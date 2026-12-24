// P4.3 native ABI v9 probe mod: keybind rows, RomFS read, TCP/UDP loopback, HUD panel, input snapshot.
#include "mod_native.h"
#include "mod_native_resources.h"
#include <stdio.h>
#include <string.h>

static int g_frame_done;
static struct {
    RmInterfaceHeader header;
    const RmHostApi *api;
    int hud, page;
} panel_probe;

RM_NATIVE_EXPORT const RmInterfaceHeader *rmod_query_interface(const char *name, uint32_t abi) {
    static const RmInterfaceHeader table = { sizeof table, 1 };
    (void)abi;  // Return a fixed version to exercise host-side validation.
    if (!strcmp(name, "panels")) return &panel_probe.header;
    return !strcmp(name, "probe") ? &table : NULL;
}

static void on_panel(const RmHostApi *api, void *user) {
    (void)user;
    api->ui_text(api, "native hud");
    api->ui_progress(0, 0, 100, 8, 0.5f, 0x50D070FFu, 0x223344FFu);
}

static void on_page(const RmHostApi *api, void *user) {
    (void)user;
    api->ui_text(api, "native page");
}

static void on_frame(const RmHostApi *api, void *user, const char *name, double dt) {
    (void)user; (void)name; (void)dt;
    if (g_frame_done) return;
    g_frame_done = 1;
    char key[64] = "";
    int kp = api->input_key_pressed(api, key, (int)sizeof key);
    float x = 0, y = 0, dx = 0, dy = 0; uint32_t btn = 0; int inside = 0;
    api->input_mouse(api, &x, &y, &btn, &inside, &dx, &dy);
    int down = api->input_down(api, 44), pr = api->input_pressed(api, 44), pad = api->input_down(api, 0x2000);
    float slx = 0, sly = 0, srx = 0, sry = 0, tx = 0, ty = 0;
    api->input_sticks(api, &slx, &sly, &srx, &sry);
    int touch = api->input_touch(api, &tx, &ty);
    // P5 hard-float: 4 ints r0-r3 + 3 floats s0-s2 (feedback layout) -> r0=0x600d, f0=6.0
    uint32_t fpi[4] = {0x1234u, 0u, 5001u, 0x81u}; float fpf[3] = {6.0f, 0.0f, 1.0f};
    uint32_t fpr = 0; float fpf0 = 0; double fpd0 = 0;
    int fp_ok = api->guest_call_fp(api, 0x220108, fpi, 4, fpf, 3, NULL, 0, &fpr, &fpf0, &fpd0) == 0 && fpr == 0x600du && fpf0 == 6.0f;
    api->input_mouse_free(api, 1);
    // v10 guest arena + ARM execution (headless stub sums args; real game executes mov/bx-lr bytes)
    uint32_t ga = api->guest_alloc(api, 64), gout = 0;
    int gok = 0;
    if (ga) {
        const unsigned char code[8] = {0x2A, 0x00, 0xA0, 0xE3, 0x1E, 0xFF, 0x2F, 0xE1};  // mov r0,#42; bx lr
        if (api->guest_write_bytes(api, ga, code, 8) == 0) {
            uint32_t ga_args[2] = {3, 4};
            if (api->guest_exec(api, ga, ga_args, 2, &gout) == 0 && gout == 42) gok = 1;
        }
        api->guest_free(api, ga);
    }
    char msg[220];
    snprintf(msg, sizeof msg, "down=%d pressed=%d key=%s mouse=%.1f/%u/%d btn2=%d guest=%d/%u sticks=%.1f/%.1f/%.1f/%.1f touch=%d/%.0f/%.0f fp=%d",
             down, pr, kp ? key : "-", x, btn, inside, pad, gok, gout, slx, sly, srx, sry, touch, tx, ty, fp_ok);
    api->notify(api, "native-p4", msg);
    api->input_mouse_free(api, 0);
}

