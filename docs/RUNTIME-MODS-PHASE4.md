# Runtime Mods — Phase 4：功能/样式对等 Forge（替代 Forge）

> 目标升级（2026-12-24）：**Runtime Mods 的长期目标是替代 Forge**，不是“只做托管小模组 + 永久保留 Forge 做内容模组”。
> Forge 已有 `.nro` 二进制不保证直接加载（架构/ABI 代差大；是否做可选 NRO 兼容层以后单独评估），但**Forge 模组能做到的功能/样式，RM 必须都能做**：
> 新增武器/装备/道具、自定义图标/文本/资源、自定义 UI/HUD/新页面、任意客机逻辑、文件/网络/输入/图形等。
> 验收样例：**新增一把模组武器 + 自定义图标/文本/UI + 可装备/可获取**。
> 外部实机项（移动端/真实战斗命中/Windows/OHOS 实机）由项目方负责；本阶段覆盖可自动化/桌面可验证部分。

## 1. Forge 模组能力面（来自 `runtime/forge.c` / `forge_imgui.c` / `RUNTIME-MOD-API.md`）

- **任意 ARM guest 代码**：`.nro` 在客机内存执行（解释/JIT），完整 ARM ABI（r0-r3 + 栈参数、浮点/NEON）、可跑循环/算法、调用游戏/SDK 函数（`rt_dispatch`）、使用游戏 heap/HLE heap；插件自带代码与数据段（低区 12MB/高区 128MB）。
- **客机内存/补丁/钩子**：`forge_mem_get*`、`forge_hook_*`、`forge_patch_*`、单例、`forge_map_regions`、`forge_alloc_import`（malloc/free HLE）。
- **完整 ImGui 镜像**：1423 个 cimgui thunk + 32 个手写桥接（`forge_imgui.c`）；独立 Forge 菜单窗口中可画任意 ImGui（窗口、表格、树、图表、自绘 DrawList、图片/纹理上传 `ImTextureData` 等）；`forge_onImGuiInit/Render/FreeRender`。
- **文件/存档/资源**：`forge_fs_*`（open/read/write/close/exists、mountSaveData、getRomFsMountPoint/GetSaveDataMountPoint）；可读/覆盖 romfs、存档。
- **图形/渲染**：`forge_graphics_*`、`forge_nvn_*`、`forge_onNvnInit/Ready/Render`（NVN 设备/窗口纹理/自绘）；`forge_socket_*` 网络；`forge_input_*` 输入/键位/鼠标。
- **UI 位置**：Forge 插件只能画在独立 Forge 菜单（Insert/ForgeMenuKey），**不能**往 F1 设置页面加行/页；RM 的 F1 行/管理页是额外优势。
- **平台**：Forge 插件是 guest 代码，随 Forge 支持的平台运行；本移植版的 Forge 插件走解释/JIT（x86-64/AArch64 宿主可 JIT）。

## 2. RM 现状 vs Forge（差距清单）

| 能力 | 当前 RM | P4 目标 |
|---|---|---|
| 函数/指令钩子、托管补丁、事件、冲突、依赖、F1 行、locale、管理页、动态上限、签名/分发 | ✅ 已领先 | 保持 |
| 自定义 UI 控件 | ⚠️ 9 类（text/button/checkbox/slider/input/select/table/tree）+ overlay 面板 | **P4.1**：即时模式 UI ABI 扩展（draw list/rect/line/circle/progress/child/columns/plot/颜色/字体/图片）、图片/纹理/字体加载、HUD/浮动/子页面、动态 F1 页或等效整页视图、输入/鼠标/键位 |
| 资源/FS | ❌ 仅 mod 目录文件（Lua `io`）；无游戏资源挂载/覆盖/纹理/模型/音频 | **P4.1/P4.3**：`asset_*`（mod 资源）、PNG/SVG/raw 纹理上传、游戏 FS/romfs 读取/覆盖、模型/音频/文本表接入 |
| 客机内存分配 | ❌ 无 `guest_alloc/free` | **P4.2**：托管 guest 分配（HLE heap / 游戏 heap / 可配置分配器） |
| 客机调用 ABI | ⚠️ `guest_call` 仅 4 个寄存器参数（r0-r3），限游戏线程钩子/事件/动作 | **P4.2**：扩展 8 参数（r0-r3 + 栈）、浮点参数/返回、可选通用调用（非仅 hook 回调） |
| 任意客机代码 | ❌ 只能 `patch_add`（≤64B/块）+ 已有函数入口；无通用 ARM 执行 | **P4.2**：`guest_exec`（ARM 代码 blob 装入可执行客机区、解释/JIT 执行；支持调用游戏函数/返回）或 NRO 风格加载（评估） |
| 新武器/装备/道具内容 | ⚠️ 可改现有武器数值/掉落/`game.equip.lookup`；无法新增条目/资产/UI/联机同步 | **P4.2/P4.3**：武器/装备/道具表与文本/图标/掉落/商店 API + 示例；端到端“新武器”验收 |
| 图形/模型/自绘 | ❌ 无 NVN/图形/模型/贴图注册 | **P4.3**：纹理/UI 自绘先行；模型/音频/游戏渲染挂钩按内容 mod 需求逐项补 |
| 网络/输入 | ⚠️ 桌面 native 可 socket；Lua 无 socket；无输入查询/鼠标释放/键位注册 | **P4.3**：socket API、输入/键位/鼠标、联机同步约定 |
| 平台 | ⚠️ native 仅桌面；Android 只有 Lua 5.4 + WASM（interp/AOT），无 native/资源/渲染 | **P4.3**：Android native 或 Android 资源/UI 对等；Windows native 实测由项目方/后续 |
| 脚本/WASM 可移植性、性能、审核、valgrind、CI | ✅ 已领先 | 保持 |

## 3. P4 里程碑

### P4.0 设计/基建（进行中）
- 本文档 + 与 `RUNTIME-MOD-API.md` §6.2（即时模式 UI ABI）对齐；确定 `RmUi` / `RmGuest` / `RmAsset` / `RmContent` 四组新 ABI（原生 v6 + Lua + WASM imports，保持 `api=1` 向后兼容）。
- 建立**能力对等清单**（按 Forge HLE 78 个名称 + ImGui 能力逐项映射到 RM API 或明确不做），CI 加 `rmod_audit` 能力检查；示例脚手架。
- 真实游戏验证改为**批处理脚本**（一次启动跑多场景/多子集；避免频繁重启）；用户对频繁重启的反馈作为流程约束。

### P4.1 UI/资源对等（第一优先）
- 立即可做：`RmUi` 扩展（draw list：`rect`、`line`、`circle`、`text_at`、`image`、`progress`、`separator`、`spacing`、`child_begin/end`、`plot`、颜色/压暗、focus/输入）；图片/纹理加载（PNG/SVG/raw RGBA；复用 overlay 的 Vulkan 纹理上传 / ImGui `ImTextureData`）；`asset_*` 读 mod 资源。
- 新页面：优先“Runtime Mods 管理页 → `<Mod> 页面`”的自定义子视图（`View::RmPage`，不破坏 F1 顶层页/几何/测试）；顶层动态 tab 评估后再做。
- HUD/输入：`ui_window` 位置/尺寸/层级、输入捕获、鼠标自由、键位注册/查询。
- 验收：`ui-custom` 示例（自绘图标/进度条/图片 + 列表）、真实游戏截图；无头测试扩展。

### P4.2 客机/内容对等（新武器核心）
- `guest_alloc/free`（先 HLE heap；评估游戏 heap/可配置分配器）、`guest_read/write` 已有；扩展 `guest_call` 8 参数/浮点；`guest_exec` 执行 ARM blob（解释器；可选 JIT）。
- 武器/装备/道具内容 API：逆向定位武器表/装备表/文本表/图标/掉落/商店/保存字段（以当前游戏版本为准，做版本标注与运行时校验）；提供 `rm.content` 高层 API + 直接内存/表操作两层。
- 验收样例 `mod-weapon`：注册新武器 ID/名称/描述/图标/数值/模型（复用或替换）、可装备/获取、UI 显示；含数据表/文本/图标资源；真实游戏验证（批量启动）。
- 新 UI 配套：武器列表/详情面板（`ui_table` + `ui_image` + 自绘）；商店/掉落/联机同步评估。

### P4.3 图形/联机/平台
- 模型/贴图/音频/字体资源与渲染挂钩（按内容 mod 需求逐项）；`forge_graphics/NVN` 对等能力评估（是否提供 RM 图形/纹理/渲染钩子）。
- socket/输入/键位/鼠标；联机同步约定（新武器跨端一致；由项目方实机联调）。
- Android：native mod 加载或 Android 侧资源/UI 对等；桌面 Windows 构建实测（外部）。

### P4.4 验证/发布
- 每个能力：无头单测 + `rmod_audit` + 示例 + 至少一次批处理真实游戏 smoke；性能不回退（`benchmarks/`）。
- Forge 对等清单逐项打勾；发布 `P4` 迁移指南（Forge 插件作者如何用 RM 重写，含“新武器 + UI”完整教程）。

## 4. 非目标/边界（当前）
- 不直接加载 Forge `.nro`（可选评估 NRO/ARM ELF 兼容层；架构代差大，优先让功能可重写实现）。
- 不在本阶段承诺完整 3D 模型/Material/Shader 注入；先做数据/UI/图标/2D 资源与可复用模型替换，模型渲染按需求再攻。
- 外部实机验证（移动端/真实战斗命中/Windows/OHOS）仍由项目方负责；本阶段只做可自动化/桌面验证。
- 一次性外部游戏数据/二进制逆向结果不入库（只留偏移/结构/测试夹具，按版本校验）。

## 5. 当前状态
- **M4-3 图标（目标轮 26，run80–82）**：GS 路径 `f_c4fb58` 应用 GS rect 到多个元素，但改 GS→class1/LS rect 后可见图标仍为 GS →
  `f_c4fb58` UV 也不是可见装备图标来源；图标由 class 经独立绘制/贴图路径决定，仍未定位/替换。`register_weapon{kind=7,base_id=1}`
  自定义名可显示，但 kind7 的 stats 扩展未生效（攻击 0），待后续修正。
- **Native ABI 兼容基础设施（2026-12-24）**：`RmHostApi` v17 冻结；宿主提供 v17(992B)/v13(944B) 视图 + `native_abi_min/max`
  声明（manifest/导出）+ 未声明 v17→v13 回退 + 无交集明确报错；`tests/native_abi_mod.c` 夹具实机 run78/79：v13/v17/默认/v13-legacy
  全部加载、v18-only 明确拒绝（5 loaded, 1 failed）；`make ci` 551、valgrind 471/0。详见 `RUNTIME-MODS-NATIVE-ABI-POLICY.md`。
- **M4-3 图标（目标轮 23，run73）**：hook `f_76104c`/`f_74700c`：LS 流程 `f_76104c` 未被调用；`f_74700c` 是颜色 setter（r3=ARGB），
  非图标纹理；`icon_set kind=4 value=7` 仍只有一次。可见图标 texture/UV 仍未捕获（GS 流程走 `f_76e810` 的 `r5!=0x16` 分支），
  下一轮对比 LS vs GS 的 `f_76e810/f_760e90/f_74700c` 调用差异或走 ARC 资源路线。
- **Anime Toon 10.0.0-beta.2 兼容性审计（2026-12-24）**：外部原生渲染模组（22 NVN 路由）；当前宿主 v17 ABI（992B，6 个新增指针
  位置匹配）、导出 `hle_lookup_impl`/`hle_register`（守卫 23/23 + 11/11）、`f_d4570c` 序言匹配；未本地编译/实机；不打包。
  详见 `ANIME-TOON-COMPAT.md`。对 M5 参考：`hle_register` 路由接管 + `sdk/observer.c` 扩展观察接口。
  **ABI 守卫**：`tests/test_native_abi.c`/`make test-native-abi` 加入 `make ci`（v17 size=992、6 个插入偏移 static assert）。
