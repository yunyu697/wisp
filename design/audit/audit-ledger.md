# Wisp 界面审计台账

本台账只追加、不回写历史结论。状态：`open` / `fixed` / `deferred`。同一问题不重复建号；复查在“复验记录”里追加。

| ID | 首次发现 | 页面/路由 | 类型 | 等级 | 状态 | 摘要 | 证据 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| WA-01 | 2026-12-03 | 聊天 / 资料浮层 | 展示 | P1 | fixed | 900–1199 应为右侧 320 浮层、<900 应为 340 抽屉；实测统一为底部 360 弹层 | `chat_page.dart:594-601`；探针 rect 360，右缘 630@900；`evidence/inspector-900.png`；复验：320@900 / 340@420 |
| WA-02 | 2026-12-03 | 会话 / 搜索空态 | 空态 | P1 | fixed | 搜索 0 命中时显示“还没有会话”，并引导新建，未给“无匹配/清除搜索” | `messages_page.dart:276-287`；探针输入 `zzz-no-match` 断言通过 |
| WA-03 | 2026-12-03 | 会话 / 搜索范围 | 声明 | P2 | fixed | hint 写“搜索联系人、文件或内容”，实际只搜会话别名/正文/附件名；联系人页无搜索 | `messages_page.dart:23-32,253`；复验：hint 改为“搜索会话、文件或内容”，不再承诺联系人搜索 |
| WA-04 | 2026-12-03 | 发送页 / 目标区 | 展示 | P1 | fixed | 仍用自有 `_TargetRow/_TargetChip` 与渐变圆、圆角 26，未接共享 `target_picker`、无 560 发送弹层 | `send_page.dart:212,304,345-360`；复验：560 弹层、52 目标行、共享 `TargetRow` |
| WA-05 | 2026-12-03 | 接收 / 请求弹层 | 展示 | P2 | fixed | 宽度已 460，但仍是旧多段卡；接收/拒绝按钮 54 高，未合单卡、未到 36 | `home_shell.dart:158,348-375`；复验：460 单卡，900 宽 460 / 420 宽 420；按钮 36；文件列表 maxHeight 190；`evidence/incoming-460-fixed.png` |
| WA-06 | 2026-12-03 | 设置 / 分类导航 | 状态 | P2 | fixed | 手动滚动内容后分类高亮不跟随，导航态与内容区不一致 | `settings_page.dart:117-130,174-187`；无滚动监听。复验：ScrollController 帧后读位置，阈值 32；900 拖 -1400 后选中「接收」，420 横向条同样跟随，点分类回位；`evidence/settings-scrolled-900-fixed.png` |
| WA-07 | 2026-12-03 | 联系人 / 次级动作 | 交互 | P2 | fixed | 右键与长按都落到底部动作单，不在指针处；附近设备行无详情/次级入口 | `contacts_page.dart:411-412,503-510,297-365`；复验：`showMenu` 指针处弹出，右键/长按/行尾 ⋯ 三入口一致；附近设备补 28×28「附近设备操作」；`evidence/contacts-menu-900-fixed.png` |
| WA-08 | 2026-12-03 | 联系人/设置/会话 | 触控 | P3 | deferred | 发消息 chip 上下 5px 内距 + 12 字号、宽栏分类 36、会话 ⋯ 28，低于 HIG 44；扩热区不改变视觉 | `contacts_page.dart:574`；`settings_page.dart:189`；`messages_page.dart:714-716` |
| WA-09 | 2026-12-03 | 设置 / 1440 落位 | 对齐 | P3 | fixed | 设置内容整体居中，rail 与 210 分类栏之间空档；2.12.1 分类栏贴轨左缘，与会话/联系人列表同一左缘 54 | `home_shell.dart` fullBleed；`settings_page.dart:236` sider 加 `settings-sider` Key；复验：1440 几何用例断言 sider.left ≈ rail 54、宽 ≈ settingsRail 200 |
| WA-10 | 2026-12-03 | 聊天 / 资料弹层 | 交互 | P3 | fixed | 资料弹层无可见关闭按钮；Esc 实测可用，鼠标仍只能点遮罩/拖拽 | `chat_page.dart:594-617`；复验：头部 44 关闭按钮 + Esc |

## 延后项

- **WA-08**：不阻塞 2.3.0 主壳发布；触发条件：下一次统一处理 HIG 点击目标或改联系人/设置行时一起做。
- **WA-09**：2.12.1 收口——设置分类栏贴轨左缘，不再套 980 居中外框。

## 复验记录

- 2026-12-03 · Wisp 2.3.0 · 建立台账，登记 WA-01～WA-10；P1 3 条、P2 4 条、P3 3 条（含 2 条延后）。本日审计未改产品代码。
- 2026-12-03 · Wisp 2.3.0 P1 修复 · WA-01：`showGeneralDialog` 右侧浮层，900 实测 320/右缘 900，420 实测 340/右缘 420；头 56、关闭 44、Esc 可退。WA-02：0 命中显示“没有匹配的会话 + 清除搜索”，清除后列表恢复。WA-04：发送收成 560×≤868 弹层，内容/发给谁两段，目标行 52 且复用 `TargetRow`；844×390 走紧凑单行入口，两目标同屏。WA-03 同步把 hint 收窄为“搜索会话、文件或内容”，未扩展联系人搜索。WA-10 补可见关闭。验证：`flutter analyze` 0；`flutter test` 383 passed / 1 skipped；设计门禁 180 组 / 0 未达标，交互 15/15。
- 2026-12-03 · Wisp 2.3.0 P2 修复 · WA-05：接收弹层合为 460 白卡，顶部 44 头像 + 别名 17/600 + 摘要，文件列表行间 1px、maxHeight 190，文字正文 maxHeight 190 / 8 行；拒绝 8 圆角描边、接收 `GradientButton`，均 36；900 实测宽 460，420 实测宽 420 且多文件可滚。WA-06：`ScrollController` 帧后同步，分类阈值 32，点击后 160ms 恢复跟随；900 拖 -1400 选中「接收」，420 横向分类条同样跟随。WA-07：`showMenu` 按指针位置弹出，右键/长按/行尾 ⋯ 三入口一致；附近设备补 28×28 次级入口与详情。验证：`flutter analyze` 0；`flutter test` 394 passed / 1 skipped；设计门禁 180 组 / 0 未达标，交互 15/15。

## 变更记录

- 2026-12-03 · Wisp 2.3.0 增量界面自查 · 新增 WA-01～WA-10。
- 2026-12-03 · Wisp 2.3.0 P1 修复 · WA-01、WA-02、WA-03、WA-04、WA-10 置 fixed；新增 7 条设计几何/空态用例，重出发送与搜索 golden。
- 2026-12-03 · Wisp 2.3.0 P2 修复 · WA-05、WA-06、WA-07 置 fixed；新增接收 460/420/多文件、设置 900/420 滚动、联系人右键/长按/⋯ 用例，新增 `24-incoming-460`、`25-settings-scrolled-900`、`26-contacts-menu-900` 三张 golden；`15-release-notes` 因设置高亮修正重出。

## 2026-12-03 · Wisp 2.4.2 复审新增

| ID | 首次发现 | 页面/路由 | 类型 | 等级 | 状态 | 摘要 | 证据 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| WA-11 | 2026-12-03 | 设置 / 全页 | 展示/布局 | P1 | open | 900×600 全壳下设置页横向溢出 56px，右侧值与开关被裁；根因是全屏 MediaQuery 未减 56px 导航轨 | `settings_page.dart:52-54,232`；`evidence/2.4.2-settings-shell-900.png`；Flutter 报 `overflowed by 56 pixels` |
| WA-12 | 2026-12-03 | 设置 / 本机 / 加密传输 | 状态/未实现 | P1 | open | 开关读持久化 `encryption=true`，副标题读实际证书/加密态；无证书时同屏出现「加密开」与「走明文」，全仓无「生成证书」入口 | `settings_page.dart:403-406,654-659`；`settings_service.dart:30`；`app_state.dart:151`；`04-settings.png`、`30-settings-desktop.png` |
| WA-13 | 2026-12-03 | 设置 / 页脚 + 更新弹层 | 声明 | P1 | open | 页脚绝对声明「不联网、不上传、不收集任何数据」，与更新检查访问 GitHub Raw/Releases 及三个镜像冲突 | `settings_page.dart:116`；`update_service.dart:32-50,208-217`；`16-update-sheet.png` |
| WA-14 | 2026-12-03 | 聊天 / 消息动作菜单 | 重复 | P2 | open | 动作按附件循环展开，3 个附件产生 9 条文件动作 + 删除；同名项只靠副标题文件名区分 | `chat_page.dart:1022-1081` |
| WA-15 | 2026-12-03 | 联系人 / 归档 | 状态 | P2 | open | 归档写 `archived`，取消归档统一写 `temporary`，未置顶的已保留联系人丢失 `kept`；pinned 可能残留隐式状态 | `app_state.dart:545-569` |
| WA-16 | 2026-12-03 | 联系人 / 行菜单 | 入口 | P2 | open | 联系人行 ⋯ 菜单没有置顶；会话行菜单与资料页都有，三个入口不一致 | `contacts_page.dart:883-903`；`contacts_page.dart:1029-1034`；`messages_page.dart` 会话菜单 |
| WA-17 | 2026-12-03 | 联系人 / A–Z 索引 | 触控/展示 | P2 | open | 索引格 20×12、9px secondary 灰字，1440 下几乎不可见；小于 24×24 P2 门槛 | `contacts_page.dart:648-674`；`wechat_metrics.dart:35`；`27-contacts-desktop.png`、`18-contacts.png` |
| WA-18 | 2026-12-03 | 设置 / 页尾 | 对齐 | P3 | open | 注释称宽屏固定 276px 靠右，实际 `_sideColumn` 无条件追加在「关于」之后；范围卡/规则卡与页头/策略卡信息重叠 | `settings_page.dart:106,1106-1117` |

### 2.4.2 复验记录

- 2026-12-03 · Wisp 2.4.2 · 复核 WA-01～WA-10：WA-01/02/03/04/05/06/07/10 的 fixed 仍成立；WA-08 仍 deferred，当前实测会话 ⋯ 24×24、联系人 ⋯ 28×28、设置分类行 40 高；WA-09 仍 deferred，当前 1440 全壳导航轨 56、设置分类栏左缘约 258，空档 202px（2.3.0 为 158px），右侧约 242px 空白。新增 WA-11 900 溢出 56px、WA-17 索引 20×12 两项可达性/布局问题。
- 2026-12-03 · Wisp 2.4.2 · 相关用例 37 条通过（settings / settings_scroll / contacts_actions / chat_interaction / history_action / incoming_sheet）；2.4.2 发布前 408 条基线未在本轮重跑。
- 2026-12-03 · Wisp 2.4.2 · 真机窗口取证 Blocked：安装实例以管理员权限运行，非提升进程 `SetWindowPos` 返回错误 5；桌面证据为同代码、同视口 Flutter 全壳渲染。

### 2.4.2 变更记录

- 2026-12-03 · Wisp 2.4.2 增量界面自查 · 新增 WA-11～WA-18（P1 3、P2 4、P3 1）；未改产品代码；报告 `design/audit/2026-12-03-wisp-2.4.2-ui-audit.md`。
### 2.4.2 修复记录（2026-12-03）

| ID | 状态 | 修复与验证 |
| --- | --- | --- |
| WA-08 | fixed | 会话 ⋯ 包 44×44 命中区，联系人 ⋯ 改 44×44，设置分类行 40→44；视觉图标尺寸不变。 |
| WA-11 | fixed | 设置页桌面宽度改用 `LayoutBuilder.constraints.maxWidth - 180`，900×600 全壳用例通过；新增 `test/settings_shell_layout_test.dart`。 |
| WA-12 | fixed | 引入 `basic_utils` 纯 Dart 生成自签证书，落应用支持目录；`WispTls.context()` 改读运行期/内置证书；设置页加密开关改为「意图 + 证书可用」派生值，无证书显示禁用并提供「生成证书」对话框；新增证书生成/加载与三态用例。 |
| WA-13 | fixed | 页脚改为「联网只用于检查更新……第三方镜像会看到请求来源 IP」，并指向「关于 · 自动检查更新」关闭；新增文案断言。 |
| WA-14 | fixed | 多附件动作收成单个「附件操作（N 个文件）」入口，二级弹层逐文件提供复制文件名/打开/定位；单附件仍保留原三动作；新增多附件菜单用例。 |
| WA-15 | fixed | `Contact` 新增 `stateBeforeArchive` 并持久化；归档保存原状态，取消归档恢复；设备重新往来也恢复原状态；新增 kept→archived→unarchived 与 JSON 往返用例。 |
| WA-16 | fixed | 联系人行菜单加「置顶/取消置顶」，复用 `pinContact`；置顶未保留联系人同时转为已保留，避免被自动归档；菜单断言补置顶项。 |
| WA-17 | fixed | 索引条从 20×12、9px 改为 28×24、10.5px；`WechatMetrics.indexBarRow=24`；新增尺寸下限用例。 |
| WA-18 | fixed | `_sideColumn` 从全页末尾移到「接收」分组之后、外观之前；新增长页位置断言。 |
| WA-09 | deferred | 1440 设置居中留白 202px 仍待产品确认，本轮未改。 |

- 验证：`flutter analyze lib` 仅 2 条既有 `curly_braces_in_flow_control_structures` info；`flutter test` 419 passed / 0 failed。
- golden：重出 `golden_test.dart` 23 张与 `release_notes_test.dart` 更新日志弹层；差异来自设置分类行高、联系人索引/行尾命中区、设置右栏位置、联系人菜单新增置顶。
- 未做：真实窗口截图仍 Blocked（管理员权限窗口无法非提升移动）；生成证书后的真实 TLS 握手未做双机验证；未提交/推送/发版。

- 2026-12-03 · Wisp 2.4.2 P1/P2/P3 修复 · WA-08、WA-11～WA-18 置 fixed（WA-09 仍 deferred）；新增 4 个测试文件/用例组，全量 419 条通过。

- 更正：新增测试文件 3 个（`settings_shell_layout_test.dart`、`encryption_state_test.dart`、`regression_fixes_test.dart`），并扩展 2 个既有用例组（多附件菜单、联系人置顶）。

### 2.4.3 发布记录（2026-12-03）

| 项目 | 内容 |
| --- | --- |
| 版本 | `2.4.3+53`，tag `v2.4.3` |
| 范围 | WA-08、WA-11～WA-18 修复随版发布；WA-09 仍 deferred |
| 静态分析 | `flutter analyze` 全仓 `No issues found`；顺带补齐 `app_state.dart` 两处 `curly_braces_in_flow_control_structures` |
| 测试 | `flutter test` 419 passed / 0 failed |
| 构建 | 本机 Windows Release 构建通过，`wisp.exe` FileVersion `2.4.3+53` |
| 发布 | 推送 `main` 与 `v2.4.3`，GitHub Actions 四平台构建并生成带 sha256 的 `update.json` |

---

## 2.5.27 界面自查（2026-12-18）

审计：`design/audit/2026-12-18-wisp-2.5.27-ui-audit.md`；采集器 `test/ui_audit_probe_test.dart`（13 组 / 76 次采样）；DPP-1.0 1.38.1（`14f0bce`）。本轮只查不改产品代码。

