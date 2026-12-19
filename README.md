# Wisp

> 只在近处发生的传递。

Wisp 是一个局域网文件互传工具，用 Flutter 重写 LocalSend 的体验层：
**不联网、不注册、不经过任何服务器**，两台设备在同一 Wi-Fi 下直接点对点传输。

---

## 一、为什么叫 Wisp

`wisp` 原意是"一缕轻烟、一束微光"——轻、短、只存在于附近，散开就没了。
这正是这类软件的行为：文件只在两米之内流动，出了这个房间什么都不剩。

| 维度 | 说明 |
| --- | --- |
| 贴合特性 | 轻量、短距、转瞬即逝，对应"局域网直传、不留痕迹" |
| 重名风险 | 4 个字母的英文实词，不在文件传输/网盘/通讯类目里；与 AirDrop、NearDrop、Snapdrop、LocalSend 均无字形或读音冲突 |
| 复杂度 | 单音节、一个词、五个字母以内，中英文都容易读（"威斯普"或直接叫 Wisp） |
| 可延展 | 图标天然可以做"一束散开的光"，与产品动作（发送）同构 |

视觉语言沿用这个意象：**一个点 + 两道向右散开的弧**，就是"轻声传到隔壁"。

---

## 二、与 LocalSend 的关系

- **协议完全兼容**：沿用 [LocalSend Protocol v2.2](https://github.com/localsend/protocol)（组播 `224.0.0.167:53317`、`/register`、`/prepare-upload`、`/upload`、`/cancel`），
  Wisp 与官方 LocalSend 客户端可以互相发现、互相收发。
- **重构的是体验层**：信息层级、动效、操作路径、命名与图标全部重做，网络语义保持不变。
- **没有私有格式**：文字消息也按协议惯例落成 `.txt` 传输，不引入自定义信封。

---

## 三、界面结构

四个一级页面，**会话在最前**——常用设备就那么几台，每次都从"附近有谁"重新认一遍人是浪费：

| 页面 | 回答的问题 | 关键设计 |
| --- | --- | --- |
| 会话 | 刚才聊到哪、现在发给谁 | 默认落地页。宽窗三栏（导航 / 会话列表 / 消息流），窄窗列表与聊天互推；列表分「置顶·保留的联系人 / 最近会话 / 临时会话 / 已归档」四组——分组只回答"这台设备有没有身份"，不再看消息条数 |
| 联系人 | 都有谁、附近有谁 | 附近设备在最上（头部常驻「立即扫描」，空态与手动输入 IP 也在），下面按拼音 A–Z 分的身份列表，置顶组在前、归档组折叠在末尾 |
| 文件 | 传过什么 | 按天分组；顶部三块「全部 / 发送 / 接收」是筛选按钮（再点一次回全部），点任意一条弹出「再次发送 / 打开所在目录 / 删除这条记录」 |
| 设置 | 怎么改行为 | 六组：本机 / 网络 / 接收 / 外观 / 系统 / 关于，每项都写清"改了会发生什么" |

发送不占导航位：它在会话里发起（聊天页的 + 菜单），或者在会话页右上角「新消息」里先选设备再选文件。**发送不跳全屏页**——Wisp 是聊天形态的产品，进度就地长在会话上；全屏传输页只是从进度条点开的详情。

**进度只有一个来源**：进行中的传输（收发都算）都挂在会话上——会话列表副标题显示「正在发送 / 正在接收 · x%」，打开会话顶部是同一条进度条（`TransferBanner`，出站带取消）。接收方以前只有桌面通知卡，应用内完全看不到进度；现在收发读的都是 `AppState.sessions` 里的同一个 session。发送时的全屏传输页保留为"详情页"，不再算另一套进度。

**鼠标的次级动作**：会话行右键出「打开会话 / 删除会话」菜单，历史记录、联系人、附近设备右键等同长按，桌面用户不需要学长按。


设置 → 关于 → **更新日志**：每个版本改了什么、当前装的是哪版，一目了然。数据集中在
`lib/core/release_notes.dart`——发新版本时加一条 `WispReleaseEntry`、把
`currentVersion` 和 pubspec 的 `version:` 同步改掉即可，弹层高亮和版本行显示都会跟着走。

设置 → 关于 → **检查更新**：优先读 Release 附件里的 `update.json`
（`releases/latest/download/update.json`，由 CI 在发版时生成，**带四个平台的 sha256**），
读不到再退回仓库根目录那份手工清单，官方源连不上时自动换加速镜像重试。
清单格式与仓库地址见 `lib/services/update_service.dart` 顶部注释
（`WispUpdateSource.repoOwner` / `repoName` 两行指到真实仓库即可启用）。

**一键更新必须校验**：清单给出本平台 sha256 时，下载完逐字节比对；不符就删包、
换下一个源，并明确提示"校验失败"（不会被后续镜像的网络错误盖掉）。清单没有校验值时
拒绝自动安装，只保留「仅下载」——否则等于"从第三方镜像下个 exe 就提权运行"。
无论检查成败，弹层都列出 **官方源 + 全部加速镜像** 的下载入口（前缀代理形式
`https://ghfast.top/https://github.com/...`），由用户自己挑，不做自动切换
（自动改写下载源有供应链风险）。镜像失效就更新 `WispUpdateSource.mirrors` 列表。

设置 → 关于 → **自动检查更新**：频率可选 每次启动 / 每天 / 每周 / 关闭（默认每天）。
到点后台静默比对一次，发现新版本只弹一条提示并存进 `pendingUpdate`，
设置页入口会显示"新版本 v…"，绝不自动下载安装。应用长期不重启时由
30 分钟一轮的兜底轮询放行到点检查；上次检查时间落在 `lastUpdateCheckMs`，
失败也算查过，避免断网时反复请求。手动「检查更新」与自动检查共用这套
闸门（`WispUpdateCadence`），刚手动查完不会被自动检查重复请求。

### 配色（1.0.10 起）

界面、图标、桌面通知卡共用同一套取值，全部集中在
`lib/core/design/app_colors.dart`；原生层的 `kBrand` / `kText` / `kLine` 等常量
（`windows/runner/flutter_window.cpp` 顶部）与之逐值对齐——**改色必须两边同时改**，
否则会出现"界面青绿、通知卡另一样"的割裂。

| 角色 | 值 | 用在哪 |
| --- | --- | --- |
| 品牌深 / 浅 | `#0E7C86` → `#23A2A9`（渐变） | 主按钮、雷达、进度环、选中态 |
| 点缀珊瑚 | `#FF7A59` | 图标上那颗数据点、服务器类型头像，用量极小 |
| 浅色底 / 卡片 / 分隔 | `#F7F6F2` / `#FFFFFF` / `#E5E2DA` | 暖中性，和图标那层暖白底同源 |
| 深色底 / 卡片 / 分隔 | `#0A0F10` / `#111A1B` / `#233032` | 带一点青的墨色，不是纯黑 |

主按钮禁用态**不靠整体淡化**（青绿压到 45% 透明度在暖白底上会发灰发脏），
而是换成浅底 + 次级文字，一眼能看出"这不能点"。

---

## 四、动效原则

| 场景 | 处理 | 理由 |
| --- | --- | --- |
| 页面切换 | 340ms 淡入 + 4% 上浮 | 建立层级，不用大幅位移打断视线 |
| 列表出现 | 每项延迟 45ms，最多累计 8 项 | 有节奏感，但长列表不会让人等 |
| 底栏切换 | 指示块 260ms 滑动 + 图标微缩放 + 触感 | 手指和视觉反馈同步 |
| 雷达 | 单控制器驱动三圈，相位差 1/3 | 省资源，节奏均匀 |
| 进度 | 环形 420ms 缓动，数字随弧线走 | 进度不会"跳"，速率文字用滑动采样平滑 |
| 按钮按下 | 0.975 缩放，180ms | 只给"按下去了"的确认，不做花哨回弹 |

所有时长集中在 `lib/core/design/app_motion.dart`，改一处即全局生效。

---

## 五、目录结构

```
lib/
├── main.dart                 入口：初始化状态、系统 UI
├── app.dart                  MaterialApp + 启动页
├── core/
│   ├── constants.dart        协议常量（端口、组播、端点）
│   ├── design/               色板、主题、动效令牌
│   └── utils/                格式化、文件选择
├── models/                   Device / TransferSession / TransferRecord
├── services/
│   ├── discovery_service.dart    组播发现 + 网段扫描兜底
│   ├── receiver_service.dart     接收端 HTTP(S) 服务
│   ├── sender_service.dart       发送端：prepare → upload
│   ├── settings_service.dart     偏好持久化
│   ├── desktop_service.dart      托盘 / 桌面通知卡的 MethodChannel 封装
│   ├── notification_router.dart  两种提醒落点（应用内 / 桌面通知卡）的唯一判定
│   └── history_service.dart      历史持久化
├── selftest/selftest.dart    命令行自测入口（--wisp-selftest / --wisp-send）
├── state/app_state.dart      全局状态中枢（ChangeNotifier）
└── ui/
    ├── shell/                主容器 + 接收拦截
    ├── pages/                附近 / 发送 / 记录 / 设置 / 传输
    ├── flows/                发送流程编排（含 PIN 重试）
    └── widgets/              卡片、底栏、雷达、进度环、设备行
```

分层原则：**UI 不碰 socket，service 不碰 Widget**。
网络事件通过回调推给 `AppState`，界面只读状态、只调方法。

---

## 六、运行

```bash
flutter pub get
flutter run                # 手机/桌面均可
flutter run -d windows     # 指定桌面端
```

各平台图标已从 `assets/icon/` 生成好了（含 Android 自适应图标）。改了图标源文件后重新生成：

```bash
dart run flutter_launcher_icons          # 从 assets/icon 生成各平台图标
bash tools/gen_cert.sh                   # 换发自签证书（内置了一张 10 年期的，一般不用跑）
```

> 环境要求：Flutter 3.24+（Dart 3.5+）。Android 需 7.0+，iOS 14+，桌面端无特殊要求。

### Windows 安装包

Release 里 Windows 给三种形态，装的是同一份程序（默认落到 `Program Files\Wisp`），选一种即可：

| 文件 | 用途 |
| --- | --- |
| `wisp-windows-x64-<v>.zip` | 便携版，解压即用，不写注册表 |
| `wisp-windows-x64-<v>-setup.exe` | Inno Setup 安装包；**客户端的一键更新走这个** |
| `wisp-windows-x64-<v>.msi` | MSI，给 Intune / SCCM / GPO 批量部署 |

MSI 支持静默安装与日志，适合脚本化分发：

```powershell
msiexec /i wisp-windows-x64-1.0.24.msi /qn          # 静默安装
msiexec /i wisp-windows-x64-1.0.24.msi /qn /l*v install.log   # 带详细日志
```

MSI 定义在 `packaging/windows/wisp.wxs`（WiX v5），由 CI 用
`dotnet tool install --tool-path .wix-tool wix --version 5.0.2` 构建。
**版本号必须锁在 v5**：WiX v6 起要求接受 OSMF 商业条款，构建会直接报 WIX7015。

### 端口

| 类型 | 协议 | 默认端口 | 说明 |
| --- | --- | --- | --- |
| 发现 | UDP | 53317 | 组播 `224.0.0.167` |
| 传输 | TCP | 53317 | HTTP(S) REST |

端口可在 设置 → 网络 → 监听端口 里修改。**同机跑两个 LocalSend（官方 + Wisp）必须改端口**，否则两个 HTTP 服务会抢 53317。

防火墙放行 Wisp 的 TCP + UDP 即可。路由器若开启 AP 隔离，设备之间会互相看不见——
这时用「会话」页右上角「新消息」里的「手动输入 IP 连接」，或在设置里把发现方式切成「扫描」。

**发现不到设备时按这个顺序排查**（前三条是 Windows 上最常见的原因）：

1. **防火墙**：首次运行 Windows 会弹窗询问网络访问，必须勾选「专用网络」并允许；
   如果当时点了取消，去「Windows 安全中心 → 防火墙 → 允许应用通过防火墙」里把 Wisp 的
   **专用/公用** 两列都勾上。TCP 53317 被拦时，对方的 register 打不进来，我们这边永远空列表。
2. **网络位置**：Windows 把 Wi-Fi 标成「公用网络」时，默认策略更严。改成「专用网络」。
3. **两端不在同一网段**：手机连的是 5G 频段、电脑插的是另一台路由器的网线，这类情况扫描也扫不到，
   用「手动连接」直接填对方 IP 最快。
4. **AP 隔离 / 访客网络**：路由器把客户端互相隔离了，任何发现手段都无效，只能手动填 IP。
5. 仍不行时看 设置 → 网络 → 本机地址 是否取到了正确的局域网 IP（有 VPN / 虚拟网卡时可能取错，
   可在「网络接口」里手动指定）。

### 桌面端特性（Windows）

- **苹果风格图标（方案 C「不分彼此」）**：青绿 squircle 底 + 白色消息卡（带气泡尾巴与两条文字线）+ 白色描边文件卡 + 右上角珊瑚圆点，对应「文字、图片、文件都只是同一条会话里的一条消息」。矢量源是 `assets/icon/wisp_icon.svg`；`tools/gen_icon.py` 从两张 1024 源图缩放分发到 7 档 ico、macOS/AppIcon、iOS/AppIcon、Android mipmap 与自适应前景、Web icons（共 47 个资产）。Windows / macOS 通知卡左上角的迷你 logo 由原生层现画（GDI+ / NSBezierPath），已按同一份 SVG 归一化坐标重画成方案 C 的两张卡构图，改图标时两处要一起改；macOS 菜单栏图标是 20pt 单色模板图，系统会自动着色，只保留主卡轮廓与实心面积，不套用彩色构图。桌面层品牌色（托盘徽章、通知按钮）与应用内主色同源，都是这套青绿，见上节「配色」。
- **关闭最小化到托盘**：点右上角关闭只是收进托盘，后台继续接收文件；托盘右键可退出。设置里可以关掉这个行为。
- **自绘通知卡片**（主窗口隐藏时）：托盘图标播放品牌色圆点的呼吸徽章动画（8 帧正弦渐隐渐显），右下角滑入一张与全局设计语言一致的通知卡——询问态（迷你图标 + 标题 + 正文 + 等宽的「接收/忽略」按钮）→ 进度态（进度条 + 百分比）→ 完成态（「打开目录/关闭」），进度更新会自动顺延存活时间；点卡片空白处打开主窗口，其余自动收起，不用系统 toast。
- **通知分流（互斥不打扰）**：两种提醒（应用内弹层 / 桌面通知卡）由 `lib/services/notification_router.dart` 一处判定，规则见下节。桌面通知卡由 `DrawCardContent` 统一绘制，字体、行距、按钮、进度条完全一致。
- **拖拽发送**（1.0.11；"拖到人身上"为未发版改动）：把文件 / 文件夹从资源管理器拖进主窗口，原生层接住 `WM_DROPFILES`，除了 UTF-8 路径，还回传 `DragQueryPoint` 的落点（客户区物理像素，Dart 侧除以 `devicePixelRatio` 换成逻辑坐标）。于是同一个手势有两种去向：**落点在某个会话行 / 联系人卡 / 附近设备卡上**，就直接打开那台设备的会话并发出去（对端不在附近时只开会话，明确提示"这次没发出去"，不偷偷塞进待发清单）——**落点优先于"当前正开着的会话"**，聊天页开着 A 时把文件扔到 B 的行上，发的是 B；**落在空白处**，若正开着某个会话就直接发给它，否则进待发清单 + 发送页。文件夹自动递归展开（保留「根目录/相对路径」层级，接收端能还原目录结构），拖进来的内容与已选内容按路径去重，全是快捷方式或没有读取权限的路径时明确提示。命中表在 `lib/services/drop_targets.dart`（登记的是"取当前 Rect 的回调"而不是缓存矩形，滚动、缩放后不会发错人），行级包装是 `lib/ui/widgets/drop_target.dart`。自动化验证用 `tools/probe_drop.dart --x N --y N`：自造 `HDROP` 内存块投递真实的 `WM_DROPFILES` 并指定落点，覆盖「原生解析 → 通道 → 命中 → 直发/待发清单」整条链；`test/drop_onto_device_test.dart` 覆盖命中与离线语义。
- **历史记录逐条操作**（1.0.11）：点任意一条记录弹出操作面板——**再次发送**（源文件还在原位时，把文件放回待发清单并对端仍在线时自动选中，旧记录没有存路径则提示）、**打开所在目录**（入站记录直达落盘目录）、**删除这条记录**（只删本机记录，不影响已传文件）。出站记录保存源文件路径、入站记录保存落盘目录与对端 IP，旧版本的历史记录缺这些字段也能正常显示，只是没有对应操作。
- **通知分流规则**（判定只看一个维度：主窗口「可见且是当前激活窗口」）：

  | 主窗口 | 提示方式 |
  | --- | --- |
  | 开着且是激活窗口 | 应用内弹层 |
  | 没开 / 开着但被切走 | 桌面通知卡 |

  任何时刻主窗口重新获得焦点（点任务栏、Alt+Tab、点通知卡空白处），桌面通知卡立刻退场，改由应用内弹层接管。
- **最小窗口 420×690**：宽度限制来自布局（再窄会错位），高度按「最窄宽度下会话页一屏放得下、不出现滚动」标定。`test/goldens/14-min-window.png` 与其中的 `maxScrollExtent == 0` 断言盯着这条线。
- **横竖屏自适应**：竖屏保持底部导航 + 单栏（手机观感）；横屏 / 宽窗口自动切到**左侧导航栏 + 多栏布局**——不是把元素拉宽，而是重新排布：会话页「列表 + 消息流（+ 身份卡）」三栏常驻（≥900 逻辑宽，见 `lib/ui/responsive.dart`）、联系人页设备变网格、设置页分组两列、文件页内容居中限宽。判定见 `lib/ui/responsive.dart`（`isWideLayout`）。
- **服务守护**（设置 → 系统 → 服务守护）：可选安装一个 Windows 服务（WispKeepAlive）。应用被误关、崩溃时自动拉起，开机登录后自动恢复；托盘「退出」属于用户主动行为，服务会尊重（写入标记文件，不再拉起），下次手动启动或重新登录时自动解除。安装/卸载各触发一次 UAC 授权。装好之后会多出一行「**重启守护服务**」——服务卡在停止中、或应用被反复拉起时用它（`sc stop` 之后要等约 3 秒 SCM 才允许 `sc start`，代码里用 `ping -n 4` 等这段，比 `timeout` 命令在无控制台时可靠）。

### 桌面端特性（macOS）

Windows 那套「托盘 + 自绘分层窗口」在 macOS 上没有对应物，1.0.31 用 AppKit 重新做了一遍，
实现集中在 `macos/Runner/WispOverlay.swift`，语义与 Windows 逐条对齐（同一批通道方法名、
同一套事件名、同一组卡片尺寸与存活时间）。

- **关窗驻留菜单栏**：关掉主窗口后 `setActivationPolicy(.accessory)`，Dock 图标消失，入口只剩
  菜单栏图标（模板图按应用图标的构图重画，深浅色菜单栏自动适配）；有新请求时图标变红。
- **通知卡**：`NSPanel`（`borderless` + `nonactivatingPanel` + `statusBar` 层级 +
  `canJoinAllSpaces/fullScreenAuxiliary`），右下角淡入，询问/进度/完成/取消四种模式，
  存活 30s / 8s / 3s，按钮点击回调与 Windows 完全相同（`accept` / `dismiss` / `openFolder`）。
  淡入只改 `alphaValue`、**不动位置**——位置一动，动画丢帧就会让卡片停在屏幕外，
  这正是 Windows 上「通知要第二次才出现」的成因，不在这里重犯。
- **通知分流与 Windows 共用同一份判定**（`lib/services/notification_router.dart`），
  所以三个平台「什么时候弹卡片」不会各说各话。
- **状态回传**：`windowState` 带 `visible` + `active`（三个 `ball*` 键恒为 false），`surfaceStatus` 带
  `visible` + `drawn`。Dart 的「发 → 查 → 没出来就重发」闭环依赖这两个字段，缺一个就会
  每次都判失败、连发两次再放弃。
- **收尾代次（generation）**：收起的淡出是异步的，期间又弹了新卡片时，旧的完成回调不能把新
  窗口 `orderOut` 掉——每个延迟动作都记代次，对不上就什么都不做。

#### 主窗口拖拽发送（`macos/Runner/WispDropView.swift`）

从访达把文件或文件夹拖进主窗口，会浮出一层「松手即可发送」的提示，松手后走上 `onFilesDropped`
→ `addDroppedPaths`，与 Windows 的 `WM_DROPFILES` 是同一条 Dart 处理器（文件夹展开、去重、
命中判断、切发送页全在那边，原生层只管交路径）。

**macOS 目前还没回传落点**（只有 `paths`），所以 `addDroppedPaths` 拿不到坐标时会退回老路：
一律进待发清单 + 发送页。"拖到某个人身上直发"这条只在 Windows 生效，要做齐得在
`WispDropView.swift` 的 `performDragOperation` 里补一次 `convert(event.locationInWindow, from: nil)`
并按 `devicePixelRatio` 换算——注意 AppKit 的原点在左下、Flutter 在左上，别直接照抄。

难点只有一个：这一层盖在 FlutterView 上面，凭什么不挡点击。答案是**拖拽与鼠标走两条不同的派发
路径**——拖拽会话里 AppKit 直接枚举注册过 `registerForDraggedTypes` 的 view，不走 `hitTest`；
普通鼠标事件才走 `hitTest`。所以这一层 `hitTest` 一律返回 `nil`：指针事件穿透给 Flutter，
拖拽照收。`test/macos_channel_parity_test.dart` 用正则盯着这个 `nil`，改成 `super.hitTest(...)`
会立刻失败——那种改法下拖拽看起来还是好的，主界面却整块点不动，是最难靠肉眼发现的一类回归。

路径在 `draggingEntered` 时取一次缓存，`draggingUpdated` 只读缓存（拖几百个文件时每次重新
反序列化 URL 会明显发涩），松手时再取一次以当时真实内容为准。

### 开机启动（Windows / macOS / Linux）

设置页「系统」里的「开机启动」只做一件事：**登录系统时自动运行 Wisp**。它和另外两项是独立的——「静默启动」管的是启动时露不露主窗口，「服务守护」管的是崩了以后自动拉起（Windows 服务，要 UAC）；开机启动走的是当前用户自己的登录项，不需要管理员授权。

| 平台 | 实现 | 真实状态从哪查 |
| --- | --- | --- |
| Windows | `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 的 `Wisp` 值 | 回读注册表，且只认指向当前 exe 的项 |
| macOS 13+ | `SMAppService.mainApp`（出现在系统设置的「登录项与扩展」） | `SMAppService.status == .enabled` |
| macOS 12 / SMAppService 被拒 | `~/Library/LaunchAgents` 里的 `RunAtLoad` plist | 文件是否存在 |
| Linux | `~/.config/autostart/wisp.desktop`（纯 Dart，不碰 runner 的 C 代码） | 文件存在且未被 `Hidden=true` / `X-GNOME-Autostart-enabled=false` 禁用 |

三条共同规矩：

- **状态一律回查系统**，不存本地设置。用户完全可能在系统设置里手动关掉登录项，本地记着「开」就是个骗人的开关。进入设置页和每次切换后都会再查一次；写完不生效会回滚开关并提示，不会假装成功。
- **只认自己这份安装**。另一份 Wisp 留下的注册表值 / desktop 文件不会让开关显示「已开启」——否则用户点关闭也删不掉它。
- 三个容易踩的坑：Windows 的 exe 路径含空格必须加引号（否则 Run 项会把 `C:\Program` 当程序）；AppImage 的 `Platform.resolvedExecutable` 指向 `/tmp/.mount_XXXX` 临时挂载目录，写进 autostart 下次开机必然失效，必须优先用 `APPIMAGE` 环境变量；Wisp 的 macOS 产物是 ad-hoc 签名，`SMAppService.register()` 可能被系统拒绝，这时退回 LaunchAgent，而不是给一个永远打不开的开关。

`test/launch_at_login_test.dart` 覆盖上述纯 Dart 分支（含回查失败、系统禁用、别的安装残留）；`test/macos_channel_parity_test.dart` 守着"三端都得有实现、都得回查"的源码契约。

### 发现机制（与官方 LocalSend 互通）

1. **组播 announce**：向 `224.0.0.167:53317` 广播自己的信息（UDP JSON），启动时连发 5 次再转 3 秒心跳；
2. **单播 register 回应**：收到对方 announce 后，用 HTTP POST /register 单播回应（声明的协议不通会自动换另一种）；
3. **接收 register**：对方主动来握手时，把它的信息收进设备列表——**这一步是发现官方客户端的唯一途径**（官方只回单播，不再发组播）；
4. **网段扫描兜底**：逐个私网地址 POST /register，并发 32 路、单点 1.2s 超时，可设置周期（15/30/60 秒）。

这条链路上有几个不显眼但致命的坑，都已经修掉，改动时别再退回去：

- **UDP 必须绑 `anyIPv4`**，不能绑本机单播地址。绑单播地址时组播报文的目的地址是 `224.0.0.167`，能不能收到完全看系统把组播组挂到了哪块网卡——表现就是「有时能发现、有时一台都看不到」。
- **组播出口必须钉在连局域网的那块网卡上**（`IP_MULTICAST_IF`，见 `_pinMulticastInterface`）。装了 VPN / Hyper-V / WSL 之后系统默认路由往往不走物理网卡，announce 从错误网卡发出去，局域网里的官方客户端一个包都收不到——这正是「Wisp 能看到对方、对方搜不到 Wisp」的成因。Dart 的 `multicastInterface` 至今没实现（调用直接抛 `UnimplementedError`），只能走 `setRawOption`；`IP_MULTICAST_IF` 常量 Windows/macOS/iOS 是 9、Linux 是 32。
- **不要往 `255.255.255.255` 补发广播**。Windows 上打到不可达广播地址会积累 ICMP 错误，下一次 `receive()` 直接抛异常，反而把组播 socket 拖进「收不到也发不出」的状态。
- **`receive()` 要 try-catch**，并且一次 `read` 事件要排空接收队列（`while (receive() != null)`）。一次事件可能对应多个数据报，只取一个就走会丢掉同刻到达的其它 announce。
- **socket 要能自愈**：连续 3 次发送失败或 stream 报错就关掉重建（延迟 2 秒），别让发现功能永久静默。
- **`multicastLoopback` 必须为 true**。它是发送端选项，关掉之后连本机其它进程都收不到——同机跑官方客户端做对照测试时，双方会彻底看不见彼此。
- **组播端口固定 53317**（`WispProtocol.multicastPort`），不跟随自定义 HTTP 端口；用户把监听端口改成别的值后，组播仍要在协议端口上收发。
- **不按「本机 IP」过滤来包**，自己的包靠 fingerprint 比对排掉。否则同机的第二个实例永远发现不了。
- **设备 60 秒未刷新自动下线**（`AppState._sweep`），离线设备不会一直挂在列表里。
- **本机地址变化自动重建链路**（同上，每 15 秒巡检一次）：换 Wi-Fi、插拔网线、VPN 启停后组播 socket 还绑在旧地址上就永远发现不到人，以前必须重启应用。

设置 → 网络 → **发现状态** 会直接给出结论：组播有没有加入、最近一次广播发在什么时候、最近一次收到别人的广播是什么时候。对方搜不到你时先看这一行——「广播尚未发出」是出站问题，「暂无广播」是入站问题（路由器隔离或防火墙）。

### 识别用户名（可选）

设置 → 本机 → 识别用户名。规则是**同名才互相可见**（去掉首尾空格、忽略大小写）：

- 你填了名字：只看得到填了同一个名字的设备，**也只有它们看得到你**；
- 你留空：只看得到同样留空的设备——设了名字的设备会互相隐藏，不会出现在你的列表里；
- 官方 LocalSend 没有这个字段（等同于留空），所以设了名字之后就看不到它，它也看不到你。

这条规则在四个地方同时执行，少一处就等于没设：

1. 组播/扫描收到设备信息时（用户名不同：不记进列表，也不回 `register`）；
2. 本机服务端的 `/register`（对不上直接 403，否则对方扫一遍网段就知道我们在）；
3. 本机服务端的 `/prepare-upload`（对不上 403，防止拿着旧记录或组播里看到的地址直接推文件）；
4. 界面列表（兜底，手动连接也走这条）。

**能保证什么、不能保证什么**：它挡的是"同一局域网里误看到别人"和"随手就能把文件推给你"，
不是加密意义上的隔离——组播报文本身是广播的，同一网段抓包仍能看到设备名和 IP；
旧版本客户端（≤1.0.21）没有这套规则，仍可能把你显示出来。真要隔离，靠 VLAN 或热点。

### 稳定性与资源占用

桌面端是要长期挂着的，所以凡是"会一直涨"的东西都设了上限：

| 项目 | 上限 | 说明 |
| --- | --- | --- |
| 传输历史 | 120 条 | 磁盘与内存同步截断，之前只有磁盘截断、内存里一直涨 |
| 会话列表 `sessions` | 只留进行中的 | 结束的会话在 `_finishSession` 里清掉 |
| 去重集合 `_finished` | 256 条 | 超过就整份重置，它只用于"只记一次" |
| 文件 token 索引 | 随会话释放 | `_dropSession` 同时清 `_tokenIndex`，否则每次传输都留一撮 |
| 原生诊断日志 | 512 KB | 超了整份重写；渲染每帧失败时不设限能写满磁盘 |
| 设备列表 | 60 秒 TTL | 离线设备自动下线 |

另外两处：

- **失败/中断的接收会删掉半截文件**。以前 `_handleUpload` 出错只关流，下载目录里会慢慢堆满残缺文件。
- **UDP 组播 socket 能自愈**：连续 3 次发送失败或 stream 报错就关掉重建（延迟 2 秒），不会一次 ICMP 错误就让发现功能永久静默。

上传是流式落盘的（`await for` 逐块写 `IOSink`），不会把整个文件读进内存；速度采样用滑动平均而不是攒点列表。

---

## 七、校验

```bash
flutter analyze                # 静态分析
flutter test                   # 冒烟 + 界面 golden（含横屏）+ 底栏/设置/网络/报文/通知分流/历史操作/TLS 端到端/更新日志/检查更新/自动检查频率专项，共 151 项
flutter test --update-goldens  # 改了界面后重画基准图
flutter build windows --release  # 桌面端正式版
```

`test/goldens/` 里是 **Flutter 真实渲染**的截图，不是设计稿：竖屏 390×844 @3x、
窄窗口 420×640、**最小窗口 420×690**，以及**横屏 844×390** 四张（侧栏主容器 / 设置双列 / 附近网格 / 发送双列）——
后者是"横过来不拉伸、切侧边栏与多栏"的看门狗，最小窗口那张则盯住"所有元素一屏放得下"
（连同 `maxScrollExtent == 0` 断言，谁加了留白把内容顶高就会立刻失败）。
加载系统中文字体与 Material 图标字体，逐像素比对。

golden 依赖固定输入——测试里注入了写死的设备指纹（生产环境用
`Random.secure()` 随机生成，每次安装都不同），否则每张图都会因指纹不同而失败。

底栏另有几何断言：高亮块必须完整包住「图标 + 文字」这一组内容。
尺寸全部由常量推导（`lib/ui/widgets/wisp_bottom_nav.dart`），
改字号或图标大小时不会再次出现"高亮切到字"的问题。

另有一组实测工具：

```bash
python tools/probe_localsend.py   # 模拟官方 LocalSend 客户端，验证组播发现是否互通
python tools/probe_announce.py    # 抓 Wisp 自己发出的 announce，逐字段对照官方解析要求
python tools/probe_send.py        # 模拟发送方向本机发文件，验证接收提醒全链路
python tools/probe_ui.py windows  # 列出主窗口/通知卡的窗口状态
python tools/probe_ui.py shot     # 截取主窗口并测平均亮度（判断黑屏）
python tools/probe_toast2.py      # 通知卡像素级诊断（DPI aware，判定 ask/progress/done）
python tools/probe_flow.py        # 卡片三态严格时序验证（等 ask → 点接收 → 追踪到 done）
python tools/probe_shot.py pid 1234 out.png   # 把任意窗口 PrintWindow 存成 PNG（肉眼看界面）
python tools/probe_shot_nopil.py class WISP_TOAST toast.png  # 同上，但不依赖 Pillow
python tools/probe_https.py       # 连接收端的 /info 并打印证书 SHA-256 指纹（验 TLS 真的开了）
python tools/probe_click.py 180 673           # 物理坐标真实点击（Flutter 只认真实输入）
python tools/gen_icon.py          # 从 1024 源图重新分发全平台图标资产
```

`probe_shot.py` 支持 `class` / `title` / `pid` 三种定位方式——**官方 LocalSend 与 Wisp
同为 Flutter 应用、窗口类名完全相同**，同机对照时必须按 PID 取窗口，否则会截到对方。

> 桌面通知卡用 GDI+ 逐像素 alpha 渲染（`UpdateLayeredWindow`），
> 图形全部现画，不依赖位图贴图。

### 受控端到端自测入口（1.0.9）

界面上的「选设备 → 选文件 → 发送」必须点系统文件对话框，自动化成本极高
（`SendInput` 对 `IFileOpenDialog` 无效）。所以发送链路改成可以走命令行：

```bash
# 全量自测：内置接收端跑一次真实发送 + 检查三类通知是否真的弹出来
wisp.exe --wisp-selftest --wisp-report=C://temp//selftest.json

# 只发一个文件给指定设备（跨机验证用；官方客户端会弹接收确认）
wisp.exe --wisp-send=192.168.0.168:53317 --wisp-file=C://a.zip
wisp.exe --wisp-send=192.168.0.168:53317 --wisp-file=C://a.zip --wisp-https
```

- 结果写进 JSON 报告（GUI 子系统没有控制台，报告文件是唯一可靠输出），
  退出码 0 = 全部通过。实现见 `lib/selftest/selftest.dart`。
- `--wisp-selftest` 的步骤：`send_loopback`（96 KB 随机数据逐字节校验，内置接收端
  **严格校验会话号与令牌**——1.0.11 之前它来者不拒，把"发送端拿本地会话号上传"的
  bug 掩盖了）、`toast_visible`（通知卡必须可见且完整落在工作区内）、
  `toast_first_shot` / `toast_painted` / `surface_drawn`（第一次弹出、像素真的画出来、
  `visible` + `drawn` 复查）与真实入站流程、失焦流程、主窗口黑屏复查。
- 断言全部基于原生窗口的真实矩形（新通道 `debugWindows`），不靠截图肉眼看。

另有 **TLS 端到端专项**（`test/lan_tls_test.dart`）：接收端用真 `ReceiverService`
（加载内置证书 → `bindSecure` → 签发 token → 落盘），发送端跑在独立 isolate 里绕开
测试桩的 HTTP 拦截，192 KB 随机数据走真实 TCP + TLS 逐字节比对。这条测试在 1.0.11
第一次把"发送端必须用对端签发的会话号上传"暴露了出来。

### 与官方客户端的实测互通（1.0.8）

同机装官方 LocalSend 1.18.2（HTTPS-only，占 53317）+ Wisp 改端口 53318，双向实测：

| 方向 | 证据 |
| --- | --- |
| Wisp → 官方 | 官方日志每 3 秒 `[DISCOVER] WISP-TEST (192.168.0.185)`；官方「发送」页出现 **WISP-TEST** 设备卡（`HTTP` `Windows` 标签） |
| 官方 → Wisp | Wisp「附近」页出现 **MS-7B54**（本机官方实例）；同网段另一台真机 **巨大的梨（192.168.0.168）** 也出现在列表里 |

两个结论值得记住：

1. **官方的 announce 不出现在本机组播回环上**，被动嗅探只能看到 Wisp 自己的包；
   Wisp 之所以仍能发现官方，是因为官方收到 announce 后会**单播 POST /register 回应**
   （`_handleRegister` → `onRegistered` 直连 `_upsertDevice`）。所以这条单播路径是
   发现能力的关键，不能当"冗余逻辑"删掉。
2. **官方「接收」页不显示设备列表**（源码 `receive_tab.dart` 只有身份卡与快速保存开关），
   设备只出现在「发送」页。看到接收页空着不代表没发现。

同机互传这条路走不通：向本机官方实例 POST prepare-upload 会被立刻断开
（`WinError 10053`），推测是它对来自自身 IP 的请求有保护性拒绝。跨机传输本机未实测
（网内另一台是真机但不是测试机，不便发文件），所以"发送"能力仍以 `probe_send.py`
的协议级验证 + 跨机发现为准。

### 会话号 bug 与真 TLS 链路（1.0.11）

`test/lan_tls_test.dart` 第一次跑就抓出一个被掩盖了很久的 bug：**发送端上传时一直带
自己的本地会话号，从不用对端 prepare 应答里签发的那个**——自测里的假服务器不校验
会话号，所以 `send_loopback` 从 1.0.9 起一直是绿的，而真 `ReceiverService` 会直接回
403。已修复（`TransferSession.remoteSessionId`，上传与取消都改用它）。

修完之后的验证边界（如实记录）：

- **真实 TCP + TLS 已验**：`lan_tls_test` 里接收端是真 `ReceiverService`（内置证书 →
  `bindSecure` → token 校验 → sha256 → 落盘），发送端走独立 isolate 的真 socket，
  192 KB 随机数据逐字节一致；`--wisp-send` 对运行中的本机实例（走 192.168.0.185
  网卡地址）同样通过。
- **跨机仍未实测**：192.168.0.x 全网段扫 53317 只有本机在听（那台真机没开
  LocalSend），Tailscale 里的另一台 Windows（thinkbook-14）离线。等一台真机配合时，
  跑一次 `wisp.exe --wipsend=<ip>:53317 --wisp-file=<文件> --wisp-https` 即可补上。

---

## 八、已知取舍

1. **证书**：2.7.0 起每台设备第一次启动时在本机生成独立自签证书（RSA 2048、
   3650 天，落在应用支持目录 `certs/`），安装包里不再带私钥；证书或私钥残缺、
   配不成对时先删后建，确实生成不了才回退到 `assets/certs/` 那张共享证书，并在
   设置页标明「安装包共享证书」。两样都取不到就退回 HTTP，设置页如实标注，
   不假装安全。
2. **指纹信任**：局域网直连无法走 CA 链。发送端的 `fingerprint` 就是本机证书的
   SHA-256（64 位小写十六进制，与 LocalSend 同义）；TLS 握手时要求对端证书的
   哈希等于它声明的 `fingerprint`，网段扫描与手动连接同样比对，对不上就断开。

   **这套校验的边界必须说清楚**，别把它当成"设备认证"：

   - 协议 §2 规定 HTTPS 模式下 `fingerprint` 是证书哈希，但 Wisp 历史上上报的是
     32 位随机串（当设备 ID 用）。所以比对只认**形状是 64 位十六进制**的声明，
     其余视为"设备 ID，不是证书声明"——否则每台真实设备都会被判成"证书与声明
     不符"（1.0.20 就栽在这：设备被踢出列表、横幅反复刷）。迁移时老的 32 位串
     自动挪进 `deviceId`，只用于过滤自己发出的组播包。
   - 独立证书解决了"所有安装共用一张公开私钥"，但**第一次见到的到底是谁**仍需
     用户确认：2.7.0 起按（别名, IP）记住证书哈希（TOFU），同一位置换了证书就
     停下问一句，选"先不发"时一条会话都不建。设置 → 安全里的「固定指纹」能看见
     记住了几台、逐条解除。换 IP 或改别名会被当成一台新设备。
   - 接收端**无法**验证发送方：入站请求的 `request.certificate` 只有在服务端索取
     客户端证书时才非空，而 Dart 的 HttpClient 不支持配置客户端证书。所以入站
     方向仍靠接收策略与 PIN，不靠证书。

   残余风险是"首次连接就被冒充"：TOFU 只能防此后再变。别在不可信网络上开
   自动接收。
3. **并发**：上传固定两路并发。更多并发在机械硬盘和弱网下反而掉速，实测两路最稳。
4. **历史**：只存本机、只存 120 条、可一键清空，不做云端同步。
5. **更新包完整性**：清单里的 sha256 由 CI 发版时计算，一键更新前逐字节比对。
   这不是签名——防的是"下载损坏"和"第三方代理投毒"，不防"清单本身被换掉"。
   彻底解决要给安装包做代码签名（Windows Authenticode / macOS 公证），目前未做。
6. **文字消息也要过接收策略**：陌生人第一条消息走接收弹层（展示正文，接收/拒绝），
   已经聊过的对端不再逐条询问（那条会话本身就是用户点过"接收"的结果），策略选
   「全部自动接收」则一律不问。PIN 不拦文字消息——PIN 的语义是"往磁盘写文件"，
   消息不写盘。早期版本把消息放在策略之前直接落会话，同网段同用户名的设备可以
   不经同意往列表里塞消息，这条已按上面规则收紧。

---

## 九、许可

协议实现参考 [LocalSend](https://github.com/localsend/localsend)（MIT）。
本项目代码以 MIT 发布。
