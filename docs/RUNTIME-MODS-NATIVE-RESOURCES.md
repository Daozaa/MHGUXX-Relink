# Optional Runtime Mod panel and Forge APIs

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
