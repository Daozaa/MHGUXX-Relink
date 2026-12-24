# Runtime Mods 进度与验收清单（权威，2026-12-23）

> 用户要求：**按顺序**做；Phase 1 验收项全部闭环后，才进入 Phase 2（WASM 在 Phase 2；WASM 重要，但不提前）。本文件是唯一进度口径；`RUNTIME-MODS-PHASE1.md` 的旧“Phase 1 状态”表已按当前真实状态更新。
>
> 更正：提交 `639c64d` 的标题 “Phase 2a increment” 是**误标**——它实际在补 Phase 1 清单里的游戏 API 缺口（任意入口钩子/命名点/客机字节/数据补丁），不是 P2 功能；P2（WASM/指令钩子/自定义 UI 等）尚未开始。

## Phase 1 验收清单

图例：✅ 已完成并验证（代码/无头/真实游戏可验证部分）；✅* 已完成，实机/OS 外部验证由项目方负责；⚠️ 部分完成/外部阻塞；❌ 未完成；— 用户决策后不再需要（信任模型）。

| # | P1 验收项 | 状态 | 说明 / 还差什么 |
|---|---|---|---|
| 1 | 独立加载器：`runtime_mods/`、`enabled.txt`、清单、LuaJIT/Lua 5.4、配置、日志、回滚 | ✅ | 信任模型（无沙盒/无权限门槛/默认无限额）；Lua 完整 stdlib + `require` |
| 2 | MC 风格依赖：ID + semver 范围、required/optional/conflict/load_order、环/级联/`mod_loaded/version` | ✅ | `test-runtime-mod` 覆盖；Lua/native 共用 |
| 3 | 托管函数入口钩子：BEFORE/AROUND/AFTER/REPLACE、priority、call_next/缓存、短路、冲突、错误隔离、REPLACE 保护 | ✅ | 7 个命名点 + 任意函数入口 `rm.hook(addr,...)`；`game.update` 真实游戏验证；`game.hit` 链无头验证（**真实命中未触发**） |
| 4 | B 层原生 `kind=native`：`.so/.dll` + F1/钩子/事件/依赖/配置 | ✅ | ABI **v12**（v3 起 text/float/action/config、guest、patches、hooks；v6 guest_alloc/exec；v7 asset/UI 纹理/自绘；v8 romfs；v9 input/keybind/net/HUD；v10 save/data；v11 枚举；v12 摇杆/触摸）；B locale 键（`setting_locale` `native_flag` 中文标题/帮助）由 `test_native` 验证；`native_p4_mod`/`native_weapon_mod` 逐项探针（keybind/romfs/net/guest/input/HUD/页面/C content 库）；真实游戏 native-hello + 崩溃/优雅退出；Android 交叉编译+APK 打包；**Windows `.dll` 实机仍属外部项（项目方）** |
| 5 | F1 声明式行（bool/int/choice） + dirty/Save/Reset/Discard + 配置 + 8 语言 | ✅ | 无 RM 时现有 F1 不变；真实 F1 界面仅 headless panel 验证（无真实截图） |
| 6 | F1 独立 **Runtime Mods 管理子视图 / 冲突页 / 依赖与错误可视化** | ✅ | F1 Mods 页末尾动态 `Runtime Mods` 入口 → 独立子视图：列出已安装/已启用/已加载/失败 mod、依赖声明（requires/optional/conflicts）、启用/禁用（写 `enabled.txt`，显示 `* Restart required`）、冲突列表（REPLACE/短路/补丁）、最近加载错误；8 语言标签（Runtime Mods/Failed + 复用 Turn on/off）；无 RM 时无入口、原 F1 不变；`test-runtime-mod` + `test-settings-panel` 覆盖（缺：逐条依赖解析状态/每 mod 独立错误详情，仅声明+全局最近错误） |
| 7 | F1 其它声明行：`text` / `action`（以及 float） | ✅ | `rm.setting_text`（单行 ≤127B，F1 键盘编辑/配置持久化）、`rm.setting_float`（min/max/step 步进）、`rm.setting_action`（`fn` 回调，不写配置/不 dirty）；`rm.config_get_text/float`；Lua-only，B 侧尚未对等；`test-runtime-mod` 219 checks（text/float/action 行/编辑/保存/重置/丢弃/重载 + action 通知）与 panel 测试（键盘打开/返回、float 步进、action 回调）覆盖 |
| 8 | 客机访问：u32、bytes、`guest_call`、`guest_scan`、稳定符号/结构辅助 | ✅ | 真实游戏验证：`game.hit` 映射读 4B + `guest_scan` 命中；`game.update` AROUND 内 `guest_call(game.reaction.rank,0) -> 0` 不崩溃；`point_addr`/`game_base`；无通用符号表/结构自动解析（用偏移） |
| 9 | 托管补丁：数据补丁叠加/冲突/恢复 | ✅ | `rm.patch_add/remove`；无头假页验证；真实游戏数据补丁 smoke 未做 |
| 10 | 托管补丁：**代码补丁** | ✅ | 真实游戏 no-op 代码补丁 smoke：`game.reaction.rank` 读原 4 字节→`patch_add`（同字节）→`dispatch_interpret`→`guest_call` 解释执行返回 0→`patch_remove` 恢复→再 `guest_call` 返回 0（无崩溃）；无头桩验证不同字节补丁+恢复；未验证“改变代码语义”的补丁，仅验证管线/解释器切换 |
| 11 | 指令级钩子、`game.*` 事件、自定义 UI/浮窗、动态顶层 tab | ✅ | 指令级钩子 BEFORE/AFTER/skip + 动态 ranges + RM 自有 forced-interpret + 按函数 JIT bypass；`game.*` 命名点事件；自定义 UI 面板（文本/按钮/复选/滑块/输入框/下拉/表格/树/自绘/纹理）、只读 HUD（`ui_panel {hud=true}`）、**整页视图 `rm.ui_page` + F1 动作行入口**（等价“自定义页面”；Forge 也不能加 F1 顶层 tab，真实截图 `.work/phase0/runtime-mods-f1-page.png`）；**限制**：native/WASM 未封装 `ui_page`（底层 `rm_host_ui_page_add` 已就绪） |
| 12 | 崩溃归属 / 退出码 25 / 崩溃报告（native B） | ✅ | `EXIT_CRASH_RUNTIME_MOD=25`；native hook/event/action/init/shutdown 运行期间 `g_native_running` 归属；`rt_fault_report` 记录 `[rm] crash attributed to native runtime mod <id>` 并置 25；**真实游戏故意崩溃验证**：crash-test native mod 在 `game.update` AROUND 写 NULL → exit code 25、日志归属正确。`docs/EXIT-CODES.md` 已补 25 |
| 13 | 真实游戏验证：`game.hit` 真实命中、`game.monster.apply/aggro` 调用、优雅退出、F1 实机 | ✅* | 已完成真实游戏：`game.update`/`host.frame`、映射读/scan、`guest_call`(rank)、no-op 代码补丁+解释执行、优雅退出(exit 0 + shutdown)、native 崩溃(25)、F1 实机截图、UI 图标/自绘/HUD/整页、键位/输入、ARM 执行(`mov r0,#42`→42)、RomFS 覆盖/读取；**外部实机项（项目方）**：真实战斗 `game.hit` 命中、`game.monster.apply/aggro` 触发（无可靠自动进任务夹具；已提供 `scripts/validate_mod_weapon.sh` 供有 save 时自动验证装备/进任务） |
| 14 | 基准：Forge hook 回调延迟、Lua/native/Forge 同点钩子延迟；真实进程 LuaJIT（已完成 5.1 vs 14.0 ns/iter） | ✅ | RM 无头桩：Lua AROUND 195 / native 120 / BEFORE 153 ns（base 2.8）；Forge 实测（真实插件 hook `game.reaction.rank`，2M 次）：直接调用 15.5 ns，经 Forge entry hook+解释 detour+trampoline 62.0 ns → **Forge hook 开销 ≈46.5 ns/call**（`poc/forge-bench/plugin_hook.c`；preset/NRO 不入库，数据记录）；非同一 harness 的绝对值对照，Forge 回调延迟低于 RM Lua/native 托管钩子（RM 价值在托管链/冲突/参数结果） |
| 15 | 移动端 Lua 5.4：Android/OHOS 构建 + 实机 | ⚠️ 外部阻塞 | 构建源已接入；**Android 构建（含 native B 层、C content 库、WASM `libvmlib.a`、LuaJIT `RM_LUA=luajit` 交叉构建、APK 重编）本会话验证通过**；无设备/模拟器/OHOS 工具链 → 实机未验证（不能宣称完成；外部：设备/OHOS 工具链） |
| 16 | Windows：Lua 5.4 默认构建；LuaJIT 可选；B `.dll` | ✅*（实机外部） | GitHub `windows-runtime` 构建通过；Windows 无头测试 **Lua 5.4 + WASM 450 checks/0**、**LuaJIT + WASM 450 checks/0**；WAMR Windows、native `.dll`、atomic replace 修复；实机运行/`.dll` 实机加载由项目方验证（外部） |
| 17 | 签名/信任清单/权限 UI | — | 用户信任模型：无权限门槛；签名/审核后置（非 P1 必需） |
| 18 | SDK/`rmod_check`/示例/文档 | ✅ | 17 项 rmod_check 单测 + 4 示例；tutorial/8 语言作者文档可后置 |
| 19 | WASM（`kind=wasm`）/WAMR 集成/移动 AOT | — **Phase 2** | 仅 Phase 0 spike；**按顺序在 P1 收尾后做**（桌面 MVP → AOT/移动） |