RM_NATIVE_EXPORT int rmod_init(const RmHostApi *api) {
    if (!api || api->size < sizeof(RmHostApi) || api->version != RM_NATIVE_API_VERSION) return 1;
    // keybind rows
    const char *rows[32];
    int nrows = api->keybind_rows(api, rows, 32);
    if (nrows != 23) return 2;
    char kb[64] = "";
    if (api->keybind_get(api, "B", kb, (int)sizeof kb) != 1 || strcmp(kb, "Space")) return 3;
    if (api->keybind_set(api, "B", "G") != 1) return 4;
    if (api->keybind_mod(api, "B", kb, (int)sizeof kb) != 1 || strcmp(kb, "G")) return 5;
    if (api->keybind_set(api, "B", NULL) != 1 || api->keybind_mod(api, "B", kb, (int)sizeof kb) != 0) return 6;
    if (api->keybind_set(api, "Nope", "G") != -1) return 7;
    // RomFS
    void *rb = NULL; int rl = 0;
    if (!api->romfs_exists(api, "app:/nativeNX/romfs-test.txt")) return 8;
    if (api->romfs_read(api, "app:/nativeNX/romfs-test.txt", &rb, &rl, 4096) != 0 || !rb || rl != 11 || memcmp(rb, "romfs-hello", 11)) {
        if (rb) api->asset_free(rb);
        return 9;
    }
    api->asset_free(rb);
    // TCP/UDP loopback
    int port = 0;
    int ls = api->net_tcp_listen(api, 0, &port); if (ls <= 0) return 10;
    int c = api->net_tcp_connect(api, "127.0.0.1", port, 1000); if (c <= 0) return 11;
    int s = api->net_accept(api, ls, 1000); if (s <= 0) return 12;
    if (api->net_send(api, c, "nhello", 6) != 6) return 13;
    char buf[32]; memset(buf, 0, sizeof buf);
    if (api->net_recv(api, s, buf, 32, 1000) != 6 || memcmp(buf, "nhello", 6)) return 14;
    int u = api->net_udp_open(api, 0, &port); if (u <= 0) return 15;
    if (api->net_sendto(api, u, "127.0.0.1", port, "np", 2) != 2) return 16;
    int rp = 0; char rh[64] = "";
    if (api->net_recvfrom(api, u, buf, 32, 1000, rh, (int)sizeof rh, &rp) != 2 || memcmp(buf, "np", 2)) return 17;
    api->net_close(api, ls); api->net_close(api, c); api->net_close(api, s); api->net_close(api, u);
    char ip[64] = "";
    if (api->net_resolve(api, "localhost", ip, (int)sizeof ip) != 0 || strcmp(ip, "127.0.0.1")) return 18;
    // v10 save/data store
    if (api->save_write(api, "save_0/native-p4.txt", "nsave", 5) != 0) return 21;
    char sbuf[16]; void *sr = NULL; int srl = 0;
    if (!api->save_exists(api, "save_0/native-p4.txt") || api->save_read(api, "save_0/native-p4.txt", &sr, &srl, 64) != 0 || srl != 5 || memcmp(sr, "nsave", 5)) return 22;
    api->asset_free(sr);
    if (api->save_delete(api, "save_0/native-p4.txt") != 0 || api->save_exists(api, "save_0/native-p4.txt")) return 23;
    if (api->data_write(api, "state/native.txt", "ndata", 5) != 0) return 24;
    if (!api->data_exists(api, "state/native.txt") || api->data_read(api, "state/native.txt", &sr, &srl, 64) != 0 || srl != 5 || memcmp(sr, "ndata", 5)) return 25;
    api->asset_free(sr);
    (void)sbuf;
    // v11 enumeration
    if (api->romfs_list_count(api, "nativeNX") != 2) return 26;
    char ln[128];
    if (!api->romfs_list_at(api, "nativeNX", 0, ln, (int)sizeof ln) || strncmp(ln, "nativeNX/", 9)) return 27;
    if (api->asset_list_count(api, "") < 2) return 28;  // mod.ini + main.lua
    if (api->data_list_count(api, "state") != 1) return 29;
    if (!api->data_list_at(api, "state", 0, ln, (int)sizeof ln) || strcmp(ln, "state/native.txt")) return 30;
    // HUD panel + host.frame event for input snapshot
    int hp = 0;
    if (api->ui_panel_add_ex(api, "P4 HUD", on_panel, NULL, 0, 1, 120, 40, 1, 160, 48, &hp) != 0) return 19;
    // v13: full-page view + save transaction
    int pg = 0;
    if (api->ui_page_add(api, "P4 Page", on_page, NULL, &pg) != 0) return 20;
    panel_probe.header.size = sizeof panel_probe;
    panel_probe.header.abi = 1;
    panel_probe.api = api;
    panel_probe.hud = hp;
    panel_probe.page = pg;
    if (api->save_tx_begin(api) != 0 || api->save_tx_status(api) != 0) return 31;
    if (api->save_tx_write(api, "save_0/native-tx.txt", "ntx", 3) != 0) return 32;
    if (api->save_tx_status(api) != 1) return 33;
    if (api->save_exists(api, "save_0/native-tx.txt")) return 34;
    if (api->save_tx_commit(api) != 0) return 35;
    if (!api->save_exists(api, "save_0/native-tx.txt")) return 36;
    if (api->save_tx_begin(api) != 0 || api->save_tx_delete(api, "save_0/native-tx.txt") != 0 || api->save_tx_commit(api) != 0) return 37;
    if (api->save_exists(api, "save_0/native-tx.txt")) return 38;
    // v16 shared state KV
    if (api->shared_set(api, "native-p4.kv", "nv", 2) != 0) return 40;
    void *sv = NULL; int sl = 0;
    if (!api->shared_exists(api, "native-p4.kv") || api->shared_get(api, "native-p4.kv", &sv, &sl) != 0 || sl != 2 || memcmp(sv, "nv", 2)) return 41;
    api->asset_free(sv);
    if (api->shared_delete(api, "native-p4.kv") != 0 || api->shared_exists(api, "native-p4.kv")) return 42;
    int h = 0;
    if (api->event_add(api, "host.frame", 0, on_frame, NULL, &h) != 0) return 20;
    api->log(api, 0, "native-p4 init ok");
    return 0;
}
