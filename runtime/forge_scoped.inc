// Opt-in Forge companions for native Runtime Mods. Stage while the module
// list is single-threaded. Keep code and trampolines resident even when a
// renderer could still be finishing the last callback of a retired plugin.
extern Module *loader_load_scoped_nro(const char *, const uint8_t *, size_t, uint32_t);
typedef struct {
    Plugin plugin;
    const RmHostApi *owner;
    int error;
    bool initialized, gui_ready;
    unsigned hooks;
    InterpViews views;
    struct ScopeAsset *assets;
} Scope;
static Scope scopes[MAX_PLUGINS];
static int nscopes;
static bool staging_done;
static __thread Cpu *scope_cpu;
static pthread_mutex_t view_lock = PTHREAD_MUTEX_INITIALIZER;
static const InterpViews *enter_scope(Scope *s, InterpViews *copy) {
    const InterpViews *old = g_interp_views;
    pthread_mutex_lock(&view_lock);
    unsigned count = s->views.count;
    if (count) memcpy(copy, &s->views, offsetof(InterpViews, items) + count * sizeof copy->items[0]);
    pthread_mutex_unlock(&view_lock);
    g_interp_views = count ? copy : NULL;
    return old;
}
static uint32_t gui_args[3];
static bool gui_seen;
void forge_finish_staging(void) { staging_done = true; }

static Scope *scope_of(uint32_t addr) {
    for (int i = 0; i < nscopes; ++i) {
        Module *m = scopes[i].plugin.m;
        if (addr - m->base - m->text_off < m->text_size) return &scopes[i];
    }
    return NULL;
}

