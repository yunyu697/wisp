# Wisp · Ant 视觉层合同

> 通用条款按 DPP-1.0 正文（本机 1.9.0，2026-12-05 核对）。本文件只写本项目的
> kit 登记、实测数值、结构规则、实现映射与已批准偏离，不复制标准正文。
> 上一代（HIG 口径）的合同见 `DESIGN-CONTRACT.md`，**视觉层以本文件为准**，
> 结构与行为条款（分组、术语、状态机）仍沿用那份。

## 1. 基准与 kit 登记（§7.2 四项）

| 项 | 值 |
| --- | --- |
| 皮肤名 | Ant Design 5（桌面）/ Ant Design Mobile 5（移动） |
| kit 名称 | `Ant Design Open Source (Community).fig`、`Ant Design Mobile (Community).fig` |
| kit 版本 | 桌面套件为 **Ant 4 期**（组件 radius 2，主色 #1890ff）；移动套件为 **Ant 5 期**（#1677ff、radius 4、NavBar 42） |
| 获取地址 | 设计资源页 `https://ant.design/docs/resources`、`https://mobile.ant.design/docs/resources`（社区 Figma 文件） |
| 取值组件名 | `Button/Default·Primary`、`Menu/Item·Selected`、`Table/Header`、`Modal`、`Input`、`Switch`、`Alert`、`List/Item`、`Card`、`Tag`、`Tabs`、`Segmented`、`NavBar`、`TabBar` |
| 补充取值源 | `antd@5.29.3` 源码：`es/theme/themes/seed.js`、`shared/genFontSizes.js`、`shared/genControlHeight.js`、`default|dark/colors.js`、`menu/style/index.js`；图标 `@ant-design/icons-svg@4.6.0` |
| 本机 kit 就绪 | **6 / 7**（缺 visionOS 26，与本项目无关）；`ant` 29.7 MB、`ant-mobile` 2.3 MB 均 `[ok]`，sha256 见 `tools/parity/kits.json` |
| 冻结日期 | 2026-12-05 |
| 合同版本 | `ant-1.0.0` |

> 为什么数值主要取自 antd 5.29.3 源码而不是桌面 fig：桌面 fig 是 Ant **4** 期，
> 直接照搬会得到 `#1890FF` + 圆角 2 的 2020 观感，与"界面太旧"的原始诉求相反。
> 移动 fig 是现行的 Ant 5，桌面改用与它同代（5.29.3）的官方实现值。

## 2. 令牌（推荐值与出处）

### 2.1 颜色

| 槽位 | 浅色 | 深色 | 出处 |
| --- | --- | --- | --- |
| bg（layout） | `#E9E9E9` | `#000000` | `default/colors.js` / `dark/colors.js` |
| surface（container） | `#FFFFFF` | `#141414` | 同上 |
| surfaceAlt（elevated） | `#FAFAFA` | `#1F1F1F` | 同上 |
| text | `rgba(0,0,0,.88)` | `rgba(255,255,255,.85)` | colorText |
| text2 | `rgba(0,0,0,.65)` | `rgba(255,255,255,.65)` | colorTextSecondary |
| text3 | `rgba(0,0,0,.45)` | `.45 白` | colorTextTertiary |
| line（split） | `#F0F0F0` | `#303030` | colorSplit / colorBorderSecondary |
| border | `#D9D9D9` | `#424242` | colorBorder |
| accent（seed） | `#0E7C86` | `#3AC8CB` | **偏离 D1**：品牌青绿替代 #1677FF（绿色非品牌色） |
| accentHover / Active | `#3BBF7D` / `#0A7F45` | `#4FD896` / `#1FA967` | 主色向白/黑各 10% |
| accentSoft（primaryBg） | `#E6F4F5` | `#08272B` | 主色 10% 摊底 |
| success / warn / danger | `#52C41A` / `#FAAD14` / `#FF4D4F` | `#73D13D` / `#FFC53D` / `#FF7875` | colorSuccess/Warning/Error |

阴影：内容卡 **无投影**，只有 1px 描边；浮层（Menu / Modal / Tooltip）用
`boxShadowSecondary` 三层 `0 6 16 / .08`、`0 3 6 / .12`、`0 9 28 / .05`。

