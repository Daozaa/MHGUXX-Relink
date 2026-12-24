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