- **M4-5 可获取（目标轮 22，run69–72）**：按 MHGU-Switch-Save-Editor 存档格式，把存档副本的 LS 0x67 当前装备箱条目（box slot11
  +0x647A）与 worn +0x110 改为自定义 0x7f01；真实游戏读档后 `local piece id=0x7f01`（无内存 patch），装备详情显示
  箱中太刀 7F01/777/88/25%/2 孔（run72 截图）。脚本 `scripts/real/save_custom_weapon.py`、探针 `scripts/real/mods/box-test`、
  文档 `RUNTIME-MODS-SAVE-OBTAINABLE.md`。参考 `MHGU-MOD源码-最新版.zip` 的 Save Editor、外观工具12.3、kat-equipment-switch 等。
- **M4-3 图标（目标轮 21，run68）**：`icon_set` BEFORE 改 kind=17/4 value7→0 均未改变可见装备图标 → 可见图标不走
  `icon_set/icon_rect/f_c4fb58` 的可见路径；结合 run67（改 class 会换图标），下一步沿 `f_76e810` / `f_76104c`（class 查表 `0x12de134`）
  或其绘制元素定位真正贴图/UV。
- **M4-3 图标基线（目标轮 20，run67）**：patch equipped piece 为 GS（kind7→0/id1）后装备详情显示“贝鲁纳大剑”+白色大剑图标，证明
  可见图标按 class 动态更新；之前改 icon_set/icon_rect/f_c4fb58 未变可见图标 → 可见图标绘制在 `f_76e810`/其 callee 或另一 UI 元素，
  下一步沿名称行定位真正 texture/UV。探针 `scripts/real/mods/gs-test`。
- **M5 stage_draw 独立实机（目标轮 19，run64）**：`game.model.stage_draw` BEFORE/AFTER 对 stage 模型（`stage\v06\...` 等，parent=0、
  joints=0、resource 有效）成对触发（run64 286/286）；与 `game.model.draw` 独立。探针 `scripts/real/mods/stage-probe`。
  M4 图标：run65 改 `f_c4fb58` rect（LS→GS）命中 element 但可见图标未变，替换仍未证。
- **M5-4 VB/IB 读写 API 实机（目标轮 18，run62/63）**：`rm.nvn_draw()`/`rm.nvn_draws(n)` 暴露最近 16 次 NVN draw 的
  `index_buffer`/`vb{address,size}`（`cmdbuf.c` 绑定影子 + RAM 环）；实机读到模型 draw `elements-basevertex count=118/376` 的索引
  `0000010002000300...` 与顶点 `-64.0f...`；`guest_write_bytes` 写回相同字节后读回一致；无头 **551 checks**、valgrind **471/0**；探针
  `scripts/real/mods/nvn-read`。
- **M5-4 NVN VB/IB 只读追踪（目标轮 17，run56/57）**：`cmdbuf.c` 增 `NvnCmdBuf.vb_addr/vb_size` 影子 + `MHGU_NVN_DRAW_VB=1`；run57 记录 UI/模型 draw 的 `(LR, ib, count, vb0, vb1)`（模型：`elements-basevertex` count=118 ib=0x6fea0060 vb0=0x6fe10120:524096）；为调试日志，下一步关联模型 draw 并暴露读写接口。
- **M4-3 图标调用链（目标轮 16，run54/55）**：`icon_rect` 仅由 `icon_set`(0x76e6a8, caller 0x76e6dc) 调用；流程
  `icon_set(ui,slot,element,kind,value)` → `icon_rect` → `f_746f84(ui+0x24,slot,element,rect)`；装备详情调用 `kind=4 value=7`（ui=0xc3c5b00, slot=6, element=2），菜单 `kind=17 value=0..8`。
  在 icon_rect 或 icon_set BEFORE 改 value7→0 后，截图可见图标仍为 LS → 可见图标不是该调用设置的（或缓存/另一 widget）；实机替换未证，下一步 hook `f_746f84`/调用者或直接改 UI UV/纹理。
- **M4-3 图标（目标轮 15，run53）**：确认 `icon_rect kind=4` 图集公式 x=class*28、y=324..352（class0→0..28，class7→196..224）；
  但 BEFORE 把 class7 改为 class0 后装备详情可见图标仍为 LS → 可见图标不直接消费该调用（或走 icon_set/缓存）；需改追 `icon_set`/装备详情绘制路径，实机替换仍未证。
- **M4-3 图标钩子实机观测（目标轮 14，run51/52）**：`game.equip.icon_rect` 真实调用：菜单 `kind=17`(value 0..8, 32×32)、`kind=10/9/0`；装备详情武器图标为 `kind=4, value=7` → rect `196,324..224,352`（LS）。尝试平移 rect 后截图未见明确不同图标，实机“替换武器图标”仍待用另一 class 的 rect 对照验证。
- **Eden Browser scan255 补丁（目标轮 13）**：`scripts/real/eden-browser-0.6.0-scan255.patch`（117 行）：bridge 改用 `ldn_scan_snapshot`（`rows`/`count`/`entries`，旧 COFF 回退），pages `MAX_FOUND=128`/截断；用当前 `-I runtime` 交叉编译 DLL 254,464 B、`rmod_check` 0/0；Windows artifact `51573806385` 符号守卫 23/23+9/9 OK；>32 实机待作者复测。
- **M5-4 资源字段（目标轮 12，run49/50）**：实机 dump 武器/猎人模型 resource：`+0x8c/+0x90/+0x9c`（Wilds 用作 nv/ni/vb 标签）及 `+0x88/+0x94/+0x98`、`+0x74` draw 对象、`+0x7c` transform；`model.lua context` 暴露 `resource_info`/`res_*`；无头 **546 checks**。真正 VB/IB 地址/对象仍未定位（下一轮按 mhgu-mods `0x152960`/`0x3071f8`、瞬时 VB 分配 `0xb0b26c`/`0xb0b2a8` 追）。
- **Eden Browser 反馈处理（32 条扫描上限，2026-12-24）**：`runtime/net/ldn.c` `MAX_FOUND` 32→255（`LDN_SCAN_CAPACITY`）；
  `found[]` 保留完整过滤结果与连接元数据，`scan_rows` 仍为实际复制给 GU 的行数（≤24）；新增 `runtime/net/ldn_scan.h`
  + 导出 `ldn_scan_snapshot(LdnScanSnapshot*)`（version/entry_size=1224/capacity=255/count/rows/entries 只读）。
  `RyuScanCache` 前缀保持 432B 兼容 0.6.0，Ryu 扫描缓存 64→128（`server_of_hi` 追加）；旧模组 `nfound>32` 自动退回原生列表；新模组按 `count/capacity` 动态溢出存储。
  `tools/check_host_symbols.py` 增导出检查；Linux 构建通过 + 编译期布局断言；>32 条实机分页待外部 Windows 复测。
- **M4-1 完整数值/自定义 stats 实机通过（目标轮 12，run43-47）**：参考 `super-wzk/mhgu-mods` 的 base/level 表布局，实机确认
  sEquipData 槽位（LS class7→槽26/40）、base 行 40B（+8 model、+0xa srqr、+0xd max level、+0xf rarity、+0x10 price、+0x15 element、
  +0x18 sort、+0x26 level start）、level 行 20B（+0 vtable 0x01939d54、+8 mNo、+9 level、+a kireT、+b kireL、+c attack、+e defense、
  +f affinity、+10 elem、+12 slots）；row779..781 → 310/320/330、def60、aff0、slots3。`content.weapon_stats` 实机精确读出；
  `register_weapon{stats={...}}` 扩展 level 表（复制真实 vtable）→ 装备详情显示 777/88/25%/2 孔（run47 截图），无头 `content-stats-test`
  → **545 checks**。参考模组（mhgu-mods / Akumi-xu / Wilds Gunlance）的 M5 线索（record +0x320/+0x322、resource +0x8c/+0x90/+0x9c、
  瞬时顶点缓冲、C90B50）记入 `RUNTIME-MODS-REPLAY-SOURCE-NOTES.md`。
- **M4 装备界面/等级接口（目标轮 11，run41-42）**：定位名称行 `f_76e810`（`r1=level` 调 vt+0xbc/+0xc0）与武器详情面板 `f_77ff24`；vtable 新方法 +0xd4 id、+0xd8/+0xdc `this+0x26` u16 setter/getter（0x030b/030e/0314/0319/031e）；`content.weapon_equip(reg,{level=..})` 可设 piece+4 高 bits 等级；无头 `content-test` 加 level=2 断言 → **539 checks**。
- **反馈 #3 修正（2026-12-24，a325775 反馈）**：
  - **交错攻击 hit_index**：`runtime/runtime_mod.c` 的 `inst_hit_count/inst_hit_last` 改为 per-instance 计数表 `inst_cnt_id[32]/inst_cnt_n[32]`；新攻击实例创建新计数，旧实例只要仍是当前实例、或有 pending 命中、或已 `game.hit` 接触但尚未 `game.hit.damage`（`hit_tracks` used=1），其计数保留；单笔 settle 按实例递增，聚合仍为 0。反馈测试 `test_interleaved_hit_index`（order 0/1/2 A-Y 均 `inst=1 idx=2`）通过。
  - **日志截断/CSV 丢行**：`examples/hit-settle-log/main.lua` 改输出 `settle_v17 [29 字段]`（与 `FIELDS` 同序，约 145-180 B，低于 `l_log` 的 `%.500s` 上限；旧 `settle {...}` 仍兼容）；`scripts/hit_settle_csv.py` 同时解析新旧格式、校验 29 字段、对残缺/非法行统计 `Skipped N incomplete or invalid hit-settle records` 到 stderr 并返回 1；新增 `tests/test_hit_settle_csv.py`（compact/legacy/截断/字段不足/无关行，7 检查），接入 `make test-rmod-sdk`。
  - 文档：`hit-settle-log` 注释、ROADMAP、PHASE4、STATUS、教程；真实游戏命中验证由反馈方已完成（18 笔正命中 hp_loss 全一致），本机离线夹具验证。
- **M4 武器等级/数值来源（目标轮 10，run39-40）**：piece+4 u16 = `(level<<5)|kind`；实机 LV3=level2（0x4e）。poke 高 3 位得 LV1/2/3/4 攻击力 **310/320/330/310**、防御+60/会心0%/3孔不变；名称 `vt+0xbc(r0=entry, r1=level)`：r1=0 基础名“宝镰之金属器”，r1=2 “真名·麦里特塞盖尔”（UI LV1/2/4 名称栏空）；`content.local_player().level` / `weapon_level(piece)` 已加；无头 **529 checks**。→ 330/60 来自等级/强化表，不是 entry 固定字段；+0x08=模型 id、+0x0a 等待定。
- **M4-4 已有武器模型替换实机通过（目标轮 9，run36-38）**：entry+0x08 确认为模型 id（0x67→171）；`content.register_weapon{model_id=170}` 追加 `{offset=8,u16=170}`；装备自定义 id 0x7f01 进入任务后，模型 draw 路径由 `swo171/ken171`+`saya171` 变为 `swo170/ken170`+`saya170`（joints 3/4），截图武器模型由金色大太刀换成另一把长刀（`.work/p5-real/run38/replace.png`）；注意城镇阶段模型缓存、任务加载/重载后生效。无头 `content-name-test` 增加 model_id/patch u16 断言 → 528 checks。
- **M5 模型 draw 回调 + 骨骼矩阵正式落地（目标轮 8/9，2026-12-24）**：
  - 命名点：`game.model.draw` = `0xa94ff0`（`f_a94ff0(model,context)`），别名 `game.model.before_draw`/`after_draw`，`game.model.stage_draw`=0x71bed0；
  - `sdk/runtime-mod/lib/model.lua`：`context`（parent/path/resource/world/alpha/cull/joint_count/joints）、`joint_addr/translation/words`、`shift_joints`/`restore_joints`、`on_draw`/`before_draw`/`after_draw`；
  - 真实游戏 run35：`before_draw` 对猎人根(19 joints)+子模型(9/8/7/6/3/1) 平移 +300 并 `after_draw` 恢复 → 猎人+长刀整体右移，截图 `.work/p5-real/run35/point.png`；
  - 无头测试 `model-point-test`（fake joint count=2、1.5→101.5→1.5、别名地址）→ `test-runtime-mod` **527 checks** 双后端；示例 `examples/model-shift`。