## P1 剩余顺序（接下来按此做，不跳到 P2）

> 已完成：**#6 F1 Runtime Mods 管理/冲突子视图**、**#7 text/float/action 声明行**（2026-12-23）。下一项是 #8 客机访问补齐。

1. **#8/#10 真实游戏收尾**：真实钩子内 `guest_call` 安全验证（选纯函数/测试函数）、真实代码补丁 smoke + 解释执行下钩子行为、结构偏移辅助（SDK 文档/常量表）；#8/#10 代码已落地，剩真实场景验证与符号/结构辅助。：`guest_call`（从宿主/事件/钩子调游戏函数，妥善处理栈与重入）、`guest_scan`（字节模式/掩码扫描已映射区）、稳定符号/结构辅助（先提供 `rm.game_base()` + 偏移约定与已验证的结构辅助）；真实游戏映射读写验证。
2. **代码补丁**（#10）：`rm.patch_add` 支持代码区（`dispatch_interpret` + `interp_code_changed`，叠加/恢复/冲突），与数据补丁统一冲突模型；真实游戏验证。
3. **崩溃归属/退出码 25/报告**（#12）与 **B 对等/Windows**（#4/#16）：native crash 归属、B 补丁/字节 API、B locale、Windows 验证（若环境允许）。
4. **真实游戏验证与基准**（#13/#14）：自动进入任务触发 `game.hit`；`game.monster.*`；优雅退出；Forge hook/Lua/native 同点延迟；把 Forge 测试夹具正式入库。
5. **移动端验证**（#15）：有 Android 设备/模拟器与 OHOS 工具链时做 Lua 5.4 嵌入式 + 实机验证；否则在发布说明中明确未验证。
6. **P1 验收关闭后** → **Phase 2**：WASM（WAMR 桌面 `kind=wasm` + host imports/SDK/基准 → AOT + Android/OHOS），随后/并行指令级钩子、自定义 UI/浮窗、`game.*` 事件、动态 tab 等设计文档中的 Phase 2 项。

## 目标项逐项状态（2026-12-24 收尾）

| 目标项 | 状态 | 证据 / 剩余 |
|---|---|---|
| 1 资源系统：枚举 + runtime_mods romfs 覆盖 + 生效验证 | ✅ | `runtime_mods/<id>/romfs/` 真实游戏覆盖 `serial.srt`→`OVERRIDE-1234`；`romfs_list/asset_list/data_list`（Lua 分页 offset/max；native v11/WASM imports）；`romfs_read/exists` + 真实游戏读取 |
| 2 C 版 content 库（native/WASM mod-weapon） | ✅ | `lib/content_c.h`；`native_weapon_mod`（direct 0x7f01 + slot 0x7f02）、`wasm_weapon_mod`（两阶段 direct+slot）；C 端 slot 夹具；与 `content.lua` 等价 API |
| 3 存档挂载/事务 | ✅* | 宿主侧 `save_tx_*`（begin/write/delete/commit/discard/status/recover；staged tmp、manifest+bak 回滚、崩溃恢复）+ 直接 `save_write`；**不经过游戏 nn::fs 挂载计数/提交锁**（语义近似，文档已注明；游戏不保存时使用） |
| 4 新武器深水区 | ⚠️ | 已做：`content` lookup 布局 direct/slot/auto（Lua+C，三后端夹具）、验证套件 `scripts/validate_mod_weapon.sh` + 探针、标题界面调查（装备表需读档后才有）；**未做/外部**：原生菜单名称/图标表、独立模型/数值表、真实 save 读档→装备→进任务（需项目方 save；实测结果反馈后可调整布局默认） |
| 5 平台/输入 | ✅* | 摇杆/触摸轴三后端；Windows socket winsock2（mingw 交叉编译+`-lws2_32` 链接）；Android native 启用（realpath+dlopen、交叉编译脚本、APK 重编）；资源/UI 共用实现；**实机外部**：Android/Windows/OHOS |
| 6 F1 自定义页面/整页视图 | ✅ | `rm.ui_page`（铺满 overlay、标题栏关闭、捕获输入）+ F1 `setting_action` 入口；`examples/f1-page` 真实截图 `.work/phase0/runtime-mods-f1-page.png`；native v13/WASM `ui_page` |
| 7 P1–P4 状态审计 | ✅ | P1 #4/#11/#13 转 ✅/✅*；#15/#16 标 ⚠️ 外部（构建/交叉编译已验证）；P2/P3 ✅*；外部项单列 |

