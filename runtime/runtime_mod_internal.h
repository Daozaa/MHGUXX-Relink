// Internal definitions shared by runtime_mod.c / runtime_mod_lua.c (not a public header).
#ifndef MHGU_RUNTIME_MOD_INTERNAL_H
#define MHGU_RUNTIME_MOD_INTERNAL_H

#include <limits.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "mod_api.h"
#include "runtime_mod.h"
#include "runtime_mod_ui.h"

typedef struct RmHost RmHost;
typedef struct RmCall RmCall;
typedef struct RmMod RmMod;

// permission bits
enum {
    RM_PERM_UI_SETTINGS = 1u << 0,
    RM_PERM_EVENT_HOST = 1u << 1,
    RM_PERM_EVENT_GAME = 1u << 2,
    RM_PERM_GUEST_HOOKS = 1u << 3,
    RM_PERM_GUEST_MEM_READ = 1u << 4,
    RM_PERM_GUEST_MEM_WRITE = 1u << 5,
};

struct RmMod {
    RmHost *host;
    char id[32];
    char name[64];
    char version[16];
    char dir[PATH_MAX];
    char lua_path[PATH_MAX];
    char native_path[PATH_MAX];
    char engine[16];  // manifest engine ("" auto, "luajit", "lua54")
    int jit;          // 2 auto, 1 on, 0 off
    uint64_t memory_max;
    uint64_t instruction_limit;
    int timeout_ms;
    uint32_t perms;
    void *lua_priv;
    // B layer (kind=native): shared library, optional rmod_shutdown, per-mod RmHostApi copy
    int is_native;
    int is_wasm;
    int wasm_aot;
    void *wasm_priv;
    char wasm_path[PATH_MAX];
    void *native_lib;
    void (*native_shutdown)(void);
    void *native_api;
    uint32_t native_abi_min, native_abi_max;  // manifest/export declared range; 0 = unspecified
    uint32_t native_abi_version;               // view actually passed to rmod_init (13 or 17)
    char *locales[8];  // locales/<code>.ini contents, or NULL
    int active, failed;
    int error_count;
    int hooks_disabled;
    int rollback_done;
};

enum { RM_SET_BOOL = 1, RM_SET_INT = 2, RM_SET_CHOICE = 3, RM_SET_TEXT = 4, RM_SET_FLOAT = 5, RM_SET_ACTION = 6 };

typedef struct RmSettingSpec {
    int kind;
    char id[40];
    char page[24];
    char key[64];
    char label[200];
    char help[512];
    char label_key[48];
    char help_key[48];
    int def_bool;
    long def_int;
    double def_float, fmin, fmax, fstep;
    char def_text[128];
    char def_choice[64];
    int nchoices;
    char choices[8][64];
    char choice_keys[8][48];
    int fn_ref;  // RM_SET_ACTION (Lua): registry ref
    void *nfn, *nuser;  // RM_SET_ACTION (native): RmActionFn + user
    int is_native_action;
    int is_wasm_action;
    void *wfn;  // RM_SET_ACTION (wasm): callback export
} RmSettingSpec;

typedef struct RmSetting {
    int active;
    RmMod *mod;
    RmSettingSpec spec;
    int page_index;
    int bval, bdef, bsaved;
    long ival, idef, isaved;
    double fval, fdef, fsaved;
    char sval[128], sdef[128], ssaved[128];
    int choice_index, choice_def, choice_saved;
} RmSetting;

