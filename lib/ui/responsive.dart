import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../core/design/wisp_tokens.dart';

/// 响应式断点：只认窗口宽度，不再看 orientation 或"是不是桌面"。
///
/// 旧实现 `isWideLayout()` 对桌面恒为 true，Windows 窄窗（420 宽）也会走
/// 三栏逻辑，消息区被压到 0、溢出、资料栏和导航互相挤——这是审计 A-02
/// 的根因。合同把三档写死：
///   ≥1200 三栏（导航 72 + 列表 320 + 聊天 + 资料 280）
///   900–1199 两栏（资料浮层）
///   <900 单栏（底部导航 56，列表/聊天二选一）
final bool isDesktopPlatform =
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.linux;

double viewportWidth(BuildContext context) => MediaQuery.sizeOf(context).width;

/// 是否用左侧导航轨（≥900）。
bool isWideLayout(BuildContext context) =>
    viewportWidth(context) >= WispMetrics.breakpointTwoColumn;

/// 会话列表 + 聊天是否并排（≥900）。
bool isConversationSplitLayout(BuildContext context) => isWideLayout(context);

/// 资料栏是否常驻（≥1200）。
bool isThreeColumnLayout(BuildContext context) =>
    viewportWidth(context) >= WispMetrics.breakpointThreeColumn;

/// <1200 时资料走浮层 / 抽屉。
bool isInspectorOverlay(BuildContext context) => !isThreeColumnLayout(context);

/// 内容最大宽度：只有设置、文件这类阅读型页面用，会话主场不受限。
const double kMaxContentWidth = 980;