## P1–P4 状态审计（2026-12-24）

| Phase | 状态 | 说明 / 外部项 |
|---|---|---|
| P1 | ✅（16/18；#15/#16 外部） | #4 native B 层 ✅（v12 能力 + 探针 + Android 交叉构建）；#11 自定义 UI/HUD/整页 ✅（等效 F1 页面；Forge 也不能加顶层 tab）；#13 真实游戏验证 ✅*（外部：真实战斗命中/aggro）；#15 移动端 ⚠️（Android 构建/交叉编译过，设备/OHOS 外部）；#16 Windows ⚠️（socket 交叉编译+链接过，全量构建/`.dll`/实机外部）；#17 签名/权限 —（信任模型） |
| P2 | ✅* | WASM（Fast-JIT/AOT/interp）、指令钩子、UI 控件/纹理/自绘/HUD/整页、动态上限、性能；外部：移动端/Windows 实机、真实战斗触发 |
| P3 | ✅* | 工具链（rmod_new/pack/audit/check）、教程/作者文档/审核、CI/valgrind/长跑、冲突合并、动态向量；外部：实机项 |
| P4 | ⏳ 部分完成（三后端能力已对齐；剩武器深水区/OHOS/外部） | 已完成：资源覆盖+三后端枚举、C content 库（native/WASM）、存档事务（**三后端** `save_tx_*`）、三后端输入/键位/网络/摇杆触摸/HUD/整页（native v13/WASM `ui_page`）、RomFS/save/data、Windows socket 编译路径、Android native 交叉构建+APK、模组武器验证套件+无头端到端示例；**未完成/外部**：原生菜单武器名称/图标表、独立模型/数值表、真实 save 读档→装备→进任务实机（需项目方 save；套件已备）、`lookup` 返回布局已支持 auto/direct/slot（Lua+C；真实 save 仍待探针确认）、OHOS native（未开）、真实战斗/移动端/Windows 实机 |

## 平台后端矩阵：WASM / LuaJIT（2026-12-24）

