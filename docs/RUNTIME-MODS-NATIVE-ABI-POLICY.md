# Runtime Mods Native API：后续 ABI 兼容方案（v17 → v18+）

面向：准备把「凌光盾斧」迁到 Runtime Mods、并新增通用 Native API 的贡献者；以及后续所有改
`runtime/mod_native.h` 的提交。**目标：新增能力不破坏已有原生插件**（Anime Toon 10.x、Eden Browser 0.6.x、
现有 v13/v17 原生模组），也不让贡献者被迫做 Anime Toon 那种“手工分段拷贝”。

## 现状与教训（v17）

- `RmHostApi` 是函数指针表：`{uint32_t size, version; void *ctx; ...}`；当前 `RM_NATIVE_API_VERSION=17`、
  `sizeof(RmHostApi)=992`；v13 为 944 B。
- v15/v16/v17 是**在表中间插入**字段（`hit_context`、`shared_*`×4、`guest_call_fp`），导致外部模组必须精确匹配
  `version`/`size` 并手工分段拷贝（Anime Toon 10.x 只接受 13 或 17，用 `sizeof rm`/`sizeof rm+6*ptr` 判断）。
  这种“中间插入”以后**禁止**再发生。
- 当前宿主只把完整 `g_native_api`（`version=17, size=992`）传给所有 `rmod_init`；没有 per-mod ABI 协商。
- 已有防护：`tests/test_native_abi.c`（`make ci`）锁定 v17 size/6 个偏移；`tools/check_host_symbols.py` 锁定
  COFF 符号与导出（含 `hle_lookup_impl`/`hle_register`、`ldn_scan_snapshot` 等）；`ldn_scan_snapshot` 自带
  `version/entry_size/capacity`。

## 规则（硬约束）

1. **v17 布局冻结**：字段顺序、类型、偏移、语义不变；`size=992` 不变。`RmHostApi` 只能在其**末尾追加**字段，
   且只在新版本号下追加；永远不在中间插入/删除/重排/改签名。
2. **新增优先走独立导出函数，而不是改表**：能通过 EXE 导出（`GetProcAddress`）提供的能力，就不进 `RmHostApi`。
   导出函数用带 `size/version` 的结构做参数/返回（如 `ldn_scan_snapshot`），可独立演进；`hle_lookup_impl`/
   `hle_register`、`rm_ui_bind`、`room_*` 等已有导出保持名字/语义不变。
3. **必须进表的扩展：只追加，并升 `RM_NATIVE_API_VERSION`**（如 18）。新增字段放在 v17 全部字段之后；v17 前缀
   就是完整的 v17 表。
4. **版本协商**：宿主不再默认把最新表交给所有 mod。
   - mod 可声明支持的 ABI 范围：`mod.ini` 的 `native_abi_min = 17` / `native_abi_max = 18`（或导出
     `rmod_abi_min`/`rmod_abi_max`；优先级：导出 > manifest > 缺省）。缺省时按 **v17**（当前公开稳定版）提供。
   - 宿主按 `[min,max]` 选最高可用视图；声明 `native_abi_min=18` 的 mod 才拿 v18 表；旧 mod 继续拿 v17；
     只接受 v13 的旧 mod 回退 v13 视图。`rmod_init` 若因 ABI 拒绝，可再试旧视图一次（要求失败无副作用；
     推荐显式声明范围）。
   - 宿主日志打印 `[rm] <id>: native ABI vN (size=...)`。
5. **兼容视图（宿主持有）**：
   - `v17 view`：v18 追加后的前 992 B 前缀（`version=17, size=992`）；之后每升一版，旧版本视图即对应前缀。
   - `v13 view`：显式结构/字段映射（去掉 v15–v17 的 6 个指针），保持 944 B；现有兼容逻辑见 Anime Toon
     `runtime.inc` 的 `bind_api()`，宿主侧做成同一套并加测试。
   - 新视图生成后必须过 `tests/test_native_abi.c` 扩展断言与 compat 测试。