### 2.2 尺寸

| 令牌 | 值 | 出处 |
| --- | --- | --- |
| sider 展开 / 收起 | 200 / 80 | `menu.collapsedWidth = 80`；展开取 200 使中文不折行 |
| menu item | 40 高 · r6 · 外距 4 · 内距 16 · 图标 16 / 间距 10 | `menu/style/index.js`（itemHeight = controlHeightLG；iconMargin = SM−fontSize） |
| 控件高 | 32 / 24 / 40（默认 / SM / LG） | `controlHeight` + `genControlHeight` |
| 圆角 | 2 / 4 / 6 / 8（XS / SM / 基准 / LG） | `borderRadius = 6` |
| 列表行 | 56 | List item 默认 |
| 卡片内距 | 16（紧凑）/ 24（标准） | Card bodyPadding |
| 栅格 | 4 / 8 / 16 / 24 | sizeUnit 4 |
| 移动 NavBar / TabBar | 48 / 50 | Ant Design Mobile 5 |

### 2.3 字号（`genFontSizes(14)` 阶梯，行高 = (size+8)/size）

| 角色 | 字号 / 行高 / 字重 |
| --- | --- |
| Display（品牌位） | 38 / 46 / 600 |
| 页面标题（每屏唯一） | 20 / 28 / 600，字距 −0.4 |
| 面板标题 · 弹层标题 | 16 / 24 / 600，字距 −0.2 |
| 卡片标题 | 14 / 22 / 600 |
| 行名（列表） | 14 / 22 / 500；长文正文 14 / 22 / 400 |
| 键值行 | 标签 12 / 20 / 400（65%）· 值 13 / 20 / 400 |
| 辅助 · 时间 · 分组头 | 12 / 20 / 400；分组头 12 / 20 / 500，45%，字距 0.2 |
| 微标（角标 / 字母索引） | 10，只允许出现在角标与索引条 |

字号只用 10 / 12 / 13 / 14 / 16 / 20 六档；11 / 15 / 17 / 18 / 19 不再新增。

**字族：只用 `WispSans`。** 随包分发的 Noto Sans SC 400 / 500 / 600 静态子集
（`assets/fonts/WispSans-Regular|Medium|SemiBold.ttf`，各 2.16 MB，OFL），
由 `tool/build_bundled_font.py` 生成；字符集为 GB2312 全集 + ASCII + 中文标点，
子集外的生僻字由 `kFontFallback`（微软雅黑 → 苹方 → Noto Sans SC → Segoe UI）兜底。

字号只用 **10 / 12 / 14 / 16 / 20** 五档（10 只给角标与索引条）。11 与 13 已并入 12 / 14：
13 与 14 只差 1px，在资料栏里读起来像失手，而不是层级。字重只用 400 / 500 / 600，
`w700` 不再是合法档位——三档都有真字面，少一档引擎就会就近挑或合成加粗。

四条硬规则：

1. `fontFamily` 必须是 `WispSans`，**不得为 null**。传 null 时字形由引擎按系统解析，
   中文可能落到宋体/等线，笔画与数字形态完全变样。
2. 代码里用到的每个字重都必须在 `pubspec.yaml` 里有对应字面。少一档（例如只给
   400/600 却用 500）时，引擎会就近取一档或直接合成加粗，同一屏的文字忽轻忽重。
3. 基准图必须加载同一份字体文件（`test/support/test_fonts.dart`），
   否则截图与真机是两套字形，视觉验收就会对着错的东西评。
4. 不新增系统字体族名（微软雅黑、苹方、SF Pro 等）作为主字体；三端一致优先于“跟随系统”。

**语义色只留一组**：品牌青绿（主色，~185°）+ 同族语义绿（成功/在线，#2BA471，~160°）
+ 警示琥珀 + 危险红。不要引入与主色相差 60° 以上的第二种绿——两颗不同色相的绿
并排时，整屏会先读出“配色错了”，再读内容。选中态例外：选中行允许「主色淡底 +
2px 主色竖标」双线索，竖标必须整条连续（画在内容之上，不得被头像或 `Stack` 默认裁切吃掉）。


## 3. 结构规则（本轮重构后的事实）