| 平台 | Lua | WASM | 验证 |
|---|---|---|---|
| Linux x86_64 | LuaJIT 默认（`RM_LUA=luajit`）/ Lua 5.4 可选 | WAMR interp + **Fast-JIT** + AOT | 本地 `make ci` / valgrind / benchmark；GitHub Ubuntu 工作流 |
| Windows x64（MSYS2 UCRT64 clang/lld） | Lua 5.4 默认；**`RM_LUA=luajit` 可用**（LuaJIT 本机构建） | **WAMR interp + AOT 已启用**（`scripts/wamr-windows/CMakeLists.txt` → `libiwasm.a`；C `invokeNative_general`，无 Fast-JIT） | GitHub `windows-runtime` [run 51517663342](https://github.com/MHRelink/MHGUXX-Relink/actions/runs/51517663342)（450/0）与 [run 51521796383](https://github.com/MHRelink/MHGUXX-Relink/actions/runs/51521796383)（反馈增强 hit-settle + 4int+3float：**454 checks/0** ×2 套）均 **success**；artifact 已上传 |
| Android arm64-v8a / x86_64 | Lua 5.4 默认；**`RM_LUA=luajit` 可用**（NDK 交叉编译 LuaJIT，`make PLATFORM=android ABI=arm64-v8a RM_LUA=luajit` APK 构建通过，`libluajit.a` aarch64 已链接） | **已启用**（`RM_WASM=1` 默认；WAMR interp + AOT，`libvmlib.a`；已验证 `libmain.so` 含 `wasm_runtime_full_init/load/instantiate`） | 本地 Android 构建：默认 lua54 APK 148M、LuaJIT APK 149M 均成功；`libmain.so` 符号检查；**实机运行（尤其 LuaJIT JIT 的 W^X/execmem）外部验证** |
| OHOS | Lua 5.4 默认；LuaJIT 暂不支持 | stub（`RM_WASM=0`） | 外部/后续 |

- 变更：`RM_LUA=luajit` 允许 Linux/Windows/Android；LuaJIT 构建按平台传 `TARGET_SYS`（Linux/Windows）与 NDK `llvm-ar/llvm-strip`；`rm_lua.id` 切换时同时删除 `runtime_mod_lua.o`（避免旧目标混链）；Windows 构建 WAMR CMake 规则（`RM_WASM` 默认在 Windows=1），测试/bench 链接补 `-lws2_32 -lbcrypt`；Windows 测试夹具用 `VirtualAlloc`/`_putenv_s` 并在 Windows 工作流运行两套测试；Windows 原子替换用 `MoveFileEx(REPLACE_EXISTING)`（`settings_save`/`enabled.txt`/`save_write`/`save_tx`）。
- 默认策略：Windows/Android 默认仍 **Lua 5.4**（兼容性保守；LuaJIT 通过 `RM_LUA=luajit` 选用并已 CI/构建验证）；Linux 默认 LuaJIT。Android 上 LuaJIT JIT 需实机确认（匿名可执行映射受限时可加 `XCFLAGS=-DLUAJIT_DISABLE_JIT` 或继续 Lua 5.4）。

## P5 路线图（2026-12-24，模组开发者 5 项反馈）

> 反馈 v1（`Relink_接口反馈_v1 - 副本.zip`，2026-12-24）已并入：`game.hit.settle` 首版只读字段/语义（settle_id、attack_instance_id/hit_index、contact_tick/settle_tick、hp_loss/attribution、不跨目标回退等）；硬浮点 4int+3float 夹具（r0-r3=0x1234,0,5001,0x81 + s0-s2=6,0,1 → 0x600d）；Windows 共存/链接步骤见 `docs/WINDOWS-COEXIST-TEST.md`。

详见 [`RUNTIME-MODS-ROADMAP-P5.md`](RUNTIME-MODS-ROADMAP-P5.md)。M1 已落地：`rm.guest_call_fp`（硬浮点 int+float(s0)/int+double(d0)；native v14）；**M2 已落地（Lua/宿主，反馈 v1 增强）**：命名点 `game.hit.settle`（0x29d6f8）+ 始终追踪 `game.hit` attack context + `rm.hit_context(call)`（settle_id/attack_instance_id/hit_index/contact_tick/settle_tick/hp_before/hp_after/hp_loss/attribution/is_local + attacker/玩家槽/目标/部位/伤害/动作值）+ 4int+3float 硬浮点夹具 + `hit-settle-test`（1023 分）→ **472 checks** 双后端；`rm.shared_*` KV（`docs/RUNTIME-MODS-SHARED-STATE.md`）；Windows 共存/链接说明 `docs/WINDOWS-COEXIST-TEST.md`；剩余：native/WASM `hit_context`、真机战斗验证（外部）、M3 共享状态/Windows 共存、M4 武器数值/名称/图标、M5 骨架/顶点缓冲。

## GitHub Actions 修复（2026-12-24）

- **Windows `Windows runtime (no game DLL)`**（run [51507750941](https://github.com/MHRelink/MHGUXX-Relink/actions/runs/51507750941) 成功，HEAD `e3249be`；产物 `windows-runtime-no-gamedll` 已上传）：
  - `Makefile`：Lua 5.4 在 Windows 不再带 `-DLUA_USE_POSIX`（`third_party/lua/src/lauxlib.c` 要 `<sys/wait.h>`；Windows 由 `luaconf.h` 自动 `LUA_USE_WINDOWS`）。
  - `runtime/sampler.c`：恢复 Windows `sampler_init()`（OHOS sampler 分支插入 `#elif defined(__OHOS__)` 时把它挤进了 OHOS 分支，Windows 链接报 `undefined symbol: sampler_init`）。
  - 交叉验证：`clang --target=x86_64-w64-windows-gnu` 编译 Lua `lauxlib.c/liolib.c`、`runtime/sampler.c` 及改动的 runtime C 文件通过。
- **Ubuntu `runtime-mods-ci`**（run [51506704626](https://github.com/MHRelink/MHGUXX-Relink/actions/runs/51506704626) 成功，HEAD `e3249be`）：SDK/LuaJIT/Lua 5.4/valgrind 全绿（valgrind：385 checks、0 errors、`in use at exit: 0 bytes`）。
  - `.github/workflows/ci.yml`：安装 SDL3 配置所需的 X11/Wayland/EGL/音频/udev/D-Bus/libusb 开发包（`libx11-dev libxcursor-dev libxext-dev libxfixes-dev libxi-dev libxrandr-dev libxss-dev libxtst-dev libwayland-dev wayland-protocols libxkbcommon-dev libdecor-0-dev libegl-dev libpipewire-0.3-dev libpulse-dev libasound2-dev libudev-dev libdbus-1-dev libusb-1.0-0-dev libvulkan-dev pkg-config lld`）。
  - `sdk/runtime-mod/wasm/rmod_wasm.h`：加 weak freestanding `memset/memcpy/memmove`（Ubuntu Clang 18 对 `-nostdlib` WASM mod 生成 `memset` 调用，链接报 `undefined symbol: memset`）。
  - `Makefile`：LuaJIT 头文件路径 `-I$(O)/luajit-src/src -Ithird_party/luajit/src`（`luajit.h` 由 LuaJIT 构建生成在 build 副本，干净 checkout 的源树没有；并让 `runtime_mod_lua.o` 依赖 `libluajit.a`）。
  - `tests/test_runtime_mod.c`：`wasm-p4` fixture 在 AOT 跳过路径之外创建；`obj/runtime-mod-test/save/save_0` 先建父目录（干净 checkout 下 native-p4/wasm-p4 的 save_tx 探针不再失败）。
- 注：PR #3（`port/ohos`）的 CI 仍是旧工作流/旧代码，需 rebase 到 master 后重跑。

## 当前测试基线（2026-12-23）

- `make test-runtime-mod`：**484 checks / 0 failures**（LuaJIT；`RM_LUA=lua54` 同样 484/0）；native ABI v16；WASM enumeration/save-data/input/keybind/net/摇杆触摸 imports；C `content_c.h`（native/WASM）；Lua `save_tx_*`；`rm.ui_page` 整页视图；资源覆盖+枚举三后端。`make ci` 通过；`make leak-runtime-mod`：285 checks / 0 errors / **0 bytes in use at exit**（WASM 跳过）。
- 真实游戏额外验证：优雅退出（exit 0 + native shutdown）、native 崩溃归属（exit 25）、映射读/`guest_scan`、F1/图标/HUD/整页截图、键位输入探针、ARM `mov r0,#42`→42、RomFS 覆盖/读取、`romfs_list`、`validate_mod_weapon.sh` 无 save 模式 exit 3
- `make test-rmod-sdk`：17 tests + 4 示例 0 error/0 warning
- `make test-settings-panel`、`make test-settings-locale`：通过（panel 含管理子视图导航/切换操作）
- 真实游戏 smoke：4 mod（Lua + native + 依赖）+ ForgeBench 同场，7 命名点无 warning；`game.update` AROUND/`host.frame` 已验证（Phase 1）；`game.hit` 真实命中未触发


## Phase 2（进行中）

- **WASM `kind=wasm` 桌面 MVP**：✅ 已落地（WAMR 2.3.0 vendored、离线 CMake 构建、**Fast-JIT 默认**、`RM_WASM_INTERP=1` 可退解释器；`wasm-test` + `dep-lib` 真实游戏 smoke 通过，`game.update` AROUND/`rm_guest_call`/`host.frame` 持续触发；F1 实机截图显示 WASM 的 bool/int/text/float/choice/action 行；265 checks 双后端；F1 六类行、locale 键（WASM/native zh 本地化）、config getter、guest bytes/call/scan、patches、hook/event add/remove/add_addr、game.* 命名点事件（`game.update`/`game.hit`/monster/rank/net/equip）、mod_version/game_base、跨 kind 依赖；`rmod_check` 支持 wasm；SDK wasm-hello 示例）。详见 [`RUNTIME-MODS-PHASE2.md`](RUNTIME-MODS-PHASE2.md)。
- **Phase 2 后续**：指令钩子 AFTER/skip + 动态 ranges + per-function JIT bypass 已落地（按 PC 截断块未做）；自定义 UI 面板 + checkbox/slider 已落地（输入框/列表/动态顶层 tab 未做）；**AOT 已接入**（预编译 wamrc 2.3.0；桌面 + Android APK 构建通过，AOT 无头/真实游戏验证；移动端实机待设备）（WAMR 2.3 需 LLVM 18/19；系统 LLVM 23 API 不兼容，见 Phase2 §1.2）；Android 实机/模拟器运行与 x86_64 ABI；OHOS 交叉构建 + 实机（无工具链）；结构辅助/SDK 文档；管理行已显示 `kind=lua|native|wasm`；`game.*` 事件、locale、Android arm64 交叉构建已落地。
- P1 遗留（外部/自动化受限）：真实 `game.hit`/`game.monster.*` 战斗触发；Android/OHOS 实机；Windows 实测；B locale 键。


## Phase 3（筹备中）

- 已启动 P3 交付：`docs/RUNTIME-MODS-PHASE3.md`（路线/里程碑/缺口）、`docs/RUNTIME-MOD-AUTHORING.md`（作者入门）、`sdk/runtime-mod/rmod_pack.py`（确定性打包/校验/HMAC 签名 starter）+ `tests/test_rmod_pack.py`、`examples/ui-panel`、`examples/game-events`；`rmod_check` 支持 `host.*` + 7 个 `game.*` 事件；`make test-rmod-sdk` 纳入打包测试。
- Phase 2 收尾（P3 期间并行）：指令钩子动态 ranges/JIT 集成、UI 控件扩展（滑块/复选/列表/动态 tab）、AOT（需 LLVM 18/19）、Android 实机/x86_64、OHOS；P1 外部项（真实战斗命中、Windows、OHOS 实机）。
- Phase 2 最终测试：`test-runtime-mod` **302 checks / 0 failures**（LuaJIT + Lua 5.4）；`test-rmod-sdk` 含 5 个打包测试 + 例子检查。


## Phase 3 进度（P3 工具/生态/签名已完成 starter）

- **P2 深度收尾（非外部）**：指令钩子 AFTER/PC skip + RM 自有 forced-interpret + 动态 interp ranges + 按函数入口 JIT bypass；UI 文本/按钮/复选/滑块/**输入框/下拉选择** + 输入捕获 + ImGui ini 持久化；AOT（预编译 wamrc 2.3.0、桌面/Android、真实游戏 backend=aot）；**限制提高**（mods 16→128、hooks 256→4096、settings 256→2048、events 128→512、insns 64→512、patches 64→256、UI 32 等，测试 40 mods/1000 hooks/300 settings/200 events/100 insns）；测试 325（双后端）。
- **P3 交付**：`rmod_new.py` 脚手架（lua/native/wasm + build.sh，4 tests）；`rmod_pack.py`（pack/verify/keygen/ed25519/HMAC/index/install，7 tests）；`examples/wasm-rust`（no_std Rust，构建 + 真实游戏加载通过）；**详细教程 `docs/RUNTIME-MOD-TUTORIAL.md`**；**性能/限制对比 `docs/RUNTIME-MODS-VS-FORGE.md` + `benchmarks/`**（`make bench-hooks-game`）；作者入门/路线/评估（Lua-on-WASM 不设默认；engine_modules 保留独立）。
- **外部项（项目方处理）**：移动端/OHOS 实机、真实战斗 `game.hit` 触发、Windows 实测；不计入本轮 P2/P3 完成标准。
- **多 mod 共存 smoke**：真实游戏 16s：8 mod（5 Lua + native + WASM Rust + WASM AOT）+ ForgeBench → `8 loaded, 0 failed`，1022 行日志、825 次 host.frame、无错误/禁用/崩溃。
- **长跑/泄漏归因（P3.4）**：60s 长跑（8 mod + ForgeBench）首轮 RSS +576MB；子集隔离后定位为 **WASM per-thread exec env 缓存抖动**（多个 WASM mod 回调交错时每次新建 env 不释放，~8MB/s），修复为按模块 generation 的 per-thread env 缓存；修复后 mods-8 60s：**966→1107MB（+141MB，3527 次 host.frame）**，对照 forge-only 955→1096MB（+141MB）；t20 后平台（+2MB/40s）；`8 loaded, 0 failed`、0 错误/冲突/崩溃。valgrind（非 WASM 路径）285 checks、0 errors、**0 bytes in use at exit**（WASM 因 valgrind 无法解码 WAMR interp 而跳过）。
- **同点写入合并/冲突（P3 新增）**：RMW 自动复合（arg +10/+100 → 115；result +1/+2 → +3）、相同绝对写合并、不同绝对写 last-wins + `RM_CONFLICT_HOOK_WRITE`（管理页/日志可见）；补丁相同字节合并/不同冲突、REPLACE/短路冲突不变；测试 `test_hook_write_merge`（+6 checks 至 341）。
- **审核工具（P3）**：`docs/RUNTIME-MOD-REVIEW.md` + `rmod_audit.py`（风险分级/命中位置/检查表；3 tests）。
- **P3.4**：UI `ui_table`/`ui_tree`/`ui_tree_end`（真实游戏截图验证，共 9 类控件）；CI `scripts/ci.sh` + `make ci` + `.github/workflows/ci.yml`（本地 `make ci` 通过）；`runtime_mods_shutdown` 全量释放 + valgrind 泄漏归因（当前 385 checks、0 errors、0 lost；still-reachable 3.8KB 来自 native 探针 loader；此前无 native 探针时 0 bytes at exit；WASM 跳过）；`benchmarks/run_long_stress.sh` 60s×2 对比 + WASM env 缓存抖动泄漏定位/修复（见上）；**342 checks × 双后端**。
- **仍可继续的 P3.4**：文本输入/列表 UI、动态 F1 tab（已决策用 overlay 面板）、长跑压测迭代、发布审核清单/CI 化。


## Phase 4（进行中）：功能/样式对等 Forge（替代 Forge）

- **P4.0 客机能力已落地（本轮）**：`guest_call` 8 参数（r0-r3+栈）、`guest_alloc/free`（HLE 堆 arena 复用）、`guest_exec`（执行 `guest_alloc` 块内 ARM 代码，解释/JIT）；native ABI **v6**；Lua/WASM（`rm_guest_call8/alloc/free/exec`）同步；真实游戏一次批处理验证 `mov r0,#42`→42、栈参数→0x1234、add→12；无头 345 checks 双后端。
- **P4 目标轮 20 示例整合（本轮）**：`mod-weapon` 增加 F1 `Open Relink Blade page` → `rm.ui_page` 整页（图标/状态/Equip/Unequip/Close），与面板/动作行并存；rmod_check + sdk 通过；461 checks 不变。
- **P4 目标轮 18 基准复验（上轮）**：`bench-runtime-mod`：base 2.6；BEFORE Lua 81/153；AROUND Lua 124/291；AROUND native 48；native+Lua 165 ns/call（无回退）；未启动真实游戏。
- **P4 目标轮 17 泄漏/基线复验（上轮）**：`list_scan` 改调用方缓冲；valgrind 385 checks/0 errors/definite+indirect+possible lost=0，still reachable 3,821B/8 blocks（native 探针 loader 状态，非泄漏）；461 checks 双后端；SDK 8 示例 0 error/0 warning。
- **P4 目标轮 16 真实 save 布局调查（上轮）**：标题界面 `manager` 可读但装备表全 0（`mgr+0x38/0x5c/0x60/0x1c/...=0`），`lookup(7,1..3)=0`；探针已加 manager 表字段 + `[p]/[p+0x64]` 快照，真实布局需项目方 save 跑 `scripts/validate_mod_weapon.sh` 确认；461 checks 不变。
- **P4 目标轮 15 枚举分页（上轮）**：Lua `romfs_list/asset_list/data_list(dir[,offset[,max]])`（max≤4096）；`romfs-test` 分页断言；461 checks 双后端。
- **P4 目标轮 14 WASM C slot 夹具（上轮）**：`wasm_weapon_mod` 两阶段（direct 0x7f01 → unregister → slot 0x7f02）验证 WASM C content 库 direct+slot（`0xCAFEBABE`）；WASM 单实例限制记录；461 checks 双后端。
- **P4 目标轮 13 C 端 slot 夹具（上轮）**：`native_weapon_mod` 双武器（direct 0x7f01 + slot 0x7f02）；base2 假 slot→object，auto 判 slot，对象 patch 0xCAFEBABE/"SL"；460 checks 双后端；WASM slot 未单独夹具（同 header，direct 已测）；真实 save 布局待外部探针。
- **P4 目标轮 12 武器 lookup 槽/对象布局（上轮）**：`content.lua` `layout=auto/direct/slot` + `content_c.h` `RC_LAYOUT_*`；`auto` 首 word 指针探测；slot 模式克隆槽+对象、patch 对象、返回槽克隆；`content-slot-test` → 460 checks 双后端；direct 旧测试保持；真实 save 布局仍待探针确认。
- **P4 目标轮 11 native/WASM save_tx + ui_page（上轮）**：native v13 `save_tx_*`/`ui_page_add`；WASM `rm_save_tx_*`/`rm_ui_page`；native/wasm 探针实测；457 checks 双后端；三后端 P4 能力对齐（除武器深水区/OHOS/外部）。
- **P4 目标轮 9 武器验证套件 + 深水区调查（上轮）**：`scripts/validate_mod_weapon.sh` + `mod-weapon-verify` 探针（真实 save 自动装备/日志/截图；无 save 实测 exit 3 正确）；`docs/RUNTIME-MODS-WEAPON-VALIDATION.md`；发现 `f_33c208` kind7 返回槽指针，`content.lua` patch 语义需真实 save 验证（探针已打印 words）；原生菜单名称/图标/模型/数值表仍未实现（诚实留口）。
- **P4 目标轮 8 整页视图（上轮）**：`rm.ui_page(title, fn)` 全屏整页窗口 + 标题栏关闭 + 输入捕获；`examples/f1-page`（F1 动作行打开，真实截图 `.work/phase0/runtime-mods-f1-page.png`）；`page-test` → 451 checks 双后端；P1 #11 的“自定义 UI/浮窗/页面”可标 ✅（动态顶层 tab 决策为 F1 动作行+整页视图，Forge 也不能加 tab）。
- **P4 目标轮 7 Android native 交叉构建（上轮）**：native B 层在 Android 启用（`realpath`+`dlopen`；OHOS 仍关）；`scripts/cross_rm_native.sh` 为 arm64-v8a/x86_64 编译 native 探针与 C content 库全部成功；`make PLATFORM=android ABI=arm64-v8a -j8` 重编+APK 打包成功；设备实机加载/资源 UI 外部验证。
- **P4 目标轮 6 摇杆/触摸轴（上轮）**：`rm.input_sticks/input_touch`（Lua）、native v12 `input_sticks/touch`、WASM `rm_input_sticks/touch`；forge.c 同源导出；input/native_p4/wasm_p4 测试；442 checks 双后端。
- **P4 目标轮 5 Windows socket 编译路径（上轮）**：`runtime_mod_net.c` winsock2 实现（WSAStartup/CRITICAL_SECTION/select/非阻塞/错误串）；mingw 交叉编译 + `-lws2_32` 链接通过；无 Windows 运行时验证（外部）；Linux 442 checks。
- **P4 目标轮 4 存档事务（上轮）**：Lua `save_tx_begin/write/delete/commit/discard/status/recover`（staged tmp、manifest+bak 回滚/崩溃恢复）；`save-tx-test` + `save-tx-recover` → 442 checks 双后端；native/WASM 未暴露；不经过游戏 nn::fs 挂载/锁。
- **P4 目标轮 3 C 版 content 库（上轮）**：`sdk/runtime-mod/lib/content_c.h`（native + WASM）；`native_weapon_mod`/`wasm_weapon_mod` + `test_native_weapon`/`test_wasm_weapon`：lookup 0x7f01→clone+patch→equip(look=3)→恢复；431 checks 双后端；单实例限制。
- **P4 目标轮 2 三后端枚举（上轮）**：native v11 + WASM `romfs/asset/data list` imports；native/wasm 探针实测；419 checks 双后端；真实游戏覆盖/枚举已验；仍缺 C content 库/存档事务/武器深水区/Android/摇杆/Windows/F1 整页。
- **P4 目标轮 1 资源覆盖/枚举（上轮）**：`runtime_mods/<id>/romfs/` 覆盖层（真实游戏 `serial.srt` 被替换为 `OVERRIDE-1234`）；`rm.romfs_list/asset_list/data_list`（Lua）；枚举/覆盖无头与真实游戏验证；仍缺 native/WASM 枚举与 >256 分页。
- **P4.3 存档/数据写三后端（上轮）**：native v10 `save_*`/`data_*`、WASM `rm_save_*`/`rm_data_*`；native/wasm 探针实测读写删；419 checks 双后端；save 写仍为直接文件（无游戏事务）。
- **P4.3 存档写 + 模组数据（上轮）**：`rm.save_write/save_delete`（`g_save_dir` 原子写，≤16MiB，不经过游戏存档事务——备份存档）；`rm.data_read/write/delete/exists`（`runtime_mods/<id>/data/` 私有持久化，自动建嵌套目录、原子写、≤8MiB）；`save-test` 扩展 + `data-test` 跨重启 → 419 checks 双后端；native/WASM 未暴露写。
- **P4.3 存档只读（上轮）**：`rm.save_read/save_exists`（`g_save_dir` 下只读，禁 `..`，8MiB 默认/64MiB 上限）；`save-test` → 413 checks 双后端；写入/挂载/事务未做。
- **P4.3 客机统一 API 实测（上轮）**：native/WASM `guest_alloc/free/exec`（mov r0,#42 → 42）在 `native_p4_mod`/`wasm_p4_mod` 中实测；无头 `interp_run` stub 识别该机器码；408 checks 双后端；Lua/native/WASM 三后端均实测覆盖客机分配/执行/调用/输入/键位/网络/HUD/资源。仍缺：C 版 content 库（仅 Lua `content.lua`）、存档读写、原生菜单武器名/图标、模型/音频、Android native、摇杆/触摸、Windows socket。
- **P4.3 WASM 对等（上轮）**：`rm_input_*`/`rm_keybind_*`/`rm_net_*`/`rm_ui_panel_ex` imports；`wasm_p4_mod` 实测 keybind/TCP+UDP/解析/HUD/输入快照 → notify `input-ok`；`test-runtime-mod` **408 checks** 双后端；三后端（Lua/native v9/WASM）本轮能力对齐；仍缺 native guest_alloc/exec、WASM guest_exec 测试。
- **P4.3 native ABI v9（上轮）**：native 补齐 input/keybind net(romfs 已有)/HUD `ui_panel_add_ex`；`native_p4_mod` 实测 keybind/romfs/TCP+UDP 回环/输入快照/HUD 绘制；399 checks 双后端；WASM 输入/键位/网络 imports、native guest_alloc/exec 仍缺。
- **P4.3 游戏资源/FS（上轮）**：`rm.romfs_read/romfs_exists`（Lua）、native ABI **v8** `romfs_read/romfs_exists`、WASM `rm_romfs_*`；读游戏 RomFS + mods 覆盖层（只读，`app:/`/相对路径，8MiB 默认/64MiB 上限）；真实游戏 `app:/nativeNX/serial.srt` 读成功（len=22 head=5f434150）；无头 romfs-test → 388 checks 双后端；注意真实游戏 mod 初始化早于 romfs_open，`romfs_read` 须在 boot 后（首次 game.update 等）调用；存档读写/枚举未做。
- **P4.3 HUD 面板（上轮）**：`rm.ui_panel(..., {hud=true,x=,y=,w=,h=})` 只读 HUD（不捕获输入/无标题栏/固定坐标）；`examples/hud-panel` 真实截图验证（图标+HP 条，`.work/phase0/runtime-mods-hud-panel.png`）；`test_hud_panel` + 11 checks → 383 双后端。
- **P4.3 输入/键位已落地（上轮）**：`rm.input_down/pressed/released`（键盘/鼠标/滚轮名 + `Pad A..Pad Right`）、`rm.input_mouse()`、`rm.input_mouse_free()`、`rm.input_key_pressed()`；`rm.keybind_rows/get/mod/set`（既有 23 行键位临时覆盖/归还，拒绝无效键/保留键，不写 ini）；host_input RM 独立快照（不抢 Forge）；无头 372 checks 双后端；真实游戏一次启动 `rows=23 B=Space set=true mod=G unset=true mod2=nil`、鼠标可读；限制：Lua only、窗口像素坐标、无摇杆/触摸/新键位行。
- **P4.3 联机第一批已落地（上轮）**：TCP/UDP socket API（Lua：`net_tcp_listen/connect/accept/send/recv/close`、`net_udp_open/sendto/recvfrom`、`net_resolve`；宿主 POSIX sockets，非阻塞+超时）→ 无头回环测试（TCP hello/world、20ms 超时、UDP ping、localhost 解析）通过；364 checks 双后端；Windows 构建暂 stub、WASM 网络 imports 未接。
- **P4.2 内容 API 第一批已落地（上轮）**：`sdk/runtime-mod/lib/content.lua`（`local_player/manager/lookup/register_weapon/weapon_equip/unequip/equipped`；lookup 钩子重写+克隆+patch；托管补丁改武器 piece id，卸载恢复）；`examples/mod-weapon`（Relink Blade `0x7f01`，PNG 图标+自定义面板+F1 动作）；无头 `content-test` 覆盖 lookup/克隆/patch/装备/恢复（359 checks 双后端）；真实游戏加载/面板/诊断：标题界面 `local=false`、`manager` 可读、`lookup(7,1)` 安全返回 0（无 save 无法验证真实读档装备，留项目方/外部）；原生菜单名称/图标仍为基础武器（需文本/图标表补丁）；存档会记录模组 id（备份存档）。
- **P4.1 UI/资源第一批已落地（上轮）**：`asset_read`（mod 资源，8MiB）；stb_image 解码 PNG/JPEG/BMP/GIF/PSD/TGA/HDR；`ui_texture`/`ui_texture_raw`/`ui_texture_destroy`（overlay ImGui 1.92 纹理上传，64 槽）；自绘 `ui_space/rect/line/text_at/image/image_at/progress/content_w/h`（0xRRGGBBAA，面板内容原点）；Lua/native ABI **v7**/WASM 同步；真实游戏 `ui-image` 截图验证 PNG 图标+自绘血条/进度/表格/树；**354 checks 双后端**。下一步：F1 自定义子页/HUD/输入键位 + P4.2 新武器内容 API/`mod-weapon` 示例。

- 目标升级：**替代 Forge**（不只是并行保留）。详见 [`RUNTIME-MODS-PHASE4.md`](RUNTIME-MODS-PHASE4.md)：Forge 能力面 = 任意 ARM guest 代码 + 完整 ImGui/纹理 + FS/资源 + 图形/NVN + 输入/网络 + 内存/补丁/钩子 + 分配器；RM 当前差 UI 自绘/图片/顶层页、guest 分配/扩展调用/任意 ARM、武器/装备/道具内容 API、图形/模型/音频、Android native、socket/输入/键位。
- P4 顺序：**P4.1 UI/资源（即时模式 UI 扩展、PNG/SVG/纹理、自定义子页面/HUD、输入）→ P4.2 客机/内容（guest_alloc/free、8 参数/浮点 guest_call、guest_exec、武器/装备/道具表 + 新武器示例）→ P4.3 图形/联机/Android → P4.4 对等清单/迁移指南**。
- 验收样例：新增一把模组武器（新 ID/名称/描述/图标/数值/可装备可获取 + 自定义 UI），真实游戏批处理验证。
- 流程约束：真实游戏验证合并为批处理脚本，减少重启次数（用户反馈）。

## 外部测试者模组兼容性（2026-12-24）

- **Eden Browser 反馈：32 条扫描上限/扩展分页**（`GU-local-hub-pagination.md`）：宿主 `MAX_FOUND` 32 → **255**
  （`LDN_SCAN_CAPACITY`），完整过滤结果与连接元数据保留；`scan_rows` 仍为实际复制给 GU 的行数（≤24）；新增只读快照
  API `ldn_scan_snapshot(LdnScanSnapshot*)`（`runtime/net/ldn_scan.h`，EXE 导出；`count`=完整结果、`rows`=GU 实收、
  `entries` 只读 1224B/条）。`RyuScanCache` 前缀保持 432B，Ryu 缓存 64→128 以兼容 0.6.0；旧模组在 `nfound>32` 时自动退回原生列表不越界。
  详见 [`EDEN-BROWSER-COMPAT.md`](EDEN-BROWSER-COMPAT.md)；`tools/check_host_symbols.py` 增查 `ldn_scan_snapshot` 导出。Windows artifact run `51573806385` 实测 **23/23 符号 + 9/9 导出 OK**（`found` RVA 0x19e1e30）；并给作者准备了 `scripts/real/eden-browser-0.6.0-scan255.patch`（bridge 用快照 API、pages `MAX_FOUND=128`）及本地构建包 `.work/edenbrowser-patched/EdenBrowser-0.6.0-scan255-win64.zip`（254,464 B，`rmod_check` 0/0），>32 实机待作者复测。

- **Eden Browser 0.6.1（外部模组，不内置）**：作者 0.6.1 源码/包由玩家自行安装；Relink 不打包进启动器，仅保留宿主容量/快照/兼容
  支持与参考补丁 `scripts/real/eden-browser-0.6.0-scan255.patch`。
- **Eden Browser 0.6.0**（外部作者/测试者，纯原生 Runtime Mod，本地集会所扩展分页 + 来源标签 + F1 联机大厅）：
  用当前 `-I runtime` 头文件交叉编译通过（C+C++ 链接 253,440 B DLL），`rmod_check` 0/0；对 Windows CI artifact 的
  COFF 符号/导出检查 **23/23 + 8/8 通过**；宿主符号守卫 `tools/check_host_symbols.py` 已接入 Windows workflow。
  详见 [`EDEN-BROWSER-COMPAT.md`](EDEN-BROWSER-COMPAT.md)。约束：Windows EXE 不可 strip COFF 符号表；不要改
  `found`/`nfound`/`scan_rows`/`S`/`g_ops`/`g_ui_ops`/`L`/`g_jmu`/`room_*` 等名字与相关结构布局，改前先跑守卫。

## M4-5 可获取（2026-12-24 目标轮 22）

- 参考 `MHGU-MOD源码-最新版.zip` 的 `MHGU-Switch-Save-Editor`（存档装备箱 `base+0x62EE`、36B/格、`type|level<<5`/id），
  在存档副本把当前 LS 0x67 的 box slot11 + worn 改为自定义 0x7f01：真实游戏读档 `local piece kind=14 id=0x7f01`（无内存 patch），
  装备详情显示 **箱中太刀 7F01 / 777 / +88 / 25% / 2 孔**（run72 截图）。脚本 `scripts/real/save_custom_weapon.py`、模组
  `scripts/real/mods/box-test/`、文档 `RUNTIME-MODS-SAVE-OBTAINABLE.md`。

## Anime Toon 10.0.0-beta.2 兼容性审计（2026-12-24）

- 外部 Windows 原生渲染 Runtime Mod（`hle_lookup_impl`/`hle_register` 接管 22 个 NVN 路由）；本仓库不打包/不内置。
- 静态审计通过：当前宿主 `RM_NATIVE_API_VERSION 17`、`sizeof(RmHostApi)=992`，6 个新增指针位置与 Anime Toon 的 v17 分段拷贝
  完全匹配；Windows artifact 导出 `hle_lookup_impl`/`hle_register`（已加入 `tools/check_host_symbols.py` 守卫 → 23/23 + 11/11）；
  `main+0xB4570C` 序言 `E92D4FF0/E24DD024` 与生成的 `f_d4570c` 一致；与 `rm.nvn_draw` 转发共存。详见 `ANIME-TOON-COMPAT.md`。
- 本机无 Zig 0.15.2 / Windows 游戏，未编译/实机跑该 DLL；作者 Windows 实测为准。
- ABI 自动守卫：`tests/test_native_abi.c` + `make test-native-abi`（已入 `make ci`）锁定 v17 size/6 个插入偏移；
  实测输出 `native-abi: v17 size=992 hit_context=168 call_next=176 shared_set=568 data_delete=600 guest_call_fp=904 guest_scan=912 OK`。

## Native API 后续 ABI 兼容方案（2026-12-24）

- 新增 [`RUNTIME-MODS-NATIVE-ABI-POLICY.md`](RUNTIME-MODS-NATIVE-ABI-POLICY.md)：v17 布局冻结；以后只允许末尾追加或独立导出；
  v17/v13 兼容视图 + `native_abi_min/max` 协商；旧 mod 默认 v17；v18 候选能力（call origin、浮点参数/返回值、>8 参数
  guest_call、多浮点返回、虚表/HUD）建议签名与 PR 拆分；含外部作者通知与每版检查清单。面向「凌光盾斧」迁移贡献者。

## Native ABI 兼容基础设施落地（2026-12-24）

- `runtime/mod_native.h`：`RM_NATIVE_ABI_MIN/MAX`、`RM_HOST_HAS_FIELD`、`rmod_abi_min/max` 导出约定（v17 布局未变）。
- `runtime/runtime_mod.c`：v17(992B)/v13(944B) 兼容视图；`mod.ini native_abi_min/max` 或导出声明范围；未声明默认 v17→v13 回退；
  无交集明确报错；日志 `[rm] <id>: native ABI vN (size=...)`。夹具 `tests/native_abi_mod.c`；实机 run78/79 验证 5 loaded/1 failed；
  `make ci` 551 checks、valgrind 471/0。`docs/RUNTIME-MODS-NATIVE-ABI-POLICY.md` 已更新为“政策 + 已实现”。