// ---- host operations used by runtime_mod_lua.c (all return 0 ok, -1 error; message via rm_host_last_error)
int rm_host_current_phase(RmMod *mod);
#ifndef RM_HIT_INFO_DEFINED
#define RM_HIT_INFO_DEFINED
typedef struct {
    uint32_t attacker, attacker_is_player, is_local, target, target_id, part, damage, kind;
    uint32_t hp_before, hp_after, hp_loss, hp_known;
    uint32_t attack, attack_number, attack_kind, attack_type, attack_shooter;
    uint32_t settle_id, attack_instance_id, hit_index, contact_tick, settle_tick;
    int32_t attacker_slot, motion_value;
    int attribution;  // 0 unknown, 1 matched, 2 ambiguous
    uint32_t hp_confirmed;   // 1: HP before/after actually measured at apply (AFTER)
    uint32_t settled;        // 1: apply-stage with pending hit(s) and confirmed HP
    uint32_t positive;       // 1: settled && hp_loss > 0
    uint32_t aggregate;      // 1: >1 pending hits in one apply (do not attribute hp_loss to one hit)
    uint32_t pending_count;  // apply: number of pending hits consumed; damage-stage: 1
    uint32_t pending;        // 1: game.hit.damage stage (HP not applied yet; hp_* nil)
} RmHitInfo;
#endif
int rm_host_hit_context(RmMod *mod, long long call_id, RmHitInfo *out);
int rm_host_call_arg(RmMod *mod, long long call_id, int idx, uint32_t *out);
int rm_host_call_set_arg(RmMod *mod, long long call_id, int idx, uint32_t value);
int rm_host_call_result(RmMod *mod, long long call_id, uint32_t *out);
int rm_host_call_set_result(RmMod *mod, long long call_id, uint32_t value);
int rm_host_call_next(RmMod *mod, long long call_id);
int rm_host_call_skip(RmMod *mod, long long call_id, uint32_t value);
int rm_host_setting_add(RmMod *mod, const RmSettingSpec *spec, int *out_slot);
int rm_host_config_get(RmMod *mod, const char *key, int *kind, int *bval, long *ival, double *fval, char *sval, size_t sval_size);
int rm_host_setting_locale(RmMod *mod, const char *id, const char *label_key, const char *help_key);
int rm_host_hook_add(RmMod *mod, const char *point, int phase, int priority, int fn_ref, int flags, int *out_handle);
int rm_host_insn_add(RmMod *mod, uint32_t addr, int phase, int priority, int fn_ref, int is_native, void *nfn, void *nuser, int is_wasm, void *wfn, int *out_handle);
int rm_host_insn_remove(RmMod *mod, int handle);
int rm_host_insn_skip(RmMod *mod, long long call_id, uint32_t next_pc);
int rm_host_ui_panel_add(RmMod *mod, const char *title, int fn_ref, int is_native, void *nfn, void *nuser, int is_wasm, void *wfn, int *out_handle);
int rm_host_ui_panel_add_ex(RmMod *mod, const char *title, int fn_ref, int is_native, void *nfn, void *nuser, int is_wasm,
                            void *wfn, int input, int has_pos, float px, float py, int has_size, float pw, float ph, int *out_handle);
int rm_host_ui_page_add(RmMod *mod, const char *title, int fn_ref, int is_native, void *nfn, void *nuser, int is_wasm, void *wfn, int *out_handle);
int rm_host_ui_panel_remove(RmMod *mod, int handle);
void rm_host_ui_text(const char *text);
int rm_host_ui_button(const char *label);
int rm_host_ui_checkbox(const char *label, int value);
double rm_host_ui_slider(const char *label, double value, double min, double max, double step);
int rm_host_ui_input(const char *label, char *buf, int size);
int rm_host_ui_select(const char *label, const char *options, int index);
int rm_host_ui_table(const char *label, const char *data);
unsigned char *rm_image_decode_rgba(const unsigned char *data, int len, int *w, int *h);  // malloc'd RGBA8; free() it
void rm_host_set_error(const char *fmt, ...);
int rm_host_input_code(const char *name);
int rm_host_keybind_get(const char *row, char *out, int outsz);
int rm_host_keybind_mod(const char *row, char *out, int outsz);
int rm_host_keybind_set(const char *row, const char *text);
int rm_host_input_down(int code);
int rm_host_input_pressed(int code);
int rm_host_input_released(int code);
int rm_host_input_key_pressed(char *out, int outsz);
void rm_host_input_mouse(float *x, float *y, uint32_t *buttons, int *inside, float *dx, float *dy);
void rm_host_input_mouse_free(int v);
void rm_host_input_sticks(float *lx, float *ly, float *rx, float *ry);
int rm_host_input_touch(float *x, float *y);
int rm_host_input_mouse_free_state(void);
int rm_host_net_tcp_connect(const char *host, int port, int timeout_ms);
int rm_host_net_tcp_listen(int port, int *out_port);
int rm_host_net_accept(int handle, int timeout_ms);
int rm_host_net_send(int handle, const void *data, int len);
int rm_host_net_recv(int handle, void *buf, int max, int timeout_ms);
int rm_host_net_udp_open(int port, int *out_port);
int rm_host_net_sendto(int handle, const char *host, int port, const void *data, int len);
int rm_host_net_recvfrom(int handle, void *buf, int max, int timeout_ms, char *host, int hostsz, int *port);
void rm_host_net_close(int handle);
int rm_host_net_resolve(const char *host, char *out, int outsz);
int rm_host_save_exists(const char *rel);
int rm_host_save_tx_begin(void);
int rm_host_save_tx_write(const char *rel, const void *data, int len);
int rm_host_save_tx_delete(const char *rel);
int rm_host_save_tx_commit(void);
int rm_host_save_tx_discard(void);
int rm_host_save_tx_status(void);
int rm_host_save_tx_recover(void);
int rm_host_save_write(const char *rel, const void *data, int len);
int rm_host_save_delete(const char *rel);
int rm_host_data_exists(RmMod *mod, const char *rel);
int rm_host_data_read(RmMod *mod, const char *rel, void **out, int *out_len, int max);
int rm_host_data_write(RmMod *mod, const char *rel, const void *data, int len);
int rm_host_data_delete(RmMod *mod, const char *rel);
int rm_host_save_read(const char *rel, void **out, int *out_len, int max);
int rm_host_shared_set(RmMod *mod, const char *key, const void *data, int len);
int rm_host_shared_exists(RmMod *mod, const char *key);
int rm_host_shared_get(RmMod *mod, const char *key, void **out, int *out_len);
int rm_host_shared_delete(RmMod *mod, const char *key);
int rm_host_shared_list_count(RmMod *mod);
const char *rm_host_shared_list_at(RmMod *mod, int index);
int rm_host_shared_list_prepare(RmMod *mod);
int rm_host_romfs_list_count(const char *dir);
int rm_host_romfs_list_at(const char *dir, int index, char *out, int outsz);
int rm_host_asset_list_count(RmMod *mod, const char *dir);
int rm_host_asset_list_at(RmMod *mod, const char *dir, int index, char *out, int outsz);
int rm_host_data_list_count(RmMod *mod, const char *dir);
int rm_host_data_list_at(RmMod *mod, const char *dir, int index, char *out, int outsz);
int rm_host_romfs_exists(const char *path);
int rm_host_romfs_read(const char *path, void **out, int *out_len, int max);
int rm_host_asset_read(RmMod *mod, const char *path, void **out, int *out_len);
void rm_host_asset_free(void *p);
int rm_host_ui_texture_raw(const void *rgba, int w, int h);
int rm_host_ui_texture_file(RmMod *mod, const char *path);
void rm_host_ui_texture_destroy(int handle);
void rm_host_ui_space(float h);
void rm_host_ui_rect(float x, float y, float w, float h, uint32_t color);
void rm_host_ui_line(float x1, float y1, float x2, float y2, float thickness, uint32_t color);
void rm_host_ui_text_at(float x, float y, const char *text, uint32_t color);
void rm_host_ui_image(int handle, float w, float h);
void rm_host_ui_image_at(int handle, float x, float y, float w, float h);
void rm_host_ui_progress(float x, float y, float w, float h, float frac, uint32_t fg, uint32_t bg);
float rm_host_ui_content_w(void);
float rm_host_ui_content_h(void);
int rm_host_ui_tree(const char *label);
void rm_host_ui_tree_end(void);
int rm_host_hook_add_addr(RmMod *mod, uint32_t addr, int phase, int priority, int fn_ref, int flags, int *out_handle);
int rm_host_hook_remove(RmMod *mod, int handle);
uint32_t rm_host_game_base(void);
uint32_t rm_host_point_addr(const char *name);
int rm_host_guest_call(RmMod *mod, uint32_t addr, const uint32_t *args, int nargs, uint32_t *out);
int rm_host_guest_call_fp(RmMod *mod, uint32_t addr, const uint32_t *ints, int nints,
                          const float *floats, int nfloats, const double *doubles, int ndoubles,
                          uint32_t *out_r0, float *out_f0, double *out_d0);