// Route without changing the caller's registers or stack arguments. Always
// keep an original, even if the guest didn't request one. This preserves
// the chain when several inactive plugins have hooked the same function.
typedef struct { Scope *scope; uint32_t entry, handler, previous; } ScopeGate;
static ScopeGate gates[256];
static unsigned ngates;
static void scope_dispatch(Cpu *c) {
    unsigned n = __atomic_load_n(&ngates, __ATOMIC_ACQUIRE);
    for (unsigned i = 0; i < n; ++i) {
        ScopeGate *g = &gates[i];
        if (g->entry != c->pc) continue;
        if (!__atomic_load_n(&g->scope->plugin.active, __ATOMIC_ACQUIRE)) {
            c->pc = g->previous;
            __attribute__((musttail)) return rt_dispatch(c);
        }
        InterpViews copy;
        const InterpViews *old = enter_scope(g->scope, &copy);
        c->pc = g->handler;
        rt_dispatch(c);
        g_interp_views = old;
        return;
    }
}
static bool scope_hook(Scope *s, uint32_t target, uint32_t handler, uint32_t *original) {
    unsigned n = ngates;
    if (!scope_cpu || !s->plugin.active || n >= sizeof gates / sizeof *gates ||
        (handler & 3) || !in_code(target)) goto failed;
    char name[64];
    snprintf(name, sizeof name, "forge:scoped-gate-%u", n);
    ScopeGate *g = &gates[n];
    // Older Forge plugins inspect the first instruction at a previous
    // detour. Give them a readable ARM entry, not an opaque HLE address.
    uint32_t stub = slot_alloc(&stub_next, FORGE_END, 16, "scope entries");
    if (!stub) goto failed;
    *g = (ScopeGate){s, hle_register(name, scope_dispatch), handler, 0};
    ST32(stub, 0xe1a00000u);      // nop
    ST32(stub + 4, 0xe51ff004u); // ldr pc, [pc, #-4]
    ST32(stub + 8, g->entry);
    __atomic_store_n(&ngates, n + 1, __ATOMIC_RELEASE);
    if (!hook_install(target, stub, true, &g->previous)) goto failed;
    *original = g->previous;
    s->hooks++;
    LOG("[forge:scope] %s hook main+%x -> %08x\n", s->plugin.name, target - main_text, handler);
    return true;
failed:
    LOG("[forge:scope] %s unsupported hook %08x\n", s->plugin.name, target);
    s->error = RM_SCOPE_HOOK;
    return false;
}
static int scope_stage(const RmHostApi *owner, const char *name, const void *bytes, uint32_t len) {
    if (staging_done || !owner || !name || !bytes || len < 128 || strlen(name) >= 256 ||
        strlen(name) <= 4 || strpbrk(name, "/\\:") || strcasecmp(name + strlen(name)-4, ".nro"))
        return RM_SCOPE_INVALID;
    for (int i = 0; i < nplugins; ++i)
        if (!strcasecmp(name, plugins[i].name)) return RM_SCOPE_DUPLICATE;
    uint32_t bss;
    memcpy(&bss, (const uint8_t *)bytes + 0x38, 4);
    uint64_t need = (uint64_t)len + bss + 0x10000;
    uint32_t *at = at_plugin + need <= PLUGIN_END ? &at_plugin : &at_high;
    if (nscopes >= MAX_PLUGINS || g_nmodules >= MAX_MODULES ||
        (at == &at_high && at_high + need > PLUGIN2_END)) return RM_SCOPE_FULL;
    Module *m = loader_load_scoped_nro(name, bytes, len, *at);
    if (!m) return RM_SCOPE_UNSUPPORTED;
    *at += (m->size + 0xffff) & ~0xffffu;
    forge_map_regions();
    interp_add_range(m->base + m->text_off, m->base + m->text_off + m->text_size);
    kernel_map_region(m->base + m->text_off, m->ro_off - m->text_off, 3, 5);
    kernel_map_region(m->base + m->ro_off, m->data_off - m->ro_off, 3, 1);
    kernel_map_region(m->base + m->data_off, m->size - m->data_off, 4, 3);
    Scope *s = &scopes[nscopes++];
    s->owner = owner;
    Plugin *p = &s->plugin;
    p->m = m;
    snprintf(p->name, sizeof p->name, "%s", name);
    p->on_load = loader_module_symbol(m, "forge_onLoad");
    p->on_init = loader_module_symbol(m, "forge_onInit");
    p->on_update = loader_module_symbol(m, "forge_onUpdate");
    p->on_imgui[FORGE_IMGUI_INIT] = loader_module_symbol(m, "forge_onImGuiInit");
    p->on_imgui[FORGE_IMGUI_RENDER] = loader_module_symbol(m, "forge_onImGuiRender");
    p->on_imgui[FORGE_IMGUI_FREE_RENDER] = loader_module_symbol(m, "forge_onImGuiFreeRender");
    LOG("[forge:scope] staged #%d %s (%u bytes)\n", nscopes, name, m->size);
    return nscopes;
}
static Scope *scope_get(const RmHostApi *api, int id) {
    return id > 0 && id <= nscopes && api && scopes[id-1].owner == api ? &scopes[id-1] : NULL;
}
// Resolve only exact assets named by the native owner. Never append a
// guest-supplied string to a host directory. Entries are immutable after init.
typedef struct ScopeAsset { struct ScopeAsset *next; char *guest, *host; } ScopeAsset;
static int scope_asset(const RmHostApi *api, int id, const char *guest, const char *host) {
    Scope *s = scope_get(api, id);
    if (!scope_cpu || !s || s->initialized || !guest || strncmp(guest, "app:/nativeNX/", 14) ||
        !host || !*host || strlen(guest) > 512) return RM_SCOPE_INVALID;
    ScopeAsset *a = calloc(1, sizeof *a);
    if (!a) return RM_SCOPE_FULL;
    a->guest = strdup(guest + 5);
    a->host = strdup(host);
    if (!a->guest || !a->host) { free(a->guest); free(a->host); free(a); return RM_SCOPE_FULL; }
    a->next = s->assets;
    s->assets = a;
    return 0;
}
const char *forge_scope_asset(const char *path) {
    Scope *s = scope_of(g_ip_last);
    if (!s || !s->plugin.active || !path || (strncmp(path, "app:/", 5) && strncmp(path, "rom:/", 5))) return NULL;
    for (ScopeAsset *a = s->assets; a; a = a->next)
        if (!strcasecmp(a->guest, path + 5)) return a->host;
    return NULL;
}
// Private read-only Forge file handles never enter nn::fs. Files are
// normally closed by the plugin, with a final sweep when it retires.
#define SCOPE_FILE_BASE 0x5fa00000u
typedef struct { Scope *owner; SDL_IOStream *file; } ScopeFile;
static ScopeFile scope_files[128];
static ScopeFile *scope_file(uint32_t h) {
    uint32_t slot = h - SCOPE_FILE_BASE;
    return slot < sizeof scope_files / sizeof *scope_files ? &scope_files[slot] : NULL;
}
static uint32_t scope_open(Scope *s, const char *path) {
    for (unsigned i = 0; i < sizeof scope_files / sizeof *scope_files; ++i) {
        ScopeFile *f = &scope_files[i];
        if (f->file) continue;
        f->file = SDL_IOFromFile(path, "rb");
        if (!f->file) break;
        f->owner = s;
        return SCOPE_FILE_BASE + i;
    }
    return 0;
}
static void scope_close(ScopeFile *f) {
    if (f->file) SDL_CloseIO(f->file);
    *f = (ScopeFile){0};
}
static int scope_views(const RmHostApi *api, int id, const RmScopedReadV1 *items, uint32_t count) {
    Scope *s = scope_get(api, id);
    if (!scope_cpu || !s || count > RM_SCOPE_VIEWS || (count && !items)) return RM_SCOPE_INVALID;
    uint64_t mask = 0;
    for (unsigned j = 0; j < count; ++j) {
        uint32_t addr = items[j].address, size = items[j].size;
        if (!size || size > 64 || addr < HEAP_BASE || addr > HEAP_BASE + HEAP_MAX - size) return RM_SCOPE_INVALID;
        mask |= 1ull << ((addr >> 12) & 63);
        mask |= 1ull << (((addr + size - 1) >> 12) & 63);
    }
    pthread_mutex_lock(&view_lock);
    s->views.base = s->plugin.m->base + s->plugin.m->text_off;
    s->views.text = s->plugin.m->text_size;
    s->views.count = count;
    s->views.pages = mask;
    if (count) memcpy(s->views.items, items, sizeof *items * count);
    pthread_mutex_unlock(&view_lock);
    return 0;
}
static int scope_stop(const RmHostApi *api, int id) {
    Scope *s = scope_get(api, id);
    if (!s) return RM_SCOPE_INVALID;
    if (__atomic_exchange_n(&s->plugin.active, false, __ATOMIC_ACQ_REL))
    {
        for (unsigned j = 0; j < sizeof scope_files / sizeof *scope_files; ++j)
            if (scope_files[j].owner == s) scope_close(scope_files+j);
        LOG("[forge:scope] stopped #%d %s\n", id, s->plugin.name);
    }
    return 0;
}
static int scope_tick(const RmHostApi *api, int id, float dt) {
    Scope *s = scope_get(api, id);
    Cpu *c = scope_cpu;
    if (!s || !c || !isfinite(dt) || dt < 0) return RM_SCOPE_INVALID;
    Plugin *p = &s->plugin;
    if (s->error) { scope_stop(api, id); return s->error; }
    Cpu saved = *c;
    InterpViews copy;
    const InterpViews *old = enter_scope(s, &copy);
    bool starting = !p->active;
    if (starting) __atomic_store_n(&p->active, true, __ATOMIC_RELEASE);
    if (!s->initialized) {
        s->initialized = true;
        p->param = hle_alloc(72);
        memset(G2H(p->param), 0, 72);
        if (p->on_load) {
            gcall(c, p->on_load, p->param, 0, 0, 0);
            ST8(p->param + 69, 0);
            unsigned major = LD16(p->param), minor = LD16(p->param+2);
            if (major > FORGE_MAJOR || (major == FORGE_MAJOR && minor > FORGE_MINOR))
                s->error = RM_SCOPE_VERSION;
            if (!s->error) gcall(c, p->on_init, 0, 0, 0, 0);
        }
    }
    if (!s->error && p->on_update) {
        c->v.f[0] = dt;
        memcpy(&c->r[0], &dt, 4);
        guest_call(c, p->on_update);
    }
    g_interp_views = old;
    *c = saved;
    if (s->error) { scope_stop(api, id); return s->error; }
    if (starting) LOG("[forge:scope] active #%d %s update=%d hooks=%u\n", id, p->name, !!p->on_update, s->hooks);
    return 0;
}
static void scope_imgui(Cpu *c, int which, uint32_t a, uint32_t b, uint32_t d) {
    if (which == FORGE_IMGUI_INIT) {
        gui_seen = true;
        gui_args[0] = a; gui_args[1] = b; gui_args[2] = d;
        for (int i = 0; i < nscopes; ++i) scopes[i].gui_ready = false;
    }
    for (int i = 0; i < nscopes; ++i) {
        Scope *s = &scopes[i];
        Plugin *p = &s->plugin;
        if (!p->active || s->error) continue;
        if (!s->gui_ready && gui_seen) {
            s->gui_ready = true;
            gcall(c, p->on_imgui[FORGE_IMGUI_INIT], gui_args[0], gui_args[1], gui_args[2], 0);
        }
        if (which != FORGE_IMGUI_INIT) gcall(c, p->on_imgui[which], a, b, d, 0);
    }
}
RM_NATIVE_EXPORT const RmScopedForgeV1 *rm_native_forge_v1(void) {
    static const RmScopedForgeV1 bridge = {sizeof bridge, 1, scope_stage, scope_tick, scope_stop, scope_views, scope_asset};
    return &bridge;
}