1. 壳层：`Layout = Sider + Content`。Sider 宽 200，窗口 < 1120 自动收起为 80 图标轨；底部触发器可手动切换，宽度跨档时重新跟随窗口。
2. 菜单项选中 = 主色文字 + `accentSoft` 底（r6），**不是反白块**；悬停 = 4% 填充。
3. 主区画布 `#E9E9E9`；侧栏 `#F7F7F7`；列表列、面板（会话列表 / 聊天头 / 输入区 / 设置分类栏）为白色 `#FFF`，列与列之间 1px `#E8E8E8`。**任何一页都不得把画布留成白色**——白底白卡会直接抹掉层级。
4. 内容卡：r8、1px `#F0F0F0` + Ant `boxShadow` 三层极轻投影（3% / 2% / 2%，y 1–2，blur 2–6）；浮层（菜单 / 弹层 / 对话框）用 `boxShadowSecondary` 三层 + 45% 遮罩。内容卡与浮层不得共用同一档投影。
5. 控件：按钮 32 高 r6、输入框 32 高 r6 + 1px `#D9D9D9`（聚焦转主色）、分段控件轨道 4% 灰 + 选中白块 r4。
6. 移动：底部 TabBar 50 高、图标 22、标签 10，选中只换主色，不缩放不加粗。
7. 图标统一 Ant Outlined 家族，16px 为基准；`WispIcons` 由官方 SVG 生成，禁止与 Material/Phosphor 混用。
8. 聊天：白卡气泡（1px 描边）+ 灰画布；发送键为 32×32 r6 主色块，不是圆形悬浮球。

### 3.9 图标系统（本轮统一）

| 用途 | 字号 | 颜色 | 容器 |
| --- | --- | --- | --- |
| 行内、列表、菜单、按钮 | 16 | 未选中 `text`（.88）；次要动作 `text2`（.65） | 无 |
| 头部独立动作（搜索 / 更多 / 返回 / 关闭） | 18 | `text2` | 32×32 热区，仅悬停出底 |
| 状态微标（锁、星、徽标） | 12 | 语义色或 `text3` | 无 |
| 空态 / 大图示意 | 24（容器 56） | `accent` | 主色软底 r8 |
| 设备身份（列表 / 聊天头 / 资料栏） | 尺寸×0.45 | `accent` | 主色软底 r8，尺寸仅 32 / 40 / 56 三档 |
| 品牌 | — | — | 展开为纯文字 wordmark；收起为 28 的「W」字标 |

- 只允许一套族：Ant Design Icons Outlined（`wisp-icons.ttf`），不得混入 Material/Cupertino。
- 同一屏内不得出现 11/13/14/15/17/19/20/22/26/30 这类中间字号——旧版本一次聊天页里出现了 8 种图标尺寸，这是"拼凑感"的主因。
- 设备头像不再按类型上色（青/蓝/珊瑚/灰四色已删除），统一主色软底，类型交给副标题文案。
- 内容区的图标不再套彩色方块（设置行、发送页拖拽区已去掉软底）；彩色块只留给设备身份与空态。

### 3.10 层次（面 / 卡 / 浮层 / 字阶）

用户第二轮的原话是「还是有些平」。第一版只做到「加了投影」，但画布仍是 `#F5F5F5`、3% 的投影落在 245 上只有 1 个 RGB 值，等于没画。第二版的结论是：**投影能不能看见，由底色决定**——层与层之间必须同时有一档明度和一条硬边。

| 层 | 数值（实测基准图取色） | 用在哪 |
| --- | --- | --- |
| 画布（第 0 层） | `#E9E9E9`（深色 `#000`） | 聊天画布、设置内容区、联系人资料区、资料栏 |
| 导航层（第 0.5 层） | `#F7F7F7` + 右侧 1px `#E8E8E8` | 侧栏（比画布亮、比白面暗） |
| 面（第 1 层） | `#FFF` + 1px `#E8E8E8` | 会话/联系人列、聊天头、输入区、设置分类栏 |
| 卡（第 2 层） | `#FFF` + 1px `#E8E8E8` + 三层 10/6/5% 投影（y 1–6 / blur 3–16） | 资料栏卡片、设置分组卡、文件卡、消息内文件卡 |
| 浮层（第 3 层） | `#FFF` + `boxShadowSecondary` 三层 + 45% 黑遮罩 | 右键菜单、发送/接收弹层、对话框、更新日志 |

