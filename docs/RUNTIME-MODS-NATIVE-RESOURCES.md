# Optional Runtime Mods host exports

These functions are independent of the frozen Native API v17 table. Resolve
them by name on the running host (on Windows, GetProcAddress on
GetModuleHandleW(NULL)). Use the function pointer types in
`runtime/mod_native_resources.h`. A missing symbol means this capability is
unavailable. Older launchers can still load a mod that checks for it.

## rm_native_guest_arena_stats

Initialize `RmGuestArenaStats` with `.size = sizeof stats, .version = 1`.
A zero return means the snapshot is valid. Counters cover all Runtime Mods
using guest_alloc, rounded to 64 bytes. Reusable blocks stay in the arena.
The largest free span can exceed the per-request cap of 16 MiB. Neither this
span nor the sum of free bytes measures unused space in the shared HLE heap.
A new allocation may also use fresh HLE space. These numbers do not measure VRAM.

The allocator uses the smallest suitable free block and merges adjacent
free spans without crossing other HLE allocations. The 64 MiB shared heap,
16 MiB request cap, zero fill and address stability of live blocks are unchanged.

## rm_native_guest_call_ex

Pass a zero-initialized `RmGuestCallEx` with size, version 1 and an aligned
recompiled ARM function address. Set word_count to the number of core and
stack words, including ABI padding. A ten-word terrain query uses four
core registers and six stack words. For hard-float signatures set vfp_count
to the number of 32-bit lanes in use and copy float or double bits with
memcpy. The mod must know the guest signature, supply guest addresses and
handle any hidden result pointer. This entry point does no signature inference.

On success (0), read out_r and out_vfp as raw register words. A negative
return leaves outputs unchanged. Only invoke from a game-thread callback
with a valid CPU and enough guest stack for the callee. The host checks
4 KiB below the argument area. Guest writes and other game side effects
persist. Recursive use is rejected. The v17 guest_call, guest_call_fp,
guest_exec and script bindings retain their original limits.

## rm_native_query_interface

An optional provider exports
`RM_NATIVE_EXPORT const RmInterfaceHeader *rmod_query_interface(const char *name, uint32_t abi)`.
Return a pointer to the first member of a static immutable function table
beginning with `RmInterfaceHeader`, or NULL. Do not query other interfaces
while resolving one. Only the named, active native mod is consulted.

Consumers resolve `rm_native_query_interface` on the host. Supply the mod ID,
interface name, exact ABI and minimum usable table size. The host returns
NULL for an absent provider, unsupported ABI, short table or shutdown.
Declare a dependency for init-time use or query from a game-thread callback
after all mods have loaded. Use the table synchronously, check for absence,
and do not hold pointers across callbacks. This discovery API provides no
sandbox, load-on-demand, lifetime extension or hot unloading.

## rm_native_panel_focus_v1

Resolve the optional exports in this section and below with the types from
`runtime/mod_native_scoped.h`. Neither export changes the v17 host table.

After adding an interactive panel from a settings action, call
`focus(api, handle, 1)` to request foreground. The host checks ownership
and returns 1 on success. Pass 0 as the last argument to check whether the
panel is still open, including when it is temporarily hidden. Clear stale
handles before opening a new panel. The most recent request takes priority.
F1 alternates between the editor and settings without discarding the editor.
Escape or the window close control dismisses the editor. Keep persistence
and cleanup in host.frame and shutdown because hidden panels do not draw.
When the export is absent the existing panel API is still available.

## rm_native_forge_v1

Resolve the export as `RmNativeForgeV1`, call it and verify a non-null
table with abi 1 and size at least sizeof(RmScopedForgeV1). Only use this
service with trusted guest plugins. This is a compatibility feature with
no sandbox or rollback of arbitrary game writes.

1. During rmod_init, stage a basename and NRO image. The host copies the
   bytes and returns a positive owner-bound handle or a negative error.
   Loading the image reserves Forge plugin space. No guest entry point
   runs yet. A globally loaded name has priority. Separate staged packages
   can use the same basename without publishing symbols to each other.
2. In host.frame before the first tick, use asset to bind each exact
   app:/nativeNX/ path to a trusted UTF-8 host filename. The owner resolves
   the filename. Matching reads through supported Forge and ImGui file APIs
   use this package's copy. Close guest file handles promptly.
3. Optionally submit views in host.frame to replace up to 12 short reads
   of heap data for this plugin only. Each item contains 1 to 64 bytes.
   Use disjoint ranges and update them when objects change. A zero count
   clears all aliases. Only interpreter loads fully contained in a range
   see the alias. Writes, host functions and other plugins see real memory.
4. Call tick once per host.frame with elapsed seconds while equipped.
   The first call follows Forge initialization conventions. Later calls
   reuse state. A return of 0 indicates success. Stop on a negative result.
   Call stop when unequipped or during shutdown. Updates and GUI callbacks
   cease and managed hooks forward to their predecessors. Code, hook
   entries and guest globals remain resident until exit. There is no hot
   unload or automatic reversal of plugin effects.

The supported subset includes frame updates, managed Forge hooks, basic
input and logging, read-only asset access and supported ImGui entry points.
Unsupported imports, static initialization arrays, TLS and NVN callbacks
are rejected. See `RM_SCOPE_*` in the header for error codes. Provide a
resource-only fallback when the export or required functionality is absent.