6. **字段可用性宏**（给 mod 作者）：
   ```c
   #define RM_HOST_HAS_FIELD(api, field) \
       ((api)->size >= offsetof(RmHostApi, field) + sizeof(((const RmHostApi *)0)->field))
   ```
   mod 先查 `version`/`size`/宏再调用；不要假设“当前最新”。
7. **废弃策略**：字段/导出只增不删；标 `deprecated` 的至少保留两个 ABI 版本；确需移除时只在大版本并用新入口
   （如 `rmod_init_v2`/新导出），旧入口继续工作或返回明确错误。
8. **回调结构**：`RmHookFn`/`RmEventFn`/`RmActionFn` 签名不变；需要传递新数据时通过 `RmCallHandle` 查询函数或
   `RmHostApi` 末尾新字段/导出，不改回调参数。
9. **UI/HUD**：`RmUiOps`、`rm_ui_bind` 现有布局冻结；新 HUD/控件用 **新导出**（`rm_ui_bind_v2` / 新 ops 结构
   带 size/version）或 `RmHostApi` 末尾追加 `ui_*` 字段；不改 `RmUiOps` 已有成员。
10. **COFF/符号面**（Eden Browser 等）：`found/nfound/scan_rows/S/g_ops/g_ui_ops/...` 名字与最小布局保持；
    查询走版本化快照（`ldn_scan_snapshot`，`version/entry_size/capacity`；旧 mod 在 `nfound>32` 回退原生列表已
    验证）；`S` 保持 432B 前缀（Ryu 扩展放追加区，已实现 64→128）；改布局前先跑
    `tools/check_host_symbols.py` 并通知作者。

## 对「凌光盾斧」迁移所需 4 项能力的落点建议

这些都应走 **v18 追加 / 新导出**，不改 v17 现有字段：

1. **Hook 调用来源查询**：新增 `call_origin(const RmHostApi*, RmCallHandle*, RmCallOrigin*)`（或导出
   `rm_native_call_origin`），返回调用点 `lr`/`pc`、调用者地址、是否嵌套/`call_next` 重入等；语义在 hook 进入时
   捕获（即 guest 调用该函数时的 LR；`AROUND` 二次进入保持不变），不要改 `RmHookFn` 签名。
2. **浮点参数/返回值读写**：当前 `call_arg/call_set_arg/call_result/call_set_result` 只覆盖整数寄存器/栈；
   AAPCS 浮点走 `s0–s15`/`d0–d7`。新增 `call_arg_f32/f64`、`call_set_arg_f32/f64`、`call_result_f32/f64`、
   `call_set_result_f32/f64`（单值读写；索引按该函数签名里的浮点参数序）；保留旧函数行为。
3. **>8 参数 `guest_call`**：新增 `guest_call_ex`（整数/浮点混合参数数组，长度可到 32+；按 AAPCS 打包
   r0–r3 + s0–s15 + 栈）；旧 `guest_call`/`guest_call_fp` 保持。
4. **多浮点返回值**：新增 `guest_call_fp_ex` 或 `guest_call_ex` 的输出数组（`r0/f0..fN/d0..dN`）；旧
   `guest_call_fp` 的单 `out_r0/out_f0/out_d0` 不动。
5. **虚表 Hook / HUD**：先逐项核实现有 `hook_add_addr` 对虚表槽（读 vtable 指针 + 槽偏移）是否可行；不足则加
   `hook_add_vtable`（追加/导出）；HUD 用新导出或 v18 末尾字段，不动 `RmUiOps` 旧成员。实现前先在 issue/PR 里列
   出精确签名与测试用例，避免边写边改 ABI。

## 落地顺序（建议 PR 拆分）

1. **先落 ABI 基础设施（独立 PR）**：v17 冻结文档 + `mod.ini native_abi_min/max`/导出声明 + 宿主 v17/v13 视图 +
   协商/回退 + 日志；扩展 `tests/test_native_abi.c`（v13/v17 视图 size/偏移/字段映射）与一个 native 夹具测试
   （声明 v17 / v18 各一）+ `tools/check_host_symbols.py` 导出守卫；此时 v18 可以只追加 1 个字段或先空表占位，
   验证旧 Anime Toon 仍走 v17。**合并前**：`make ci`、valgrind、Windows CI。
