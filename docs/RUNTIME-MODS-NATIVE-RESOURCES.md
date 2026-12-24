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