配套四条硬规则：

- **一屏一个 20。** 页面标题 20 / 600 是全屏唯一的焦点，其余标题一律 16 及以下；行名 14，辅助 12。
- **行间发丝线。** 列表行之间画 1px `#E8E8E8`；行高不变，靠线读行，不靠留白硬撑。
- **栏头是一条带。** 标题 + 搜索合起来算「栏头」，下方压 1px 发丝线；聊天头用「白面 + 1px 底边 + 向下浅影」、输入条用「白面 + 1px 顶边 + 向上浅影」，中间画布才被夹成一口下沉的井。
- **分组头是基准线。** 分组头 12 / 600，下方压 1px 线，不再用 45% 半透明小字（会被读成禁用态）。
- **选中态给硬边。** 导航项与会话行在淡青底之外各加一条 2px 主色竖标；淡底在浅灰面上只有一点点色差，靠色差读选中不可靠。

### 3.11 基准图的投影是可信的

`test/golden_test.dart`、`bottom_nav_test.dart`、`update_sheet_test.dart`、`release_notes_test.dart` 四个截图用例统一走 `shadowTest()` 包装：用例体内把 `debugDisableShadows` 置为 `false`，结束还原。默认值 `true` 会把 `boxShadow` 画成实心灰块——那种图不能用来判断层次，2.5.0 早期基准图里的"灰带"就是这个伪影。
## 4. 实现映射

| 合同 | 落点 |
| --- | --- |
| 颜色 / 阴影 / 语义色 | `lib/core/design/app_colors.dart` |
| 字号阶梯 / 控件主题 / 动效 | `lib/core/design/app_theme.dart`、`app_motion.dart` |
| 令牌镜像（供门禁读） | `lib/core/design/wisp_tokens.dart`、`design/ant-contract.json` |
| 骨架尺寸 | `lib/ui/ant_metrics.dart` |
| 侧栏 / 底栏 / 角标 | `lib/ui/widgets/wisp_bottom_nav.dart` |
| 图标出口 | `lib/core/design/wisp_icons.dart` + `assets/fonts/wisp-icons.ttf` |
| 会话列表 | `lib/ui/pages/messages_page.dart` |
| 聊天 / 输入区 | `lib/ui/pages/chat_page.dart` |
| 设置分类栏 | `lib/ui/pages/settings_page.dart` |
| 文件页卡片 / 分段 | `lib/ui/pages/history_page.dart` |
| 目标行 / 单选 | `lib/ui/widgets/target_row.dart`、`pages/send_page.dart` |
| 基准图 | `test/goldens/*.png`（25 张，随本轮重录） |

## 5. 已批准偏离（§8）

| 编号 | 偏离 | 原因 | 批准 |
| --- | --- | --- | --- |
| D1 | 主色用品牌青绿 `#0E7C86`（图标同源），不用 `#1677FF` | `colorPrimary` 是可配置 seed；产品品牌不能因为换皮肤而消失 | 用户既有品牌口径 |
| D2 | 桌面不逐字复刻桌面 fig（radius 2 / #1890FF），改用 Ant 5 的 6/8 与 5 档中性色 | 桌面 fig 为 Ant 4 期，照搬会放大"界面过时"的观感；移动 fig 已是 5 期，两端需同代 | 本轮设计决策，待用户确认 |
| D3 | 会话行高 56、行内圆角 6 | 菜单式导航用 Menu 的 40 会过密，List 的 56 更贴合双行内容；数值仍在 Ant 令牌内 | 同上 |
| D4 | Switch 沿用 Flutter Material 的 44×22 造型 | Ant Switch 同为 44×22，形态一致；不为像素重写自绘控件 | 同上 |

## 6. 验收

- `flutter analyze` 0 issue。
- `flutter test` 418 项全绿；25 张 golden 已按本轮重录（`--update-goldens`）。
- 逐皮肤实测值：见 `design/render-audit/` 的既有口径，本轮新增 Ant 组见交付卡。
- kit 本机就绪 6/7（visionOS 与本项目无关）。