2. **再逐项加能力**（每项一个小 PR）：`call_origin` → 浮点 call 读写 → `guest_call_ex`（>8 参数）→ 多浮点返回 →
   虚表/HUD；每项带 native 无头夹具 + 文档 + `mod_native.h` 注释；旧函数回归测试。
3. **通知外部作者**：Anime Toon 10.x（v13/v17 精确 size）、Eden Browser 0.6.x（COFF/导出）、其它原生插件；
   发布说明写清 `native_abi_min/max` 用法与 v18 新字段表；宿主保持 v17 默认视图，旧 DLL 无需重编。
4. **每版检查清单**（写进 CONTRIBUTING/README）：
   - [ ] 不插入/不重排 `RmHostApi`；只追加或导出；`RM_NATIVE_API_VERSION` 递增
   - [ ] 更新 `tests/test_native_abi.c`（新偏移/大小）与旧视图断言；compat/协商测试通过
   - [ ] `tools/check_host_symbols.py`（COFF/导出）通过；`make ci`、valgrind、SDK、Windows CI 通过
   - [ ] 文档/头文件/导出清单/发布说明同步；外部模组作者可提前拿到测试 build

## 已落地的基础设施（2026-12-24，提交紧随本政策）

- `runtime/mod_native.h`：新增 `RM_NATIVE_ABI_MIN 13` / `RM_NATIVE_ABI_MAX` / `RM_HOST_HAS_FIELD(api, field)` 宏与
  `rmod_abi_min/rmod_abi_max` 导出约定说明（v17 布局未变，`tests/test_native_abi.c` 仍通过）。
- `runtime/runtime_mod.c`：
  - 宿主持有 **v17 视图（992B）** 与 **v13 视图（944B，按字段语义分段复制，带 offset static assert）**；
  - ABI 声明来源：导出 `uint32_t rmod_abi_min(void)`/`rmod_abi_max(void)`（优先）或 `mod.ini` 的 `native_abi_min/max`；
    两者都没有 = 未声明 → 依次尝试 **v17 → v13**（失败的 `rmod_init` 必须无副作用；日志记录实际视图）；
  - 声明范围与宿主无交集（如只支持 v18）→ 明确报错 `no compatible native ABI: mod needs v18..v18, host supports v13 and v17`；
  - 日志：`[rm] <id>: native ABI v17 (size=992)` / `(size=944 declared)`；`close_native` 释放所选视图。
- 实机验证（run78/79，Linux 原生 `.so` 夹具 `tests/native_abi_mod.c`）：
  - 声明 13..13（导出 / manifest 各一）→ `native ABI v13 (size=944 declared)`，加载成功；
  - 声明 17..17 → `v17 (size=992 declared)`；未声明 → `v17 (size=992)`；
  - 未声明但只接受 v13 的旧式 mod → 先试 v17 失败，回退 `v13 (size=944)` 加载成功；
  - 只支持 v18 → 拒绝并给明确错误；`Runtime Mods: 5 loaded, 1 failed`。
  - `make ci`（native-abi 守卫、551 checks 双后端）与 valgrind（471/0）通过。
- 说明：v18 表尚未存在；本次先把「旧视图 + 声明/协商/回退 + 错误」基础设施落地，后续贡献者 PR 可按上文规则
  **末尾追加 v18 字段**（v17 视图即前 992B 前缀），无需再改旧视图；`tests/test_native_abi.c` 需同步补充 v18 偏移断言。

## 立即可用（不改 v17 的过渡做法）

在 v18 基础设施落地前，本次 4 项能力也可先做 **纯导出 + 版本化结构**（不动 `RmHostApi`）：
`rm_native_call_origin`、`rm_native_call_f32_get/set`、`rm_native_guest_call_ex` 等由 EXE 导出，mod 用
`GetProcAddress` 解析（宿主已有 `--export-all-symbols`）；这样 v17 完全不动，Anime Toon/Eden/旧 mod 零风险，
后续再把稳定签名收进 v18 表。推荐作为「凌光盾斧」迁移的首个 PR 形态。