| ID | 首次发现 | 页面/路由 | 类型 | 等级 | 状态 | 摘要 | 证据 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| WA-19 | 2026-12-18 | 联系人 / A–Z 索引 | 触控/展示 | P2 | fixed | 索引格 28×18、字母 10px，WA-17 修的 28×24 与 10.5px 被改回；`AntMetrics.indexBarRow=24` 常量无人使用 | `contacts_page.dart:680-707` 硬编码 `height: 18`、`fontSize: 10`；`ant_metrics.dart:79`；探针 `contacts@1440/1024/420/420p` 全档 28.0×18.0 + `K@10.0`/`T@10.0` |
| WA-20 | 2026-12-18 | 聊天 / 窄窗口 | 布局 | ~~P1~~ | withdrawn | 420 宽下输入条 Row 横向溢出 120px，头部搜索条溢出 85px | `chat_page.dart:1882`、`chat_page.dart:883`；Flutter 报 `overflowed by 120 / 85 pixels`；探针 `J7-framework|chat` |
| WA-21 | 2026-12-18 | 设置 / 窄窗口 | 布局 | ~~P1~~ | withdrawn | 420 宽下设置行横向溢出，单次运行 24 处，最大 92px | `settings_page.dart:2466`（`_SettingRow` 主 Row），连带 `1469/1627/2135/2225`；探针 `J7-framework|settings` |
| WA-22 | 2026-12-18 | 会话列表 / 排序行 | 触控 | P2 | fixed | 「最新 ▾」可点区 43.5×16，低于桌面 24 命中区；外层 `SizedBox(height:16)` 卡死高度 | `messages_page.dart:320-372`；探针 `InkWell 43.5×16.0 最新` |
| WA-23 | 2026-12-18 | 全站 / 令牌 | 呈现 | P2 | fixed（2.5.29） | 11 组低于 WCAG AA 4.5：浅色 tertiary 3.36/3.31/3.28、accent 2.87/2.48/2.75、白字压绿 2.87、link 3.05；深色 tertiary 4.30/4.41、白字压绿 2.87 | `app_colors.dart`；探针 contrast 组 `CONTRAST|...|FAIL` |
| WA-24 | 2026-12-18 | 聊天 / 资料浮层 | 语义 | P3 | fixed | 「免确认接收」Switch 无文本/语义标签，读屏只念「开关」 | `contact_inspector.dart:305-312`；探针 `J6-unlabeled|inspector@1440 Switch 60.0×40.0` |
| WA-25 | 2026-12-18 | 手机档 / 多处 | 触控/语义 | P2 | fixed | 底栏标签 10px；设置分类行 28.5×48；文件筛选 chip 高 28；「清空」40×30；搜索清除键 22×22 且无标签——全部低于触屏 32 | 探针 `@420p` 读数（`J1/J2/J6` 三类） |
| WA-26 | 2026-12-18 | 会话列表 / 空态 | 布局 | P3 | fixed | 「选择设备」与「重新扫描附近」两枚次级按钮间距 4px，紧贴 | `messages_page.dart` 空态行；探针 `J4-gapZero|messages@1440 vertical gap=4.0` |
| WA-27 | 2026-12-18 | 壳层 / 像素门 | 验证基线 | P2 | fixed | 本机像素基准 `.shots\`（已 gitignore）停在 2026-12-09，2.5.21～2.5.27 的壳层改动未重录：全量 `flutter test` 534 过 4 败，`shot_compare_test` 的 shell-1112x690 / -dark / 1440x900 / 390x844 四张全差 0.14%–0.24%（1852/1852/1852/717px） | `.gitignore:35`、`.shots` 最后写入 2026-12-09 16:25、`test\shot_compare_test.dart` |

### 台账复核（2.5.27 实测）

| 旧条目 | 结论 |
| --- | --- |
| WA-08（deferred，触控目标偏小） | 桌面档已不成立（设置分类行 40、会话 ⋯ 44 均在 24 以上）；手机档仍偏小，转入 WA-25 继续跟踪 |
| WA-09（deferred，1440 设置留白） | 本轮未复测落位空档，**保持 deferred** |
| WA-17（fixed，索引条） | **回归**：本轮实测 28×18 / 10px，见 WA-19 |
| WA-01～WA-07、WA-10～WA-18 | 本轮只做读数回证，未逐条重放原用例；状态不变 |

### 豁免记录（0/1px 间距，非缺陷）

聊天头三按钮 0、底栏四格 0、设置分段控件 0、文件分段控件 0、设置行间 1.0、索引条字母间 0 —— 均为同族接合，命中区本身达标。

### 覆盖率

页面 11/27（41%）、元素 4920/7282（67.6%）、判据 7/8、档位 4（1440/1024/420 窄桌面/420 手机 ×明暗）、状态每页 1–3 态（未达 ≥3）。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-18 | Wisp 2.5.27 界面自查（只查不修） | 新增 WA-19～WA-26；WA-17 记回归；WA-08/WA-09 复核 |
| 2026-12-18 18:52 | Wisp 2.5.27 界面自查（探针清零＋全量回归） | 新增 WA-27（.shots 像素基准过期）；探针 analyze 清零、13 组复跑全过 |
| WA-28 | 2026-12-18 | 聊天 / 资料浮层 | 布局 | P3 | fixed | 底部「给 X 发文件」与「删除这段对话」间距 4px，破坏性动作贴着常规动作 | `contact_inspector.dart` 底部按钮列；复验：4→8 |
| WA-29 | 2026-12-18 | 联系人 / 行内动作 | 触控 | P3 | fixed | 手机档「发消息」与「⋯」横向 0 间距，两枚不同语义动作连成一片；「发消息」高 28 | `contacts_page.dart:856-892`；复验：中间加 6、发消息 28→32 |

### 复验记录（2.5.28 修复轮，2026-12-18 19:00–20:00）

- **WA-20 / WA-21 撤回（withdrawn）。** 两条 P1 的溢出读数只出现在探针自造的 420×900 桌面档，而三平台最小窗口都锁 900×600（`windows/runner/flutter_window.cpp:123` `kMinWindowWidth = 900`、`macos/Runner/MainFlutterWindow.swift:19` `contentMinSize`、`linux/runner/my_application.cc:60` `geometry.min_width`）。420 宽桌面真机拖不出来，采到的是「三栏压成 29px 聊天区」的不可达状态。探针窄桌面档改 900×600 后 `J7-framework` 归零，不复现。**教训：造窄档位前先核平台最小窗口，别自己造一个不存在的前端状态。**
- **WA-19 fixed。** 索引条 `height: 18→AntMetrics.indexBarRow(24)`、字号 `10→10.5`、触屏宽 `28→32`，外层挂 `Key('index-bar')` 供探针按列表语义豁免（26 字母 ×32 = 832 超窄手机可用高度）。复验：`EXEMPT|J2-tapSmall|contacts 28×24（桌面）/32×24（手机）`，字母 10.5 入 J1 标签档。
- **WA-22 fixed。** 排序行热区 `16→24`（桌面）/`32`（触屏）。复验：`InkWell 43.5×24.0`，J2 达标；J5 曾把它误判居中（`dx=17.75`），按「文字 + 尾部箭头不是图标按钮」给 J5 加 `hasPlainText` 前置，判据侧修掉。
- **WA-23 open。** 对比度 11 组仍低于 4.5，处置方式（提 token / 登记 §8 偏离）待用户拍板，本轮未动色。
- **WA-24 fixed。** `Switch` 外裹 `Semantics(label: '免确认接收')`；探针 `labelOf` 改为同时读 4 层祖先的 `Semantics`（原来只扫子孙，把有标签的开关误报成无标签）。复验：`J6-unlabeled` 归零。
- **WA-25 fixed。** 设置分类页签左右各 +4（28.5→36.5）、文件「清空」30→32、聊天「发送」`minWidth: 32`、标题行「+」24→32、历史分段 36（内格 32）。底栏 10px 标签按 J1 标签档（9.5–10.5）合规，不算缺陷。
- **WA-26 / WA-28 fixed。** `empty_state.dart` 4→8、`contact_inspector.dart` 底部 4→8。
- **WA-27 fixed。** 代码定稿后重录：`test/goldens/*` + `15-release-notes.png`（版本升 2.5.28）、本机 `.shots/` 四张（2026-12-18 19:57）。重录前差异 3.18% / 3.19% / 1.88% / 0.35%（24416 / 24452 / 24416 / 1151px）。`.shots/` 是否转入库仍待拍板。
- 验证：`flutter analyze`（全项目）No issues found；探针 13 组全过、`J1/J2/J5/J6/J7` 零条；全量 `flutter test` **538 过 / 0 败**。

### 变更记录（2.5.28 修复轮）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-18 19:54 | Wisp 2.5.28 界面自查修复轮 | WA-20、WA-21 置 withdrawn（不可达档位伪读数）；WA-19、22、24、25、26、27 置 fixed；新增 WA-28、WA-29（均 fixed）；WA-23 保持 open |
### WA-23 收口与新增条目（2.5.29 令牌轮，2026-12-18 20:30–21:30）

| ID | 首次发现 | 页面/路由 | 类型 | 等级 | 状态 | 摘要 | 证据 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| WA-30 | 2026-12-18 | 全站 / 语义色 | 呈现 | P3 | fixed（2.5.30） | 与 WA-23 同族但没进对比度表：`danger` 当文字 3.07、白字压它 3.07（浅）；`danger` 深色支白字压它 2.28；`success` 当文字 1.98、`warning` 1.51。口径未定——语义色要不要像强调色那样拆成「文字支 / 填充支」 | `app_colors.dart`；2.5.30 拆两支后进探针，contrast 44 组全过 |

### 复验记录（2.5.29 令牌轮）

- **WA-23 fixed。** 11 组全部过 4.5，做法是改令牌值、不登记 §8 偏离（用户 2026-12-18「按建议做」拍板）。
  - 三级文字：`tertiaryText` 45% → 浅色 `lightTertiaryOpacity 0.56` / 深色 `darkTertiaryOpacity 0.52`。复采：浅色压白 **4.94**、压气泡 **4.82**、压 `#EEEEEE` **4.75**；深色压 `#181818` **5.57**、压气泡 **5.23**、压 `#1F1F1F` **5.40**。
  - 强调色按主题拆两支：浅色 `accentGreenLight #197A45`（压白 5.37 / 压 `#EEEEEE` **4.63** / 压 `#FAFAFA` 5.14 / 白字压它 5.37）；深色 `accentGreenDark #4FC97F`（压 `#181818` 8.45 / 压 `#FAFAFA` 8.77）；压在上面的字 `onAccent` 深色改深墨 `#101010`（**9.06**），浅色仍白。
  - 链接蓝：浅色 `#1B6FA8`（压白 5.40 / 压 `#EEEEEE` **4.66**），深色 `#5CB6EA`（压 `#181818` 7.89）。
  - 稿内 `#27AE60` / `#2D9CDB` 没有删，降为 `accentGreenSeed`（只喂 `ColorScheme.fromSeed`，不落界面）与文档记载值；`wisp_tokens.dart` 是 `design/ant-contract.json` 生成的死代码（`lib` 里无人引用），本轮不动。
  - 调用点侧改了三处「白字压绿」：会话未读数徽标（`messages_page.dart`）、设置页勾选圈（`settings_page.dart`）、连接弹层的 loading 圈（`device_sheets.dart`），全部改读 `onAccent(context)`；主题侧 `FilledButton.foregroundColor` 与 `Switch` 选中滑块同口径，深色下不再出现白滑块压亮绿（1.9）。
  - 探针侧：对比度表原来自己抄了一份 `0x73000000 / 0x73FFFFFF` 与固定 `accentGreen`，改令牌它还在测旧值；现改为读 `lightTertiaryOpacity / darkTertiaryOpacity` 与两支令牌本体，对表 22 → 24 组（补 `light link/field`、`dark link/surface`）。复采 **24/24 过、`CONTRAST|...|FAIL` 零条**。
- **连带修的两处断言**（不是新缺陷，是旧断言把「白字」写死了）：
  - `bottom_nav_test.dart` 断言选中标签等于 `#27AE60` → 改为 `accentGreenLight`。
  - `pixel_state_gate_test.dart` 未读胶囊门原来按「红通道 > 150」判字比底亮，深色支现在是亮绿底配深墨字，红通道本身只有 79 → 改为量胶囊内**亮度差 > 120**，极性相反也能量。
  - `pixel_fill_gate_test.dart` 搜索框禁主色描边，改为浅/深两支都禁。
- 验证：`flutter analyze` No issues found；探针 13 组全过、`J1/J2/J3/J5/J6/J7` 零条（`J4-gapZero` 164 条为既有豁免族、`EXEMPT|J2-tapSmall` 16 条为索引条豁免）；全量 `flutter test` **538 过 / 0 败**；`test/goldens/*` 31 张因色值位移全部重录（含 `15-release-notes.png`、底栏明暗两张、检查更新弹层），本机 `.shots/` 四张重录。

### 变更记录（2.5.29 令牌轮）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-18 20:49 | Wisp 2.5.29 令牌轮（WA-23 收口） | WA-23 置 fixed；新增 WA-30（语义色文字支/填充支口径待定，open）；探针对表 22→24 组 |

### WA-30 收口（2.5.30 语义色轮，2026-12-19）

口径按强调色同款拆两支（用户 2026-12-19「按建议做」拍板），条目本身见上表 WA-30 行。

#### 复验记录（2.5.30 语义色轮）

- **WA-30 fixed。**
  - 文字支（浅色）：`lightDangerText #B3261E` / `lightWarnText #8A5A00` / `lightSuccessText #186B35`，压白 **6.54 / 5.93 / 6.58**、压气泡 5.95 / 5.40 / 5.99、压 `#EEEEEE` 5.63 / 5.11 / 5.67、压 12% 淡底 5.37 / 5.00 / 5.49。
  - 文字支（深色）：`darkDangerText #FF8A84` / `darkWarnText #FFDD7A` / `darkSuccessText #7BDD80`，压 `#181818` **7.80 / 13.42 / 10.57**、压气泡 6.80 / 11.71 / 9.22。
  - 填充支只给「整块有色底 + 压字」：`lightDangerFill #B3261E` 配白字 **6.54**、`darkDangerFill #FF8A84` 配深墨 `#101010` **8.35**。唯一调用点是资料浮层「删除这段对话」的确认按钮（原来白字压 `#F96057` 3.07）。
  - 稿内三个色值降为 `successSeed / warningSeed / dangerSeed`（只作色相基准，不落界面）；`lightSuccess/lightWarn/lightDanger/darkSuccess/darkWarn/darkDanger` 六个别名删除，调用点全部改读 `successOf / warningOf / dangerOf`，销毁性填充改读 `dangerFillOf / onDangerOf`。
  - 探针：对比度表 24 → **44 组**（三种语义色 × 三种面 × 明暗 + 两支填充墨色），复采 **44/44 过、`CONTRAST|...|FAIL` 零条**。
- **三处口径同时定稿**（2026-12-18 / 19 两轮「按建议做」）：
  - 对稿替代口径：仓库无稿侧 PNG，DPP §7.7 EV2 记 Blocked，采「合同读数 vs 机侧读数」为替代证据；自拼对照板仍不作证据。
  - 弹层分母：仍按 27 个界面单元记 11/27，不把 40 余处触发器全开；未覆盖触发器在报告 §6 列名。
  - `.shots`：继续 gitignore，每轮本机重录，不入库。
- 验证：`flutter analyze` No issues found；全量 `flutter test` **538 过 / 0 败**；goldens 重录 8 张（`15-release-notes`、`18-contacts`、`25-settings-scrolled-900`、`26-contacts-menu-900`、`27-contacts-desktop`、`28-history-desktop`、`29-history-phone`，`04-settings` 读数未变）；本机 `.shots/` 四张重录。

#### 变更记录（2.5.30 语义色轮）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-19 | Wisp 2.5.30 语义色轮（WA-30 收口） | WA-30 置 fixed；探针对表 24→44 组；对稿替代口径 / 弹层分母 / `.shots` 三处口径写入本表 |

## 弹层覆盖补采（2.5.31，2026-12-19）

上一轮把「弹层分母 11/27」定成口径，代价是 16 个界面单元从没被采过。这一轮按触发形态分三类补齐（确认类 / 选择类 / 输入类），补采当场抓到两条只在最小窗口出现的裁切。

| ID | 首次发现 | 页面/路由 | 类型 | 等级 | 状态 | 摘要 | 证据 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| WA-31 | 2026-12-19 | 聊天 / 设备详情弹层 | 布局 | P2 | fixed（2.5.31） | 900×600 下弹层内容比可用高度高 **57px**，底部「发送文件」整块被切；Flutter 报 `RenderFlex overflowed by 57 pixels on the bottom`。1440×900 与 1024×768 正常，所以只跑常驻页时永远碰不到 | `device_sheets.dart:131-190`；探针 `J7-framework|sheet-device` 明暗各 1 条 |
| WA-32 | 2026-12-19 | 设置 / 网络接口弹层 | 布局 | P2 | fixed（2.5.31） | 900×600 + 三块网卡时高 **21px**，最后一块「虚拟网卡」被切，连它上面的说明一起顶出可视区 | `settings_page.dart:1042-1086`；探针 `J7-framework|sheet-nic` 明暗各 1 条 |

- 修法一致：弹层高度不动，内容外包一层 `SingleChildScrollView`，小窗口下滑能看到最后一项；1440 下渲染不变（goldens 零位移）。没有改任何间距、字号或颜色——这两条是「容器没给滚动」，不是「排得太挤」。
- 两条都不会报错、只是内容消失，属于「静默裁切」：没有 `J7` 就没有任何判据会红。因此探针新增 `LAYER|` 行（对话框 / 菜单 / 弹层条数），一个「触发点了但弹层没开」的场景不再输出一份主界面读数冒充全绿。

### 复验记录（2.5.31 弹层补采）

- **覆盖：11/27 → 24/27。** 新增 19 个场景，全部实测真的打开了对应弹层（`LAYER` 行 dialog=1 / menu=2–5 / sheet=1–2）：
  - 确认类 3：`dlg-conv-delete`（删除会话）、`dlg-chat-delete`（删除这段对话）、`dlg-history-clear`（清空记录）。
  - 选择类 13：`menu-conv-row`、`menu-chat-more`、`menu-msg-actions`、`menu-composer`、`menu-contact-row`、`sheet-history-actions`、`sheet-device`、`sheet-target-picker`、`sheet-manual-connect`、`sheet-update`、`sheet-release-notes`、`sheet-walkthrough`、`sheet-nic`。
  - 输入类 3：`dlg-edit-alias`、`dlg-edit-username`、`dlg-edit-port`。
  - 手机分支 2（420p android）：`sheet-msg-actions`（长按消息走底部弹层，桌面走 `showMenu`）、`menu-composer`。
- **仍未覆盖 3 项**（写清原因，不占覆盖率）：
  - 传输页：需要真实传输会话（socket + 进度流），探针在 widget test 里造不出稳定的进度，硬造就是假数据。
  - 目录选择对话框：`FilePicker.platform.getDirectoryPath` 是系统原生弹窗，widget test 拿不到它的界面。
  - 附件动作菜单：多附件消息的二级菜单，需要构造带 2 个以上附件的消息，本轮未造。
- **部分覆盖 1 项**：设置内值编辑对话框 3/6（设备名称 / 识别用户名 / 监听端口），另 3 个（更新频率、保存位置、超限回落阈值）与它们同骨架但不建议算满。
- 读数：探针 **19 组全过、51 秒**；`J1/J2/J3/J5/J6/J7` 零条；`J4-gapZero` 476 条（新采的弹层带进来的菜单项/行间距，仍按既有口径只统计、不判红）；`probe-miss / scene-failed / scene-empty` 零条。
- 全量：`flutter analyze` No issues found；`flutter test` **544 过 / 0 败**（538 + 新增 6 组探针），`test/goldens/*` 与本机 `.shots/` 零位移。

### 变更记录（2.5.31 弹层补采）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-19 | Wisp 2.5.31 弹层覆盖补采 | 新增 WA-31、WA-32 并置 fixed；覆盖 11/27 → 24/27；探针新增 19 个场景、6 个测试组与 `LAYER|` 行；未覆盖 3 项 / 部分覆盖 1 项写进报告 §6 |
## 状态维度补齐（2.5.32，2026-12-19）

上一轮把弹层补到 24/27，但覆盖率表里「状态（每页 ≥3 态）」一直写着不达标（会话 3、聊天 2、联系人 1、文件 1、设置 1）。这一轮按空态 / 超长文本 / 超量三种造数把五页都补到 ≥3 态，补采当场抓到一条只在 900×600 出现的溢出。

| ID | 首次发现 | 页面/路由 | 类型 | 等级 | 状态 | 摘要 | 证据 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| WA-33 | 2026-12-19 | 联系人 / A–Z 索引条 | 布局 | P2 | fixed（2.5.32） | 26 个字母全出现时索引条按固定 24/格 排到 **624** 高，900×600 下可用约 **484**，底部溢出 **140px**：Y–Z 与下面一截索引点被顶出可视区，点不到也看不见。1024×768（可用 660+）与 1440×900 不溢出、420p 不出索引条，所以只在最小桌面窗口出现 | `contacts_page.dart` `_indexBar`；探针 `J7-framework|contacts-many@900` 明暗各 1 条（`RenderFlex overflowed by 140 pixels on the bottom`） |

- 修法：`SizedBox` 里套 `LayoutBuilder`，每格高改成 `((maxHeight - 2) / letters.length).clamp(8.0, AntMetrics.indexBarRow)`，无界高度时退回 `indexBarRow`。字母少（≤20）时仍是 24 高、外观零变化；字母铺满 A–Z 时整体压缩到可用高度内，下限 8 保证还点得中。**未改字号、颜色、宽度**。
- 回归用例：新增 `test/contacts_index_fit_test.dart`（900×600 / 26 字母 / 浅色），断言无异常、索引条矩形 `bottom <= 600`、每格 ≥8。做变异自检：把 `per` 改回常量 `AntMetrics.indexBarRow` → 用例在 `rect.bottom` 断言处必红（exit 1），恢复后通过。
- 为什么以前照不到：这条索引条的可点区比 J2 的下限还小（每格 24×24 但整条被压出可视区），J2 只判「单个可点件够不够大」，J4 只统计间距，没有任何判据管「整条带子放不放得下」——直到 J7 在 900 档撞上 RenderFlex。

### 状态维度覆盖（本轮实测）

| 页面 | 覆盖的状态 | 态数 |
| --- | --- | --- |
| 会话 | `messages` / `messages-search` / `messages-empty` / `messages-many` | 4 |
| 聊天 | `chat` / `chat-search` / `chat-long` / `chat-many` | 4 |
| 联系人 | `contacts` / `contacts-empty` / `contacts-long` / `contacts-many` | 4 |
| 文件 | `history` / `history-empty` / `history-long` / `history-many` | 4 |
| 设置 | `settings` / `settings-long` / `settings-scrolled` | 3 |

- 造数：`seeded()` 加 `variant`（`default` / `long` / `many`），`stateFor(scene)` 按场景名后缀选。超长态用 66 字设备别名、无空格长文件名（`IMG_20261219_143012_edited_final_version_backup_with_very_long_unbroken_token.png`）、长中文路径消息、多附件记录；超量态铺 60 条设备 / 60 个联系人 / 60 条会话 / 60 条记录，别名循环铺满 A–Z。
- 探针场景 8 → **19 组**，每组仍走 1440/1024/900 × 明暗 + 420p × 明暗。

### 新增判据 J9（硬切）与 TRUNC 取证行

- **J9-clipHard**：`RenderParagraph.didExceedMaxLines && overflow == TextOverflow.clip` → 红。省略号截断是设计选择，硬切是丢字，两者必须分开。
- **`TRUNC|scene|width|theme|overflow|wxh|text`**：逐条记「哪条被截、多宽、用什么方式截」，超长态不再靠肉眼判断。
- 本轮读数：`TRUNC` **270 条，全部 `ellipsis`**；`clipHard` 在全部场景 **恒 0**。

### 固定宽度两处：登记为设计选择（不改布局）

| 位置 | 实测 | 完整值去处 | 判定 |
| --- | --- | --- | --- |
| 设置页「设备名称」值列 | `BoxConstraints(maxWidth: 190)` → 190×20，66 字别名显示为省略号 | 「设备名称」编辑对话框可读全文 | 设计选择 |
| 聊天页头部标题 | 1440 下 `Flexible` 后可用 156×16 | 联系人资料浮层可读全名 | 设计选择 |

两处都是摘要位、截断方式都是省略号（`TRUNC` 可查），完整值在二级表面都能读到，因此不按缺陷记；若以后把完整值入口拿掉，这两行要重新判。

### 复验记录（2.5.32 状态轮）

- 探针 **19 组全过（1 分 53 秒）**；`J1/J2/J3/J5/J6/J7/J8/J9` 零条；`J4-gapZero` **990 条**（新增索引条 26 字母与超量行接合，仍按既有口径只统计）；对比度 **44/44**；`probe-miss / scene-failed` 零条。
- **WA-33 fixed**：`contacts-many@900` 明暗两档的 `J7-framework` 从各 1 条归零。
- 全量：`flutter analyze` No issues found；`flutter test` **545 过 / 0 败（`All tests passed`，3 分 08 秒）**（544 + 新增 `contacts_index_fit` 1 组；探针新增场景并入原有 19 组，不另加组）。
- goldens：`15-release-notes` 重录（见下条更正），其余 7 张零位移。

### 更正：2.5.31 的「544 过 / 0 败」不成立

- 事实：v2.5.31（`ab6e659`）里 `test/goldens/15-release-notes.png` 仍停在 **2.5.30** 的画面（图内写「共 86 个版本，当前 v2.5.30」）。把 2.5.32 的改动 `git stash` 掉、单跑 `test/release_notes_test.dart`，该用例照样红：`Pixel test failed, 14.39%, 135408px diff`。
- 原因：2.5.31 改了 `lib/core/release_notes.dart` 的文案与版本，但没重录这张基准；当时那份「0 败」的口径与实际提交不符。
- 处理：2.5.32 一并重录（840×1120 尺寸不变、仅文案像素变化，重录前先看图确认差异只来自文案），并把「改 release_notes 必须同时重录 `15-release-notes`」写进本节；跨项目坑见 DT-1030。

### 变更记录（2.5.32 状态轮）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-19 | Wisp 2.5.32 状态维度补齐 | 新增 WA-33 并置 fixed；状态维度五页达标（4/4/4/4/3）；探针新增 11 个状态场景、J9-clipHard 判据与 `TRUNC|` 行；更正 2.5.31 的 0 败口径 |
## 错误态补齐（2.6.0，2026-12-19）

上一轮把五页状态补到每页 ≥3 态，但那三类（空 / 超长 / 超量）都还是「一切正常」。报告 §6 留了一句「错误态需要真实失败链路」——这一轮造失败数据补上：会话列表的失败预览、聊天页的失败气泡、文件页的中断记录。补采当场抓出一条只靠颜色的状态。

| ID | 首次发现 | 页面/路由 | 类型 | 等级 | 状态 | 摘要 | 证据 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| WA-34 | 2026-12-19 | 会话 / 会话行摘要 | 可访问性 | P2 | fixed（2.6.0） | 最新一条消息投递失败时，整行只有摘要被染成 danger 色，行内没有任何「失败」字样；红字与黑字对色觉障碍用户只差明度，状态位只剩颜色（WCAG 1.4.1 Use of Color） | `messages_page.dart` 摘要行；探针 `J12-colorOnlyState` 在 messages-failed 的 1440 / 1024 / 900 / 420p × 明暗共 8 条 |

- 修法：摘要前加 `[发送失败] `，沿用草稿行已有的 `[草稿] ` 句式，前缀放最前面——窄列里先截消息正文、状态留住。只在「无实时传输 / 无搜索命中 / 无草稿」时加，这三种状态各有自己的摘要语义。**未改字号、颜色、行高。**
- 回归用例 `test/conversation_failed_marker_test.dart`（1440 + 420 两档）：断言失败行以 `[发送失败] ` 开头、正文仍在、相邻正常会话不带前缀、窄列仍走 `ellipsis`。变异自检：把前缀改成空串 → 两档都在「失败行没有文字状态，等于只靠颜色标」处红（exit 1），恢复后通过。

### 三条新判据（J10 / J11 / J12）

- **J10-noNextStep**：失败之后有没有原位下一步（重试 / 重新发送 / 再次发送 / 重新扫描），来源是可见 Text 与 tooltip。本轮 **0 条**。
- **J11-rawError**：有没有把原始异常甩给用户（Exception / SocketException / TimeoutException / HandshakeException / errno / OS Error），只看可见 Text。本轮 **0 条**——失败文案写的是中文原因（「连接超时：对方可能不在同一网段，或者被防火墙挡住了」）。
- **J12-colorOnlyState**：失败是不是只靠颜色（整页没有任何「失败 / 未送达 / 中断 / 异常 / 超时」字样）。本轮 **修前 8 条 → 修后 0**。
- 取证行 `ERRSTATE` 记为 `场景｜档位｜明暗｜next=N｜raw=N｜state=N｜hits=…｜tips=…`，三场景 × 4 档 × 明暗 = **24 行**。

### 两条口径（免得下次误判）

- J10 只在**原位就能给出下一步**的两页判：聊天页失败气泡自带「发送失败，点这里重试」，文件页「再次发送」在记录动作里（场景已点开这一层）。**会话列表的失败态不按 J10 判**——它的下一步是点进会话，行内本来就没有重发入口。
- 文件页「再次发送」的可用性走 `File.existsSync`：探针为此落了一个真实临时文件（`wisp-probe-resend-2532.pdf`），否则采到的是「按钮在、但禁用」，等于没验到重发这条路。

### 错误态造数

- `seeded()` 加 `variant: 'error'`：`Conversation` 末条消息 `MessageStatus.failed` + 中文原因；`history` 插三条 `success: false` 记录（源文件还在、可重发一条；接收中断一条；多附件一条）。
- 探针场景 19 → **22 组**（`messages-failed` / `chat-failed` / `history-failed`），每组仍走 1440/1024/900 × 明暗 + 420p × 明暗。

### 复验记录（2.6.0 错误态轮）

- 探针 **22 组全过（1 分 16 秒）**；`J1/J2/J3/J5/J6/J7/J8/J9/J10/J11/J12` 全零；`J4-gapZero` **1056 条**（只统计，比上轮多 66 条：三场景 × 档位的新行接合）；对比度 **44/44**；`CENSUS` 268 行、错误态 24 行；`clipHard` 恒 0。
- `flutter analyze lib test` No issues found；全量 `flutter test` **547 过 / 0 败**（545 + 新增 `conversation_failed_marker` 2 组）。
- goldens：`15-release-notes` 重录（图内「共 89 个版本，当前 v2.6.0」，5 条 bullet 分行正常），其余零位移。

### 变更记录（2.6.0 错误态轮）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-19 | Wisp 2.6.0 错误态补齐 | 新增 WA-34 并置 fixed；探针新增 3 个错误态场景、J10/J11/J12 判据与 ERRSTATE 取证行；版本号进位到 2.6.0 |

### 补记：CI 首轮失败与修法（2.6.0）

首轮 CI（run `50442045761`）在 `Analyze & test` 挂掉，6 条 `PathAccessException`：`Cannot open file, path = '/tmp\wisp-probe-resend-2532.pdf' (errno = 13)`。两个问题叠在一起——

- 探针里为了造「可重发」的样本，用 `'${Directory.systemTemp.path}\\wisp-probe-resend-2532.pdf'` 拼路径：反斜杠在 Linux runner 上不是分隔符，整个 `/tmp\wisp-...` 被当成一个文件名，父目录不存在 → 打不开。
- 而且这一步没有兜底：造不出文件就直接抛异常，把整轮普查判红——本该是「样本退化」，变成了「功能坏了」。

修法：路径改 `Platform.pathSeparator`；写入包 `try on FileSystemException`，失败时把该记录的 `paths` 置空（「再次发送」变禁用），只降级样本、不判红。修后本机探针 22 组全过，`history-failed` 仍采到 `再次发送`（真文件在 Windows 上造得出来）。跨项目坑见 DT-1042。

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-19 | Wisp 2.6.0 错误态轮（CI 补记） | 探针临时文件路径改 Platform.pathSeparator + FileSystemException 兜底；DT-1042 |

---

## 2.6.1 覆盖口径轮（2026-12-19）

这一轮不修产品界面，修的是「自检量出来的数」。三条都是上一版报告 §6 自己写下的未覆盖项，收口时一并关掉。

### WA-35 · 元素覆盖率的分母是假的

旧口径把每个 `DecoratedBox`（卡片、分隔面、徽标底）都算成一个元素。268 次采样里这类壳体有 **6876** 个，再加上 **3976** 个图标字形，分母 36072、覆盖 24894 → **69.0%**，而且换哪一版都不动。这个数字既不能反映可读性，也定位不到问题：问「哪块图形没有标签」，答案被几千个背景盒淹掉。

新口径（2.6.1 起）：

| 类别 | 旧 | 新 | 理由 |
| --- | --- | --- | --- |
| `DecoratedBox` 背景盒 | 分母 | 只计数 `decor=` | 容器不是内容；一屏几十个，进分母只会稀释 |
| 图标字形（`WispIcons` / `MaterialIcons`） | 分母 | 只计数 `icons=`，另出 `ICON|` 清单 | 图标是所在按钮/行的图形标签，归 J5 居中、J6 标签、J13 图形标签管 |
| 输入框边框 / 滚动条 `CustomPaint` | 分母 | 只计数 `decor=` | `_Decorator` / `_BorderContainer` / `Scrollbar` 链上是控件壳体 |
| 文字 / 可点件 / 独立图形 | 分母 | 分母（图形需 ≥24×24） | 这三类才是「读屏和肉眼都要抓」的单元 |

读数：300 次采样，元素 **28434**、覆盖 **28430** = **99.99%**。4 处差值是 420p 搜索态里框架自绘的文本选择手柄（`SelectionHandle`），按既有豁免不计覆盖——不掩盖，也不用它拉低整体。

### J13-unlabeledGraphic（新判据）

`Image`，或不在壳体链上、且 ≥24×24 的 `CustomPaint`，如果自己与祖先都没有 `Semantics.label` / `Tooltip.message`，**判红**。理由：插画、空态图、示意图属于「内容图形」，读屏读不出来就是内容缺失；而它们又常常因为旁边有文案而被 J6 漏掉。

本轮 **0 条**——Wisp 现在没有任何 Image 与自绘插画。判据先就位，插画一进场就被它拦。

### 无标签图标清单（`ICON|`）

340 条，按尺寸分：40×40 空态插画 30、26×26 头部图标 76、18×18 42、16×16 36、10×10 144、22×22 12。共同点：都不在可点容器内（在的话会被 `inHit` 吃掉），旁边有文案，所以读屏跳过不影响操作流程。**不判红**，作为「补 semanticLabel」的待办清单入账，逐条靠 `ICON|场景@档位|宽×高 ← 祖先链` 定位。

### WA-36 · 弹层只采默认态

补四个状态单元：

- `sheet-target-picker-empty`：0 台设备（新消息选择器的空态要能说清下一步怎么加设备）
- `sheet-target-picker-many`：60 台设备（滚到最后一行才算采到）
- `sheet-device-long`：39 字别名（`王梓涵的工作站（设计部-三楼东侧-固定资产 WX-2026-0431，备用机）`）的设备详情
- `sheet-nic-8`：有线 1 + Wi-Fi 1 + 六块虚拟网卡（WSL / Default Switch / VMnet8 / Tailscale / ZeroTier / 蓝牙）

弹层普查循环从 `seeded()` 改成 `stateFor(scene)`，弹层与页面用同一套后缀造数（`-empty` / `-many` / `-long`）；`-failed-long` 这类复合后缀先判，避免被 `-long` 抢走。四个场景 `LAYER` 行都是 `bar=2|sheet=1`，900×600 下都滚得到最后一行，`J7-framework` 零条。

`sheet-nic-8` 命名刻意不带 `-many`：带上的话会连 60 台设备的造数一起背上，多采一份用不上的数据。

### WA-37 · 失败原因只有一条

上一版只造「连接超时」。真实的失败说明长度差一个量级，长原因最容易在窄窗里把气泡撑出屏幕或被硬切。

新增 `variant: 'errorLong'`：出站消息正文 54 字，失败原因 66 字（「对方拒绝接收：目标设备的接收目录已关闭写入权限（只读挂载），并且磁盘剩余空间不足 200 MB……」，刻意保留 `MB` 这类西文混排），同一会话配 39 字超长别名，两处折行一起采。场景 `messages-failed-long` / `chat-failed-long` 进探针，`stateFor()` 里 `-failed-long` 先于 `-long` 判断。

读数：两场景 `TRUNC` 共 **110 条、全部 `ellipsis`**（别名 156px 列 36 条、`[发送失败]` 前缀摘要 199px 列 24 条、正文 185px 列 24 条，余 26 条是同页其他会话）；`clipHard` 零条；`ERRSTATE|chat-failed-long` 每档 `next=4 raw=0`。

### 探针结构（2.6.1 后）

- 页面场景 22 → **24**（加 `messages-failed-long` / `chat-failed-long`）
- 弹层场景 19 → **23**（加四个状态单元），页面 24 × 档位 + 弹层 23 × 档位 → `CENSUS` **300 行**
- `census()` 输出字段加 `icons=` 与 `orphan=`，新增 `ORPHAN|` / `ICON|` 两类取证行
- 顶层辅助函数：`_hasTextOrHit`（子树里有没有文字或可点件）、`_semanticLabel`（自身/祖先的 Semantics.label 或 Tooltip.message）、`isInteractiveType`

### 复验记录（2.6.1）

- `flutter analyze lib test` No issues found。
- 探针 **19 组全过、1 分 18 秒**；`J1/J2/J3/J5/J6/J7/J8/J9/J10/J11/J12/J13` **全零**，`J4-gapZero` 1144 条（只统计），`clipHard` 恒 0，`CENSUS` 300 行、`ERRSTATE` 40 行、`ICON` 340 行、`ORPHAN` 0 行。
- 全量 `flutter test` **547 过 / 0 败**；goldens 仅 `15-release-notes` 重录（图内「共 90 个版本，当前 v2.6.1」，5 条 bullet 折行正常）。

### 变更记录（2.6.1 覆盖口径轮）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-19 | Wisp 2.6.1 覆盖口径轮 | 新增 WA-35 / WA-36 / WA-37 并置 fixed；新增 J13-unlabeledGraphic；元素口径剔除背景盒与图标字形；弹层补四个状态单元、失败原因补长短两档；版本号进位到 2.6.1 |

## 2.6.2 覆盖率一致性轮（2026-12-19）

### WA-38 · 覆盖率分子分母不同口径

上一版分母 28434、分子 28430，差的 4 个是**选区手柄**：`SelectionHandle` / `SelectionOverlay` / `Magnifier` 这些是系统给文字选区自绘的拖拽把手，不是界面内容，`covered` 侧一直没算它，`elements` 侧却照算。结果是覆盖率永远差 0.01%，却指不出差的是谁——这种差值下次会被当成浮点误差放过。

修法：`census()` 里加 `chromeHit = isHit && inSelectionChrome(e)`，`elements++` 的条件与 `covered++` 的条件改成同一个口径（手柄类可点件两边都不算）。读数 **28430 / 28430**。

### J14 · covered < elements 直接判红

只在总分里对账不够：某一场景分子分母错位，只要量级小就会被总分摊薄。新增判据 J14-coverMiss，逐场景比对 `elements` 与 `covered`，分母大于分子即判红并吐出两个数。这条判据是「口径守卫」——它红了不一定是界面坏了，但一定说明探针的度量坏了，必须先查探针。

### WA-39 · 340 处无标签图标（2.6.1 待办，本轮收口）

2.6.1 把 340 处无标签图标作为「后续补 semanticLabel」的待办入账。本轮判定这个待办本身是错的：

- 图标字形是**注脚**不是**单元**。`Icon` 组件自己就带 `ExcludeSemantics`，它天生不该出现在语义树里；读屏该念的是它旁边那句话。
- 340 处分布：304 处同一格里有文字（按钮文字、导航标签、卡片标题、空态标题），36 处是输入框里的放大镜与清除钮（输入框有 placeholder）。**孤岛图标 0 处**——没有任何一处是「旁边没字、也没标签」的纯图。
- 给这 340 处补标签会让读屏把同一句话念两遍（「新消息 新消息」），是负收益。

改为常态豁免：`EXEMPT|J13-decoIcon|` 输出豁免族，`ICON|` 清单清零。

### 判「旁边有没有字」的三次改法（都写在这，免得下次再走一遍）

1. 先按「往上几层」找文字：窗口 4 / 6 / 8 / 14 全试过——导航图标的文字隔着十层，按层数够不着；放到十几层又会一路碰到页面根，变成「人人都有字」。
2. 再按「容器尺寸」找：≤240×96 的小盒子里找文字——底部导航的「图标 + 文字」同列，整列有一整屏高，被判成大盒子直接跳过。
3. 最后按「同一格的兄弟节点」判：逐层往上，看当前元素的兄弟子树里有没有非图标文字，命中即「行内注脚」。340 处一次全部归类，不需要调参。

结论：凡是靠「层数」或「像素尺寸」界定的「附近」都是拍脑袋，正确做法是判**结构关系**（兄弟/父子）。

### 探针结构（2.6.2 后）

- `census()` 新增 `chromeHit` 口径、`exemptIcon` 列表、`EXEMPT|J13-decoIcon|` 输出
- 新增判据 J14-coverMiss（分母 > 分子即红）
- 新增顶层辅助函数 `_decoReason(Element, String)`（16 层认归属 + 按钮/空态/输入框负责人）与 `_textBeside(Element, int)`（同格兄弟找文字，深度上限 10）

### 复验记录（2.6.2）

- `flutter analyze lib test` No issues found。
- 探针 19 组全过；`CENSUS` 300 行、元素 **28430 / 覆盖 28430 = 100%**；`J1~J14` 全零，只剩 `J4-gapZero` 1144 条（只统计）；`ICON` **0 行**、`EXEMPT|J13-decoIcon|` **340 行**（304 行内注脚 + 36 输入框装饰）、`ORPHAN` 0 行；`clipHard` 恒 0。
- 探针 300 行读数：`decor` 与 `icons` 仍逐场景输出，作为「剔除量」留证。

### 变更记录（2.6.2 覆盖率一致性轮）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-19 | Wisp 2.6.2 覆盖率一致性轮 | 新增 WA-38（分子分母同口径）/ WA-39（340 处无标签图标判为注脚、改为豁免族）并置 fixed；新增判据 J14-coverMiss；新增 `_decoReason` / `_textBeside`；版本号进位到 2.6.2 |

---

## 2.6.3 真实链路轮（2026-12-19）

目标：把上一版 §6 里剩下的最大一块未覆盖项——传输页——收掉，并且不用假数据收。结论：**收掉了，但界面普查和协议链路必须分两处做**。

### WA-40 · 传输页从未上过屏

进度、速率、剩余时间都由真实发送字节算出来（`TransferSession.sample()` 的 400ms 滑窗），塞一个假 `progress` 等于只验了布局、没验这一页。本轮改成读磁盘真文件（64KB 一块、真读），把读到的字节记进 `TransferFile.sent`，速率交给产品自己的 `sample()`。五态 × 四档 × 明暗全部采到：

| 场景 | 造法 | 读数样例 |
| --- | --- | --- |
| running | 读到 `progress ≥ 0.2` 且 `bytesPerSecond > 0` 才收手 | `21%`、`bps=5356308` |
| many | 6 个文件同时进行 | `54%`、`bps=12779520` |
| long | 单个 96 字无断点长文件名 | `20%`、`bps=2646347` |
| done | 全量读完并置 `completed` | `100%`、`bps=17793024` |
| failed | 读 1/3 后置 `failed` + `describeFailure` 的产品文案 | `33%`、`bps=0` |

样本量不能小：总量小于一个滑窗时速率恒为 0，环形里的速度与剩余时间会是空的（第一次跑就是这个结果）。文件放大到十几兆后读数才成立。

### 真 socket 在 widget test 里连不出来（本轮最长的一段时间）

想在 `testWidgets` 里起真 `HttpServer` + 真 `SenderService`，六种写法全部失败，逐条记下来免得重走：

1. 直接起服务器 → 请求被拦，返回空 400。根因在 `flutter_test` 初始化绑定时就设了 `HttpOverrides.global = _MockHttpOverrides()`，所有 `HttpClient` 走 mock。
2. 在 `runAsync` 里 `HttpOverrides.global = null` → 请求挂死，服务端零命中。
3. 在 `runAsync` 里 `HttpOverrides.runZoned(createHttpClient: (c) => HttpClient(context: c))` → **栈溢出**（自己调自己）。
4. 写一个不覆写的 `_RealOverrides` + `runWithHttpOverrides` → 先返回 `GOT|null` 再挂死。
5. 在 `setUpAll` 里摘掉 mock，再在 `runAsync` 打 loopback → 依旧挂死（服务端 `hits=0`）。
6. 对照实验：纯 `test()`（不初始化 widget 绑定）+ 真 `HttpServer` + 真 `HttpClient` → 一切正常（`hit|POST|17B`、`RAW|200`）。

结论：**两段式**。链路验证放纯 `test`（`test/transfer_link_test.dart`），界面普查喂真文件字节。

### 传输页协议用例（3 条，全过）

1. `prepare` 换回 `sessionId` 与每文件 token、`status → active`；两路并发把 2 × 96 KB 一个字节不少送到对端；查询串里真有 `sessionId=` 与 `token=`；`session.progress == 1`。
2. 对端返回 500 → 用户看到「写盘失败」，不是裸异常。
3. 对端关端口 → `SocketException` 被 `describeFailure` 收成「对方没有在接收」。

踩到一处坑：`WispDevice.https` 默认 `true`，测试里必须显式 `https: false`，否则走 TLS 报「建立加密连接失败」。

### WA-41 · 图形和字形不是同一套判法

补采立刻红了三条：`J13-unlabeledGraphic`（`Image 24×24`，`…←AnimatedSwitcher←Column←_RingContent←Center`）与 `J14-coverMiss`（`elements=70 covered=69`）。

根因：环形中心的品牌标记是 `Image`（不是图标字体），`census()` 判孤立图形时只看「自身子树有没有文字」，而它旁边就是百分比——兄弟节点。于是同一处事实被数了两遍：进分母（`elements+1`）→ J14 差一；无标签 → J13 再报一条。

修法：图形沿用字形的 `_decoReason`。非空 = 注脚图形，不进分母、不进 J13，只输出 `EXEMPT|J13-decoGraphic|`；四周无字的才是内容图形。改完两条红同归零，`orphan` 在 340 次采样里全 0。

### 只统计不判红的一条

420 手机档底部四个页签之间横向间距 0（每次 3 条 `J4-gapZero`）。等分页签栏每格都是整块可点区，留缝会点空，按设计意图记档。

### 探针结构（2.6.3 后）

- 新增 `actTransfer(scene)`：构造 `TransferSession(status: active)` 插进 `state.sessions` 并设 `state.activeSession`；`runAsync` 内逐文件真读 64KB，按场景分三路收尾；随后 `nav.push(TransferPage(session:))`，`pump(200ms) ×2`（不用 `pumpAndSettle`，传输中进度一直在变）。
- 新增场景族 `transferPages`（running / many / long / done / failed）与 8 个 testWidgets（三桌面档 × 明暗 + 420p × 明暗，`timeout: 10min`）。
- `census()` 改：`graphicWhy = isGraphic && !inHit && !_hasTextOrHit(e) ? _decoReason(...) : ''`，`orphan = ... && graphicWhy.isEmpty`；新增 `exemptGraphic` 与 `EXEMPT|J13-decoGraphic|`。
- 新增顶层辅助 `probeTransferFiles()`（在系统临时目录造真文件并缓存）。

### 复验记录（2.6.3）

- `flutter analyze lib test` No issues found。
- 探针 **27 组全过**、2 分 01 秒、340 次采样；`CENSUS` 340 行；元素 **31848 / 覆盖 31848 = 100%**；`J1~J14` 全零，只剩 `J4-gapZero` 1174 条（只统计）；`EXEMPT|J13-decoIcon|` 378、`EXEMPT|J13-decoGraphic|` 32、`EXEMPT|J2-tapSmall|` 256；`ORPHAN` 0、`clipHard` 恒 0、`TRUNC` 554 条全 `ellipsis`。
- 链路 3 过 / 0 败；全量 `flutter test` **557 过 / 0 败**；goldens 仅 `15-release-notes` 重录（「共 92 个版本，当前 v2.6.3」）。
- 读数明细：`texts` 26166、`interactive` 5682、`decor` 7256、`icons` 4298。

### 变更记录（2.6.3 真实链路轮）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-19 | Wisp 2.6.3 真实链路轮 | 新增 WA-40（传输页进自查，真文件字节驱动五态 × 四档）并置 fixed；新增 WA-41（图形与字形同口径，注脚图形改豁免族）并置 fixed；新增 `test/transfer_link_test.dart` 3 条真 socket 用例；新增 `actTransfer` / `transferPages` / `probeTransferFiles`；版本号进位到 2.6.3 |

## 2.6.4 弹层表面补全轮（2026-12-20）

目标：把 §6 里剩下的 9 个界面单元补进普查，让「弹层」这一维不再有「验过行、没验过点开之后」的空档。结论：**补完了，并且在补的过程中抓到普查自己在骗自己**。

### 为什么这 9 个一直没上过屏

先把全仓库的弹层触发器数一遍：35 处。再与探针已采集合逐项对照，差 9 个。它们不是遗漏，而是有共同特征——都是「某一行 / 某个入口的第二次分叉」，靠页面截图看不出来：

| 场景 | 入口 | 造数要点 |
| --- | --- | --- |
| `sheet-update-cadence` | 设置 · 自动检查更新 | 单选列表，小屏需 `SingleChildScrollView` |
| `sheet-scan-interval` | 设置 · 周期扫描 | 关闭 / 15 / 30 / 60 秒四项 |
| `dlg-cert-setup` | 设置 · 加密传输 | `certFingerprint == null` 分支：生成证书 |
| `dlg-fingerprint` | 设置 · 加密传输 | 同上，证书就位后的指纹详情（31 字节长串） |
| `dlg-trust-pick` | 设置 · 白名单 · ＋ 添加设备 | 候选需「有稳定标识且不在名单」 |
| `dlg-pin` | 设置 · PIN 保护开关 | 行本身无 `onTap`，动作在 `Switch` 上 |
| `dlg-attachment-preview` | 聊天 · 图片附件缩略图 | 需真存在且可解码的图片文件 |
| `dlg-contact-delete` | 聊天 · 联系人资料 · 删除这段对话 | 900×600 下按钮在浮层滚动区外 |
| `sheet-text-compose` | 发送弹层 · 文字 | 多行输入 + 字数上限 + 落成 `.txt` |

覆盖率口径：31 = 页面 8 + 弹层 23。本轮加 9 个弹层后 **40 = 页面 8 + 弹层 32**，分子 38。

### WA-42 · 弹层「点了没开」没有判据，普查照样全绿

首跑 9 个新场景，全部「通过」，但 `LAYER` 行露馅：`dlg-attachment-preview` 四档全 `dialog=0`，`dlg-contact-delete` 在 900×600 也 `dialog=0`。两条都是点的位置不对：

1. **资料浮层删除按钮**：900×600 下要滚动才够得着，`tester.tap` 照样把事件发到屏幕外坐标，界面毫无反应。修法：先 `ensureVisible` 再点。
2. **图片附件**：文件名那行在缩略图外面（`_largeImage` 的 `Padding` 与 `GestureDetector` 是兄弟节点），点名字永远不进预览；而且 `Image` 在路径缺失时会退化成占位图，照样能点到，看着像采到了。修法：点缩略图本身，并断言 `ImageProvider` 解包后必须是 `FileImage`（`cacheWidth` 会包一层 `ResizeImage`）。

这不是产品缺陷，是普查口径缺陷——**触发点了但弹层没开，普查会照常输出一份主界面读数**。所以本版把它从读数升级成判据。

### 新增判据：scene-empty

`census()` 里对场景名以 `dlg-` / `sheet-` / `menu-` 开头者，要求 `AlertDialog + Dialog + PopupMenuItem + BottomSheet` 至少一层，否则输出 `ISSUE|scene-empty|`。页面场景不受约束（它们本来没有层）。

顺带修了一处计数口径：`LAYER` 的 `dialog` 早先只数 `AlertDialog`，而大图预览用的是 `Dialog`——修好点击之后，明明已经打开，仍被读成 `dialog=0`。现在两类一起数。

### 文件夹展开：唯一没法走界面的那条路

系统原生目录选择器在 widget test 里没有界面，「发送文件夹」这条路一直只能验到名字。本轮把 `Pickers.expandFolder` 单独拎出来用真目录树验（`test/folder_expand_test.dart`，3 条）：

- 两级中文目录 + 一个空目录 + 5 B / 2 KB / 4 KB 三个文件；断言名字是 `根目录名/相对路径`、相对路径分隔符统一为 `/`、`size` 与 `mimeFor` 都是真读；
- 尾分隔符（`C:\a\b\`）不能把第一段切歪；
- 空目录不产生任何条目。

### 探针结构（2.6.4 后）

- `overlaysDeep` 由 23 项扩到 32 项；`actOverlayDeep` 新增 9 个 case。
- 新增 `seeded(variant: 'attachment')`：同步落一张真 1×1 PNG（`_kPng1x1`，67 字节）并挂进 Travis 会话；`stateFor()` 把 `dlg-attachment-preview` 映射到该档。同步写而非 `await`，避免 fake async 挂住（同 DT-1058）。
- `census()` 新增 `scene-empty` 判据；`LAYER` 的 dialog 计数并入 `Dialog`。

### 复验记录（2.6.4）

- `flutter analyze lib test` No issues found。
- 探针 **27 组全过**、2 分 28 秒、**376 次采样**（2.6.3 为 340，多出 9 场景 × 4 档）；唯一场景 65 个。
- 元素 **35940 / 覆盖 35940 = 100%**；`J1~J14` 全零，只剩 `J4-gapZero` 1384 条（只统计）；`EXEMPT` 行：`J13-decoIcon` 412、`J13-decoGraphic` 32、`J2-tapSmall` 256。
- `ORPHAN` 0、`clipHard` 恒 0、`TRUNC` 570 条全 `ellipsis`；**弹层场景 `LAYER` 全零 0 条**（新判据生效）。
- 读数明细：`texts` 29466、`interactive` 6474、`decor` 8204、`icons` 4850。
- 文件夹展开 3 过 / 0 败；全量 `flutter test` **561 过 / 0 败**；goldens 仅 `15-release-notes` 重录（「共 93 个版本，当前 v2.6.4」）。

### 变更记录（2.6.4 弹层表面补全轮）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-20 | Wisp 2.6.4 弹层表面补全轮 | 新增 WA-42（弹层场景点了没开无判据，两条静默漏采）并置 fixed；新增判据 `scene-empty`；`LAYER` 的 dialog 计数并入 `Dialog`；`overlaysDeep` 23 → 32、`actOverlayDeep` +9 场景、新增 `seeded(variant: attachment)` 与 `_kPng1x1`；新增 `test/folder_expand_test.dart` 3 条；版本号进位到 2.6.4 |

## 2.6.5 剩余两单元收口轮（2026-12-20）

目标：§6 里最后挂着的两个单元。结论：**一个补上，并在补的时候抓出一处真缺陷；另一个改成「平台原生、不占应用界面分母」，把分母口径一次定死**。

### 附件动作弹层：为什么一直采不到

它不是没做，而是造数里没有一条消息带 2 个以上附件——`AttachmentBundle` 只在 ≥2 个文件时折叠成卡，`_messageActions` 也只在 `attachments.length > 1` 时给出「附件操作」。于是「消息菜单 → 附件操作 → 逐条文件」这第二层从未上过屏。

本轮 `seeded(variant: 'bundle')` 造三个附件：两个真落盘的 1×1 PNG + 一个路径不存在的 PDF。一层弹层里同时给出两种行态——「本机可打开」（复制 / 打开 / 定位三个钮）与「文件已不在本机」（只剩复制）。场景名 `sheet-attachment-actions`，四档宽度 × 明暗都采。

### WA-43 · 纯附件消息在触屏上没有任何动作入口（P2，已 fixed）

`chat_page.dart` 里长按入口只挂在气泡上（`hasText` 分支），附件区只有 `onSecondaryTapDown`。正文为空的纯附件消息没有气泡，于是手机 / 触屏上：

- 「附件操作」「复制文件名」「打开文件」「打开所在文件夹」「删除这条消息」全部不可达；
- 桌面右键开得出、触屏开不出——同一份功能两套可达性。

这不是探针问题而是产品问题：普查第一次跑到这个场景就点不出「附件操作」。修法是给附件区的 `GestureDetector` 补 `onLongPress`，与气泡同一个回调（`position` 为空即触屏长按 → 底部弹层）。顺手核了全站其余 `onSecondaryTapDown`：联系人行、会话行、设备卡、目标行都有长按对位，只有这一处缺。

### 目录选择对话框：从「未覆盖」改成「不进分母」

`FilePicker.platform.getDirectoryPath` 是操作系统自己的窗口，不是本应用的界面，widget test 拿不到，真机截图也只能拍到系统绘制。口径改成两句：

1. 它**不进应用界面分母**（从 41 里剔出这一项，另记「平台原生 1 项」）；
2. 应用侧逻辑用调用契约覆盖：`test/folder_pick_test.dart` 3 条——取消返回空清单、选中整棵展开（名字带根目录名）、选择器抛异常时原样上抛不吞成空清单；并断言 `dialogTitle` 真的传成「选择要发送的文件夹」。

第 3 条不是凑数：吞异常会把「对话框起不来」变成「用户没选」，归因错一次，排查就多绕一圈。

### 探针结构（2.6.5 后）

- `overlaysDeep` 32 → 33 项（`sheet-attachment-actions`）；`actOverlayDeep` 新增该 case：进会话 → 长按折叠附件卡（`共 N 个文件` 那行）→ 点「附件操作」。
- 新增 `seeded(variant: 'bundle')`：两个真 PNG + 一个缺路径 PDF；落盘失败时退化成第二个缺路径文件，保住「3 个附件」的形状（数量一变就退化成单卡，采到的就不是这一层）。
- `stateFor()` 把 `sheet-attachment-actions` 映射到 `bundle` 档。

### 复验记录（2.6.5）

- `flutter analyze lib test` No issues found。
- 探针 **27 组全过**、**380 次采样**（2.6.4 为 376，多出 1 场景 × 4 档）。
- 元素 **36444 / 覆盖 36444 = 100%**；`J1~J14` 全零，只剩 `J4-gapZero` 1408 条（只统计，多出的 24 条全部来自新场景 4 档 × 6）。
- `EXEMPT`：`J13-decoIcon` 416、`J13-decoGraphic` 32、`J2-tapSmall` 256；`TRUNC` 570 条全 `ellipsis`；`clipHard` 恒 0；`scene-empty` / `probe-miss` / `scene-failed` 全零。
- 新场景读数（1440 / 900，明暗同值）：元素 126、可点件 20、`trunc` 0、`clipHard` 0；`LAYER` 为 `sheet=1`，第二层真开出来。
- 新增 golden 两张：`35-attachment-actions-1440.png`、`36-attachment-actions-900.png`，该表面自此有像素基线。
- `test/folder_pick_test.dart` 3 过 / 0 败。

### 变更记录（2.6.5 剩余两单元收口轮）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-20 | Wisp 2.6.5 剩余两单元收口轮 | 新增 WA-43（纯附件消息触屏无动作入口）并置 fixed；`overlaysDeep` 32 → 33、新增 `seeded(variant: bundle)`；新增 `test/folder_pick_test.dart` 3 条；新增 golden 35 / 36；目录选择对话框改为「平台原生、不进分母」口径；版本号进位到 2.6.5 |

## 2.6.6 · J4 零间距从「只统计」转成真判定（2026-12-20）

### 结论

- `J4-gapZero` 从此是判据，不再是流水：全站零间距 **504 条全部落到四族**（segmented 168 / icon-group 84 / list-rows 236 / index-letters 16），**红 0 条**。J1–J14 十四维全部为真判定。
- 元素 **36450 / 覆盖 36450 = 100%**、文字 29896、可点件 6554、380 次采样 / 27 组。
- 新增 WA-44（判据空转）并置 fixed。

### 判据形态

- `test/support/gap_family.dart`：`GapFacts` + `gapFamily()` 四族 + `gapFamilyReasons` 文案表；常量 `gapEqualTolerance = 1.5`、`gapZeroLimit = 2.0`。
  - 前置：岛内全部整块可点、间距 ≤2（3～4px 一律红）。
  - `index-letters`：竖直、≥3、标签全是单个 A–Z。
  - `segmented`：水平、等宽、≥2、首尾铺满父容器（±2）。
  - `icon-group`：水平、等宽、≥2、全无真文字。
  - `list-rows`：竖直、每个交叉轴尺寸 ≥0.6×父交叉轴。
- `gapIslands()`：先切岛（间隙 ∈ (-1,4] 才同岛，整宽兄弟 ≥0.6×父跨度不进岛），再分族。没有这一步会重演 2.6.6 首版的假红：420p 页头 `[48 返回键, 32 搜索, 32 资料, 32 更多]` 被当成一组，报 28 条「不等宽」。

### 控制组

- `test/gap_gate_test.dart` **18 条**：7 正例（事实抄自探针读数）+ 7 反例（同几何不同语义）+ 4 条切岛。判据放宽前必须先补反例。

### 复验记录（2.6.6）

- `flutter analyze lib test` No issues found。
- 探针 **27 组全过**、380 次采样、2 分 20 秒；`ISSUE|` 行零条；豁免 `EXEMPT|J4-gapZero` 504 条。
- `CENSUS` 行新增 `gapExempt=`；元素 36450、文字 29896、可点件 6554。
- 元素比 2.6.5 多 6：逐场景比对后只来自 `sheet-release-notes@900`（89 → 92，明暗各 3），懒加载边界铺满差异，非界面改动。
- golden `15-release-notes` 重录（图内「共 95 个版本，当前 v2.6.6」）。

### 变更记录（2.6.6）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-20 | Wisp 2.6.6 J4 转正轮 | 新增 WA-44 并置 fixed；新增 `test/support/gap_family.dart`（四族 + 切岛）与 `test/gap_gate_test.dart` 18 条；探针 Flex 分支改为「先切岛再分族」，`CENSUS` 加 `gapExempt=`；版本号进位到 2.6.6 |
## 2.7.0 · 设备身份与接收前置条件（2026-12-20）

### 结论

- 三处「界面说安全、实际不安全」和「先做后说」的账一次收清：**每台设备独立证书**（私钥不再随包分发）、**`fingerprint` 回归证书 SHA-256 + TOFU 固定**、**接收前磁盘空间预检**。
- 元素 **36928 / 覆盖 36928 = 100%**、文字 30276、可点件 6652、**384 次采样 / 27 组**（新增 `dlg-pinned` 四档）。
- 新增 WA-45（共享证书 + 名义加密）、WA-46（声明非证书哈希、无首次信任）、WA-47（接收先动手后报错）并全部置 fixed。

### 判据形态

- 身份层：`WispTls.ensureDeviceCertificate()` 三态来源 `device / bundled / none`；配不成对先删后建（`File.delete`，不进回收站）；`generate()` 变常规路径（CN `Wisp Device Certificate`，3650 天）。
- 声明层：`WispSettings.fingerprint` 只存 64 位小写 hex，老 32 位串迁进 `deviceId`；`isSha256Fingerprint()` 是 TOFU 与握手比对的同一判据；非 hex 声明一律不参与比对（老客户端不被误挡）。
- 信任层：`PeerTrust` key `别名小写@IP`，三态 `unknown / trusted / changed`；`changed` 走 `onTrustConflict` 确认，拒绝则返回阻断文案且不建会话；设置 → 安全的条件行「固定指纹」是唯一出口，可逐条解除。
- 空间层：`DiskSpace.freeBytes`（Win `GetDiskFreeSpaceExW` / `statvfs` / `statfs`）+ 64 MiB 预留 → `shortfall`；接收端在 `onStarted` 之前判，装不下回 **507**；弹层「还差 X」+ 按钮禁用，发送端有对应 507 文案。

### 控制组

- `test/identity_trust_test.dart` **18 条**：证书生成/复用/形状/残缺重建、设置迁移（32→deviceId、64 保留、copyWith 落盘）、TOFU 三态与换 IP 不误判、坏固定表当空表、shortfall 四档、路径不存在返回 null、Windows 真实读数与 `Get-PSDrive` 差 < 2 GiB。
- `test/trust_ui_test.dart` **4 条**：证书变拒绝 → 不建会话；确认 → 换新固定；解除固定 → 重算首次信任；设置弹层列出并解除。
- `test/incoming_sheet_test.dart` 补 1 条：装不下时弹层写清差额、按钮变「空间不足」且按不动。

### 复验记录（2.7.0）

- `flutter analyze lib test` No issues found。
- 探针 **27 组全过**、384 次采样、3 分 36 秒；`ISSUE|` 零条；`EXEMPT|J4-gapZero` 520 条；`tapSmall / fontSmall / clipHard / unlabeled / centerOff / gapZero / orphan` 全 0；`TRUNC` 570 条全 `ellipsis`。
- `dlg-pinned` 四档 `LAYER|dialog=2`；元素 134 / 108（1440 / 900），截断 0、小热区 0。
- golden 重录 5 张：`04-settings` / `09-narrow-settings` / `11-settings-landscape` / `30-settings-desktop`（加密行新增「本机证书 · 指纹」副标题）、`15-release-notes`（图内「共 96 个版本，当前 v2.7.0」）；`03-transfer` 重录后像素 0.0% 差异，已还原为 HEAD 版本，不进提交。

### 变更记录（2.7.0）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-20 | Wisp 2.7.0 身份与前置条件轮 | 新增 WA-45 / WA-46 / WA-47 并置 fixed；新增 `lib/services/trust_store.dart`、`lib/services/disk_space.dart`、`test/identity_trust_test.dart`（18）、`test/trust_ui_test.dart`（4）；探针新增 `dlg-pinned` 场景；`pubspec` 加 `ffi`；README §八 第 1、2 条按新实现重写；版本号进位到 2.7.0 |- 全量 `flutter test` **607 过 / 0 败**（2.6.6 的 584 + 18 + 4 + 1）；goldens 重录 5 张，`03-transfer` 像素无变化已还原。

## 2.8.0 · 断点续传（2026-12-20）

### 范围

- 一轮只做一件事：断线后从断点接着传。不碰加密、不碰接收策略、不改协议形状。
- 判据仍是「用户能感知到的行为」：断一次是否白传、下载目录里会不会出现半个文件、传了九成的大文件会不会被空间预检挡掉。

### 结论

- 断线不再白传：进度留在接收端，下载目录只出现完整文件，续传身份四项缺一不可。
- 元素 **38126 / 覆盖 38126 = 100%**、文字 31230、可点件 6896、**396 次采样 / 27 组**（新增 `settings-resume` 8 次、`dlg-resume-clear` 4 次）。
- 新增 WA-48（断线整份重传 + 预检挡自己）并置 fixed。

### 接口与语义

- 进度：`<接收目录>/.wisp-resume/` 下 `<key>.part` + `index.json` 账本（name / size / bytes / updatedAt / peerAlias）；`commit()` 用 rename 落地，失败退 copy + delete。
- 身份：`keyFor = sha256("wisp-resume-v1\npeer\nname\nsize\nmtime")[:32]`；`peer` 取发送方 `fingerprint`（证书 SHA-256），空则 `alias@ip`。四项缺一不可。
- 协议：prepare 应答加 `resumeOffsets: {fileId: bytes}`；upload 加 `?offset=`；文件条目加 `mtime`。既有 `files: {fileId: token}` 形状不动。
- 裁决：offset ≠ 盘上实长 → **409** `resume mismatch` + `offset`；长度不够 → **400** + `offset`（残片保留）；超量 → 400（丢弃）；校验失败 → **422**（丢弃）。
- 兼容：老发送端不带 offset → 接收端 `FileMode.write` 截断重来；老接收端忽略未知 query；对方不声明 `resumeOffsets` 时发送端一律不带 offset。
- 空间：507 改判 `sum(size - offset)`。
- 校验：续传前先把已有 `.part` 顺序读一遍灌进哈希器，sha256 覆盖整份内容。
- 生命周期：启动 `attach` + `gc(7 天)` + 清孤儿 `.part`；对端取消即清该会话全部残片。

### 控制组

- `test/resume_transfer_test.dart` **7 条**：身份四项敏感性（含 mtime 变即换身份）；账本 record / lookup / commit / discard 与 `store.bytes`；过期 GC + 孤儿 `.part` 清理；真链路 400 KB 推一半断开 → 400、下载目录无半截、第二次 prepare 拿到 offset、`uploadAll` 完成、两端 `resumedBytes` 一致、落盘逐字节相同；同大小改内容 + mtime → 不许续；老客户端整传且 `resumedBytes == 0`；取消后缓存归零且再 prepare 无续传位置。

### 复验记录（2.8.0）

- `flutter analyze lib test` No issues found。
- 探针 **27 组全过**、396 次采样、2 分 28 秒；`ISSUE|` 零条；`EXEMPT|J4-gapZero` 556 / `J13-decoIcon` 430 / `J13-decoGraphic` 32 / `J2-tapSmall` 256；`scene-empty / probe-miss / scene-failed` 全零；`ORPHAN` 0；`clipHard` 恒 0；对比度 44/44。
- 新场景：`settings-resume`（条件行）× 8 次采样、`dlg-resume-clear` × 4 次，四档均 `LAYER|dialog=2`，无截断、无小热区。
- 元素覆盖 **38126/38126 = 100%**（比 2.7.0 多 1198）。
- golden 重录 1 张：`15-release-notes`（149,435 → 144,389 B，图内「共 97 个版本，当前 v2.8.0」）；四张设置页基线零位移（条件行在测试环境里不出现，口径未变）。

### 变更记录（2.8.0）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-20 | Wisp 2.8.0 断点续传轮 | 新增 WA-48 并置 fixed；新增 `lib/services/resume_store.dart`、`test/resume_transfer_test.dart`（7）；改 `transfer.dart` / `receiver_service.dart` / `sender_service.dart` / `app_state.dart` / `settings_page.dart` / `transfer_page.dart`；探针新增 `settings-resume`、`dlg-resume-clear` 两场景；README §八 新增第 3 条并顺延原 3–6；版本号进位到 2.8.0 |
| 2026-12-20 | 同轮 | 全量 `flutter test` **614 过 / 0 败**（2.7.0 的 607 + 7）；goldens 仅 `15-release-notes` 重录 |

## 2.9.0 · 继续传输（2026-12-20）

### 范围

断在半路的出站记录，用户这一侧只有一个入口：文件页记录动作里的「继续传输」；批次里个别文件断掉时，失败会话的文件列表给未完成的行一个「重发这个」。另外把「能续多少」提前到推之前说清（`resumableBytes`），并把整批续传放进 CI 门禁。

### 结论

- 入口判定四条缺一不可：出站、`success == false`、源文件仍在、对端在线（记录 IP 优先，别名兜底）。缺一条不显示该行——不给点了没反应的菜单。
- 「继续传输」= `openChat` 切到该对端会话 + `sendTo(device, filesFromRecord(record))`，走的是同一条 prepare-upload，对端在应答里给 `resumeOffsets`，已收字节不重传。
- 「再次发送」保留原分工（放回待发清单，供换设备 / 改清单）；两者共用 `filesFromRecord`，文件名取记录里那份（保留「根目录/相对路径」层级）。
- 单文件「重发这个」不需要协议扩展：只推这一个文件，新起一条发送会话；已完成的文件接收端本来就回「收齐了」。

### 接口与语义

- `AppState.canContinueRecord(record)` / `deviceForRecord(record)` / `filesFromRecord(record)` / `continueRecord(record)`；`continueRecord` 在对端不在或源文件不在时返回可照做的文案且**不建会话**。
- `TransferSession.resumableBytes`：prepare 应答里 `resumeOffsets` 求和（计划值）。界面顺序：未推 → 「对方已留着 X，这次从断点接着传」；推起来 → 「已续传 X，这部分没有重传」，两者不并存。
- `TransferPage._resendOne`：失败出站会话里未完成（`sent < size` 且有 `path`）的行带「重发这个」，对端不在时给提示不建会话。

### 控制组

- `test/continue_transfer_test.dart` **13 条**：判定六条（可续 / 已成功不续 / 对端离线不续 / IP 变别名对上仍算 / 源文件全无 / 入站永不续）；还原两条（名字保层级 + 大小现读 + mtime > 0；只剩一个文件照样发）；行为两条（对端不在、源文件被移走时都不建会话）；菜单三条（失败 + 在线有该行且文案指向对端 / 成功记录没有 / 对端离线没有）。
- `test/resume_transfer_test.dart` 新增「整批续传」1 条：真接收端 + 三文件，第一个推 400 KB 后断开；第二次整批重推，断言只有 `f0` 命中 `resumeOffsets`、`resumableBytes == resumedBytes`、其余两份整份送达、三个文件逐字节一致、两端 `resumedBytes` 相同。

### 复验记录（2.9.0）

- `flutter analyze lib test` No issues found。
- 探针 **27 组全过**、400 次采样、3 分 53 秒；`ISSUE|` 零条；`EXEMPT|J4-gapZero` 564 / `J13-decoIcon` 430 / `J13-decoGraphic` 32 / `J2-tapSmall` 256；`scene-empty / probe-miss / scene-failed` 全零；`ORPHAN` 0；`clipHard` 恒 0；`TRUNC` 574 条全 `ellipsis`；对比度 44/44。
- 新场景：`sheet-history-continue`（条件行「继续传输」）× 4 次采样，四档 `LAYER|sheet=1`、元素 88、无截断、无小热区；豁免只落在「整宽列表行相邻 0 间距」同族。
- 元素覆盖 **38550/38550 = 100%**（比 2.8.0 多 424）。
- golden 重录 1 张：`15-release-notes`（144,389 → 157,573 B，图内「共 98 个版本，当前 v2.9.0」）；其余 27 张零位移。

### 变更记录（2.9.0）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-20 | Wisp 2.9.0 继续传输轮 | 新增 WA-49 并置 fixed；新增 `test/continue_transfer_test.dart`（13）；改 `app_state.dart`（`filesFromRecord` / `deviceForRecord` / `canContinueRecord` / `continueRecord`）、`transfer.dart`（`resumableBytes`）、`history_page.dart`（记录动作首项）、`transfer_page.dart`（计划值一行 + 「重发这个」）、`resume_transfer_test.dart`（+1）；探针新增 `sheet-history-continue` 场景；README §八第 3 条补入口与单文件出口；版本号进位到 2.9.0 |
| 2026-12-20 | 同轮 | 全量 `flutter test` **628 过 / 0 败**（2.8.0 的 614 + 14）；goldens 仅 `15-release-notes` 重录；真实跨机续传仍未跑（实机测试按用户要求搁置） |

## 2.10.0 · 入站验签与接收弹层身份一行（2026-12-20）

### 范围

接收方向的设备身份：收到 prepare 后回连核对发送方证书（`mismatch` 拒、其余三态放行并如实标注），入站也进 TOFU 固定表，接收弹层多一行身份结论。不改协议字段、不加客户端证书，也不动发送侧既有校验。

### 结论

- **回连核对**：`GET https://<ip>:<port>/api/localsend/v2/info`，取握手证书的 SHA-256 与对方声明的 `fingerprint` 比对；`mismatch` 回 403 `identity mismatch` 且不建会话，`unreachable` / `unchecked` 照收但结论进弹层。
- **缓存只缓存结论**：键「地址|端口|声明指纹」，TTL 5 分钟；只存 `verified` / `mismatch`。`unreachable` 是瞬时态（防火墙只放进了入站），不缓存。
- **入站 TOFU**：`ReceiverService.onTrustCheck` 与发送侧共用 `PeerTrust.check` 与同一张固定表；`changed` 强制回落询问，用户点「接收」后 `AppState.acceptIncoming` 才写表，被拒的不写。
- **界面**：弹层身份行三态互斥，`changed` 用警示色块并写清两次指纹前 8 位；`changed` 不与「已核对」同屏。

### 接口与语义

- `InboundIdentity`（`verdict` / `basis` / `declared` / `actual`，`allowsTransfer`、`badge`、`summary`）；`InboundIdentityProbe.verify(WispDevice)`；`IdentityCache.check(sender, probe)`。
- `IncomingRequest.identity` / `.trust` / `.identityChanged`；`ReceiverService(identityProbe:, onTrustCheck:)`。
- 判定口径：`allowsTransfer = verdict != mismatch`；`unchecked` 的三种根因分开写（明文 / 非指纹形状 / 地址不可回连）。

### 控制组

- `test/inbound_identity_test.dart` **7 条**：真 TLS 服务端五条（一致 / 不一致 / 连不上 / 明文与随机串与 0.0.0.0 / 缓存命中与不缓存）+ 接收端整路径两条（冒充 403 且无会话；未核对照收并把结论带进弹层）。
- `test/incoming_sheet_test.dart` **+3 条**：核对通过 / 没能核对（接收按钮仍可用）/ 换了证书（警示块 + 两次指纹，且不出现「已核对」）。

### 复验记录（2.10.0）

- `flutter analyze lib test` No issues found。
- 探针 27 组、400 次采样；`ISSUE|` 零条；`J2-tapSmall` 0、小字 0、`clipHard` 0、`orphan` 0；`TRUNC` 574 条全 `ellipsis`；对比度 44/44。
- 元素覆盖 **38560/38560 = 100%**（比 2.9.0 多 10，全部来自弹层身份行）。
- golden 重录 2 张：`24-incoming-460`（52,410 → 55,226 B）、`15-release-notes`（157,573 → 154,845 B，图内「共 99 个版本，当前 v2.10.0」）；其余零位移。

### 变更记录（2.10.0）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-20 | Wisp 2.10.0 入站验签轮 | 新增 WA-50 并置 fixed；新增 `lib/services/inbound_identity.dart`、`test/inbound_identity_test.dart`（7）；改 `receiver_service.dart`（核对接线 + 入站 TOFU + 403 identity mismatch）、`app_state.dart`（`onTrustCheck` + 接收后固定）、`home_shell.dart`（身份一行）、`incoming_sheet_test.dart`（+3）；README §八第 2 条把「接收端无法验证发送方」改写成回连核对与残余风险；版本号进位到 2.10.0 |
| 2026-12-20 | 同轮 | 全量 `flutter test` **638 过 / 0 败**（2.9.0 的 628 + 10）；goldens 重录 2 张；真实跨机入站验收仍未跑（实机测试按用户要求搁置），以真 TLS 服务端用例替代，不声称已实机验收 |
## 2.11.0 · 镜像入口收成下拉并带实测延迟（2026-12-21）

### 范围

「检查更新」弹层的下载入口区：把官方源 + 三个加速镜像的常驻链接列收成一个「下载源」下拉，打开弹层时自动测一遍各线路延迟并显示，出口跟所选线路走。

### 结论

- **一个入口区**：删掉 `_downloadSection`（4 行 ListTile + `_fallbackEntries`），改成一行「下载源」下拉 + 一个「下载页」按钮。三种状态（有新版本 / 已是最新 / 检查失败）都显示，兜底出口不再依赖检查成功。
- **测速口径**：弹层打开时并行探每条线路，对发布清单发 `Range: bytes=0-0`，`request.close()` 返回即停表（只量首包），随即 `close(force: true)`，不读正文；超时 2.5 秒；结论缓存 5 分钟，`force` 可重测。
- **四态如实写**：`ok` → 毫秒；`timeout` → 超时；`failed` → 连不上；没轮到 → 测速中。不写 0 ms。
- **数字不参与选源**：默认官方直连，镜像只在用户主动选了之后先走、失败退回官方；测速不改变校验链（下载完照样比 sha256）。
- **出口跟随所选**：`下载页` 用所选线路的地址打开，镜像打不开退回官方，并提示第三方与 IP 可见。

### 接口与语义

- `WispSourceProbe.measure({force, sources})` / `measureOne(option)` / `last` / `isFresh` / `forget()`；`WispSourceSpeed(prefix, verdict, [ms])`、`WispSpeedVerdict { pending, ok, timeout, failed }`、`label` / `isOk`。
- `UpdateSheet(speeds:)`：注入结论（测试与基准图），非空时不发真实请求、也不给「重测」。
- 缓存只留一份，键是前缀（官方为 null）；换网络后不自动重测，由「重测」显式触发。

### 控制组

- `test/update_speed_test.dart` **5 条**：结论写法 2（四态文字、只有 ok 算测通）；真链路 3（本地服务端首包计时 + 结论进缓存后不重复敲、`force` 真的再敲一次、端口关门落到「连不上」且不写 ms）。
- `test/update_sheet_test.dart` **11 条**（10 + 1）：新增「没测到结论时写测速中」；改「发现新版本」为断言旧镜像链接彻底消失、下拉与出口在位；「下载源下拉」加数字断言（96 ms / 138 ms / 超时 / 连不上）；「已是最新」「检查失败」断言出口仍在。

### 复验记录（2.11.0）

- `flutter analyze lib test` No issues found。
- 探针 27 组 / 400 次采样；`ISSUE|` 零条；`tapSmall` 0、小字 0、`clipHard` 0、`orphan` 0；`TRUNC` 574 条全 `ellipsis`；对比度 44/44。
- 元素覆盖 **38592/38592 = 100%**（更新弹层四档各 +5，更新日志两档各 +5）。
- golden 重录 2 张：`16-update-sheet`（布局重排）、`15-release-notes`（146,857 B，图内「共 100 个版本，当前 v2.11.0」）。

### 变更记录（2.11.0）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-21 | Wisp 2.11.0 镜像下拉轮 | 新增 WA-51 并置 fixed；新增 `test/update_speed_test.dart`（5）；改 `lib/services/update_service.dart`（`WispSourceSpeed`/`WispSpeedVerdict`/`WispSourceProbe`）、`lib/ui/widgets/update_sheet.dart`（下拉带延迟、出口跟随所选、删除常驻镜像列与兜底清单）、`test/update_sheet_test.dart`（+1 并改写四处断言）；README §更新把「列出全部镜像入口」改写成下拉 + 测速 + 不参与选源；版本号进位到 2.11.0 |
| 2026-12-21 | 同轮 | 全量 `flutter test` **644 过 / 0 败**（2.10.0 的 638 + 6）；goldens 重录 2 张；真实网络下的镜像测速未在实机逐条核（实机测试按用户要求搁置），以本地真服务端用例替代，不声称已实机验收 |

## 2.12.0 · 主壳全局勘误：去冗余头像、列宽对齐、自绘标题栏（2026-12-23）

### 范围

四张主界面截图指出的三处全局外壳问题，按「一个产品一套几何」收口，而不是逐页补：① 图标轨顶部黑色「W」品牌圆标与下方灰色「M」个人头像都是死位置；② 各页侧栏 / 列宽各写一套，会话与联系人列表宽度不一致；③ Windows 原生标题栏跟随 OS 深浅主题，应用内切明暗主题时标题条与界面割裂。

### 结论

- **删两个冗余位**：导航轨顶部 `_RailMark('W')` 黑圆标与 `_RailAvatar` 灰底首字母圆（点击走 `onProfile`）整体移除；个人头像本就和沉底的「设置」导航项重复，品牌位挪到自绘标题条左侧。轨内只剩会话 / 联系人 / 文件 / 设置四项，清掉常量 `kRailLogo` / `kRailAvatar` 与两个旧图标族死常量。
- **列宽收成全局令牌**：`responsive.dart` 新增 `kReadingContentWidth = 760`（阅读型正文列）；会话 / 联系人两张列表统一 337 贴 54 轨；文件、设置、资料卡正文列统一收 760，不再每页各写 760 / 860 / 980。外壳判定把联系人页并入列表型 fullBleed（`_index == 0 || _index == 1`），列表贴轨左缘；阅读型页（文件 / 设置）仍走 980 居中外框。
- **自绘标题栏（Windows）**：新增 `WispTitleBar`，高 32，左 12 边距放 16px 应用图标 + 「Wisp」，Expanded 拖曳区（`onPanStart` → `windowStartDrag` 发 `WM_NCLBUTTONDOWN / HTCAPTION`，双击切最大化），右三钮 46×32（最小化 / 最大化·还原 / 关闭），关闭钮悬停翻红底白字。原生层 `OnCreate` 去掉 `WS_CAPTION`（保留 thickframe / sysmenu / min / max），通道 `wisp/desktop` 增 `windowMinimize / windowToggleMaximize / windowClose / windowStartDrag / windowMaximized` 五分支；`WM_SIZE` 在最大化态变化时回推 `onWindowMaximized` 事件。macOS / Linux 保留系统原生标题栏，组件在非 Windows 平台 `SizedBox.shrink()` 不占高度。

### 接口与语义

- `DesktopService.minimizeWindow / toggleMaximizeWindow / closeWindow / startDragWindow()`；`AppState.windowMaximized` + `onWindowMaximized` 事件（去重后 notify）。
- `WispTitleBar.kTitleBarHeight = 32`；`kReadingContentWidth = 760`；列表宽沿用 `AntMetrics.chatList = 337`，轨宽沿用 `AntMetrics.rail = 54`。
- 标题栏颜色只取 `chrome / line / secondaryText / hover / dangerOf / onAccent` 既有令牌，不新增主色。

### 控制组

- `test/design_parity_test.dart` +1 条：1440 下断言标题栏满宽 32、联系人列表 337 贴轨（left = 54、top = 32）、轨内只有会话 / 联系人 / 文件 / 设置四个导航 tooltip；既有轨高断言改扣标题栏 32。
- `test/macos_channel_parity_test.dart`：五个窗口控制方法列入 `windowsOnly` 豁免（自绘标题栏仅 Windows），带理由留痕。
- `contacts_page.dart` 列表列加 `ValueKey('contacts-list')` 供几何断言。

### 复验记录（2.12.0）

- `flutter analyze lib test` No issues found。
- 探针 27 组 / 400 次采样；`ISSUE|` 零条；`orphan` 0、`clipHard` 0、`tapSmall` 0；`TRUNC` 574 条全 `ellipsis`；对比度 44/44；元素覆盖 **38794/38794 = 100%**（标题条三钮 + 图标 + 标签进壳层场景，净增 202）。
- golden 重录 12 张：`14-min-window`、`15-release-notes`（图内「共 101 个版本，当前 v2.12.0」）、`19-shell-three-column`、`20-shell-three-column-dark`、`24-incoming-460`、`30-settings-desktop`、`31-search-hit-list`、`32-search-hit-chat`、`33-search-jump-1440`、`34-recent-search-1440`、`35-attachment-actions-1440`、`36-attachment-actions-900`。
- 全量 `flutter test --exclude-tags golden` **609 过 / 0 败**（上轮 608 + 1 条几何用例）；golden 套件 36 过。
- Windows debug 构建编译链接通过（`build\windows\x64\runner\Debug\wisp.exe`）；原生去 caption 后的缩放边框 / Aero snap / 三钮悬停 / 拖曳与双击最大化等真机表现未实机核（实机测试按用户要求搁置），不声称已实机验收。

### 变更记录（2.12.0）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-23 | Wisp 2.12.0 主壳勘误轮 | 删轨顶 W 圆标与 M 头像（`wisp_bottom_nav.dart` 去回调 / 常量 / 两类）；`responsive.dart` 增 `kReadingContentWidth`；`home_shell.dart` 联系人并入 fullBleed、body 包 `WispTitleBar`；`history / settings / contacts` 三页正文列改用 760 令牌；新增 `wisp_title_bar.dart`；`desktop_service.dart` 增五方法、`app_state.dart` 增最大化态；`flutter_window.cpp / .h` 去 `WS_CAPTION` + 五通道分支 + `WM_SIZE` 回推；版本号进位到 2.12.0 |
| 2026-12-23 | 同轮 | 全量非 golden **609 过 / 0 败**；goldens 重录 12 张；macOS/Linux 保留原生标题栏；真机标题条交互与明暗两态未实机取证（实机测试搁置），以几何用例与 golden 明暗壳图替代 |
| 2026-12-23 | Wisp 2.12.0 发包 | `update.json` 升到 2.12.0（notes + 四平台地址）；CI 质量门首轮挂在两条 1440 几何用例——标题栏仅 Windows 渲染，ubuntu runner 上收缩成 0 高，导航轨/列表高度少 32px；用例显式注入 windows 平台后通过。CI 四平台构建全绿，`update.json`（带四平台 sha256）随 Release 发布；macOS 首轮被 runner 取消，重跑成功。发布物：`wisp-windows-x64-2.12.0-setup.exe / .msi / .zip`、`wisp-macos-2.12.0.dmg / .zip`、`wisp-linux-x64-2.12.0.AppImage / .deb / .rpm / .tar.gz`、`wisp-android-2.12.0.apk` |

## 2.12.1 · 主壳勘误：轨内容边界线、设置贴轨、标题栏去系统窄带（2026-12-23）

### 范围

2.12.0 自绘标题栏与列宽收口后，用户三张截图指出三处仍未对齐的主壳问题，本轮一次修完：① 文件页导航轨与内容区同为浅底，没有白色列表列隔开，轨与内容糊成一片、层次混乱；② 设置页分类栏脱离导航轨，与会话/联系人列表的左缘不齐；③ Windows 还原态标题栏上方露出一条系统框色窄带，与应用内标题条颜色不一致。

### 结论

- **轨右缘发丝线**：`wisp_bottom_nav.dart` 的 `WispNavRail` 外层由纯 `color: chrome` 改为 `BoxDecoration(color: chrome, border: Border(right: BorderSide(line)))`。浅色下 `chrome == bg == #FAFAFA`，无白列表列的页面（文件）色差分不出边界；这条 1px 线照原型 `.rail` 的 `border-right`，对四页统一生效，不改任何卡片底色。
- **设置分类栏贴轨**：`home_shell.dart` 增 `settingsPage = _index == 3`、`fullBleed = listPage || settingsPage`，设置页不再套 980 居中外框，分类栏与 54 轨贴齐；文件页（index 2）仍是阅读型正文列，在 980 框内居中收 760。`settings_page.dart` 宽屏 sider 容器加 `ValueKey('settings-sider')` 供几何断言。
- **原生去顶部窄带（Windows）**：`flutter_window.cpp` 补 `WM_NCCALCSIZE`（`wParam=TRUE` 时先取默认结果，非最大化把 `rgrc[0]` 置整窗矩形，返回 `default_result | WVR_REDRAW`；最大化态保留系统边距）与 `WM_NCHITTEST`（非最大化按窗口矩形四周 `max(SM_CXFRAME+SM_CXPADDEDBORDER, ScaleFor(8))` 返回八个边缘缩放命中；最大化态不返回边缘热区；标题带拖曳仍走 Dart 通道 `WM_NCLBUTTONDOWN / HTCAPTION`）。macOS / Linux 仍保留系统原生标题栏。

### 接口与语义

- 无新增 Dart 公开方法；`settings-sider`、`nav-rail` 为纯测试锚点 Key。
- 边界线只取既有 `line` 令牌，不新增色值；边缘缩放热区宽度 = 框架度量与 `ScaleFor(8)` 取大者。

### 控制组

- `test/design_parity_test.dart` +1 条：1440 宽窗注入 windows，点「设置」后断言 `settings-sider` 的 `left ≈ AntMetrics.rail(54)`、`width ≈ AntMetrics.settingsRail(200)`，与会话/联系人列表同一左缘。
- 既有壳层 golden 10 张因轨右缘发丝线重录（`14-min-window`、`19-shell-three-column`、`20-shell-three-column-dark`、`24-incoming-460`、`31-search-hit-list`、`32-search-hit-chat`、`33-search-jump-1440`、`34-recent-search-1440`、`35-attachment-actions-1440`、`36-attachment-actions-900`）；`30-settings-desktop` standalone 无轨，未变；`15-release-notes` 随版本号与条目数重录（图内「共 102 个版本，当前 v2.12.1」）。

### 复验记录（2.12.1）

- `flutter analyze lib test` No issues found。
- 全量 `flutter test --exclude-tags golden` **610 过 / 0 败**（2.12.0 的 609 + 1 条设置贴轨几何用例）；golden 套件 **28 过**。
- 原生 `WM_NCCALCSIZE` / `WM_NCHITTEST` 改动本机无 MSVC，未编译链接；CI Windows 构建在 MSVC 下编译链接通过（5m0s），缩放边框、Aero snap、边缘拖曳、双击最大化、最小化还原在真机的表现仍待官方打包产物装机复核，不声称已实机验收。

### 变更记录（2.12.1）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-23 | Wisp 2.12.1 主壳勘误轮 | `wisp_bottom_nav.dart` 轨右缘补 line 发丝线；`home_shell.dart` 设置并入 fullBleed 贴轨；`settings_page.dart` sider 加 Key；`flutter_window.cpp` 补 NCCALCSIZE + NCHITTEST；`design_parity_test.dart` +1 几何用例；版本号进位到 2.12.1+101，`release_notes.dart` / `update.json` 同步；WA-09 置 fixed |
| 2026-12-23 | 同轮 | 非 golden **610 过 / 0 败**；golden 重录 11 张（含 15-release-notes）；原生窗口行为待 CI 包装机复核，本机 GUI 通道不可用，未取真机截图 |
| 2026-12-23 | Wisp 2.12.1 发包 | CI 运行 51381049722：质量门 analyze + 610 非 golden 测试通过；windows/linux/android 构建一次成功，macOS 前两次在运行器分配阶段被取消（未进编译、runnerName 为空，非代码问题），第三次分到运行器后编译、zip、dmg、上传全成功；Release `v2.12.1` 发布，11 个产物 + `update.json`（四平台 sha256 由 CI 算入）；Windows setup.exe 下载后逐字节复核 sha256 与清单一致。产物：`wisp-windows-x64-2.12.1-setup.exe / .msi / .zip`、`wisp-macos-2.12.1.dmg / .zip`、`wisp-linux-x64-2.12.1.AppImage / .deb / .rpm / .tar.gz`、`wisp-android-2.12.1.apk` |

## 2.12.2 · 主壳几何错位根治：NCCALCSIZE 客户区不再用陈旧外框快照覆写（2026-12-24）

### 范围

2.12.1 装机后真机主壳错位：导航轨、会话列、自绘标题栏被挤出窗外，只露右侧空态。2.12.1 轮补的 NCCALCSIZE 块是在根因未明时引入的，本轮先 A/B 定位再从原生层根治。

### 结论

- **根因**：`windows/runner/flutter_window.cpp` 的 `WM_NCCALCSIZE` 覆写先 `DefWindowProc` 算客户区，再用 `GetWindowRect` 快照覆写 `params->rgrc[0]`；快照是上一次的陈旧外框，客户区被钉在初始尺寸。窗口按记忆位置还原或缩放后，表面比新外框还宽，左侧轨与会话列被裁出窗外。A/B 把该块整体交还默认处理后，外框、客户区、子视图吻合，由此确认是 NCCALCSIZE 覆写本身，而非记忆位置、启动顺序或 Dart 侧。
- **修法**：最大化态交还 `DefWindowProc`；正常态先存入口 `rgrc[0]`（本次提议外框），`DefWindowProc` 走完非客户区计算，再把 `rgrc[0]` 设回该提议外框，返回 `WVR_REDRAW`。把 `rgrc[2]`（内嵌客户区）覆写已实测同样不行，不作方案。根因未明时加的延后放置、显式 RelayoutChildContent、自定义消息、诊断日志全部还原，只留这一块修正。

### 接口与语义

- 无新增 Dart 公开接口；原生仅改 NCCALCSIZE 一块，NCHITTEST 边缘缩放与拖曳维持 2.12.1 口径。

### 复验记录（2.12.2）

- `flutter analyze lib test` No issues found；非 golden **610 过 / 0 败**；golden 套件 **28 过**；WCAG AA 对比度门 **44/44**。
- 真机（7B54，200% 缩放、DPI 192）官方 CLI release 产物装机 2.12.2+102：记忆还原 Outer == Client == 子视图；最大化 3864×2184 / 客户区 3840×2160（系统任务栏边距）；还原 1800×1200；手动缩放 1100×700 Outer == Client。DPI 感知物理截屏三栏完整：标题栏图标 + 三钮、导航轨、会话列、右侧空态齐全。
- CI 运行 51494098350：质量门通过；macOS 首次在运行器分配阶段被取消（runnerName 为空，非代码问题），重跑后分到运行器编译、打包、上传全成功；Release `v2.12.2` 发布，11 个产物 + `update.json`（四平台 sha256 由 CI 算入）；Windows setup.exe 下载逐字节复核 sha256 与清单一致。

### 变更记录（2.12.2）

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-24 | Wisp 2.12.2 主壳错位根治 | `flutter_window.cpp` NCCALCSIZE 块修正：正常态客户区铺回本次提议外框、最大化交还系统；版本号进位到 2.12.2+102，`release_notes.dart` / `update.json` 同步；前期探索改动全部还原 |
| 2026-12-24 | 同轮 | 非 golden 610 过、golden 28 过、对比度 44/44；官方 CLI release 装机真机几何复测三栏完整；CI 四平台产物与清单 sha256 复核一致 |

## 静态契约体检接入 Wisp（2026-12-21，工具轮，不发版）

### 范围

把 UFA 第十八把（`ui-feature-audit` v1.58.3 的 `scripts/contract-probe.py`）的思路接到 Wisp：判据本体只认 Python + JS/HTML/CSS，直接套到 Flutter 项目会让六项全部打「未校验」再退 0——那是假绿。所以按 Dart 形态重写四条判据落在项目侧，判据口径（求差、三级分档、例外留痕）不加不减。

### 结论

- **C1 路径契约（P0）**：客户端引用的 `WispProtocol.*Path` 与接收端 `switch` 的 `case` 求差。当前 5 条路径两端齐。
- **C2 元素契约（P0）**：用例 `find.byKey` 里的字面量 Key 必须在 lib 或同一批用例的夹具里存在；`ValueKey<String>('history-word-$word')` 这种插值按前缀认。
- **C3 临时件配对（P0）**：按函数作用域计 `createTemp`/`openWrite` 与 `delete`/`rename`，创建多于清理就报。当前零命中。
- **C4 吞错（P1/P2）**：`catch {}` 空块看 `try` 体里有没有写盘/改名/起进程定级；`// noqa: SWALLOW <理由>` 写在块内即可豁免。落地时命中两处真留痕缺口（`resume_store._writeIndex`、`update_installer._openPath`），补标记后归零。
- **C5 语法**：不重复实现，`--analyze` 转给 `flutter analyze`。
- 判据文件 `tools/check_contract.py`、口径 `contract-probe.json`、可选钩子 `tools/pre-commit`（`git config core.hooksPath tools` 才生效，未擅自改仓库配置）。

### 控制组

- `python tools/check_contract.py --self-test`：临时目录造四类缺陷，断言 path/key/tmp/swallow 各会红，且「已声明 SWALLOW」「已配对的临时件」「存在的 Key」三种干净样本不红。
- `python tools/check_contract.py` 与本仓实跑：P0 0 / P1 2 → 补两处 `noqa: SWALLOW` → P0 0 / P1 0 / P2 59；`--analyze` 同批通过。
- 三次误报都在自检与实跑里暴露并修掉：注释里写的 `Key('index-bar')` 被当成引用、`ValueKey<String>(...)` 泛型形态没匹配、插值 Key 全被当成缺失。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-21 | 静态契约体检接入 | 新增 `tools/check_contract.py`（四条判据 + `--self-test` + `--analyze`）、`contract-probe.json`、`tools/pre-commit`；`resume_store.dart` / `update_installer.dart` 两处既有吞错补 `noqa: SWALLOW` 留痕（只改注释，无行为变化）；README §七 增一节 |
| 2026-12-21 | 同轮 | 不发版：门禁工具不属于产品行为；全量 `flutter test` 未重跑（仅注释变更），以 `flutter analyze` 覆盖 |

## 静态契约体检瘦身：判据搬回技能，项目只留薄壳（2026-12-21，工具轮，不发版）

### 范围

上一轮的接入把四条判据的**实现**写在了项目里（`tools/check_contract.py`）。这与「判据只此一份」冲突：
判据一旦在项目里有副本，技能升版后项目那份不会跟，两边的红绿从此不可比。本轮把实现搬进 UFA 技能
（`scripts/contract-probe-dart.py`，作为第十八把的 Dart / Flutter 后端，不开新编号），项目侧只留
仓库根的 `contract-probe.json`（口径）与 `tools/audit.py`（转发参数的薄壳）。

### 结论

- 删掉 `tools/check_contract.py`（判据副本）；新增 `tools/audit.py`，只做三件事：找真身（`UFA_CONTRACT_PROBE`
  → 口径里的 `probe` → 本机技能目录）、转发 `--config/--root` 与其余参数、**找不到就以 2 退出**。
- `contract-probe.json` 去掉自指条目（`exclude` 不再需要排掉自己那份判据），补 `lang: dart` 与
  `protocol_class`，口径本身不变。
- `tools/pre-commit` 改调 `tools/audit.py`，仍随版本库走、仍需 `git config core.hooksPath tools` 才生效。
- README §七改成「判据住技能、项目只留口径与薄壳」，把四条查法与 `noqa` 写法留在项目侧，判据细节指回技能。

### 控制组

- 换实现后读数必须一模一样，否则说明移植时口径动了：薄壳 `python tools/audit.py` 与真身直接跑
  `contract-probe-dart.py --config contract-probe.json` 都得到 P0 0 / P1 0 / P2 59，与旧实现同值。
- `python tools/audit.py --self-test` 跑的是技能里那份的自检：四类缺陷各会红，插值族、夹具门牌、
  注释里的同形文本、已声明 `SWALLOW` 四类干净样本都不红。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-21 | 判据移植轮 | 删 `tools/check_contract.py`；新增 `tools/audit.py`（薄壳）；改 `contract-probe.json`、`tools/pre-commit`、README §七；判据实现移入 `ui-feature-audit/scripts/contract-probe-dart.py`，移植规程写入该技能 `references/contract-probe-porting.md` |
| 2026-12-21 | 同轮 | 不发版：门禁工具不属于产品行为；未改产品代码，不重跑全量用例；实测以薄壳与真身两条命令同值、自检通过为准 |

## 平台判定单源收口（2026-12-23，内部一致性轮，不发版）

### 范围

UI 层残留两处 `defaultTargetPlatform` 平台判定，与服务层 `DesktopService.platform`（读 dart:io）双源分叉；测试侧靠 flutter test 默认 `defaultTargetPlatform=android` 落手机档。本轮把 UI 门控收成单一源头、测试改服务层注入；不改产品行为、不改真机视觉口径。

### 结论

- `lib/ui/responsive.dart`：`isDesktopPlatform` 由 `defaultTargetPlatform == win/mac/linux` 改读 `DesktopService.platform != mobile`；删 foundation 导入，引 desktop_service。
- `lib/ui/pages/chat_page.dart`：右键菜单桌面/手机门控同切 `DesktopService.platform`；删 foundation 导入。
- 测试迁移：非 golden 10 文件 + `golden_test` / `shot_compare_test` / `release_notes_test` / `ui_audit_probe_test` 原靠 `debugDefaultTargetPlatformOverride` 或测试默认值落档，改 `DesktopService.debugSetDesktopPlatform(...)` 注入并在 tearDown / finally 复位 `null`；探针 420p 档注入 mobile、桌面档注入 windows。
- 度量审计（只审计不改值）：圆角 4 / 6 / 8 / 12 / 91 / 999 与字号 10 / 12 / 14 / 16 / 20 / 23 基本落在合同 ladder；离群字号 10.5（`contacts_page.dart:722`）、13（`messages_page.dart:1481`）与胶囊 `circular(91)`（与 999 同为全圆角、视觉等价）留台账观察，本轮不换字面量（零视觉 churn），不动规格值。

### 复验记录

- `flutter analyze lib test` No issues found。
- 契约探针 `python tools/audit.py`：P0 0 / P1 0（P2 67 卫生项，既有基线）。
- 探针普查 400 采样：`clipHard / tapSmall / fontSmall / centerOff / orphan / gapZero` 全 0，`trunc` 574（只统计），`unlabeled` 336，与基线同值。
- golden 套件 36 过；`15-release-notes` 背景滚动偏移重录一张（弹层主体像素未变，图内仍为「共 101 个版本，当前 v2.12.0」）。
- 非 golden 全量分 11 批跑：除 `discovery_pinning_test` 一条 30s 超时（独立重跑 +3 全过，判为环境抖动）外全绿。
- 真机表现未实机取证（实机验收按既定口径搁置）；本轮为内部一致性收口，真机视觉无变化。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-23 | 平台判定单源收口轮 | `responsive.dart` / `chat_page.dart` 门控切 `DesktopService.platform`；测试 14 文件改服务层注入；探针读数与 golden 复跑；不进位版本（无产品行为变更）；离群字号 10.5 / 13 与胶囊 91 留观察 |

## 2.12.2 后续 · 原生几何回归护栏与令牌离档复核（2026-12-24，内部一致性轮，不发版）

### 范围

回应「明显 UI 问题为什么门禁没发现」：先厘清现有门禁的真实覆盖边界，再把 2.12.2 修好的 NCCALCSIZE 几何形态钉成提交前回归断言；复核全站离档字号 / 圆角，区分合同 ladder 内与留观察项。

### 结论

- **漏检根因（有据）**：现有两层门禁都在 Dart VM 内——`windows_native_guard_test.dart` 把 `.cpp/.h` 当纯文本正则扫（const 正确性、默认 / 最小窗宽、头文件声明），不编译、不运行；`probe_geometry_test.dart` 与 golden 都在 flutter_test 假视口里量 widget 矩形 / 光栅化，不碰真实 HWND、外框、客户区。原生层没有运行时几何断言，CI 只过 C++ 编译链接、不起真实窗口。2.12.1 的 NCCALCSIZE 陈旧外框快照覆写属原生消息层语义，正落在这片空档里，当时只能靠装机人工看。
- **回归护栏**：`windows_native_guard_test.dart` 新增 NCCALCSIZE 块结构断言：最大化 `IsZoomed` 交还 `DefWindowProc`；正常态先存 `proposed_outer = params->rgrc[0]`，`DefWindowProc` 走完非客户区计算后回填；本支内禁止 `GetWindowRect(` 取值覆写 `rgrc[0]`；返回 `WVR_REDRAW`；`DefWindowProc` 共两处。变异自检：回插 `GetWindowRect` 快照覆写后该用例提交前即红，还原后通过。
- **离档复核（只审计不改值）**：合同字号 steps `[10,12,14,16,20,23]`、圆角 `{2,4,6,8,12,16,999}`。
  - 落档：字号 10 / 12 / 14 / 16 / 20 / 23；圆角 4 / 6 / 8 / 12 / 16 / 999。
  - 留观察（视觉等价或需对稿，本轮不换字面量、零视觉 churn）：字号 10.5（`contacts_page.dart:722` 索引条）、13（`messages_page.dart:1481` 最近搜索词）；圆角 91（`messages_page.dart:1370`、`chat_page.dart:2269/2271/2277`，与 999 同为全圆角）、14（`send_page.dart:517` 卡片，上轮台账漏列）。

### 复验记录

- `flutter analyze lib test` No issues；非 golden **611 过 / 0 败**（基线 610 + 新增护栏 1 条）；golden **28 过**；对比度 **44/44**。
- 本轮未改任何 `lib` 产品代码；原生 `.cpp/.h` 零改动（护栏为源码结构断言）。真机几何仍以 2.12.2 官方 CLI 装机验收为准。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-24 | 原生几何护栏轮 | `windows_native_guard_test.dart` +1 NCCALCSIZE 结构回归断言；离档字号 / 圆角复核入账（10.5 / 13 / 91 / 14 留观察）；不进位版本 |

## 2.12.2 后续 · 真实窗口几何 CI 门 + 离档令牌归并（2026-12-24，内部一致性轮，不发版）

### 范围

承接上轮护栏轮留观察项，两条线并行：① 补原生消息层盲区的自动门禁——起真实包后从外部量 Outer == Client == 子视图，不再只靠装机人工看；② 四个离档字号 / 圆角照合同 / 原型稿逐一定档收敛，保留项写明依据。

### 结论

**任务 A · 真实窗口几何门（外部观察者，产品原生代码零改动）**

- 既有 `wisp/desktop` 通道只吐 toast 矩形、不吐主窗 / 子视图；在 app 内加几何上报通道要改 C++ + Dart 服务面。改用外部 harness：`tools/window_geometry_check.py` 起真实进程，ctypes user32 从外部读 HWND 几何，参照仓库既有 `tools/verify_tray.py` 的 EnumWindows / Popen / SendMessage 模式。
- 读数口径：`GetWindowRect`=外框；`GetClientRect` + `ClientToScreen`=客户区；`GetWindow(hwnd, GW_CHILD)`=Flutter 子视图；boot 帧 + 两档 resize（2400×1500、2000×1300，均高于最小窗 900×600 避免被钳位）后各读一帧；三元组（原点 + 宽高）全等才 PASS。进程内设 per-monitor v2 DPI awareness，避免跨进程读数被 DPI 虚拟化 ÷2。找不到 exe 时兜底 `GEOMETRY|FAIL|无法启动...` 干净退出 1。
- CI 接入：`release.yml` 在 `Build (windows)` 后新增 `Geometry smoke (windows)` 步骤（`if: matrix.target == 'windows'`，pwsh，调 `python tools/window_geometry_check.py build/windows/x64/runner/Release/wisp.exe`）。NCCALCSIZE 客户区语义为 Windows 特有，macOS / Linux 无外框 / 客户区对比，不纳入。
- 本机实测：对已装官方产物 2.12.2+102（`C:\Program Files\Wisp\wisp.exe`）三帧 outer == client == child 全等，退出 0；缺失 exe 路径干净退出 1。CI hosted windows runner 为交互式会话（非 session 0 服务），可拉起 GUI 窗口；本仓 workflow 仅 tag / dispatch 触发，该步骤尚未在线上跑过，待下次 build / RC 在线复核。

**任务 B · 离档令牌归并（依据已取证，非就近取整）**

合同 `design/ant-contract.json`：字号 steps `[10,12,14,16,20,23]`；圆角 `{2,4,6,8,12,16,999}`；`radiusPill=999`、`radiusCard=12`。原型稿 `design/prototype/Wisp 主壳交互稿.html`：`.pill/.chip/.dchip` 用 `--r-pill:999px`，`--r-card:12px`；稿内无 A–Z 索引条、无最近搜索词行。

- **圆角 91 → 999（胶囊，4 处全圆角）**：`chat_page.dart` `_UnseenPill` 三处（2269 / 2271 / 2277，注释自述「胶囊而不是方牌」）、`messages_page.dart:1370` 未读徽标 `_UnreadDot`（高 14 / minWidth 14 / h-padding 3）。沿用仓库既有惯例写字面量 `BorderRadius.circular(999)`（settings / update_sheet / chat 2164 均为字面量 999，未用 radiusPill 常量）。
- **字号 13 → 12**：`messages_page.dart:1481` `_RecentWord` 最近搜索词行（secondaryText）。同页同类 secondaryText 兄弟行 `messages_page.dart:335`（排序）、`1306` 均为 12 / 16 / 12，13 是唯一离档；改 `fontSize: 12, height: 16/12`，行高固定 SizedBox 30，不影响布局。
- **圆角 14 → 12**：`send_page.dart:517` `_DraftList` 草稿列表卡（WispCard，内部分隔线 + 添加行）。结构与 settings_page 6 张分组列表卡同构（全部 `radius: 12`），原型 `--r-card:12px`、合同 radiusCard 12；改字面量 `radius: 12`（settings 同口径用字面量，未加 token 导入）。
- **字号 10.5 保留不改**：`contacts_page.dart:722` A–Z 索引条字母（tertiaryText，height 16/10.5）。探针 J1 把标签档 9.5–10.5 单列为合法档（`ui_audit_probe_test.dart:1615` 注释，DPP §7.4 正文下限 11，标签自成一档 9.5–10.5 入表即可不判红）；索引条被 `Key('index-bar')` 豁免；历史 WA-19 曾回归到 10 被判过小，2.5.28 复验改回 10.5 / 28×24；合同 / 原型均无索引条选择器，强压 10 或 12 属无依据就近取整。记为「标签档合法值，非离档正文」，不纳入正文字号 ladder。

### 复验记录

- `flutter analyze lib test` No issues found。
- 非 golden **611 过 / 0 败**；golden **28 过**；契约探针 `python tools/audit.py`：P0 0 / P1 0（P2 67 既有卫生基线）；`python tools/check_imports.py` 退出 0（14 处 Dart 导入启发式为既有基线）。
- golden 重录：13→12 使 `test/goldens/34-recent-search-1440.png` 栅格变化；先备份旧图至 `$env:TEMP\34-old.png`，单跑 `--update-goldens --plain-name` 生成后套件上下文差 0.02%（索引条 / 词字抗锯齿上下文差异），改为不带 plain-name 全量上下文 `--update-goldens` 重录，全量 28 绿，仅这一张图改动；肉眼比对新旧图词字略小，行位置 / 间距 / 其余界面零变化。
- 探针快照 `design/render-audit/2.5.27/ui-audit-probe.json` 提交前已 `git checkout` 还原。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-24 | 几何门 + 令牌归并轮 | 新增 `tools/window_geometry_check.py`；`release.yml` windows 矩阵加 Geometry smoke 步骤；`chat_page` 3 处 / `messages_page` 1 处 91→999；`messages_page:1481` 13→12；`send_page:517` 14→12；重录 `34-recent-search-1440.png`；`contacts_page:722` 10.5 保留（标签档）；不进位版本；CI 几何门待下次 build 线上复核 |

## 2.12.3 · 界面细节对齐标准档位 + 真实窗口几何自检（2026-12-24）

### 范围

承接上两轮（原生几何护栏、CI 几何门 + 离档令牌归并）落地代码，进位发版 2.12.3+103：把归并后的字号 / 圆角与新增的真实窗口几何自检随正式包发布；发版前全量门禁回归，tag 触发 CI 四平台构建并复核产物与清单。

### 结论

- **版本进位（patch，无新功能）**：`pubspec.yaml`、`lib/core/release_notes.dart`（`currentVersion` + 列表首条）、`update.json` 三处同步到 2.12.3；历史版本条目保留不动。
- **几何门线上复核成立**：CI hosted Windows runner 可拉起真实 GUI 窗口并从外部读到矩形；三帧（boot + 两档 resize）outer == client == child 全等，相等性断言通过。观察项：runner 桌面较小，两档 resize 被钳到同一尺寸（1044×788），尚未测到两次真实不同缩放；相等性断言不受影响，runner 侧档位是否需要调整留后续。
- **首次 CI 编码崩溃（已根治）**：几何读数本身通过，崩溃在最后一行打印中文 PASS 串时——runner Python 3.12.10 stdout 默认 cp1252，`UnicodeEncodeError: 'charmap' codec can't encode`，把脚本打成退出 1。修复：`window_geometry_check.py` 启动段对 stdout/stderr `reconfigure(encoding="utf-8", errors="replace")`（带 AttributeError/ValueError 兜底）；`release.yml` 几何步骤补 `env: PYTHONIOENCODING: utf-8` 双保险。本地强制 cp1252 下中文串可正常打印，对已装官方产物复跑三帧全等、退出 0。
- **macOS 分配取消**：首跑 macOS arm64 作业因容量约束排队 15 分钟被取消，Release 作业被跳过；`gh run rerun --failed` 重跑 macOS 成功后，Release 作业自动重跑并发版（与 2.12.2 同口径）。

### 复验记录

- 发版前：`flutter analyze lib test` 0 问题；非 golden **611 过**；golden **28 过**；更新日志单测 **6 过**；契约探针 P0 0 / P1 0（P2 67 既有基线）；`check_imports.py` 退出 0。
- 重录 `test/goldens/15-release-notes.png`：旧基准停在 102 版本 / v2.12.1，新版本下栅格差 12.87%；备份旧图至 TEMP 后全量上下文 `--update-goldens` 重录，新图为「共 104 个版本，当前 v2.12.3」、badge v2.12.3、两条新 bullet、下方 v2.12.2，其余界面零变化。
- CI 第二次运行 `51522908540`：Analyze & test、windows / linux / android / macOS 全部 success；Publish GitHub Release success。Release `v2.12.3` 含四平台产物 + `update.json`；清单 version 2.12.3、四平台下载地址与四枚 sha256 齐全。Windows 安装包下载后本地 SHA256 与清单 `f63be87a…d43d54a3` **MATCH**。
- 探针快照提交前已 `git checkout` 还原；工作树干净，无未推送提交。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-24 | 2.12.3 发版 | 提交 `1f42523`（版本进位）、`384b8b4`（update.json + 重录 15 基准图）、`1c366de`（几何门编码修复）；tag `v2.12.3` 指向 `1c366de`；四平台产物与清单 sha256 复核一致，Windows 包哈希 MATCH |

## 2.12.4 · 恢复 Windows 窗口外框圆角（2026-12-24）

### 范围

2.12.3 装机验收后用户指出：窗口外框圆角在出问题之前是有的，是后续界面改动过程中被改没的。根因定位到 `466e39f`（2.12.0 自绘标题栏）：`OnCreate` 移除 `WS_CAPTION` 后窗口变为非标准边框，DWM 不再按默认给外框切角；本次在主窗口上显式请求圆角偏好，恢复改自绘标题栏之前的外框形状。

### 结论

- **根因**：去 caption 的自绘标题栏改动后，窗口样式只剩 thickframe / sysmenu / min / max，DWM 对该非标准边框不再默认圆角；运行时读 `DWMWA_WINDOW_CORNER_PREFERENCE(33)` 回 `0`（default），浮窗外角呈直角。
- **修复**：`windows/runner/flutter_window.cpp` 主窗口 `OnCreate` 去 caption 之后，`DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE=33, DWMWCP_ROUND=2, 4)` 显式要求圆角；`dwmapi.lib` 已在 CMake 链接，无需新增库。最大化态 DWM 本身仍自动去圆角，行为不变。
- **护栏**：`windows_native_guard_test.dart` 补一条源码级断言，钉死自绘标题栏必须显式设圆角偏好，防止后续标题栏改动再次把圆角改没。
- **运行时取证**：在运行中的装机窗口上临时设 `DWMWCP_ROUND=2`，悬浮露出壁纸的窗口左上角外角回到圆弧（临时属性重启即失效，不影响装机产物）；本修复把同一设置固化进 `OnCreate`。
- **版本进位**：patch，无新功能；`pubspec.yaml`、`release_notes.dart`、`update.json` 三处同步 2.12.4+104。

### 复验记录

- 发版前：`flutter analyze lib test` 0 问题；非 golden **612 过**（含新增圆角护栏 1 条）；golden **28 过**；更新日志单测 **6 过**；契约探针 P0 0 / P1 0（P2 67 既有基线）；`check_imports.py` 退出 0。
- 重录 `test/goldens/15-release-notes.png`：新增 2.12.4 首条后栅格变化，备份旧图到 TEMP 后 `--update-goldens` 重录；新图「当前 v2.12.4」、badge v2.12.4、圆角恢复首条，下方 v2.12.3，其余界面零变化。
- 本地 `flutter build windows --release` 编译通过，runner 初始化正常（GDI+ 启动日志、进程响应）。
- 探针快照 `design/render-audit/2.5.27/ui-audit-probe.json` 提交前已 `git checkout` 还原。
- CI 运行 `51540162552`（tag v2.12.4）：质量门 ✓、linux/android/windows ✓（含 Windows 真实窗口几何 smoke）；macos 首跑被 runner 取消（环境性，与本次改动无关），重跑 ✓；Release 组装 ✓。
- 产物清单：`update.json` version 2.12.4，四平台下载地址 + 四枚 sha256 齐全；Windows `wisp-windows-x64-2.12.4-setup.exe` 本地算 SHA256 `998a4c06…f1c77`，与清单 MATCH。
- 装机官方 CLI 包后版本 `2.12.4+104`；对真实主窗口 HWND 读回 `DWMWA_WINDOW_CORNER_PREFERENCE(33)=2`（`DWMWCP_ROUND`），旧 2.12.3 同属性读回 `0`（default）。
- 取证限制：本代理会话取交互式桌面合成帧失败（屏幕截图与 `PrintWindow` 对 Impeller GPU 面均为黑帧，CU 设备工具本机不可用），四角圆弧的目视截图未能在本会话产出；以「属性读回=2 + 此前同机运行时置 2 已见圆弧 + CI 几何门通过」为佐证，四角圆弧目检留待用户从托盘唤出窗口后确认。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-24 | 2.12.4 圆角回归 | `flutter_window.cpp` OnCreate 显式 `DWMWCP_ROUND`；护栏测试补圆角偏好断言；版本/清单/基准图同步；本地 release 编译通过；CI 四平台 + Release 组装通过，Windows 安装包哈希 MATCH，装机读回圆角偏好=2 |

## 2.12.5 · 窗口可调尺寸、设置分组过滤导航、分隔线与卡片阴影归一（2026-12-24）

### 范围

2.12.4 装机后走查提出四类界面问题：①分隔线粗细不一、颜色深浅不一；②容器阴影有的有、有的没有；③窗口不能拖边调尺寸、只能最大化；④设置页摊成一长条，未按分组只显示当前内容。本轮逐项收口。

### 结论

- **窗口可调尺寸（根因）**：铺满客户区的 FLUTTERVIEW 子视图把系统命中测试收走，其原过程一律返回 HTCLIENT，顶层窗口自定义的四边/四角缩放热区永远收不到；样式本身带 `WS_THICKFRAME`、最小尺寸 900×600 已在。修复在 `win32_window.cpp` 的 `SetChildContent` 对子视图做窗口过程替换（`ChildViewProc`）：`WM_NCHITTEST` 先 `SendMessage` 顶层窗口判定，返回非 HTCLIENT 直接用，内部区域再退回引擎视图原过程；`Destroy` 还原原过程。最小尺寸沿用既有 900×600（两栏下限：导航轨 56 + 会话栏 280 + 聊天区 564），即 UI 不变形不错位的档位。
- **设置分组过滤导航**：右侧只渲染当前分组 `groups[active]`，点分类只 `setState` 切分组；删除长列表 scroll-spy（跟随滚动高亮、Timer、分组键列表）。窄档横条与宽档左栏复用同一 `settings-cat-$index` 语义键；接收分组（active=2）后挂 `_sideColumn`。原 WA-06 的滚动跟随机制被本过滤模型取代。
- **分隔线归一**：统一到同一套 1px 中性 `line(context)`；去掉三处透明度衰减变浅（line alpha 0.7/0.8）与两处半宽 0.5 细线。
- **卡片阴影归一**：按合同 `shadow.card=none`（卡片靠明度分档 + 描边读层级），独立卡片去掉双层投影，与共享 `WispCard` 扁平口径一致；浮层/弹层保留 `floatShadow`。删除已无引用的 `cardShadow` 令牌。
- **护栏**：`windows_native_guard_test.dart` 补源码断言，钉死「子视图过程替换 + NCHITTEST 转发 + 退回原过程」链。

### 复验记录

- 发版前：`flutter analyze lib test` 0 问题；非 golden **613 过**；golden **27 过**；更新日志单测 **6 过**；`check_imports.py` 退出 0（14 处既有待确认）；契约探针 P0 0 / P1 0（P2 67 既有基线）；`check_balance.py` 0 问题。
- 基准图：旧 scroll-spy 快照 `25-settings-scrolled-900.png` 随机制删除；重录 `30/04/09/11-settings`、`18/26/27-contacts`、`15-release-notes`；新设置基准（宽/窄/横屏/手机）右栏仅当前分组，卡片扁平描边。
- 本地 `flutter build windows --release` 编译通过；`window_geometry_check.py` 几何门 PASS（外框 == 客户区 == 子视图，跨两档一致）。
- CI 运行 `51570358604`（tag v2.12.5）：质量门 ✓；linux/android/windows ✓（Windows 几何 smoke ✓）；macOS 两次因 GitHub macOS arm64 runner 容量未被拾取而取消（环境性，与改动无关），重跑后 ✓；Publish Release ✓。
- Release `v2.12.5` 四平台产物 + `update.json`；清单 version 2.12.5、四枚 sha256 齐全；Windows `wisp-windows-x64-2.12.5-setup.exe` 本地下载 SHA256 `bb85b18f…ee562e` **MATCH**，体积 15,183,082 字节。
- 装机官方包后版本 `2.12.5+105`；运行时对真实主窗口 / FLUTTERVIEW 发 `WM_NCHITTEST`：左缘 child=10(HTLEFT)/parent=10、右缘 11/11、下缘 15/15、中心 1/1，子视图边缘热区已转发可达。
- 取证限制：本会话取交互式桌面合成帧仍为黑帧（Impeller GPU 面 + CU 工具不可用），分隔线与扁平卡片的目视截图留待用户从托盘唤出窗口后确认；以基准图、几何门、运行时命中读回为佐证。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-24 | 2.12.5 界面收口 | `win32_window.cpp/.h` 子视图过程替换与 NCHITTEST 转发；`settings_page.dart` 分组过滤导航；分隔线/卡片阴影按合同归一；移除 `cardShadow` 令牌；护栏测试 + 契约用例更新；重录 8 张基准图、删除 1 张过时快照；CI 四平台 + Release 通过，Windows 包哈希 MATCH，装机命中读回 PASS |

## 2.12.6 · 未读角标 / 分段控件 / 品牌与遮罩令牌归一（2026-12-24）

### 范围

2.12.5 已发版后，按 UFA 合同口径继续做界面一致性收口：未读角标两套语法、分段控件两套规格、品牌实心底字色与遮罩深浅各写一处，本轮逐族归一并补齐分段基准覆盖；进位 patch 发版 2.12.6+106。

### 结论

- **未读角标归一**：导航轨 / 底栏 / 会话行未读数统一走共享 `WispBadge`，强调色 `accent` 底 + `onAccent` 字 + 药丸 `r999`；新增 `dense` 开关（行内小胶囊 14，导航悬浮角标 16）。会话行私有 `_UnreadDot` 删除，复用共享组件。危险红 `dangerOf` 只留给错误 / 危险操作，不再承载未读语义。
- **分段控件归一**：抽出共享 `lib/ui/widgets/wisp_segmented.dart`（`WispSegmented<T>` + `WispSegmentItem<T>`）：track 为 `surfaceAlt` 底 `r8`，选中项 `surface` 白块 + 黑 6% / blur8 / dy2 软投影，12 号字（选中 w600 accent / 未选 w500 secondaryText），可选尾部计数。文件页历史筛选（全部 / 发送 / 接收）与设置页发现方式、主题、列表密度三处选择器全部改走该组件，圆角、选中块、间距口径一致。
- **令牌归一**：会话页搜索放大镜硬编码 `Color(0xFF676767)` 改为 `secondaryText(context)`；新增 `WispColors.onBrand`（压品牌青绿实心底的字 / 图标，两主题固定纯白，不走 onAccent 翻墨口径；白压 teal `#0E7C86` 对比度约 5.0，过 AA 小字 4.5）；新增 `WispColors.scrim()`（黑 0.45 零参，不随主题翻色），`home_shell` 两处 + `chat_page` 资料抽屉一处 `barrierColor` 统一取这里。
- **基准覆盖与抽屉投影复核**：新增 `37-settings-appearance-1440.png`（主题跟随系统 / 浅色 / 深色 + 密度舒适 / 紧凑两档分段选中态）。聊天页右侧资料抽屉仍是 Material `elevation 20` + 黑 0.22 阴影：复核判定它是贴右边的整高侧栏（`Align centerRight` + 高度 `double.infinity`，无圆角无边框），不是居中浮卡；框架 elevation 是侧栏惯用语法，与已被基准收下的接收底弹层、右键菜单同路径，`floatShadow` 三层投影只留给居中浮卡（发送弹层）。故抽屉投影保持现状，未并入 floatShadow。

### 复验记录

- 发版前：`flutter analyze lib test` 0 问题；非 golden **613 过 / 0 败**；golden **28 过**；更新日志单测 **6 过**；`check_balance.py` 0 问题；`check_imports.py` 14 处既有待确认基线；契约探针 P0 0 / P1 0 / P2 67（既有卫生基线）。
- 基准图：新增 `37-settings-appearance-1440.png`；新增 2.12.6 条目后重录 `15-release-notes.png`（新图「当前 v2.12.6」、badge v2.12.6、三条新 bullet，下方 v2.12.5）；23 张既有基准随角标 / 分段栅格变化重录。
- 本地 `flutter build windows --release` 编译通过；`window_geometry_check.py` 几何门 PASS：boot + 两档 resize（2400×1500、2000×1300）outer == client == child 全等，退出 0。
- CI 运行 `51596953442`（tag v2.12.6）：Analyze & test ✓；linux / android / windows / macos ✓；Publish GitHub Release ✓。Release `v2.12.6` 四平台产物 + `update.json`；清单 version 2.12.6、四枚 sha256 齐全；Windows `wisp-windows-x64-2.12.6-setup.exe` 本地下载 SHA256 `1c651a16…bb38a8f` **MATCH**，体积 15,181,868 字节。
- 装机官方包后磁盘读回版本 `2.12.6+106`。
- 取证限制：本会话取交互式桌面合成帧仍为黑帧（Impeller GPU 面 + CU 工具不可用），角标药丸 / 分段选中块的目视截图留待用户从托盘唤出窗口后确认；以基准图、几何门、运行时读回为佐证。
- 探针快照 `design/render-audit/2.5.27/ui-audit-probe.json` 提交前已 `git checkout` 还原。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-24 | 2.12.6 界面一致性收口 | 提交 `ec76100`；tag `v2.12.6`；新增共享 `wisp_segmented.dart`；`WispBadge` 改 accent 药丸 + dense 开关，删会话行私有 `_UnreadDot`；历史筛选 / 设置三处选择器改走共享分段；搜索图标走 secondaryText；新增 `onBrand` / `scrim()` 令牌；新增 37 基准、重录 15 与 23 张既有基准；版本 / 清单同步 2.12.6+106；本地 release 编译 + 几何 smoke PASS；CI 四平台 + Release 通过，Windows 包哈希 MATCH，装机读回 2.12.6+106 |

## 2.12.7 · 批次1：抽屉/分段基准补齐 + 导入探针卫生收口（2026-12-25）

### 范围

2.12.6 发版后批次 1（P1，纯测试/门禁/基准补齐，产品界面零变化）：资料抽屉两种落地形态与发现方式分段补像素基准；设置内值编辑对话框覆盖矩阵对账；14 处导入启发式逐条核对；进位 patch 发版 2.12.7+107。

### 结论

- **三张基准**：`38-inspector-overlay-900`（900 宽右浮层）、`39-inspector-drawer-420`（420 窄抽屉整高侧栏）、`40-discovery-mode-1440`（网络组发现方式 自动/组播/扫描 分段）。资料抽屉此前只有矩形/存在性/tooltip 断言与探针采样，没有像素看门狗，后续抽屉样式回归不会被基准拦住。
- **设置对话框覆盖对账**：四个带 TextField 的 AlertDialog（设备名称 / 识别用户名 / 监听端口 / PIN）均已被探针覆盖；更新频率走单选 sheet（`sheet-update-cadence`）、周期扫描走 `sheet-scan-interval`；「保存位置」走原生 FilePicker（平台通道，测试不可达），「超限回落确认」是静态信息行、无独立表面。无新增可探针场景。
- **导入启发式 14 处全误报（0 真漏）**：脚本两处缺陷——`showDeviceSheet` 映射指向不存在的 `nearby_page.dart`（真身 `device_sheets.dart`）；dartdoc `[符号]` 与行内注释里的符号被当成代码引用。已更正映射、扫描前剥离注释；另删除 `app_theme.dart` 末尾重复定义、成员零调用的 orphan `WispMotion` 旧类（`fast/mid/slow/easeOut/easeInOut` 无调用点，在用的是 `app_motion.dart` 那一份）。

### 复验记录

- `flutter analyze lib test` 0 问题；非 golden **613 过**（`inbound_identity_test` 冒充用例偶发瞬时网络抖动，单跑 7 过，非回归）；golden **31 过**；更新日志单测 **6 过**；`check_balance.py` 0；`check_imports.py` 0 处；契约探针 P0 0 / P1 0 / P2 67（既有卫生基线）。
- 基准图：新增 38/39/40；版本进位后重录 `15-release-notes.png`（当前 v2.12.7、badge v2.12.7、两条 bullet，下方 v2.12.6）。
- 本地 `flutter build windows --release` 编译通过；`window_geometry_check.py` 几何 smoke PASS：boot + 两档（2400×1500、2000×1300）outer == client == child 全等。
- 探针快照提交前已 `git checkout` 还原。
- 取证限制同前：本会话取交互式合成帧为黑帧（Impeller GPU 面 + CU 工具不可用），抽屉 / 分段选中块目视截图留待用户唤出窗口后确认；以基准图、几何门、探针为佐证。

### 发版事实（CI / 产物 / 装机）

- CI run `51661486572`，最终 **success**：质量门 Analyze & test 通过；android / linux / windows / macos 四平台构建 + Publish Release 通过。首跑 Build macos 在 17m26s 被 runner 取消（conclusion `cancelled`，步骤未持久化，与本轮 Dart 改动无关——质量门 ubuntu analyze 已过、改动不触及 macOS 原生层）；`gh run rerun --failed` 重跑仅 macos，一次通过。
- Release `v2.12.7`：10 个产物 + `update.json`。Windows 便携 zip 18,597,860、setup.exe 15,181,706、msi 15,810,560；macos dmg 29,326,089 / zip 26,031,741；linux tar.gz 16,162,271 / deb 16,109,010 / rpm 16,101,012 / AppImage 25,963,000；android apk 32,781,378。
- 本地下载 Windows setup.exe 复核：15,181,706 字节，SHA256 `7c81239cf9c07169cd42eb96c1a219ae0fd620b22524db1f0ae4df9c750b541d`，与 `update.json` windows 条目 **MATCH**。
- 清单四枚 sha256：windows `7c81239c…7541d`；macos `f7af4199…3f7338`；linux `fbbb2be5…8b9da77`；android `a8178e40…80c36`。
- 官方安装包静默装机，已装 `C:\Program Files\Wisp\wisp.exe` 读回 **2.12.7+107**（FileVersion / ProductVersion 一致）。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-25 | 2.12.7 批次1 基准/卫生 | 新增 38/39/40 三张 golden；`check_imports.py` 更正 showDeviceSheet 映射并剥离注释；删 orphan `WispMotion` 旧类；版本 / 清单同步 2.12.7+107；本地 release 编译 + 几何 smoke PASS；CI run `51661486572` 四平台 + Release success；Windows 安装包哈希 MATCH；装机读回 2.12.7+107 |

## 2.12.8 · 批次2：SWALLOW 空 catch 分级收口（2026-12-25）

### 范围

2.12.7 发版后批次 2（P2 工程卫生）：探针报出的 67 处空 catch（SWALLOW）按 try 体分级收口。勘查确认 67 处在源码里本就写了最佳努力理由，只是缺探针认的豁免标记；仓库无共享 logger、也没有被漏记的静默失败写路径。沿用 `resume_store.dart:346` 既有豁免约定，逐条补 `// noqa: SWALLOW <理由>`，不改行为、不新引入日志槽位；进位 patch 发版 2.12.8+108。

### 结论

- **67 处全部判为有意最佳努力**，分三类：
  - 原生 MethodChannel 通道：平台无实现或原生异常忽略，不打断主链路（`desktop_service` 28 处、`discovery_service` 通道/锁/选项、`external` 落回 explorer、`sender` 会话清理）。
  - 读失败回退缺省 / 空值：拼音解析、`jsonDecode` 落盘损坏、目录列举、长度 / 头像读取等，读不到按缺省值处理，不崩界面（`contact_index`、`settings_service`、`trust_store`、`tls_service` 回落、`resume_store` 长度读）。
  - 清理 / 删除重试：删不掉留待下次 GC 或覆盖写，不影响当前收发（`resume_store` GC 重试、`receiver_service` 半截 / 句柄清理、`update_installer` 残留换源、`tls_service` 旧证书覆盖）。
- **未新增 logger 或错误回调**：各服务错误上报走自带回调（receiver `onLog`、discovery `onError`），无共享 logger；这些 catch 是作者刻意静默以免刷屏，注释已写明理由，补日志会改变噪声行为并与现有注释冲突。故沿用既有豁免写法，把决定与理由固化到探针可识别的标记里。
- **仅注释改动**：13 个源文件 67 行增 / 67 行删，`git diff` 校验无代码行改动；无行为、界面或协议变化。

### 复验记录

- `flutter analyze lib test` 0 问题；非 golden **613 过 / 0 败**；golden **31 过**；更新日志 / 更新链路单测 **28 过**；`check_balance.py` 0；`check_imports.py` 0 处；契约探针 **P0 0 / P1 0 / P2 0**（67 处 SWALLOW 全部豁免后清零）。
- 版本进位后重录 `15-release-notes.png`（当前 v2.12.8、badge v2.12.8、一条 bullet，下方 v2.12.7）。
- 探针快照 `design/render-audit/2.5.27/ui-audit-probe.json` 提交前已 `git checkout` 还原。
- 取证限制同前：本会话取交互式合成帧为黑帧（Impeller GPU 面 + CU 工具不可用），本轮无界面改动，以基准图、探针、门禁为佐证。

### 发版事实（CI / 产物 / 装机）

- CI run `51687111694`（tag v2.12.8），最终 **success**：Analyze & test ✓；windows / android / linux ✓；Publish Release ✓。macos 前两次被 runner 取消（conclusion `cancelled`，容量排队，与本轮 Dart 改动无关——质量门 ubuntu analyze 已过、改动不触及 macOS 原生层）；`gh run rerun --failed` 两次后第三次拿到 runner，4m35s 通过，Publish Release 随之成功。
- Release `v2.12.8`：11 个产物 + `update.json`。Windows setup.exe 15,182,217、msi 15,806,464、便携 zip 18,598,061；macos dmg 29,326,504 / zip 26,031,881；linux AppImage 25,963,000 / deb 16,109,412 / rpm 16,101,067 / tar.gz 16,162,244；android apk 32,782,171。
- 本地下载 Windows setup.exe 复核：15,182,217 字节，SHA256 `149ea0754adfd160529aa89211acdb7d75510b8732d74a12e9480f80e8105dc3`，与 `update.json` windows 条目 **MATCH**。
- 清单四枚 sha256：windows `149ea075…105dc3`；macos `86b45bb3…ede82f`；linux `709e2df0…c2bdd7`；android `901f057a…8bc9`。
- 官方安装包静默装机，已装 `C:\Program Files\Wisp\wisp.exe` 读回 **2.12.8+108**（FileVersion / ProductVersion 一致）。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-25 | 2.12.8 批次2 SWALLOW 收口 | 13 个源文件 67 处 catch 逐条补 `noqa: SWALLOW` 豁免理由（通道 / 读回退 / 删除重试三类）；版本 / 清单同步 2.12.8+108；重录 15 基准；门禁全绿，探针 P2 清零；CI run `51687111694` 四平台 + Release success（macos 两次 runner 取消后重跑通过）；Windows 安装包哈希 MATCH；装机读回 2.12.8+108 |

## 2.12.9 · 批次3：暗色基准补齐 + 探针 J5/J3 口径复核（2026-12-25）

### 范围

2.12.8 发版后批次 3（P3 测试 / 门禁 / 基准，产品界面零变化）：为联系人 / 历史 / 设置 / 会话补深色 golden 对照；复核探针 J5 纯图标按钮匹配面与 J3/J9 截断分流。进位 patch 发版 2.12.9+109。

### 结论

- **8 张深色基准**：`41-contacts-dark`（手机）、`42-contacts-desktop-dark`（1440）、`43-history-desktop-dark`、`44-history-phone-dark`、`45-settings-desktop-dark`、`46-settings-appearance-dark`、`47-messages-dark`（手机）、`48-three-column-dark`（1440）。复用既有浅色造数，`host(mode: ThemeMode.dark)` 同态复采；既有浅色基准零位移。
- **J5 匹配面复核**：旧台账记「纯图标按钮独立正例仅导航轨 3 枚」，实证已过时。普查为 J5 新增命中计数 `j5Subjects`（与居中偏差 `centerOff` 分离）：实测每场景命中纯图标钮 messages 8 / chat 12 / contacts 8 / history 7 / settings 7，`centerOff` 全 0；matcher 已覆盖 SoftIconButton 与 IconButton 两族，无需放宽尺寸区间或文字前置。
- **J3/J9 分流复核**：J3 截断保持只统计——`didExceedMaxLines` 入 TRUNC 日志留证 overflow 方式；仅 `TextOverflow.clip`（硬切）进 J9-clipHard 判红，ellipsis 省略号是设计内选择、不算缺陷。普查 `clipHard` 恒 0、TRUNC 全 ellipsis，两者无交叉，未把 ellipsis 转判红。

### 复验记录

- `flutter analyze lib test` 0 问题；非 golden **613 过**；golden **31 过**；更新日志 **6 过**；`check_balance.py` 0；`check_imports.py` 0；契约探针 **P0 0 / P1 0 / P2 0**。
- 重录 `15-release-notes.png`（当前 v2.12.9、共 110 版）；新增 41–48 八张深色基准。
- 探针快照提交前已 `git checkout` 还原。
- 取证限制同前：交互式合成帧黑帧，以基准图、探针、门禁为佐证。

### 发版事实

- CI run `51699373532`（tag v2.12.9），最终 **success**：Analyze & test ✓；windows / android / linux / macos ✓；Publish GitHub Release ✓。macos 排队后由 runner 正常接手，无 cancelled 重跑。
- Release `v2.12.9`：11 个产物 + `update.json`。Windows setup.exe 15,182,156、msi 15,814,656、便携 zip 18,598,239；macos dmg 29,326,838 / zip 26,032,213；linux AppImage 25,963,000 / deb 16,109,448 / rpm 16,101,122 / tar.gz 16,162,615；android apk 32,782,398。
- 本地下载 Windows setup.exe 复核：15,182,156 字节，SHA256 `969a8c44726c65533ad1914b1c4ba6b3b4e18515962a09d8ed5292606fa37308`，与 `update.json` windows 条目 **MATCH**。
- 清单四枚 sha256：windows `969a8c44…37308`；macos `50eb7300…3173`；linux `995b7a96…0883`；android `d48fd3ab…3385`。
- 官方安装包静默装机，已装 `C:\Program Files\Wisp\wisp.exe` 读回 **2.12.9+109**（FileVersion / ProductVersion 一致）。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-25 | 2.12.9 批次3 基准/口径 | 新增 41–48 八张深色 golden；探针 J5 加 `j5Subjects` 命中计数；J3/J9 分流复核无改动；版本 / 清单同步 2.12.9+109；重录 15 基准；门禁全绿；CI run `51699373532` 四平台 + Release success；Windows 安装包哈希 MATCH；装机读回 2.12.9+109 |

## 2.12.9 · 界面全量排查（只读轮，2026-12-25）

### 范围

2.12.9 发版收口后，按用户会走到的全部操作路径做只读排查：功能对账（声明→入口→展示三角）+ 逐页/逐弹层 PACES 走读 + 探针全量复跑。**本轮未改任何产品代码**；下列条目按「产品缺陷 / 测试侧缺口」分开归类，修法方向留待拍板。

### 门禁基线（本轮新鲜复跑）

- `flutter analyze lib test`：0 问题。
- `flutter test --exclude-tags golden`：611 过 / 2 败；两条隔离复跑全过，判为并行负载瞬时抖动（见 WA-55），非回归。
- golden `test/golden_test.dart`：31 过；更新日志 `test/release_notes_test.dart`：6 过。
- `check_balance.py` 0；`check_imports.py` 0；`audit.py --all` P0 0 / P1 0 / P2 0。
- 探针 `ui_audit_probe_test.dart` 复跑全绿（ISSUE 仅 debugPrint 留证、不判红）：J2-tapSmall 30、J6-unlabeled 336、probe-miss 36、scene-empty 40、scene-failed 4。
- 取证限制同前：交互式合成帧黑帧，以基准图、探针、门禁、原生属性读回为佐证。

### 新增条目

#### WA-52 · 历史页手机档筛选分段内格命中高 28（P3，fixed，产品·触控）

- **范围**：历史页「全部 / 发送 / 接收」筛选分段，手机档（420p）。
- **结论**：内格命中高 28.0，低于产品自有触屏下限 32。桌面档阈值 24 不受影响；设置页三处同类分段无外层 SizedBox 包裹，内格约 34，达标。
- **根因**：`wisp_segmented.dart:34` 外层 `Container(padding: all(4))`；`history_page.dart:131` 手机档外层 SizedBox 高 36，内格 = 36 − 4 − 4 = 28。注释 `:129-130` 的算法按「32 − 4」估，实际上下各扣 4，注释算式有误。
- **证据**：探针 `J2-tapSmall history-long/many/failed@420p` 全部/发送/接收，GestureDetector 129.3×28.0；`history_page.dart:127-132`；`wisp_segmented.dart:33-45`。
- **修法（采用①）**：历史页外层 SizedBox 桌面 32→34、手机档 36→40（内格 = 外层高 − 8；触屏内格 ≥32、桌面留余量 ≥24）；共享 widget 的 4px 内边距未动，设置页三处不受影响。
- **复验**：探针复跑 400 场景 `tapSmall=0`（历史手机档内格 32）；golden `28/29/43/44` 随行高 +2/+4 重录，复跑稳定绿。

#### WA-53 · 发送弹层 busy 态瓦片无禁用视觉（P3，fixed，产品·禁用态一致性）

- **范围**：发送弹层拖放区与「文件 / 文件夹 / 文字」三枚瓦片，busy 态。
- **结论**：`onTap` 置 `null` 后外观仍与可点态相同（图标 accent、文字 secondaryText 不变），无 Opacity 弱化、无置灰；与历史页 `_ActionRow` 禁用态 Opacity 0.45 的口径不一致。
- **证据**：`send_page.dart:364`（拖放区 `onTap: busy ? null`）、`:408/:416/:424`（三枚 `_PickAction`）、`:447`（`_PickAction` 内 `onTap: onTap`，未读 null 套用禁用样式）；对照 `history_page.dart` `_ActionRow` 禁用 Opacity 0.45。
- **修法**：拖放区按 `busy`、`_PickAction` 按 `onTap == null` 套 `Opacity(0.45)`，与历史行 0.45 口径对齐；onTap 仍置 null，不可点。
- **复验**：探针空闲态外观不变；golden `13/23` 仅 Opacity 包裹层抗锯齿噪声（0.01%/42px、0.00%/2px），已重录，复跑稳定绿。

#### WA-54 · 设置分组导航重构后，9 个弹层/对话框场景探针断链（P3，fixed，测试·覆盖缺口）

- **范围**：设置页「网络 / 接收 / 关于」分组下的弹层与确认/输入对话框。
- **结论**：分组导航重构（#168）后，右栏只渲染当前分组；普查探针 `tapRow` 默认停在「本机」分组，找不到其它分组下的行 → probe-miss 且弹层未开出（scene-empty）。产品行源码均存在，非产品漏项；但普查通道在重构后断链，这些表面的 J 族判据本轮未真正跑到。
- **证据（probe-miss，9 场景 × 4 轮）**：`sheet-update`（检查更新，settings:599）、`sheet-release-notes`（更新日志，:574）、`sheet-walkthrough`（键盘走查，:582）、`sheet-nic` / `sheet-nic-8`（网络接口，:433）、`sheet-update-cadence`（自动检查更新，:590）、`sheet-scan-interval`（周期扫描，:448）、`dlg-edit-port`（监听端口，:440）、`dlg-resume-clear`（续传缓存，:884 条件行）。探针 `tapRow` 定义 `ui_audit_probe_test.dart:929-943`。
- **条件态另记**：`dlg-trust-pick` 候选需「有稳定标识且不在名单」，造数不满足时 `Bad state: No element`（scene-failed），属测试数据条件不满足，非缺陷；该断链同源分组导航，切组后候选行可定位。
- **修法**：探针新增 `tapSettingGroup(tester,index,scene)`（点 Key `settings-cat-$index`），网络=1、接收=2、关于=5 场景先切组再点行；分组序号同 `SettingsPage.categories`（0 本机/1 网络/2 接收/3 外观/4 系统/5 关于）。
- **复验**：探针复跑 400 场景，`scene-empty=0`、`probe-miss=0`，上述 9 弹层全部开出；`dlg-trust-pick` 切组后不再 `Bad state`。

#### WA-55 · 两条身份/发现用例并行负载下偶发抖动（P3，open，测试·抗抖动）

- **范围**：`discovery_pinning_test.dart`、`inbound_identity_test.dart`。
- **结论**：并行负载下偶发红，隔离单跑全过，缺抗抖动护栏钉住，易在 CI 误报回归。
- **证据**：`discovery_pinning_test.dart`「对端报的是 32 位设备 ID（Wisp 现状）时，不应判成证书不一致」；`inbound_identity_test.dart`「回连判定为冒充：prepare 直接 403，一条会话都不建」。
- **复验**：本轮隔离复跑两文件共 10 条全过；并行负载偶发红根因未在本轮复现定位，未加盲重试（避免掩盖真实回归）。
- **修法方向**：复核这两条是否存在时序/共享状态竞争，补确定性等待或隔离夹具，钉死不抖动。

#### WA-56 · 长别名 / IP / 指纹文本缺 Flexible/ellipsis 防御（P3，fixed，产品·长文本）

- **范围**：设备详情弹层、传输页对端头部。
- **结论**：Column 内居中的长别名换行属可接受；但 Row + Spacer 的值文本缺 `Flexible` 包裹，是真实溢出风险。已有 `sheet-device-long` 长别名基准，极端长串是否换行/裁切需在实机复核。
- **证据**：`device_sheets.dart:146`（别名 headlineMedium）、`:150`（`modelLabel · ip:port`）、`:206`（`_DetailRow` value，Row + Spacer 无 Flexible）；`transfer_page.dart:198`（`peerAlias`）、`:209`（`peerIp`）。
- **修法**：别名、`modelLabel · ip:port`、`peerAlias`、`peerIp` 加 `maxLines:1 + ellipsis`；`_DetailRow` value 包 `Flexible` + ellipsis（Row+Spacer 无 Flexible 是真实溢出点）。
- **复验**：探针长别名/长 IP 场景无 `clipHard`、无溢出报错；golden 相关表面未出像素位移。

#### WA-57 · 标题栏窗口拖曳区被 J6 误判为哑按钮（P3，fixed，测试·探针豁免缺口）

- **范围**：自绘标题栏全局拖曳区。
- **结论**：336 条 J6-unlabeled 全部为同一族——`wisp_title_bar.dart:74-80` 的 `Expanded` + `GestureDetector`（`onPanStart` 拖窗、`onDoubleTap` 最大化），它是拖曳区、不是动作按钮，无文字属正常，产品无缺陷。探针 J6 把「可点、无文字、无 tooltip」的拖曳区误报成哑控件。
- **证据**：探针 J6-unlabeled 路径 `Expanded←Row←…←WispTitleBar←Column←KeyedSubtree←_BodyBuilder`，唯一路径族；`wisp_title_bar.dart:73-80`。
- **修法**：探针新增 `inTitleBarDrag(e)`（沿祖先找 Key `title-bar`），J6 判定时把拖曳区移入 `exemptUnlabeled`，批量打印 `EXEMPT|J6-titleBarDrag|…`；Caption 三钮自带 tooltip、标签非空，不受豁免影响。
- **复验**：探针复跑 J6 `unlabeled=0`，336 条全部进豁免列表。

#### WA-58 · 弹层「未开出层」只留证不判红，覆盖率假绿（P2，fixed，测试·覆盖门禁）

- **范围**：探针普查 `scene-empty` / `probe-miss` 通道。
- **结论**：触发点落空后，探针照常挂一份主界面读数，`_issue()` 只 `debugPrint` 留证、不进断言；`scene-empty`（该开出层却 `layers==0`）与 `probe-miss`（入口行找不到）都不会让测试变红。普查看着全绿，实际弹层根本没上屏——这是本轮「方法完善很久、实测问题仍漏」的主因之一。
- **修法**：新增 `_overlayMiss` 收集器，census 判定 `expectsLayer && layers==0` 时记入；三个弹层测试（`overlays` / `overlaysDeep` / `overlaysPhone`）末尾 `expectOverlayOpened()` 硬判空。夹具内联造数的条件场景（固定指纹 / 信任候选 / 附件 / 续传缓存）按确定性对待，不另设豁免白名单——夹具没造出所需数据属夹具回归，同样要红。
- **复验**：探针复跑 27 组全过，当前基线 400 场景无 `scene-empty` / `probe-miss`；analyze 清零。

### 延后项复核（本轮未复测，保持 deferred）

- **WA-08**：桌面档已不成立；手机档触控偏小并入 WA-52 跟踪。
- **WA-09**：1440 设置页居中留白 202px 是否收窄列宽，待产品确认，本轮未复测。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-25 | 2.12.9 界面全量排查（只读） | 归集 WA-52（历史手机档分段 28）、WA-53（发送 busy 禁用态视觉）、WA-54（探针分组断链 9 场景）、WA-55（两条身份用例抖动）、WA-56（长文本防御）、WA-57（标题栏拖曳区 J6 误报）；未改产品代码；门禁基线全绿，探针快照提交前已还原 |
| 2026-12-25 | WA-52/53/54/56/57 修复 | 52 分段外层抬高（桌面 34/手机 40）；53 禁用态 Opacity 0.45；54 探针切分组再点行；56 长文本 ellipsis+Flexible；57 标题栏拖曳区豁免。复跑探针 400 场景 tapSmall/unlabeled/scene-empty/probe-miss 全 0；analyze/balance/imports/audit/非golden 613/golden 31/更新日志 6 全绿；6 张 golden 随行高与层 AA 重录。WA-55 保持 open（隔离全过、并行抖动根因未复现，未加盲重试） |
| 2026-12-25 | WA-58 覆盖门禁加固 | 弹层未开出层由 debugPrint 留证升级为收集器 + 测试末尾硬判空（`_overlayMiss`/`expectOverlayOpened`），条件场景不设白名单；探针 27 组复跑全过、analyze 清零 |
| 2026-12-25 | 实机 / 界面核对（release 包） | 工作树代码 `flutter build windows --release` 出包；几何门 `window_geometry_check.py` PASS（boot 900×600，外框==客户区==子视图，两档缩放三者一致）；自测 `--wisp-selftest` 11 步 10 过：loopback 98304 字节逐字节一致、通知卡可见/首绘/上屏/真实入站/失焦/托盘唤回/任务栏点亮均过。唯一未过项 `main_not_black_activate` 与已装机基线包（2.12.9+109）报告逐位相同（mean 58.69、dark 0.436，activate 阈值 dark>0.4），判为基线既有自测阈值/环境读回事项，非本轮改动回归；本轮 diff 未触碰任何原生 runner / 激活 / 背景路径。窗口枚举：主窗口 `FLUTTER_RUNNER_WIN32_WINDOW` 900×600、通知卡 `WISP_TOAST` 372×164，启动可见性与基线一致。PrintWindow 亮度 0 为 Impeller/DirectComposition 黑帧读回限制，不作黑屏判据 |

### 实机核对 · 遗留观察（未建新号，不阻塞本轮）

- **自测 activate 黑屏阈值偏严**：`selftest.dart:685` activate 用 `dark > 0.4`，而同组 tray（`:536`）/ taskbar（`:566`）用 `dark > 0.6`；本机读回 dark 0.436 落在两者之间，activate 红、另两条过。基线包同样红，非本轮回归。后续若在 CI/实机稳定复现黑屏误报，应先统一三档 dark 阈值口径，再评估是否放宽；当前不盲改自测门。
- **启动后主窗口 IsWindowVisible=false**：基线包与工作树包一致；`minimize_to_tray_` 只在 WM_CLOSE 生效，启动隐藏路径不在本轮 diff 内，留待真机人工确认是否为预期托盘启动。

### 2026-12-25 · 启动灰框闪现 / 缩放问题勘查（未钉死，open，待真机取证）

真机反馈两条：①刚启动时窗口阴影先闪成一个灰色实心框；②拖拽缩放窗口时出现各种几何/布局问题。本轮先做静态走查与可复现取证，未改产品代码。

- **启动可见性时序（已核）**：`main.cpp:101-107` 只 `Create`，全程不主动 `Show`；窗口藏到 `MaybeShowOnStartup`（`flutter_window.cpp:1139-1154`）——首帧回调 `first_frame_ready_`、Dart 表态 `startup_decided_/startup_visible_` 都齐了才 `Show()`。`OnCreate`（`:756-795`）先剥 `WS_CAPTION`、设 `DWMWCP_ROUND`、`ApplyWindowPlacement` 摆位，再建引擎视图。主窗口非分层，`hbrBackground=0`（空擦除刷）；首帧壳 `_LaunchView` 是不透明 `Scaffold` 底色。
- **灰框候选方向**：`NextFrameCallback` 在首帧**构建**完成时回调，DWM 合成上屏可能晚一个合成帧；`Show()` 到 Impeller 表面真正出图之间，DWM 可能把未绘内容连同圆角阴影合成成一个占位灰框。静态读不出「哪个合成帧在空帧上出图」，需真机抓启动前 1~2 秒录像/逐帧截图才能钉死。
- **缩放静态走查（已核）**：`WM_GETMINMAXINFO`（`:1887-1894`）只钳 `ptMinTrackSize=900×600`（按 DPI 缩放），未误设 `ptMaxTrackSize`；`WM_NCCALCSIZE`（`:1900-1915`）正常态存提议外框→`DefWindowProc`→回填→`WVR_REDRAW`，最大化交还系统；`WM_NCHITTEST`（`:1920-1941`）边缘热区按 `max(frame, 8px)` 返回；`WM_SIZE` 子视图 `MoveWindow` 跟随。
- **Dart 布局缩放矩阵（新增门禁，已过）**：新增 `test/resize_matrix_test.dart`，按宽 900/1000/1100/1200/1440/1920 × 高 600/720 共 12 档泵主壳、切遍四导航页并打开一次会话，无 `FlutterError`/溢出，12/12 过；非 golden 全量 625 过、analyze 清零。既有基准只覆盖 900/1200/1440 等离散点，中间过渡宽档此前未泵。
- **本机取证限制（重申）**：本会话无头虚拟显示，窗口放大被钳回 900×600（`SetWindowPos` 1000/1200/1440/1920 均不生效，属环境钳制，非产品缺陷）；PrintWindow 为 Impeller/DirectComposition 黑帧读回。缩放过程中的表面跟随/错位、启动占位灰框都属于运行时合成层现象，本会话无法肉眼或截图复核。
- **待真机信号**：①启动前 1~2 秒逐帧录像（看灰框是客户区底色还是外框阴影、持续几帧）；②拖拽缩放时具体症状（列宽错位 / 表面留缝 / 溢出裁切 / 边缘抓不住），最好附一次缩放录像。拿到信号前不动原生 runner，避免再次在自绘标题栏/圆角路径上引入回归。

#### 2026-12-25 · 二轮复核（取证环境已量化，仍 open）

- **虚拟屏实测**：`SystemInformation.VirtualScreen` 仅 640×480（工作区 640×432），单屏 `DISPLAY1`；显卡含 GameViewer Virtual Display Adapter 3840×2160，但本会话 GDI 桌面只绑到 640×480 合成面。窗口任何 `SetWindowPos` 到 >640 宽都被环境钳回 900×600，缩放过程无法在本会话复现。
- **几何门本地读数（注意：PASS 在此为真空通过）**：`window_geometry_check.py` boot 帧 outer/client/child 三者均 900×600 一致；两档 `resize-1-2400×1500`、`resize-2-2000×1300` 实际仍停在 900×600（被虚拟屏钳回）。本轮已给脚本补「请求 vs 实际」钳制告警：被钳回的帧单独打 `GEOMETRY|WARN`，PASS 文案标注「N 帧被环境钳回，post-resize 跟随未实测」，不再把真空通过读成实测过缩放；退出码仍 0，不影响 CI 真实显示器上的判定。
- **门禁基线（本轮复跑全绿）**：`flutter analyze` No issues；非 golden `flutter test --exclude-tags golden` 625 过；golden `flutter test --tags golden` 39 过。`.shots/` 三张 shell 本地基线（1112×690 亮/暗、1440×900）重录后 0.12~0.17% 仅抗锯齿边缘漂移，新候选与旧基线目检一致，未改布局；`.shots/` 不入库。
- **截图通道逐项复核（仍不可用）**：`CopyFromScreen`/窗口 DC `BitBlt`/`PrintWindow` 0·1·2·3 均只回壁纸透穿或黑帧；`omni_device_use`（gcu）在准备阶段即返回 `CU_PREPARATION_FAILED: computerUse.isPipSystemEnvironmentInitialized`，PIP 桌面未初始化，`switchDesktop('main')` 同样被拦；本机无其它落盘录屏通道。启动灰框与缩放跟随都属合成层运行时现象，本会话拿不到可核对的帧。
- **结论**：在拿到真实桌面会话或用户录像前，WA-52 同类的原生 runner 改动不落地；当前仅保留 Dart 缩放矩阵门禁与本地基线，不升版本、不提交原生改动。

#### 2026-12-25 · 三轮：7B18 真实控制台一次性取证（空态几何已实测干净，帧级现象仍 open）

经用户许可在 MS-7B18 取一次证（仅此一次）；装机包 `C:\Program Files\Wisp\wisp.exe` 读回 **2.12.9+109**，与 7B54 基线同版。取证结束后临时实例与全部抓图/脚本已不可逆删除，未在 7B18 落盘任何产物。

- **截图通道结论修正**：7B54 隔离私有窗口站里 PrintWindow/CopyFromScreen/BitBlt 全黑帧是**该会话特有**；在 7B18 真实控制台（1920×1080 真实桌面，非 640×480 虚拟屏）上 `PrintWindow(flag=3)` 可正常镜像 Impeller 表面，首帧、各导航页、最大化/还原均可读到客户区像素。此前「PrintWindow 一律黑帧」的口径不适用于真实控制台，台账其余条目里的黑帧限制仍以 7B54 隔离站为准。
- **原生几何实测（空态，已核）**：窗口类 `FLUTTER_RUNNER_WIN32_WINDOW`；`hbrBackground=0`（空擦除刷）；GWL_STYLE `0x140F0000`（thickframe + sysmenu + 最小/最大化框 + 可见/剪枝兄弟），`WS_CAPTION` 已在 `OnCreate` 剥除。`WM_GETMINMAXINFO` 最小尺寸 **900×600** 钳制生效：请求 800×560、760×560 均被钳回 900×600；≥最小档 outer 矩形 == client 矩形（自绘标题栏铺满整窗，无原生边框）。逐档实测 1000×600 / 1200×720 / 1440×820 / 1920×1000 / 900×720，空态表面跟随，未见留缝、黑边、裁切或列错位；最大化/还原 AX 态切换正常，无留缝。
- **启动灰框仍取不到**：shell 仅能经 `Process.MainWindowHandle` 触达 HWND，句柄在进程拉起后约 2055ms 才暴露；首帧可达采样（约 3203ms）客户区已完整出图（`_LaunchView` 底色 + 图标 + 文案）。灰框发生在 HWND 暴露之前的 DWM 帧/阴影层：PrintWindow 只裁剪客户区、不含外框圆角与投影，gcu 通道也无法强制拉起全新进程首帧。故「占位灰框是客户区初始底色还是 DWM 空窗投影、持续几帧」仍无法由本侧钉死。
- **本轮仍未覆盖的现场**：①有数据现场（会话列表 / 联系人 / 传输记录、长文本、多附件）下的缩放重排；②连续拖拽 live 合成帧——gcu 无 resize/矩形 API、PIP 表面固定，静态 `SetWindowPos` 分步改尺寸不等于松手前的连续合成；③暗色主题首帧。
- **处置**：本轮未改任何产品代码、未升版本、未提交原生改动。原生钳制、外框一致性、空态重排在真实控制台已实测干净；缺陷 A（启动占位灰框帧级根因）与缺陷 B（有数据现场缩放症状）仍需真机启动前 1~2 秒逐帧录像 + 一段有数据现场的拖拽缩放录像才能对到具体帧。

#### 2026-12-25 · 四轮：残影定性 + 缩放退出补漏（部分落地，帧级根因仍 open）

用户上传一张 1800×1200 截图：沿左上到右下逐级变实的一串 Wisp 窗口副本（标题/轨图标/三钮/底部齿轮重复约 5 组，最右活窗口为设置·关于 2.12.9+109）。本轮在 7B54 对代码与运行 HWND 做了对照复核，并落地一处保守补漏（不动 NCCALCSIZE/NCHITTEST/样式）。

- **排除多窗口叠放（枚举实测）**：EnumWindows 全量枚举当前会话顶层窗口，Wisp 相关仅 1 个主窗 `FLUTTER_RUNNER_WIN32_WINDOW`（pid 6456）+ 1 个通知卡 `WISP_TOAST`（372×164），无第二主窗。单实例 `Local\Wisp.Desktop.SingleInstance` 守卫在 `main.cpp:67-73`，第二启动 `ActivateExistingWindow` 后置前退出。截图里的逐级副本是**移动/缩放后旧位置像素未擦除的重绘残影（afterimage）**，不是多个真实窗口叠放；月牙状齿轮是旧位置被窗口边缘裁切的残留形态。
- **父窗命中判定对称（探针实测）**：对隐藏默认态主窗直接 `SendMessage(WM_NCHITTEST)` 扫四边扫描线，左/右/上/下热区各 8px 对称命中（`HTLEFT/RIGHT/TOP/BOTTOM`，四角 `HTTOPLEFT/TR/BL/BR`），内部返回 `HTCLIENT`；`WM_GETMINMAXINFO` 只钳 900×600、未误设最大尺寸。父窗 `WM_NCHITTEST` 分支（`flutter_window.cpp:1920-1941`）与子视图转发链（`win32_window.cpp:274-293`）读码对称，未见左右偏置。
- **与上游 stock 模板对照**：本机 `flutter/packages/flutter_tools/templates/app/windows.tmpl/runner/win32_window.cpp` 与 `flutter_window.cpp` 逐段比对——类注册 `CS_HREDRAW|CS_VREDRAW`、`hbrBackground=0`、`WS_OVERLAPPEDWINDOW`、`WM_SIZE` 子视图 `MoveWindow(...,TRUE)` 均与 stock 一致。Wisp 相对 stock 的自绘偏离仅：①`OnCreate` 剥 `WS_CAPTION` + 设 `DWMWCP_ROUND`；②`WM_NCCALCSIZE` 正常态把客户区铺满整个外框（非客户区归零）；③自定义 `WM_NCHITTEST` 边缘热区；④`SetChildContent` 替换引擎子视图过程做 NCHITTEST 转发；⑤独立分层通知卡。
- **既有补绘链路未覆盖缩放/移动退出**：`ForceMainWindowRepaint()`（置顶→落回 + ForceRedraw + RedrawWindow）与 `ScheduleRestoreRedraws()`（60/120/240/480/960ms 六步连扫）目前只在「收起置顶通知卡后激活主窗」「从隐藏态恢复」两条路径触发；`WM_EXITSIZEMOVE`（拖拽/缩放松手）只落盘位置（`:1952-1955`），不触发补绘。Impeller 交换链重建异步，松手后若旧帧残留，现有连扫不会覆盖这条路径。
- **本轮落地（保守补漏，非根因定论）**：`WM_EXITSIZEMOVE` 松手落盘后，补调 `ForceMainWindowRepaint()` + `ScheduleRestoreRedraws()`——把既有恢复路径用的补绘连扫接到拖拽/缩放退出路径，覆盖 Impeller 交换链重建异步留下的旧帧残留；两个补绘方法内部已判可见/非最小化，隐藏态不空跑。`windows_native_guard_test.dart` 加一条源码护栏钉死这条触发路径（落盘 + 单次强绘 + 异步连扫三者齐全）。未改 NCCALCSIZE 几何、NCHITTEST 判定、背景刷、窗口样式。
- **本地门禁（本轮）**：`flutter analyze lib test` No issues；非 golden 626 过、golden 39 过；原生护栏 8/8 过。C++ 本机无 MSVC 工具链，编译链接以 CI / 官方 CLI release 出包为准；残影是否在松手后被连扫彻底清掉、右侧两角抓不住的偏置，仍需真实桌面会话的连续拖拽帧复核。
- **未钉死项**：残影究竟来自交换链旧帧未清、空背景刷擦除、还是 NCCALCSIZE 非客户区归零后右/下边缘表面与客户区差 1px，静态读不出帧级证据；「右侧两角抓不住、左侧可抓」在父窗探针里对称，偏置若存在更可能落在子视图覆盖边界或标题栏右三钮遮挡。启动灰框（缺陷 A）仍在首帧前 DWM 帧层，未在本轮触碰。

#### 2026-12-25 · 五轮：缩放热区起循环链路补齐（非客户按下/松开转发落地）

针对「右侧两角抓不住、左侧可抓」那条 open 项，本轮不再等连续拖拽帧，回到代码链路定位并落地。

- **复核排除项**：父窗 `WM_NCHITTEST` 判定对称（`:1920-1941`，左/右/上/下与四角分支一一对应）；运行 HWND 实测 outer==client==子视图、四边零间隙（96DPI 隐藏默认态）；Dart 侧标题栏三钮/手势只吃 Dart 指针事件，拦不住原生非客户区命中与消息。父窗探针此前直连父窗、绕开了引擎子视图这一跳，所以对称读数掩盖了子视图这一层的缺口。
- **根因（代码层）**：`WM_NCLBUTTONDOWN` 按 MSDN「发给光标所在的窗口」，即铺满客户区的引擎子视图；`DefWindowProc` 只对收到该消息的窗口起缩放/移动循环，子视图收到后既不转发、也起不了父窗的系统循环。2.12.5 的子视图过程替换只转发了 `WM_NCHITTEST`（只决定光标形态），非客户区的按下/松开留在子视图被吞——热区光标是对的，但点下去起不了循环。左/上侧若残留 DWM 边框细缝（子视图未覆盖的真实非客户区）仍能直连父窗起循环，右/下侧被子视图覆盖后被吞，与「右两角死、左侧活」的实测现象一致。
- **本轮落地**：`win32_window.cpp` `ChildViewProc` 在 `WM_NCLBUTTONDOWN`/`WM_NCLBUTTONUP` 且父窗 `WM_NCHITTEST` 命中非客户区时，先 `ReleaseCapture()`，再 `PostMessage(parent, message, wparam, lparam)` 异步投递给顶层窗，由父窗 `DefWindowProc` 跑系统循环；客户区仍退回引擎原过程，不吞正常鼠标输入。触发方式对齐既有标题栏拖拽（`windowStartDrag`：ReleaseCapture + PostMessage(WM_NCLBUTTONDOWN, HTCAPTION)），不在子视图过程里嵌套进模态循环。未改 NCCALCSIZE 几何、NCHITTEST 判定、背景刷、窗口样式。
- **源码护栏**：`windows_native_guard_test.dart` 新增一条，钉死子视图拦截 `WM_NCLBUTTONDOWN`/`WM_NCLBUTTONUP`、`ReleaseCapture()`、`PostMessage(parent, message, wparam, lparam)` 三者齐全，防止以后又被改回只转发 NCHITTEST。
- **本地门禁**：`flutter analyze lib test` No issues；`flutter test` 全量 **666 过**（含既有 golden 基准）；原生护栏 9/9 过。C++ 本机无 MSVC，编译链接以 CI / 官方 CLI release 出包为准；八边/四角缩放循环是否在真机全部起得来，仍需官方产物装机后真实桌面复核。
- **仍 open**：①启动占位灰框（缺陷 A）在首帧前 DWM 帧层，本轮未触碰；②松手残影是否被四轮连扫彻底清掉，待真机复核；③WA-55 两条身份/发现用例并行抖动，根因未复现。

#### 2026-12-25 · 六轮：WA-09 收口（760 阅读列宽，按设计保留）

产品确认：设置页 1440 下居中留白**不收窄列宽**，保留 `kReadingContentWidth = 760`。

- **口径**：760 是会话 / 联系人 / 文件 / 设置共用的阅读型正文列宽，宽窗两侧留白为有意的阅读边距，与会话/历史/联系人同口径，非挤迫或错位缺陷；设置行（标签 + 开关/取值）在 760 下不局促。
- **处置**：WA-09 置 closed（by-design），本轮不改任何布局代码、不动列宽令牌。1440 下设置内容列两侧约 213px 留白属预期。
- **复核基线**：探针 27 组全过，tapSmall/unlabeled/clipHard/gapZero/centerOff 全 0；balance 0、imports 0、audit P0/P1/P2 0；analyze 清零。
- **仍 open（不变）**：启动占位灰框（缺陷 A）、松手残影真机复核、WA-55 并行抖动；右角热区转发与残影补绘待官方 CLI 产物装机复核。

#### 2026-12-25 · 七轮：缺陷 A 形态纠正——空白外框是未覆盖客户区透出壁纸（非阴影）

用户上传 1933×1303 截图并纠正此前描述：出现的不是「阴影变成灰框」，而是主窗一块未被引擎表面覆盖的客户区，透出桌面壁纸（失焦时停留、正常启动时一闪而过）。

- **像素取证（截图）**：外层浅蓝区与窗外天空壁纸同色（外 `#C1D5E0` ≈ 内 `#C2D6DF`），左侧未覆盖区透出岩石壁纸；内层为引擎已绘制的白色界面。即主窗客户区存在一块透明/未绘制区域，引擎表面矩形比主窗客户区小、偏向右下。
- **代码排除**：runner 仅主窗（`FLUTTER_RUNNER_WIN32_WINDOW`）+ 通知卡（`WISP_TOAST`，`WS_EX_LAYERED`）两个顶层窗；主窗未设 layered/透明扩展样式，无 acrylic/window 类插件（pubspec 仅 provider/shared_preferences/file_picker/crypto/lpinyin/basic_utils/ffi）。子视图挂接与 `WM_SIZE` 跟随与 Flutter stock 模板逐行一致（`SetChildContent` 挂父窗 + `MoveWindow` 到客户区；`WM_SIZE` 再 `MoveWindow` 子视图）。
- **本机过渡实测（隔离会话，640×480 虚拟屏）**：正常态主窗 `FLUTTERVIEW` 矩形与主窗完全一致；最大化态仅 7px 标准非客户边距；最小化/还原/取消最小化后两者仍对齐。本会话复现不出截图里的偏右下大矩形内缩，且 PrintWindow 为 Impeller/DirectComposition 黑帧读回，取不到真实合成帧。
- **未钉死项**：引擎表面在真实桌面某条过渡路径（启动首帧 / 隐藏→恢复 / 缩放移动）后未铺满客户区的触发条件，本隔离会话无法复现；不盲改自绘标题栏/NCCALCSIZE/边框几何（2.12.1、2.12.2、2.12.5 已三次几何回归）。
- **下一步候选（待官方 CLI 产物在真实桌面装机）**：①自测通道补主窗 vs `FLUTTERVIEW` 矩形对照读数，真机上直接给出是否内缩及差值；②显示/激活/移动路径对子视图再做一次对齐客户区的防御性 `MoveWindow`（同 stock 矩形，不改几何）；③首帧上屏前客户区底色与引擎表面收口。

#### 2026-12-25 · 八轮：几何门过渡态覆盖 + stock 对照结论（缺陷 A 仍 open）

- **几何门补齐过渡态**：`tools/window_geometry_check.py` 在 boot/两档静态缩放之外，接入 maximize→restore-after-max、minimize→restore-after-min 两段隐藏→露面路径；最大化态只要求 client==child 且不越出外框（保留系统边框），正常态仍 outer==client==child。隔离会话实测装机包 2.12.9+109：boot/restore-after-max/restore-after-min 三对齐 900×600；maximize outer(-7,-7,893,593)、client/child(0,0,886,586) 为 7px 标准边距；两档缩放被虚拟屏钳回并打 WARN，PASS 文案标注未实测。`py_compile` 过、脚本退出码 0。
- **stock 对照结论（代码层）**：与引擎仓库 `dev/benchmarks/complex_layout` 模板逐段比对，父/子窗管理与 stock 一致：类注册 `hbrBackground=0`、`WM_SIZE`/`WM_DPICHANGED`/`WM_ACTIVATE` 子视图 `MoveWindow`/`SetFocus`、`SetChildContent` 挂父窗、`FlutterWindow::MessageHandler` 末尾 `return Win32Window::MessageHandler` 把子视图跟随交回基类。Wisp 相对 stock 的原生偏离仅在 `flutter_window.cpp`：剥 `WS_CAPTION`+圆角偏好、`WM_NCCALCSIZE` 客户区铺满、`WM_NCHITTEST` 边缘热区、位置记忆恢复、补绘连扫。父/子 HWND 树上找不到偏右下内缩的来源。
- **未钉死项（不变）**：截图里未覆盖客户区偏右下、透出壁纸；若子视图 HWND 已铺满客户区（隔离会话探针三对齐），差值落在引擎交换链/合成层内部，runner 侧 HWND 矩形读不到。仍需真实桌面官方产物上的几何门读数 + 一帧可见合成图，才能区分「子视图 HWND 内缩」与「表面内部偏移」。不盲改 NCCALCSIZE/边框几何（已有三次几何回归前科）。
- **本地门禁**：`flutter analyze lib test` No issues；原生护栏 9/9 过。C++ 本机无 MSVC，编译链接以 CI/官方 CLI 产物为准。

#### 2026-12-25 · 九轮：露面/恢复路径子视图防御性重对齐 + 几何遥测（缺陷 A 仍 open）

- **本地编译环境纠正**：旧台账「本机无 MSVC」已过时。实测本机装有 MSVC `14.52.37025` + VS 自带 CMake/Ninja，`flutter build windows --release` 本地编译链接干净（约 20~40s 出 `build\windows\x64\runner\Release\wisp.exe`）。本地编译产物仅作兜底与自检，**不作验收产物**，实机验收口径仍只认官方 CLI 打包产物。
- **几何遥测（只读，不改几何）**：`flutter_window.cpp` 新增 `LogGeometry(tag)`，把主窗外框 / 客户区 / 子视图 HWND 矩形与可见/最小化/最大化态写进 `wisp_native_debug.log`，挂在 oncreate、first-frame、after-show、wmsize、showwindow、activate 六个节点。真机复现后读该日志即可区分「子视图 HWND 内缩」与「表面内部偏移」，不依赖连续帧录像。
- **防御性子视图重对齐**：新增 `SyncChildToClient()`——按当前客户区 `MoveWindow` 子视图并补发一次 WM_SIZE，逼引擎表面按当前客户区重排；已是同尺寸则为 no-op，不产生新偏移。挂到三处隐藏→露面 / 回焦路径：`MaybeShowOnStartup` 露面后、`RestoreWindow` 托盘恢复后、`WM_ACTIVATE` 回焦时。依据：隐藏态期间父窗矩形不变，露面不发 WM_SIZE，子视图交换链可能仍停在隐藏态布局；这是八轮列的候选②，本轮落地。
- **本地隔离会话实测（640×480 虚拟屏）**：GEO 读数 oncreate / first-frame `outer==client==child=(0,0,900,600)`，本会话链路无偏移；窗口按托盘启动保持 `vis=0`，不触发 after-show/activate。`flutter analyze lib test` No issues；非 golden 627 过；原生护栏 9/9 过；本地 release 构建成功。
- **仍 open（不变）**：①缺陷 A 在真实桌面某条过渡路径触发的表面未铺满，待官方 CLI 产物装机后用 GEO 日志 + 可见合成图定位；②松手残影是否被连扫彻底清掉，真机复核；③右角热区转发真机复核；④WA-55 两条身份/发现用例并行抖动，根因未复现（禁止加盲重试）。

#### 2026-12-25 · 十轮：2.12.10 发版收口（界面小修 + runner 硬化，缺陷 A/B/C 仍 open）

**本轮改动**

- WA-52 分段选择器外层容器加高（桌面 34 / 触屏 40），内格触屏 ≥32、桌面 ≥24；WA-53 禁用按钮改 0.45 不透明度，不再压 Material 灰底；WA-56 长名称/长路径单行省略号，值列包 Flexible，防硬切与溢出。
- runner：子视图把非客户区按下/松开转发主窗，四边四角起系统缩放循环；拖放/缩放松手后补绘连清扫旧帧；露面/托盘恢复/回焦按当前客户区 `SyncChildToClient` 重对齐；新增只读 GEO 几何遥测。

**门禁（本机）**

- `flutter analyze lib test` No issues；非 golden **627 过**；含 golden 全量 **666 过 / 0 败**；原生护栏 **9/9**；本地 `flutter build windows --release` 编译链接干净。
- 重录 `15-release-notes.png`（当前 v2.12.10、共 111 版）+ 前序 6 张 golden；探针快照提交前已 `git checkout` 还原。

**发版事实（CI / 产物 / 装机）**

- CI run `51773223510`（tag v2.12.10，headSha `c4f985a`），最终 **success**：Analyze & test ✓；windows / linux / android / macos ✓；Publish GitHub Release ✓。首跑 `51769267184` 的 macOS 作业在 `macos-latest`（已迁 macOS 26 池）排队约 15 分钟拿不到 runner 被取消、发布作业跳过；工作流把 macOS 显式钉到 `macos-15` 独立池，移动标签到新提交后重跑，macOS 立刻分到 runner 编译打包。
- Release `v2.12.10`：11 个产物 + `update.json`。Windows setup.exe 15,182,883、msi 15,814,656、便携 zip 18,599,815；macos dmg 29,448,225 / zip 26,145,475；linux AppImage 25,963,000 / deb 16,109,924 / rpm 16,101,529 / tar.gz 16,163,237；android apk 32,784,546。
- 本地下载 Windows setup.exe 复核：15,182,883 字节，SHA256 `446f31855f1aac1fdf01882d98ac818a44cb1c1665daa5e15b271f4a0b29e002`，与 `update.json` windows 条目 **MATCH**。
- 清单四枚 sha256：windows `446f3185…29e002`；macos `0b0bbd9e…08d3c7`；linux `e0e50998…35dce73`；android `ff57fe78…6e8f3e`。
- 装机官方包后，`C:\Program Files\Wisp\wisp.exe` 读回 **2.12.10+110**（ProductVersion / FileVersion 一致）。
- GEO 日志已在真机落盘：`wmsize` 过渡态可见 child 相对 client 偏移，`activate` 回焦后 outer==client==child 三对齐；缺陷 A 仍需可见合成图 + 明确复现路径定位，**未声称已修复**。

**仍 open（不变）**

- 缺陷 A（未覆盖客户区透出壁纸）、B（松手残影）、C（右角热区）真机目视复核；WA-55 两条身份/发现用例并行抖动根因未复现。

**变更记录**

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-25 | 2.12.10 界面小修 + runner 硬化 | WA-52 分段触控高度、WA-53 禁用态 0.45 透明度、WA-56 长文本省略；runner 非客户区消息转发、松手补绘连扫、露面/回焦子视图重对齐、GEO 遥测；版本/清单/基准同步 2.12.10+110；门禁全绿；CI run `51773223510` 四平台 + Release success；macOS 钉到 macos-15 池绕开 26 池排队；Windows 包哈希 MATCH；装机读回 2.12.10+110 |

## 2.12.11 · 联系页间距 / 设备向措辞 + 文件页分段裁切（2026-12-25）

### 范围

装机后反馈三处界面问题：①联系页「附近设备」分区行与下方设备列表之间无间距；②「联系人」称谓不符合设备对设备互传定位；③文件页顶部分段（全部 / 发送 / 接收）被顶部裁切，遗留多版此前门禁未抓到。

### 结论（三处修复）

- **文件页分段裁切（根因）**：`history_page.dart` 把共享 `WispSegmented` 包在写死高度的 `SizedBox`（桌面 34 / 触屏 40）里；轨道 4px 内边距把内格压到 26 / 32，选中白块上下被切、未选中文字发虚。去掉外层写死高度，分段按自然高度撑开（与设置页三处同规格），保留宽度约束（桌面 296 / 触屏全宽）；自然高内格 ≈34，触屏 ≥32、桌面 ≥24 仍达标。
- **附近组间距**：`contacts_page.dart` 仅当 nearby 非空时，在入口行与首台附近设备之间插 8px `SizedBox`（稿 sp-2）；附近为空不产生多余间距。
- **措辞设备向**：可见 UI「联系人」相关标题 / 搜索 / 资料 / 保留菜单统一改为「设备」（导航标签、联系页标题 / 搜索 / 空结果 / 资料 / 菜单、聊天页资料按钮与抽屉、会话页保留菜单、设置页标识来源说明）；内部标识符与历史 release notes 条目不动。

### 复验记录（本机）

- `flutter analyze lib test` No issues；`check_balance.py` 0；`check_imports.py` 0；`audit.py --all` P0 / P1 / P2 0；全量 `flutter test` **666 过**。
- 本地 `flutter build windows --release` 编译链接干净；几何门 boot / restore-after-max / restore-after-min 三对齐 900×600，两档缩放被 640×480 虚拟屏钳回打 WARN（同既有基线）。
- 自测 10/11；唯一未过 `main_not_black_activate` 与装机基线包逐位相同（mean 58.69 / dark 0.436），判为既有阈值 / 环境读回事项，非本轮回归。
- 基准重录：`15-release-notes`、联系页 / 历史页明暗与主壳受影响基准随文案与自然高重录；探针快照提交前已 `git checkout` 还原。

### 发版事实（CI / 产物 / 装机）

- CI run `51785912836`（tag v2.12.11，headSha `175ccb2`），最终 **success**：Analyze & test ✓；windows / linux / macos / android ✓；Publish GitHub Release ✓。
- Release `v2.12.11`：11 个产物 + `update.json`。Windows setup.exe 15,181,934、msi 15,806,464、便携 zip 18,600,129；macos dmg 29,450,576 / zip 26,145,513；linux AppImage 25,963,000 / deb 16,109,958 / rpm 16,101,560 / tar.gz 16,163,477；android apk 32,784,826。
- 本地下载 Windows setup.exe 复核：15,181,934 字节，SHA256 `84f53e9e7ff3bbb56234f03db2871d999b86f87be96551e07772f6b775e0485d`，与 `update.json` windows 条目 **MATCH**。
- 清单四枚 sha256：windows `84f53e9e…e0485d`；macos `b9a37a20…165532`；linux `e961d0ad…8effc8`；android `53d56713…688b06`。
- 官方安装包静默装机，`C:\Program Files\Wisp\wisp.exe` 读回 **2.12.11+111**（ProductVersion / FileVersion 一致）。
- 取证限制同前：本会话取交互式合成帧为黑帧（Impeller GPU 面），三处修复的目视以重录基准图、门禁与装机读回为佐证；缺陷 A / B / C 真机目视复核与 WA-55 仍 open，未声称已修复。

### 变更记录

| 时间 | 任务 | 条目 |
| --- | --- | --- |
| 2026-12-25 | 2.12.11 界面收口 | 文件页分段去写死高度；附近设备组 8px 间距；「联系人」可见措辞统一改「设备」；版本 / 清单 / 基准同步 2.12.11+111；本机门禁全绿；CI run `51785912836` 四平台 + Release success；Windows 包哈希 MATCH；装机读回 2.12.11+111 |