uint32_t rm_host_guest_alloc(RmMod *mod, uint32_t size);
int rm_host_guest_free(RmMod *mod, uint32_t addr);
int rm_host_guest_exec(RmMod *mod, uint32_t addr, const uint32_t *args, int nargs, uint32_t *out);
int rm_host_wasm_hook_add(RmMod *mod, const char *point, int phase, int priority, void *wfn, int flags, int *out_handle);
int rm_host_wasm_hook_add_addr(RmMod *mod, uint32_t addr, int phase, int priority, void *wfn, int flags, int *out_handle);
int rm_host_wasm_event_add(RmMod *mod, const char *name, int priority, void *wfn, int *out_handle);
int rm_host_wasm_call_arg(RmMod *mod, long long call_id, int idx, uint32_t *out);
int rm_host_wasm_call_set_arg(RmMod *mod, long long call_id, int idx, uint32_t value);
int rm_host_wasm_call_result(RmMod *mod, long long call_id, uint32_t *out);
int rm_host_wasm_call_set_result(RmMod *mod, long long call_id, uint32_t value);
int rm_host_wasm_call_next(RmMod *mod, long long call_id);
int rm_host_wasm_call_skip(RmMod *mod, long long call_id, uint32_t value);
int rm_host_guest_scan(RmMod *mod, const void *pat, int plen, uint32_t start, uint32_t size, uint32_t *out, int max);
int rm_host_event_add(RmMod *mod, const char *name, int priority, int fn_ref, int *out_handle);
int rm_host_event_remove(RmMod *mod, int handle);
int rm_host_mod_loaded(RmMod *mod, const char *id);
const char *rm_host_mod_version(RmMod *mod, const char *id);
int rm_host_guest_read32(RmMod *mod, uint32_t addr, uint32_t *out);
int rm_host_guest_write32(RmMod *mod, uint32_t addr, uint32_t value);
int rm_host_guest_read_bytes(RmMod *mod, uint32_t addr, void *out, int len);
int rm_host_guest_write_bytes(RmMod *mod, uint32_t addr, const void *data, int len);
int rm_host_patch_add(RmMod *mod, uint32_t addr, const void *bytes, int len, const char *label, int *out_handle);
int rm_host_patch_remove(RmMod *mod, int handle);
void rm_host_log(RmMod *mod, int level, const char *msg);
void rm_host_notify(RmMod *mod, const char *title, const char *text);
const char *rm_host_last_error(void);

#endif