- **M5 模型 draw/骨骼落点确认（目标轮 8，回放源码 + run31-34）**：真实游戏 `f_a94ff0(model, context)` 是模型提交入口；
  模型字段 parent 0x30 / world 0xb0 / resource 0xf0（path +8）/ joint count 0x490 / joints 0x494；joint stride 0xa0、world 0x10。
  猎人根=猎人对象（joints 19），子模型 arm9/wst8/leg7/helm6/hair3/face1；武器 `weapon\w07\swo171\ken171`（joints 3）+`saya171`（1），
  entry+0x08=171=武器模型 id。仅改 model world 不动画面；在 draw AROUND 改/恢复所有 joint world 平移 → 猎人+长刀整体位移，实机截图验证通过。
- **M5 骨架/恢复时机（目标轮 7，run28-30）**：`hunter+0x494` = 10 个 0x140 步长节点数组（node+0x10 是 4×4 世界矩阵，+0x60/+0x70/+0x80 与 +0x100/+0x110/+0x120 是两组四元数/缩放/位置，+0x98 owner）；`part+0x494` 指向节点，`node+0x04` 指向 part 实例对象（tag 01952028, number 0x2de）。世界矩阵每帧被游戏重算（run29：poke 后 1 秒内恢复）；在 `f_dbe9c8` 入口前改 node0 世界矩阵画面不变（run30）→ 渲染消费的是更早/另一份矩阵，需继续找矩阵提交/蒙皮路径。
- **M5 变换对象（目标轮 6，run26）**：`hunter+0x494`/各 `part+0x494` = 4×4 变换矩阵对象（+0x10 起 4×4 浮点矩阵、+0x60 旋转/缩放、+0x98 回指 hunter；`part+0x04` 部分非零指针如 0c05624c，待 dump 确认模型/骨架对象）。`fntrace r0=skel` 未命中。
- **M4/M5 实机定位（目标轮 5）**：run24 首次打开前 poke entry 仍为 330/+60 → UI 攻击/防御来自其它表/对象（entry+8/+a 非直接来源）；run25 `model-probe` 拿到 `0x488d10` 的 `(hunter,no,part,model)`（part+0x1378 state、+0x137c number、+0x1384 model 指针），并发现任务内 `hunter+0x2384[i]+0x494` 非零指针（疑似部件模型/渲染对象；part[0]+0x494 = hunter+0x494 胸甲/骨架），`+0x1384` 为 0（与加载阶段 part 对象不同批）。工具 `scripts/real/mods/model-probe/`。
- **M4 装备详情/属性字段实测（2026-12-24 目标轮 4）**：实机打开装备详情（`PLUS→RIGHT→DOWN→A`）显示 基础武器 真名·麦里特塞盖尔/LV3/攻击 330/会心 0%/3 孔/防御 +60；getter 覆盖实验（`scripts/real/mods/stat-override`）发现 `vt+0x98`（entry+0x15）控制**属性行**（置 50 → 出现“属性 调和 0”）；`vt+0x30`(+8)/`vt+0xa0`(+a) 覆盖与直接 poke entry +8/+a/+18/+14 均未改变 UI 的 330/+60 → 330/60 另有来源（等级/强化表或 UI 缓存，待“首次打开前 poke/换武器”确认）；名称 +0xbc、描述 +0xc0、稀有度 +0x1c、价格 +0x20 已确认。
- **M4 原生名称覆盖实机通过（2026-12-24）**：
  - 真实武器条目 = C++ 对象：`entry+0`=vtable（`0x1939a4c`），`+4`=id；getter 映射（`+0x1c` 稀有度、`+0x20` 价格、`+0x30` 攻击候选 +0x8 等）；名称方法 **vtable +0xbc = 0x326dd8**（`r0=entry` → 指针 → UTF-8 名称），描述 **+0xc0**（带 `<CNTR><COL>` 富文本）；`0x326c48`（+0x3c）返回武器树/基础名（“宝镰之金属器”）。
  - `sdk/runtime-mod/lib/content.lua`：修复 `slot_like` 把 vtable 指针误判为 slot 的问题（`base+4 == base_id` 时 direct）；`register_weapon{name=...}` 对克隆对象安装 +0xbc AFTER 钩子，返回 `guest_alloc` 的 UTF-8 名。
  - **实机验证**：`scripts/real/mods/name-test`（`base_id=0x67`、`id=0x7f01`、`name='Relink Blade 测试'`）→ 装备详情显示自定义名称，其余数值保持基础武器（`.work/p5-real/run20/equip.png`）；装备详情菜单路径 `PLUS → RIGHT → DOWN → A`（`.work/p5-real/run16`）。
  - 无头测试 `content-name-test`（direct 判定 + vtable +0xbc 名称钩子，fake 0x220000）→ `test-runtime-mod` **521 checks** 双后端。
  - 菜单实机还确认：攻击力 330 / LV3 / 会心 0% / 插槽 3 孔 / 防御 +60（基础武器），后续用于对照 entry 字段（+8/+a/+18/+15/+d 等）与攻击公式。
- **反馈 v1 #1/#2 修复（2026-12-24，本轮）**：
  - **#1 空 RM/无订阅跳过原函数**：`runtime_mod_hook_enter` 在无 hook/event 时沿原链执行 `fnhook_get` detour 或 `fnhook_call_original`；回归 `test_empty_rm_originals`（noop mod / 零 mod / 仅 settle 钩子）→ `noop game.hit=23`、`game.update=107`、damage→apply HP 70、原函数各执行一次；`zero mods game.hit=23`。
  - **#2 结算 HP 旧值**：按真实管线重做——`0x29d6f8` 改名 **`game.hit.damage`**（逐笔 pending，不改 HP；BEFORE 可改 damage，pending 同步）；**`game.hit.settle`** 移到 **`0x297ddc`**（与 `game.monster.apply` 同地址别名；仅存在 pending 命中时运行该名字的钩子/事件）。`rm.hit_context`：damage 阶段 `pending=true/hp_known=false/hp_confirmed=false/hp_*=nil/settle_id=0/hit_index=0`；apply AFTER `hp_known=true/hp_confirmed=true/hp_before/after/loss`（实际 HP 差，过量时 hp_loss<damage）、`positive/settled/aggregate/pending_count`；多笔 pending → `aggregate=true, pending_count=N, attacker/attack/hit_index=0, damage=pending 和, hp_loss=本次总差`（不把总差给单刀）；无 pending 但 HP 有差 → `game.monster.apply` 上 `attribution=unknown`。
  - native ABI **v17**（`RmHitInfo` 31×u32 增 `hp_confirmed/settled/positive/aggregate/pending_count/pending`）；WASM `rm_hit_context(call, out[31])`；事件 kind：10=`game.hit.damage`、13=`game.hit.settle`。
  - 测试：`hit-settle-test`（延迟应用：damage 后 HP 仍 100 → apply 后 75；BEFORE 改 damage 30→25；pending/apply BEFORE/AFTER 快照 63 分）；`hit-attr-test`（unknown/ambiguous/matched，不跨目标回退）；`hit-apply-test`（同帧两笔 pending → `ambiguous agg=true pend=2 atk=0 idx=0 dmg=30 hp=100/70 loss=30`；过量 50 打到 HP 20 → `matched dmg=50 hp=20/0 loss=20`）；native/WASM 探针新字段；**517 checks** 双后端。
  - 示例/工具：`hit-settle-log` 改挂 `game.hit.settle`（应用阶段，仅 `positive` 记录）；`hit_settle_csv.py` 增列；`mod_api.h`/`rmod_check` 事件列表更新。
  - 仍需实机：用新版 `hit-settle-log` 重跑 23 窗口；确认 `0x297ddc` 后 HP 差与 `0x29d6f8` pending 的顺序/偏移（真实游戏 `hp_before/after`）。
