// Optional host exports. Resolve by name on the running executable. These do
// not extend RmHostApi or change the v17 ABI. Do not link them unconditionally.
#pragma once
#include <stdint.h>

typedef struct {
    uint32_t size, version;  // caller supplies sizeof(RmGuestArenaStats), 1
    uint32_t live_bytes, live_blocks;
    uint32_t reusable_bytes, free_blocks, largest_free;
} RmGuestArenaStats;

// Snapshot of the Runtime Mods arena only, not HLE headroom or GPU memory.
// Returns 0 on success. Unsupported versions / short buffers are left alone.
typedef int (*RmNativeGuestArenaStatsFn)(RmGuestArenaStats *stats);
