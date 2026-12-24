// Test fixture for native ABI negotiation (runtime_mods_init): built with -DABI_MIN/-DABI_MAX/-DEXPECT_ABI/-DEXPECT_SIZE.
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "mod_native.h"
static char err[160];
#ifdef ABI_MIN
RM_NATIVE_EXPORT uint32_t rmod_abi_min(void) { return ABI_MIN; }
RM_NATIVE_EXPORT uint32_t rmod_abi_max(void) { return ABI_MAX; }
#endif
RM_NATIVE_EXPORT const char *rmod_last_error(void) { return err; }
RM_NATIVE_EXPORT int rmod_init(const RmHostApi *api) {
    // v13-built mods only see the 944-byte legacy table: read just the size/version prefix (never fields whose v17
    // offsets lie past 944). v17/default fixtures may use the full current header.
    const uint32_t *hdr = (const uint32_t *)api;
    uint32_t size = api ? hdr[0] : 0, version = api ? hdr[1] : 0;
#if EXPECT_ABI == 13
    if (!api || version != 13 || size != 944) {
        snprintf(err, sizeof err, "expected v13/944, got v%u/%u", version, size);
        return -1;
    }
    return 0;
#else
    if (!api || version != EXPECT_ABI || size != EXPECT_SIZE) {
        snprintf(err, sizeof err, "expected v%d/%d, got v%u/%u", EXPECT_ABI, EXPECT_SIZE, version, size);
        return -1;
    }
    if (!api->hit_context || !api->shared_set || !api->guest_call_fp || !RM_HOST_HAS_FIELD(api, guest_scan)) {
        snprintf(err, sizeof err, "v17 fields missing");
        return -1;
    }
    char msg[96];
    snprintf(msg, sizeof msg, "fixture: got v%u size=%u OK", api->version, api->size);
    api->log(api, 0, msg);
    return 0;
#endif
}