- **回归修复（2026-12-24，Windows 实测反馈 #1）**：无挂接/无事件订阅（空 RM / 无 enabled.txt / 零 mod）时，跟踪点 `game.update`/`game.hit`/`game.hit.settle`(0x29d6f8) 的 `runtime_mod_hook_enter` 提前返回导致原函数（及 Forge detour）被跳过、停在进村前。现无 hook/event 时沿原链执行 `fnhook_get` detour 或 `fnhook_call_original`；新增 `test_empty_rm_originals`（noop mod + 零 mod）→ **503 checks** 双后端。
- **Windows ABI v16 验证（本轮）**：run [51527066736](https://github.com/MHRelink/MHGUXX-Relink/actions/runs/51527066736)（`79677b7`）**success**：Lua 5.4+WASM **474/0**、LuaJIT+WASM **474/0**，覆盖 native ABI v16 `shared_*` 与 WASM `rm_shared_*` 探针；artifact 已上传。
- **Windows 共存/链接检查工具（本轮）**：`scripts/check_coexist_log.py`（`[rm] Runtime Mods` 摘要、`[forge] plugin`、`[rm:<id>]`、load error/冲突/FATAL 检查；`--require-rm/--require-forge`）；`scripts/check_windows_artifact.py`（必含 exe/dll.a/gamelib.id/pipelines.list/DLL、不得含 mhgugame.dll、打印链接命令）；均用合成样例验证；用法写入 `WINDOWS-COEXIST-TEST.md`。
- **M4 图标探针进验证脚本（本轮）**：`scripts/validate_mod_weapon.sh` 的 `mod-weapon-verify` 增加 `game.equip.icon_rect` AFTER 探针（kind=4 记录 class + rect 位模式，最多 20 条），随真实 save 验证套件一起跑；`sh -n` 通过；文档 `RUNTIME-MODS-WEAPON-VALIDATION.md` 增加图标验证步骤。
- **P5 M2 归因边界测试（本轮）**：`hit-attr-test` 覆盖反馈关键语义：
  - `unknown`：无对应攻击记录的扣血（新目标 HP 50→20）→ `attribution="unknown"`、`attacker=0`、`attack_instance_id=0`、`hit_index=0`，**不跨目标回退**、不把合计伤害算给某刀；
  - `ambiguous`：同目标先后两次 `game.hit`（A=0x12008C00/号 90、B=0x12008D00/号 91）在一次结算前 → `attribution="ambiguous"`，取最早 A、`hit_index=1`、HP 100→70；紧接着第二次结算 → 只剩 B → `matched`、B 新实例 `hit_index=1`、HP 70→40。
  - `test-runtime-mod` **503 checks** 双后端。
- **P5 M3 三后端共享状态（本轮完成）**：native ABI **v16** `shared_set/get/delete/exists`；WASM `rm_shared_set/get/delete/exists`；`native_p4_mod`/`wasm_p4_mod` 探针校验（native-p4/wasm-p4 测试通过）；Lua `forge_snapshot.lua` 消费助手；`test-runtime-mod` **488 checks** 双后端，valgrind 408/0 leaks（WASM 跳过）。
- **P5 M3 共享快照消费助手（本轮）**：`sdk/runtime-mod/lib/forge_snapshot.lua`（`parse/read/is_current`；校验 schema_version=1、quest_instance_id/seq/tick、end_reason、旧 seq/旧 tick/换任务失效）；`snapshot-test` 覆盖 → **488 checks** 双后端；`docs/RUNTIME-MODS-SHARED-STATE.md` 明确 k=v 编码与 Forge 写入示例/失效规则。
- **P5 M4 图标钩子（本轮）**：新增命名点 **`game.equip.icon_rect`**（`0x760918(manager, kind, value, float rect[4])`；kind 4 = 武器 class）与 **`game.equip.icon_set`**（`0x76e6a8(ui, slot, element, kind, [sp] value)`）；AFTER 钩子可通过 `rm.guest_write_u32` 重写 rect[4]，让自定义武器 class 使用现有图集 `HD_cmn_icon_GSM_NOMIP` 的任意 rect（`examples`/UI 可配）；`icon-rect-test`（class 5 → 10/20/30/40；class 6 保持默认 1/2/3/4）→ **488 checks** 双后端。限制：仅 rect 覆盖（纹理图集替换/独立图标资源后续）；原生名称/完整数值表仍需真实 save 逆向与验证；`game.equip.icon_set` 用于观察/着色（如红 X）。
  - 事件 kind 11 = `game.equip.icon_rect`、12 = `game.equip.icon_set`（`rmod_wasm.h` 已更新）。
- **Windows 验证（2026-12-24）**：run `51524304182`（`6d1ae44`）**success**：Lua 5.4+WASM **466/0**、LuaJIT+WASM **466/0**，覆盖 native ABI v16 `hit_context` 与 WASM `rm_hit_context` 探针；Android 默认 APK 在 PR #3 合并+P5 改动后重编通过（148M）。
- **M5 调研**：`docs/RUNTIME-MODS-MODEL-HOOKS.md`（NVN draw HLE、part 模型 `+0x1384`/骨架 `+0x494`、三阶段计划；尚未实现、无占位 API）；`scripts/hit_settle_csv.py` 把只读日志转 CSV 供 23 窗口对照。
- **P5 M2 native/WASM `hit_context`（本轮完成）**：native ABI **v15** 新增 `hit_context(api, call, RmHitInfo*)`（结构体 25×u32，与 Lua 表字段一致）；WASM 新增 `rm_hit_context(call, out[25])` 导入；`rm_host_hit_context` 支持 native/WASM 回调（按 call_stack id 解析，不再仅限 Lua）；新增 `native_hit_mod.c`/`wasm_hit_mod.c` 探针与 `test_hit_context_backends`（假目标 HP 100→70、attacker/玩家槽/目标/部位/攻击实例/HP/归因/时间等全字段校验）→ **480 checks** 双后端。
- **P5 M3 共享状态（RM 侧，本轮）**：`rm.shared_set/get/delete/exists/keys`（`runtime_mods/shared/<key>` 文件 KV，64KiB/值、key 白名单、原子替换；Lua）；`shared-test` → **472 checks** 双后端；新增 `docs/RUNTIME-MODS-SHARED-STATE.md`（按反馈预留 schema：schema_version/quest_instance_id/seq/tick/actor_id/move_instance_id/slot/local_frame/charge_tier/amp_active/gauge/end_reason；Forge 写、RM 只读；失效规则；Forge 侧适配器/guest 块后续）。
  - 限制：Forge 侧尚无写入适配器；native/WASM `shared_*` 未暴露；当前通用 KV 而非强制 schema。
- **P5 M2 命中结算增强（反馈 v1，本轮）**：按模组开发者反馈（`Relink_接口反馈_v1`）补齐首版只读字段与语义：
  - `game.hit.settle`（`0x29d6f8`）每笔扣血独立 `settle_id`（进程内单调）；`game.update` 入口 `logic_tick++`，接触/结算分别记 `contact_tick`/`settle_tick`。
  - attack 追踪：`attack_instance_id`（attack 指针或 `+0x34` 攻击号变化即新实例）、`hit_index`（同实例第几次结算，1 起）；`attack_number` 对应 CSV `legacy_attack_id`；`motion_value`（`+0x38`）；`motion_id`/`motion_frame`/`hitzone`/`target_kind`/`world_pos` 首版 nil。
  - attacker/target：attacker=attack owner 指针、`attacker_is_player`/`attacker_slot`/`is_local`；`target`/`target_id`（status+0x1b6）；`part`；`attribution`：`matched`/`ambiguous`（同目标多笔待结算，取最早并标 ambiguous）/`unknown`（无同目标记录，不跨目标回退）；不把合计伤害算给某刀。
  - HP：`hp_before`/`hp_after`/`hp_loss`（BEFORE after=before；AFTER 实际扣血；HP 不可读为 nil + `hp_known=false`）；`enemy+0x1428` 状态块 `+0x370`（max `+0x374`）。
  - 硬浮点（三后端）：`fp-test` 增加反馈同布局测试（4 整数 r0-r3=`0x1234,0,5001,0x81` + 3 float s0-s2=`6.0,0.0,1.0` → 返回 `0x600d`/f0=6.0，无串位）；**WASM `rm_guest_call_fp`** 导入（`wasm_p4_mod` 校验）；**native v14 `guest_call_fp`**（`native_p4_mod` 校验，notify 增 `fp=1`）；`hit-settle-test` 扩展到 1023 分（含 settle_id/instance/hit_index/ticks/hp_loss/attribution/is_local）。
  - 示例 `sdk/runtime-mod/examples/hit-settle-log`（只读日志，无 UI/输入/改伤害，配合 Forge 共存与 CSV 验收）；valgrind 396 checks/0 leaks（still reachable 3.8KB）、benchmark 同步（baseline 2.7；BEFORE 79.0/167.5；AROUND 126.2/244.5；native 45.8；native+Lua 168.5 ns/call）。
  - 新增 `docs/WINDOWS-COEXIST-TEST.md`（已验证提交/run、本地完整构建、CI artifact 单独链接 DLL 步骤、Forge 共存只读方案、反馈验收对照表）；`test-runtime-mod` **468 checks** 双后端。
  - 限制/待实机：真实战斗与 `v014b_命中对照_23窗口.csv` 对照（外部/项目方）；同攻击指针+同攻击号但不同出招的极端情况可能合并实例（需实机数据校准）；`motion_id`/肉质/世界坐标/暴击/属性/`quest_instance_id` 待后续。
- **P5 M2 命中结算事件（本轮已落地）**：新增命名点 **`game.hit.settle`**（`0x29d6f8`，args: `enemy, part, damage, kind`；BEFORE 可改 `damage`，如减伤/免疫；AFTER 可读结果/HP）；宿主始终在 `game.hit`（`0x370968`）记录 attack context（attack 指针、owner、attack number `+0x34`、motion value `+0x38` s16、kind `+0x6d`、type `+0x3a`、shell shooter `+0x70`），在 `game.hit.settle` 进入时记录目标 HP before（`enemy+0x1428` 状态块 `+0x370`，max `+0x374`）；Lua `rm.hit_context(call)` 返回表：`attacker, attacker_is_player, attacker_slot, target, target_id, part, damage, kind, hp_before, hp_after, attack, attack_number, motion_value, attack_kind, attack_type, attack_shooter`（attacker 为玩家时按 `sPlayer` 4 槽匹配 slot 并置 `attacker_is_player`）。
  - 测试：`hit-settle-test`（假 attack `0x12008000`/玩家 0/目标 `0x12006000`/HP 100；`game.hit` 记录 → `game.hit.settle` BEFORE 读上下文并改 damage 30→25 → 原扣血 → AFTER 校验 attacker/slot/target/id/part/damage/attack/number/motion/kind/type/HP before=100/after=75 → 结果 127，HP 75）；`test-runtime-mod` **468 checks** 双后端；`rmod_check` 已知 API 更新。
  - 限制：`rm.hit_context` 目前 Lua（native/WASM 可用命名点原始 args，`hit_context` 结构体/imports 后续）；attacker/attack 关联取“同目标最近一次 `game.hit`”，多目标/同帧连击的极端情况可能需按 attack 实例关联；真实战斗命中验证需 `MHGU_DUMMY`/真实任务（外部/项目方，套件 `validate_mod_weapon` 可扩展）；HP 偏移 `+0x370/+0x374` 来自 hpscale/dummy 记录，需真机确认。
- **平台 WASM/LuaJIT（2026-12-24，本轮）**：Windows 与 Android 补齐：
  - **Windows WASM**：`scripts/wamr-windows/CMakeLists.txt` 构建 WAMR `libiwasm.a`（interp+AOT；`WAMR_BUILD_INVOKE_NATIVE_GENERAL=1`，无 Fast-JIT/WASI/libc）；`RM_WASM` 默认含 windows；`make` 链接 WAMR；Windows 工作流新增两套无头测试：**Lua 5.4+WASM 450/0、LuaJIT+WASM 450/0**（run 51517663342 success）。
  - **Windows/Android LuaJIT**：`RM_LUA=luajit` 允许三平台；LuaJIT 构建按平台（Windows 本机；Android NDK 交叉 `TARGET_SYS=Linux TARGET_AR/STRIP=llvm-*`；Linux 原样）；`rm_lua.id` 切换同时删除旧 `runtime_mod_lua.o`；Windows 测试夹具移植（`VirtualAlloc`/`_putenv_s`/`mkdir` via win_compat、WASM 测试在 Windows 运行）；Windows 原子替换用 `MoveFileEx(REPLACE_EXISTING)`（修 settings/enabled.txt/save_write/save_tx 在 Windows `rename` 覆盖失败导致 17 个测试失败）。
  - **Android**：WASM 已默认启用（`libvmlib.a`，libmain.so 含 `wasm_runtime_full_init/load/instantiate`）；`make PLATFORM=android ABI=arm64-v8a RM_LUA=luajit` APK 构建成功（aarch64 `libluajit.a` 链接）；默认仍 lua54；实机/Android LuaJIT JIT W^X 外部验证。
  - 平台矩阵/证据见 STATUS “平台后端矩阵”；Windows 默认仍 Lua 5.4（`RM_LUA=luajit` 可选并已测试）。
- **P5 路线图 + M1 硬浮点调用（本轮）**：新增 `docs/RUNTIME-MODS-ROADMAP-P5.md`（5 项调研/计划/里程碑）。落地 `guest_call_fp`（Lua `rm.guest_call_fp(addr, {ints, floats, doubles}) -> r0,f0,d0`；native ABI **v14** `guest_call_fp`；AAPCS VFP 硬浮点：整数 r0-r3+栈，float s0-s15 或 double d0-d7（混用报错）；WASM/真实浮点函数验证后续）；无头 `fp-test`（int+float s0、int+double d0、混用拒绝）→ `test-runtime-mod` **464 checks** 双后端；`rmod_check` 已知 API 更新。
- **GitHub Actions 修复（2026-12-24）**：Windows `windows-runtime.yml` 与 Ubuntu `runtime-mods-ci` 在 HEAD `e3249be` 均绿；根因/修复：Lua 5.4 Windows 去掉 `LUA_USE_POSIX`（`sys/wait.h`）、恢复 Windows `sampler_init`（被 OHOS `#elif` 分支截走）、CI 补 SDL3 的 X11/Wayland/EGL/音频等开发包、WASM 头加 weak freestanding `memset/memcpy/memmove`（Clang 18 `-nostdlib` 生成 `memset`）、LuaJIT `luajit.h` 从构建副本包含、测试 fixture 在干净 checkout 下创建顺序/父目录修复；详见 STATUS “GitHub Actions 修复”。
- **P4 目标轮 20：示例整合（已落地）**：`examples/mod-weapon` 增加 F1 动作行 `Open Relink Blade page`（`setting_action` → `game.update` 置 `want_page` → `rm.ui_page` 整页视图）：整页内显示图标/模组名/`mod piece id 0x7f01`/base id/进度条/本地猎人状态、`Equip Relink Blade`（置 `want_equip` 由游戏线程应用）、`Unequip`、`Close Page`；与面板/动作行并存。`luajit` 语法检查通过、`rmod_check` 0 error/0 warning、`test-rmod-sdk` 通过；461 checks 不变；未启动真实游戏（页面交互与 `f1-page` 同机制，后者已截图验证）。
- **P4 目标轮 19：收尾状态表**：`docs/RUNTIME-MODS-STATUS.md` 增加“目标项逐项状态”表（1 ✅ / 2 ✅ / 3 ✅* / 4 ⚠️（原生名称/图标/模型/数值表 + 真实 save 实机外部）/ 5 ✅*（实机外部）/ 6 ✅ / 7 ✅）；461 checks 双后端、`make ci`、valgrind 385 checks/0 errors/0 lost、bench-runtime-mod 已复验；未再启动真实游戏。
- **P4 目标轮 18：基准复验（无头，已落地）**：`make bench-runtime-mod`（2026-12-24）：baseline original 2.6 ns/call；BEFORE Lua ×1 **81.0**、×2 **153.4**；AROUND Lua call_next ×1 **124.1**、×2 **291.1**；AROUND native ×1 **47.9**、native+Lua **164.5** ns/call（stub dispatch；不含 Forge detour）。与早期（Lua AROUND 195 / native 120）相比无回退/更快；本轮未启动真实游戏（`bench-hooks-game` 属真实游戏基准，留待批量实机轮）。
- **P4 目标轮 17：泄漏/基线复验（已落地）**：
  - `list_scan` 改为调用方分配/释放（移除 `__thread` 静态 64KiB 缓冲，避免退出时驻留）；`make leak-runtime-mod`（`RM_TEST_SKIP_WASM=1`）：**385 checks / 0 failures**、**0 errors**、`definitely/indirectly/possibly lost = 0`；`still reachable: 3,821 bytes in 8 blocks`（native 探针 `dlopen/dlclose` 的 loader 残留；非泄漏；此前无 native 探针时为 0）。`make test-runtime-mod` **461 checks** 双后端；`make test-rmod-sdk`（含 `f1-page` 等 8 示例）0 error/0 warning。
  - 文档如实记录 still-reachable 变化；后续如需恢复 0 bytes at exit 可在 `close_native` 后检查 `dlclose`/loader 保留（低优先级）。
- **P4 目标轮 16：真实 save 布局调查（标题界面探针，一次启动）**：真实游戏标题界面 `manager=0x19ad2350` 可读，但 `mgr+0x1c/0x38/0x3c/0x50..0x84/0xf8/0x1d0/0x1d4` **全部为 0**（装备各表未初始化，`lookup(7,1/2/3)` 全返回 0/`piece not found`）；证明必须读入存档/进入游戏后 `manager` 表才可用，`lookup` 返回布局的真实确认只能由项目方用 save 跑 `scripts/validate_mod_weapon.sh`。已把 `manager` 表字段 + `[p]/[p+0x64]` 快照加入探针日志，便于项目方回报；本次未新增代码/测试（461 checks 不变）。
- **P4 目标轮 15：枚举分页（已落地）**：Lua `rm.romfs_list(dir [, offset [, max]])`、`rm.asset_list(...)`、`rm.data_list(...)` 支持 offset/max 分页（`max` 默认 256、上限 4096；原 `(*, 256)` 调用不变）；native/WASM 的 `*_list_count/at` 本就按 index 取，可直接分页。测试：`romfs-test` 增加 `list('nativeNX',1,1)` → `nativeNX/sub/a.txt`、`list('nativeNX',9,4)` → 空；`test-runtime-mod` **461 checks** 双后端。
- **P4 目标轮 14：WASM C slot 夹具**：WASM `content_c.h` 两阶段 direct `0x7f01` + slot `0x7f02`（`0xCAFEBABE`）；WASM 单实例限制记录。
- **P4 目标轮 14：WASM C slot 夹具 + 单实例限制记录（已落地）**：
  - WASM 的 `content_c.h` 回调使用模块全局 current 指针，**同一 WASM 模块同一时刻只能激活一个 `RmContent`**（native 用 user 指针可多实例）；`wasm_weapon_mod` 改为两阶段：第一次 `game.hit` 用 direct 武器 `0x7f01`（base1）lookup/clone/patch + equip(look=3) → 结果 `0xBABBCCDD`；随后 `rm_content_unregister` 并注册 slot 武器 `0x7f02`（base2，槽→对象），第二次 `game.hit` 校验槽对象 `+0x10=0xCAFEBABE`、`+0x20="SL"` → 结果 `0xCAFEBABE`；`test-runtime-mod` **461 checks** 双后端（+1：两次 hit 断言）。
  - 文档：WASM 单实例限制写入教程 §7.9/PHASE4/STATUS；native 双武器夹具仍覆盖 direct+slot 共存。
  - 真实 save 布局仍待项目方 `scripts/validate_mod_weapon.sh` 确认；原生菜单名称/图标/模型/数值表仍未做。
- **P4 目标轮 13：C 端 slot 布局夹具 + 复核（已落地）**：
  - `native_weapon_mod` 现在同时注册两把武器：`0x7f01`（base 1，direct 数据）与 `0x7f02`（base 2，slot→object）；测试夹具给 base 2 的假 lookup 返回槽 `0x10000600`（首 word=对象 `0x10000680`）；
  - `content_c.h` 的 `layout=auto` 对 base 2 判为 slot：克隆槽+对象、对对象 patch（`+0x10=0xCAFEBABE`、`+0x20="SL"`）、槽首指向克隆对象、返回槽克隆；hook 内校验 slot 路径成功并置结果标记位（`0x40000000`），与 direct 路径（`0x10000000`）共同构成 `0xF...`；`test-runtime-mod` **460 checks** 双后端；`test_native_weapon` 通过。
  - WASM 的 C content 库共用同一 `content_c.h`（direct 路径由 `wasm_weapon_mod` 实测；slot 路径未单独加 WASM 夹具，逻辑与 native/Lua 相同）。
  - 真实 save 布局仍待 `scripts/validate_mod_weapon.sh` 外部确认；原生菜单名称/图标/模型/数值表仍未做。
- **P4 目标轮 12：武器 lookup 布局（slot/object）支持（已落地）**：按 `f_33c208` 发现（kind7 返回 `[manager+0x38]+id*8` 槽指针，槽首 word 为对象指针）：
  - `content.lua`：`register_weapon{ layout="auto"|"direct"|"slot", slot_size=8 }`；`auto` 用首 word 是否为合理对齐指针（0x100000..0x80000000、!=base）判断；slot 模式下克隆槽 + 对象（`size` 字节）、对**对象**应用 `patches`、把槽首 word 指向克隆对象并返回槽克隆；`unregister` 同时释放槽与对象；日志记录 `layout=slot/direct`。
  - `content_c.h`：同逻辑 `RC_LAYOUT_AUTO/DIRECT/SLOT`，`rm_content_set_layout(&c, layout, slot_size)`；`rc_slotish` 自动探测；`object_clones` 单独释放。
  - 测试：新增 `content-slot-test`（假 lookup 返回槽 `0x10000280` → 对象 `0x10000300`，auto → 返回槽克隆、对象 +0x10=`0xCAFEBABE`、+0x20=`SL`）→ `0xCAFEBABE`；原有 `content-test`/`native-weapon`/`wasm-weapon`（direct 假数据首 word `0x5A5A5A5A` → auto 判 direct）保持通过；`test-runtime-mod` **460 checks** 双后端。
  - 真实 save 行为仍待项目方用 `scripts/validate_mod_weapon.sh` 确认（探针打印 `words` 与 `layout`；若真实返回不是槽/对象两种之一，再按 words 调整）；原生菜单名称/图标、模型/数值表仍未做。
- **P4 目标轮 11：native/WASM `save_tx_*` + `ui_page`（已落地）**：三后端最后一块对齐：
  - native ABI **v13**：`save_tx_begin/write/delete/commit/discard/status/recover`、`ui_page_add(api,title,fn,user,&h)`；
  - WASM：`rm_ui_page(title,pl,fn,fl)`、`rm_save_tx_begin/write/delete/commit/discard/status/recover`；
  - 测试：`native_p4_mod` init 实测 save_tx（begin→staged 不可见→status=1→commit→可见→delete+commit→消失）+ `ui_page`（第 2 面板 page=1/input=1，绘制 `native page`）；`wasm_p4_mod` init 同样实测 + `rm_ui_page`（`wasm page`）；`test-runtime-mod` **457 checks** 双后端。
  - 现在 Lua/native v13/WASM 三后端覆盖：hooks/events/patches/guest/asset/romfs/枚举/输入/键位/网络/摇杆触摸/HUD/整页/save+data/save_tx/C content 库；剩余差距集中在武器深水区（原生菜单名称/图标、模型/数值表、真实 save 结论）、OHOS native、外部实机。
- **P4 目标轮 9：模组武器真实 save 验证套件 + 深水区调查（已落地）**：
  - 新增 `scripts/validate_mod_weapon.sh`（+ 探针 `mod-weapon-verify`）：安装 `mod-weapon` 到临时 `runtime_mods/`、以 `MHGU_SAVE_DIR`/`MHGU_CONTROL` 启动、每 60 帧记录 `local_player`、`lookup(7,0x7f01)` 指针与 words、托管补丁装备、截图、汇总；退出码 0（通过）/3（无本地猎人）/1；无 save 模式实测（本环境）→ 正确输出 `local_player unavailable: local player not loaded`，exit 3，`log` 含 `mod-weapon diag: local=false mgr=... lookup(7,1)=nil ...`。步骤/回报清单见 `docs/RUNTIME-MODS-WEAPON-VALIDATION.md`。
  - **深水区调查（诚实记录）**：`generated/main/main_019.c` 的 `f_33c208(kind=7)` 返回 `[manager+0x38] + id*8`（槽数组指针，调用方再 `LD32` 取对象），而 `content.lua` 当前假设 lookup 返回可直接克隆/打补丁的数据指针；真实 save 上 `patches` 的偏移语义可能需改为“克隆对象 + 槽指针”；验证探针打印 `words` 供项目方确认并指导后续修正。**原生菜单名称/图标表、独立模型/数值表未实现**；`mod-weapon` 仍以基础武器数据 + 托管补丁 + 自定义 UI 展示模组身份。
- **P4 目标轮 8：整页视图 `rm.ui_page`（已落地）**：`rm.ui_page(title, draw_fn)` 创建**铺满 overlay 的整页窗口**（标题栏 + 关闭 X；`page=1` 时 overlay 用 `SetNextWindowPos(0,0)` + `SetNextWindowSize(显示宽高)`、不自动尺寸；捕获输入；`rm.ui_remove(handle)` 关闭）。F1 入口：`rm.setting_action(..., 'mods', ...)` 动作行 → 打开整页；也可从 `game.update`/事件/按钮打开。`rust`/native/WASM 暂未暴露 `ui_page`（Lua 先行；底层 `rm_host_ui_page_add` 已供 native 后续封装）。
  - 测试：`page-test`（`ui_page` → `panel_page==1`、`input_any==1`；绘制 `page body` + `Close Page` 按钮 → 页面被移除、count 0）；`test-runtime-mod` **451 checks** 双后端。
  - 真实游戏截图：`examples/f1-page`（F1 动作行 `Open Relink Blade page` + 演示用首帧自动打开）→ `.work/phase0/runtime-mods-f1-page.png`：整页窗口（标题栏 `Relink Blade`）、图标/文本/进度条/`Close Page` 按钮全屏渲染；无错误。
  - 说明：Forge 不能给 F1 加顶层 tab；RM 通过 F1 动作行 + 整页 overlay（或管理页/面板/HUD）提供等效“自定义页面”。
- **P4 目标轮 7：Android native 交叉构建（已落地）**：
  - `runtime_mod.c`：native B 层门禁改为 **桌面 + Android**（`RM_NATIVE_DESKTOP=1`；仅 OHOS 仍 0）；Android 下 `native_open_lib` 先 `realpath` 再 `dlopen`（设备 ABI 的 `runtime_mods/<id>/<lib>.so`）；失败仍为普通加载错误（不崩溃）。**设备上 dlopen 是否被 Android linker 命名空间允许需实机验证（外部）**。
  - 交叉构建验证：`scripts/cross_rm_native.sh` 用 NDK 为 `arm64-v8a`/`x86_64` 编译 `native_test_mod`、`native_p4_mod`、`native_weapon_mod`（含 `content_c.h`）全部成功；`make PLATFORM=android ABI=arm64-v8a -j8` 完整重编并通过，`build-android/MHGUXX-Relink.apk`（148M，arm64-v8a）重新打包成功。
  - Android 的资源/UI（asset/romfs/纹理/自绘/面板/HUD）与桌面共用同一实现、无平台分支；Android 实机资源/UI/输入验证由项目方进行（外部）。
  - 仍缺：OHOS native（门禁 0）；Android 实机测试（外部）；F1 整页；武器深水区；P1–P4 状态表转绿。
- **P4 目标轮 6：摇杆/触摸轴（已落地）**：`runtime/forge.c` 导出 `forge_rm_input_sticks`/`forge_rm_input_touch`（与 Forge `forge_input_getStickL/R/getTouch` 同源：`in_sticks[4]` 原始值、`touch_down/touch_x/y`）；`runtime_mods_frame` 每帧快照归一化（-1..1）与触摸坐标；三后端：
  - Lua：`rm.input_sticks()` → `{lx,ly,rx,ry}`（-1..1）；`rm.input_touch()` → `x,y`（屏幕像素 1280×720）或 nil；
  - native ABI **v12**：`input_sticks(api,&lx,&ly,&rx,&ry)`、`input_touch(api,&x,&y)`（返回 1/0）；
  - WASM：`rm_input_sticks(double*,double*,double*,double*)`、`rm_input_touch(double*,double*)`（返回 1/0）。
  - 测试：`input-test` 扩展（sticks=-1/0/1/0、touch=320/240 → 位掩码 1023）；`native_p4_mod` 通知含 `sticks=-1.0/0.0/1.0/0.0 touch=1/320/240`；`wasm_p4_mod` input-ok 含轴条件；`test-runtime-mod` **442 checks** 双后端（检查数不变，断言替换）。
  - 仍缺：Android native/资源 UI；Windows 运行时实机；F1 整页；武器深水区。
- **P4 目标轮 5：网络 Windows 编译路径（已落地）**：`runtime/runtime_mod_net.c` 去掉 Windows 的 "not supported" 桩，改为 winsock2：
  - `WSAStartup` 延迟初始化、`closesocket`、`WSAGetLastError` + `FormatMessageA` 错误串、`ioctlsocket(FIONBIO)`、`select`、`inet_pton/getaddrinfo`、`SO_REUSEADDR/SO_ERROR` 的 winsock 签名；锁在 Windows 用 `CRITICAL_SECTION`，POSIX 仍 `pthread_mutex_t`（不再依赖 Windows 的 pthread 头，任何 mingw 交叉工具链可编）。
  - 验证：Linux `make -j4` 对象编译无警告；`x86_64-w64-mingw32-gcc -c -Wall ... runtime_mod_net.c` 无警告；与带 `rm_host_set_error` 桩的 loopback 测试程序链接 `-lws2_32` 成功（`/tmp/win_net_test.exe`）；本环境无 wine/Windows，**Windows 运行时实机未跑**（外部验证）；Linux `test-runtime-mod` 仍 442 checks 双后端。
  - 仍缺：Windows 全区构建/实机 socket 运行（外部）；Android native、摇杆/触摸轴。
- **P4 目标轮 4：存档事务（已落地，Lua）**：`rm.save_tx_begin()`（挂载/开始事务，自动先 `recover`）→ `save_tx_write(rel,data)` / `save_tx_delete(rel)`（暂存到 `*.mhgu-rm-tmp`，**提交前不改存档**）→ `save_tx_commit()`（写 `.mhgu-rm-journal` 清单；备份原文件 `*.mhgu-rm-bak`；逐个 rename/unlink 应用；任何失败**整体回滚**；成功后清理备份/清单）→ `save_tx_discard()` 丢弃暂存；`save_tx_status()`（未挂载 -1 / 待提交数）；`save_tx_recover()`（从清单+备份恢复中断的提交；新建文件无备份则删除半成品）。直接 `save_write/delete` 保留。
  - 语义：宿主侧 `g_save_dir` 上的挂载/提交/备份/失败恢复（Forge `forge_fs_mountSaveData/openFile/commit` 的安全近似）；**不经过游戏 `nn::fs` 的挂载计数/提交锁**，不感知游戏同刻的存档写入；建议在游戏不保存时使用并保留备份；不写 `backups/` 自动备份（原子提交+失败回滚+崩溃恢复，不是版本备份）。
  - 测试：`save-tx-test`（staged 不可见 → commit → 读回；写后 discard 保持旧值；delete+commit 移除）；`save-tx-recover`（模拟中途崩溃：base 被替换为 partial-new、bak=orig、journal=W → recover → 恢复 orig、bak 清理）；`test-runtime-mod` **442 checks** 双后端。
  - 缺口：native/WASM 的 `save_tx_*` 未暴露（Lua 先行）；与游戏自身异步保存的互斥/挂起等待（`fs_writing`）未接；无时间戳多版本备份。
- **P4 目标轮 3：C 版 content 库（已落地）**：`sdk/runtime-mod/lib/content_c.h`（单头文件、native 与 WASM 共用同一逻辑）：
  - 等价 `content.lua`：`rm_content_manager/local_player/lookup/register_weapon/unregister/weapon_equip/weapon_unequip/weapon_equipped/data`；`RmContentPatch` 支持 `RC_PATCH_U32/U16/U8/BYTES`；`RmContentPlayer`（manager/slot/player/record/piece/kind/id/look/class/style）；`game.equip.lookup` BEFORE/AFTER 地址钩子（150/0? 100/0）、克隆到 `guest_alloc`、托管补丁装备/恢复、look 补丁。
  - native：`#include "mod_native.h"` + `content_c.h`（`rm_content_init(&c, api)`）；WASM：`#define RM_CONTENT_WASM` + `rmod_wasm.h` + `content_c.h`（`rm_content_init(&c)`，header 定义并导出 `rm_content_before/rm_content_after`；另导出 `on_*` 回调与 `rmod_init`）。
  - 测试：`tests/native_weapon_mod.c` + `tests/wasm_weapon_mod.c`；`test_native_weapon` / `test_wasm_weapon`（假玩家内存，与 Lua `content-test` 同夹具）：`lookup(7,0x7f01)` → clone+patch `0xAABBCCDD`/`XY` → `equip(look=3)`（piece id `0x7f01`、look 3）→ 卸载恢复 `1/1`；结果 `0xBABBCCDD`（高位标记）；`test-runtime-mod` **431 checks** 双后端。
  - 限制：单实例（每 mod 一个 `RmContent`/一次注册）；无 C 版 `on_base_error`/命名表；WASM 需要静态内存（无 malloc）；`content.lua` 仍保留（Lua 可用）。
- **P4 目标轮 2：三后端枚举（已落地）**：native ABI **v11** 新增 `romfs_list_count/at`、`asset_list_count/at`、`data_list_count/at`；WASM 新增 `rm_romfs_list_count/at`、`rm_asset_list_count/at`、`rm_data_list_count/at`；与 Lua `rm.romfs_list/asset_list/data_list` 语义一致（rpath 前缀 / mod 相对 / data 相对；排序；上限 256）。
  - 测试：`native_p4_mod` init 实测 `romfs_list_count("nativeNX")==2` + `romfs_list_at`、`asset_list_count("")>=2`、`data_list_count("state")==1` + `data_list_at`；`wasm_p4_mod` init 同样实测；`test-runtime-mod` **419 checks** 双后端。真实游戏覆盖/枚举验证见上轮（`serial.srt` → `OVERRIDE-1234`）。
  - 仍缺：`romfs_list` 每表 256 上限（native/WASM 同 Lua）；asset/data 写覆盖（`data_*` 已可写；romfs 覆盖通过 mod 目录 `romfs/`）；C 版 content 库；存档事务；武器深水区；Android/摇杆/Windows；F1 整页。
- **P4 目标轮 1：资源覆盖 + 目录枚举（已落地）**：
  - **resource overlay**：`mods_romfs_layers` 现在同时把 `runtime_mods/<id>/romfs/`（`enabled.txt` 顺序，追加在 `mods/` 之后；romfs_open 中后者覆盖前者）作为 RomFS 覆盖层；无需 Forge 桥接即可替换游戏资源。真实游戏验证：`romfs-probe/romfs/nativeNX/serial.srt` = `OVERRIDE-1234` → `rm.romfs_read('app:/nativeNX/serial.srt')` 返回 `OVERRIDE-1234`；日志 `[mods] runtime mod romfs-probe: romfs ...` / `[romfs] mod ...: 1 files found ... applying them`。
  - **枚举**（Lua）：`rm.romfs_list([dir])`（`romfs.c` 的 `romfs_list_count/at`，rpath 前缀大小写不敏感；每表上限 256）、`rm.asset_list([dir])`（mod 目录递归、返回相对 mod 目录路径、排序、上限 256）、`rm.data_list([dir])`（`data/` 递归、返回相对 data 目录路径、上限 256）。`rmod_check` 已知 API 更新；无头 `romfs-test`/`data-test`/`p4-ui` 覆盖。
  - 真实游戏 `romfs-probe`：`override=OVERRIDE-1234 list_nativeNX=256 all=256 first=nativeNX/serial.srt`。
  - 仍是 Lua 侧枚举（native/WASM 的 `romfs_list`/`asset_list`/`data_list` 未暴露）；覆盖层只读（运行时不能写游戏 RomFS；覆盖通过 mod 目录 `romfs/` 提供）；`romfs_list` 上限 256（后续可加 max/分页）。
- **P4.3 存档/数据写三后端对齐（本轮）**：native ABI **v10** 新增 `save_read/write/delete/exists`、`data_read/write/delete/exists`（`asset_free` 释放读缓冲；写返回 0 成功/负错误）；WASM 新增 `rm_save_exists/read/write/delete`、`rm_data_exists/read/write/delete`；Lua 已有同套。
  - 测试：`native_p4_mod` init 实测 `save_write("/save_0/native-p4.txt")→read→delete` + `data_write("state/native.txt")→exists/read`；`wasm_p4_mod` init 实测 `rm_save_*`/`rm_data_*`；`test-runtime-mod` **419 checks** 双后端。
  - 注意：`save_write` 仍是**直接写 `g_save_dir` 文件（原子 rename）**，不经过游戏存档事务/校验（备份存档）；`data_*` 写 `runtime_mods/<id>/data/`（自动建嵌套目录、原子写）；read 缓冲用 `asset_free` 释放（native/WASM）。
- **P4.3 存档写/模组数据（本轮）**：
  - `rm.save_write(path, data)` / `rm.save_delete(path)`（Lua）：`g_save_dir` 下**原子写（临时文件+rename）**、≤16MiB、禁 `..`/绝对/冒号/反斜杠；**直接写存档文件，不经过游戏存档事务/校验（相当于 Forge 插件直接写 savedata；备份存档，风险自担）**。
  - `rm.data_read(name [,max])` / `rm.data_write(name, data)` / `rm.data_delete(name)` / `rm.data_exists(name)`（Lua）：mod 私有持久化目录 `runtime_mods/<id>/data/`（自动建嵌套目录、原子写、≤8MiB、禁 `..`）；适合内容 mod 保存自定义状态（如新武器配置），跨重启保留。
  - 无头 `save-test` 扩展（write/read/delete/gone）与 `data-test`（写读、跨 restart 保留、嵌套目录）→ `test-runtime-mod` **419 checks** 双后端。native/WASM 尚未暴露 save/data 写（Lua 先行；native 可用宿主文件/socket，WASM 后续 imports）。
- **P4.3 存档只读（上轮）**：
- **P4.3 存档只读（本轮，轮次 12）**：`rm.save_read(path [,max])` / `rm.save_exists(path)`（Lua）：读 `g_save_dir` 下的存档文件（如 `"save_0/system"`；禁 `..`/绝对/反斜杠/冒号；默认 8MiB、上限 64MiB；**只读**，不写/不挂载/不提交事务）。无头 `save-test` 验证读/存在/缺失/`..` 拒绝；`test-runtime-mod` **413 checks** 双后端。
- **剩余（未完成，需后续/外部）**：存档写入/挂载事务（Forge `forge_fs_mountSaveData/openFile` 写）、资源覆盖写入/枚举；**武器深水区**——原生菜单名称/图标表补丁、独立模型/数值表、真实 save 读档装备实机（本环境无 save，需项目方）；C 版 content 库（仅 Lua `content.lua`）；Android native/资源 UI；摇杆/触摸轴；Windows socket；F1 顶层动态页（设计用 overlay 面板/HUD/管理页承载；Forge 也不能加 F1 页）。
- **P4 总览（截至轮次 12）**：托管钩子/补丁/冲突/动态上限/性能保持；P4.1 UI（纹理/自绘/表格/树/HUD）、P4.2 内容 API + `mod-weapon` 示例、P4.3 客机 `guest_alloc/exec`、输入/键位/网络/RomFS/存档只读在三后端（Lua/native v9/WASM）对齐；408→413 checks 双后端、真实游戏验证 UI/图标/重绘/输入键位/ARM 执行/RomFS；未完成项如上，P4 目标（完全替代 Forge）仍需后续轮次（真实 save/原生菜单/模型/Android/存档写）。
- **P4.3 客机统一 API 验证（本轮）**：确认 native ABI v6 起已有 `guest_alloc/guest_free/guest_exec`（此前未测）；本轮给 `native_p4_mod` + `wasm_p4_mod` 增加真实调用验证：
  - native：`guest_alloc(64)` → `guest_write_bytes(mov r0,#42; bx lr)` → `guest_exec` → 42 → `guest_free`；`host.frame` 通知 `... guest=1/42`。
  - WASM：`rm_guest_alloc`/`rm_guest_write_bytes`/`rm_guest_exec`/`rm_guest_free` → 42；`host.frame` 通知 `wasm-p4/input-ok`。
  - 无头测试的 `interp_run` stub 识别 `mov r0,#42` 机器码（0xE3A0002A）返回 42（否则按参数求和，供 guest-alloc 8 参测试）；`test-runtime-mod` **408 checks** 双后端（未增 API/版本，仍 native v9 / WASM imports 上一轮）。
  - 因此 Lua/native/WASM 三后端现在都实测覆盖 `guest_alloc/free/exec`、8 参 `guest_call`、输入/键位/网络/HUD、资源（Lua/native/WASM romfs）、内容（Lua `content.lua`；native/WASM 可用 guest+pacth+hooks 组合，尚无 C 版 content 库）。
- **P4.3 WASM 对等（已落地，本轮）**：`rmod_wasm.h` + imports 补齐：`rm_input_down/pressed/released/key_pressed/mouse/mouse_free`、`rm_keybind_rows_count/row/get/mod/set`、`rm_net_tcp_connect/listen/accept/send/recv`、`rm_net_udp_open/sendto/recvfrom`、`rm_net_close/resolve`、`rm_ui_panel_ex`（HUD 参数）。
  - 测试：新增 `tests/wasm_p4_mod.c` + `test_wasm_p4`：WASM init 跑通 keybind 行/get/set/mod/restore、TCP/UDP 回环、`net_resolve`、HUD `rm_ui_panel_ex`；`host.frame` 回调读输入快照 → notify `wasm-p4/input-ok`；HUD 绘制 `wasm hud`；`test-runtime-mod` **408 checks** 双后端。
  - 现在 **Lua / native (v9) / WASM** 三后端覆盖：hooks/events/patches/guest/asset/romfs/UI/纹理/自绘/输入/键位/网络/HUD；仍缺：native `guest_alloc/guest_free/guest_exec`（v9 未加；native 可直接宿主内存/代码）、WASM 摇杆/触摸、WASM 的 `ui_panel` HUD 参数已由 `rm_ui_panel_ex` 提供、WASM `guest_exec` 已有 import 但无专门测试。
- **P4.3 native ABI v9 对等（已落地，本轮）**：`RM_NATIVE_API_VERSION = 9`，native mod 补齐本轮 Lua API：`input_down/pressed/released/key_pressed/mouse/mouse_free`、`keybind_rows/get/mod/set`、`net_tcp_connect/listen/accept/send/recv`、`net_udp_open/sendto/recvfrom`、`net_close`、`net_resolve`、`ui_panel_add_ex`（HUD 参数）；错误经 `api->last_error`。
  - 测试：新增 `tests/native_p4_mod.c` + `test_native_p4`：native init 跑通 keybind rows/get/set/mod/restore/未知行、`romfs_exists/read`、TCP/UDP 回环、`net_resolve`、HUD `ui_panel_add_ex`；`host.frame` 事件读输入快照 → `down=1 pressed=1 key=Space mouse=100.5/1/1 btn2=1`；HUD 绘制 `native hud` + progress；`test-runtime-mod` **399 checks** 双后端。
  - 缺口：WASM 的输入/键位/网络 imports 未接（WASM 已有 guest/asset/romfs/UI/纹理/自绘）；native 的 `romfs_read` 等已在 v8；HUD native/WASM also done via `ui_panel_add_ex`（WASM 仍旧 `rm_ui_panel`，无 HUD opts）；`guest_alloc/exec` native 仍缺（v9 未加；native 可直接用宿主内存/代码）。
- **P4.3 游戏资源/FS 第一批（上轮）**：
- **P4.3 游戏资源/FS 第一批（已落地，本轮）**：`rm.romfs_read(path [,max])` / `rm.romfs_exists(path)`（Lua）；native ABI **v8** `romfs_read/romfs_exists`（`asset_free` 释放）；WASM `rm_romfs_exists/rm_romfs_size/rm_romfs_read`。
  - 路径：相对路径或 `app:/…`/`rom:/…`/`romfs:/…` 前缀（禁 `..`/反斜杠/其他冒号）；通过 `romfs_host_path` 读游戏 RomFS（含 `mods/<id>/romfs/` 覆盖层，即 Forge `forge_fs_*` 的 `app:/` 只读对等）；只读、默认最大 8MiB（可传 `max`，上限 64MiB）。
  - **时序**：真实游戏里 `runtime_mods_init` 早于 `romfs_open`（日志：mod 加载在同帧 19.815，romfs 打开 19.820），所以 `romfs_read` 必须在启动后（首次 `game.update`/`host.frame`/事件/动作/UI 回调）调用；`rm.asset_read`（mod 目录）在初始化即可用。
  - 验证：无头 `romfs-test`（`app:/nativeNX/romfs-test.txt`、裸相对路径、exists/缺失/`..` 拒绝）→ 388 checks 双后端；真实游戏一次启动：`romfs-probe` 读 `app:/nativeNX/serial.srt` → `len=22 head=5f434150 exists=true missing=false`（与 `build/data/romfs/nativeNX/serial.srt` 一致）。
  - 未做：存档读写/挂载（Forge `forge_fs_mountSaveData/openFile` 写/存档；RM 需要 save 服务或 host 路径 API）；游戏资源覆盖写入；WASM 的 romfs 已接（需在 boot 后调用）；路径列表/目录枚举。
- **P4.3 HUD/只读面板（上轮）**：
- **P4.3 HUD/只读面板（已落地，本轮）**：`rm.ui_panel(title, draw_fn, opts)` 支持 `{hud=true}`（等价 `input=false`）与可选 `{x=,y=,w=,h=}`：
  - HUD 面板不捕获输入（overlay 仅在存在 input 面板时自动打开输入/`g_open`；HUD 窗口 `NoInputs|NoTitleBar|NoMove|NoResize|NoSavedSettings`），坐标/尺寸为 1280×720 逻辑空间随缩放；普通面板行为不变（自动输入捕获/可移动/ImGui ini 持久化）。
  - 原因：HUD 用 `ui_image_at`/`ui_text_at`/`ui_progress` 等原始 draw list 绘制，ImGui 自动尺寸看不到这些项，故 HUD 支持显式 `w/h`（默认 240×80）；`ui_content_w/h` 返回面板可用区域。
  - API：`runtime_mods_ui_panel_input(i)`、`runtime_mods_ui_input_any()`、`runtime_mods_ui_panel_pos(i,&x,&y)`、`runtime_mods_ui_panel_size(i,&w,&h)`；`rm_host_ui_panel_add_ex`（native/WASM 后续暴露参数）。
  - 示例 `examples/hud-panel`：图标 + 名称 + HP 文本 + 进度条，固定 (900,36)、200×60，无标题栏/不抢输入；真实游戏截图 `.work/phase0/runtime-mods-hud-panel.png`（HUD 正确渲染）。
  - 测试：`test_hud_panel`（HUD input=0/any=0/pos=100,50/绘制文本；普通面板 input=1/any=1/无 pos）；`test-runtime-mod` **383 checks** 双后端。
  - 限制：Lua 先支持 opts（native/WASM 仍需旧 `ui_panel_add`，无 HUD 参数；可后续扩展）；HUD 仍走 overlay 帧（不打开 Forge 窗口/不抢输入），但与 F1/Forge 菜单的输入互斥仍由宿主 overlay 仲裁；原始 draw list 不参与 ImGui 自动布局（HUD 用显式 w/h + 绝对坐标，普通面板继续用控件布局）。
- **P4.3 输入第一批（已落地，本轮）**：`runtime/host_input.c` 增加 Runtime Mods 独立输入快照（不影响 Forge 的 take）：`host_input_rm_mouse`、`host_input_rm_key_take`、`host_input_key_name/code`；`runtime_mods_frame` 每帧快照 held 列表/鼠标/首按键；Lua API：
  - `rm.input_down(name|code)` / `rm.input_pressed(...)` / `rm.input_released(...)`：键盘/鼠标/滚轮用 `[Keybinds]` 名称（如 `"Space"`、`"Mouse Left"`、`"Wheel Up"`），手柄用 `"Pad A"`/`"Pad B"`/`"Pad X"`/`"Pad Y"`/`"Pad L"`/`"Pad R"`/`"Pad ZL"`/`"Pad ZR"`/`"Pad LStick"`/`"Pad RStick"`/`"Pad Plus"`/`"Pad Minus"`/`"Pad Up"`/`"Pad Down"`/`"Pad Left"`/`"Pad Right"`（或原始 code）。
  - `rm.input_mouse()` → `{x,y,buttons,inside,dx,dy}`（窗口像素；`buttons` 含 held|pressed）；`rm.input_mouse_free([bool])` → 当前/设置鼠标自由（mod 指针，不被游戏捕获）；`rm.input_key_pressed()` → 本帧首个按键/鼠标/滚轮名（`"Pad A"` 等，无则 nil）。
  - 无头测试 `input-test`：两帧快照模拟（Pad B 松开、Space+Pad A 按下、鼠标 x=100.5/buttons=1、key Space、mouse_free 开关）→ 位掩码 255；`test-runtime-mod` **368 checks** 双后端。
  - **键位行（Forge `forge_input_*Keybind` 对等）**：`rm.keybind_rows()` → 23 个 `[Keybinds]` 行名；`rm.keybind_get(row)` → 玩家自己的键（如 `"Space"`/`"Q, Mouse 4"`）；`rm.keybind_set(row, keys)` → mod 临时覆盖该行（`nil` 归还玩家按键；拒绝无效键/空串/聊天/暂停/Forge 菜单键；不写 ini）；`rm.keybind_mod(row)` → 当前覆盖（无则 nil）；宿主 wrapper `host_input_bind_get/mod/set` 复用 `config_parse_keys/format_keys/live_bind/mod_bind`。真实游戏一次启动验证：`rows=23 B=Space set=true mod=G unset=true mod2=nil`，输入快照/鼠标可读，无错误。
  - 限制：Lua 先行；native/WASM 的输入/键位 API 未接（native 可自行用宿主 SDL/平台输入）；鼠标坐标为窗口像素（Forge `forge_input_getMouse` 映射 1280×720 屏幕坐标，RM 未做 `window_to_screen` 映射）；无摇杆/触摸；**不能新增键位行**（Forge 也不能；只覆盖既有 23 行）；`keybind_set` 不持久化到 ini（mod 卸载/重启后恢复玩家设置，同 Forge）。
- **P4.3 联机第一批（已落地，本轮）**：`runtime/runtime_mod_net.c` + Lua API（Forge `forge_socket_*` 对等起步；POSIX Linux/Android，Windows 构建当前返回“not supported in this build”）：
  - TCP：`rm.net_tcp_listen(port)`→`sock, bound_port`、`rm.net_tcp_connect(host, port [,timeout_ms])`、`rm.net_accept(sock [,timeout_ms])`、`rm.net_send(sock, data)`、`rm.net_recv(sock [,max [,timeout_ms]])`（`nil,"timeout"`/`nil,"closed"`）、`rm.net_close(sock)`。
  - UDP：`rm.net_udp_open([port])`→`sock, bound_port`、`rm.net_sendto(sock, host, port, data)`、`rm.net_recvfrom(sock [,max [,timeout_ms]])`→`data, host, port`。
  - 工具：`rm.net_resolve(host)`→IPv4；非阻塞 + select 超时（0..60000ms，默认 0 非阻塞；connect 默认 3000ms）；最多 64 个 socket；收发缓冲 1MiB 上限；`MSG_NOSIGNAL` 未设但 SIGPIPE 风险（Linux 默认关闭才安全；后续处理）；仅 IPv4。
  - 测试：无头 `net-test` 回环验证 TCP listen/connect/accept/send/recv（hello/world）+ 20ms 超时 + UDP sendto/recvfrom（ping）+ `localhost` 解析；`test-runtime-mod` **364 checks** 双后端。
  - 说明：Forge 的 socket 为 guest HLE；RM 为宿主 socket；native mod 可直接用宿主 socket（Windows/Linux）；WASM 网络 imports 未接（P4.3 后续）；不做协议兼容（Forge 插件之间的自有协议需作者自行实现）。
- **P4.2 内容 API 第一批（已落地，本轮）**：
  - `sdk/runtime-mod/lib/content.lua`：本地猎人记录读取（`local_player()`：`sPlayer`/`game control`/`player`/`record`/武器 piece kind/id/look/class/style；地址来自 `hitsync.c`/`input_view.c`/`equipcheck.c` 的已验证常量）、`manager()`（设备管理器 GOT 路径）、`lookup(kind,id)`（`game.equip.lookup` 调用）。
  - **`register_weapon{ id, base_id=1, name, size=0x200, patches, kind }`**：挂钩 `game.equip.lookup`（BEFORE 把新 id 重写为 base id，AFTER 将基础武器数据克隆到 `guest_alloc` + 应用 `patches` 后返回），按职业缓存克隆（新武器适用于猎人当前武器职业 7..21）；`unregister()`。
  - **`weapon_equip(reg)` / `weapon_unequip(reg)` / `weapon_equipped(reg)`**：用**托管 2 字节补丁**改本地猎人武器 piece id（+6）为模组 id（禁用/卸载自动恢复原 id；可选 look patch）；不改 class/style/kind，游戏按本职业基础武器数据运行；`weapon_equip` 仅在本地猎人已加载时成功（标题界面返回原因）。
  - **示例 `examples/mod-weapon`**（`Relink Blade`，piece id `0x7f01`，base id 1）：`lib/content.lua` + `assets/blade.png` 图标 + 自定义面板（图标/名称/id/状态/进度条/Equip·Unequip 按钮/How it works 树）+ F1 动作；`game.update` 钩子在猎人加载后自动应用装备请求；诊断日志 `mod-weapon diag`。
  - **验证**：无头 `test-runtime-mod` **359 checks**（双后端）：`content-test` 假游戏内存（sPlayer/record/GOT/manager/武器数据）验证 `local_player`→`lookup(7,0x7f01)` 克隆+patch（`0xaabbccdd`/`XY`）→`weapon_equip` 后 record piece id=`0x7f01` → `stop()` 托管补丁恢复为 `1`；真实游戏一次批处理启动：`mod-weapon` 加载、面板显示图标/名称/状态/按钮（`.work/phase0/runtime-mods-mod-weapon.png`）；标题界面 `local=false`、`manager` 可读、`lookup(7,1)` 返回 0（数据未加载，安全）；**真实读档/装备/进任务验证需 save，由项目方/后续外部验证**。
  - **当前限制/下一步**：原生菜单仍显示基础武器名称/图标（需文本/图标表补丁或 UI 钩子）；新增**独立外观/模型/数值表**需要继续逆向武器数据字段并支持资源/模型替换；存档会记录 `0x7f01`，禁用 mod 后原版视为未知武器（请备份存档，等同 Forge mod 行为）；`lookup` 仅在游戏线程 hook/事件可用；无 save 自动加载/装备实机验证在本环境不可做。下一步：武器文本/图标/数值表补丁、`ui` 自定义页面/HUD、`mod-weapon` 真实存档验证与独立模型资源。
- **P4.1 UI/资源（第一批，已落地）**：
  - **资源读取**：`rm.asset_read(path)`（mod 目录内相对路径，禁 `..`/绝对/盘符/反斜杠，≤8MiB；Lua 返回 string；native `asset_read/asset_free`；WASM `rm_asset_size/rm_asset_read`）。
  - **图片/纹理**：vendor `third_party/stb/stb_image.h`（v2.34，公共领域/MIT）在 `runtime_mod_ui.c` 解码 PNG/JPEG/BMP/GIF/PSD/TGA/HDR→RGBA8；`rm.ui_texture(path)`（解码+创建纹理，返回句柄）/`rm.ui_texture_raw(rgba_string,w,h)`/`rm.ui_texture_destroy(handle)`；overlay 用 ImGui 1.92 `ImTextureData` + 现有 Vulkan 纹理上传管线（`ImGui::RegisterUserTexture`，`WantDestroy` 延迟回收；64 槽、≤2048×2048）；`rm_ui_textures_reset` 随 shutdown 清理。
  - **自绘原语**（面板内容区坐标，颜色 `0xRRGGBBAA`）：`ui_space(h)`、`ui_rect(x,y,w,h,color)`、`ui_line(x1,y1,x2,y2,thickness,color)`、`ui_text_at(x,y,text,color)`、`ui_image(handle[,w,h])`（自动布局，0=原始尺寸）、`ui_image_at(handle,x,y,w,h)`、`ui_progress(x,y,w,h,frac,fg,bg)`、`ui_content_w()/ui_content_h()`；Lua/native/WASM 同步；native ABI **v7**；WASM 新 imports（`rm_asset_size/read`、`rm_ui_texture_file/raw/destroy`、`rm_ui_space/rect/line/text_at/image/image_at/progress/content_w/content_h`）；`rmod_check` 已知 API 更新。
  - **验证**：`test-runtime-mod` **354 checks**（双后端）：PNG 解码（1×1 红）、非法图拒绝、`asset_read`、`ui_texture` 走真实解码+纹理 stub、`ui_image/image_at/space/rect/line/text_at/progress/content_w/h` 全调用、纹理销毁计数；**真实游戏一次批处理启动**：`ui-image` 模组显示 PNG 图标（64×64 剑/盾）、自绘血条矩形/进度条/分隔线/text_at、自动布局图标、表格、折叠树（`.work/phase0/runtime-mods-ui-p4.png`），无崩溃/错误。
  - 仍需 P4.1 后续：F1 自定义子页面/HUD 门控（`View::RmPage`）、键位/输入/鼠标自由、纹理动态更新/图集/按钮；P4.2 新武器内容 API 与 `mod-weapon` 示例。
- **P4.0 客机能力（已落地，本轮）**：
  - `guest_call` 扩展为 **8 参数**（r0-r3 + 栈上 a4-a7，AAPCS；保留 4 参旧调用）；`rm.guest_alloc(size)` / `rm.guest_free(addr)`（HLE 共享堆上的可复用 guest 内存 arena，64B 对齐、1..16MiB/次、free 合并复用，耗尽返回错误不 FATAL）；`rm.guest_exec(addr [, a0..a7])` 在 `guest_alloc` 块内执行 ARM 代码（解释器/JIT；`bx lr` 返回到偶数哨兵；可调用重编译函数/HLE；游戏线程钩子/事件/动作内调用）。
  - native ABI **v6**（新增 `guest_alloc/guest_free/guest_exec`）；Lua/WASM 同步（WASM 新 import：`rm_guest_call8`、`rm_guest_alloc`、`rm_guest_free`、`rm_guest_exec`）；`rmod_check` 已知 API 更新。
  - 测试：`test-runtime-mod` **345 checks**（双后端）：`guest-alloc` 8 参 guest_call/exec 求和 72、free 后复用；真实游戏一次批处理启动：`guest-arm` 验证 `mov r0,#42`→42、`ldr r0,[sp]` 栈参数→0x1234、`mov+add`→12、`guest_alloc/free` 正常。
  - 下一步：P4.1 UI/资源（自绘/图片/纹理/F1 自定义页/资源读取）、P4.2 内容（武器表逆向 + `mod-weapon` 示例，使用 guest_alloc/exec/扩展调用）；P4.0 剩余：guest 分配升级（游戏 heap/可配置分配器）、guest_exec 对游戏函数调用/异常/超时的更完整测试。
- 既有 P1–P3 能力/测试保持：`test-runtime-mod` 342 checks（双后端）、`test-rmod-sdk`、`make ci`、`make leak-runtime-mod`、`benchmarks/`。
