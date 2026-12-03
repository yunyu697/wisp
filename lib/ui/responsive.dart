import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../core/design/wisp_tokens.dart';

/// 响应式断点：移动端只认窗口宽度；桌面端永远走侧栏宽布局。
///
/// 旧实现把桌面窄窗也切到「底部导航 + 单栏」，Windows 首次启动又给
/// 440×820 竖屏，结果桌面软件打开就是手机界面。桌面端不是放大的手机：
/// 原生层把最小宽度锁在 900（两栏下限），这里再加一道平台护栏，任何
/// 桌面窗口都不再进入底栏分支。
///   ≥1200 三栏（导航 56 + 列表 280 + 聊天 + 资料 280）
///   900–1199 两栏（资料浮层）
///   <900 仅移动端单栏（底部导航 56）
bool get isDesktopPlatform =>
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.linux;

double viewportWidth(BuildContext context) => MediaQuery.sizeOf(context).width;

/// 是否用左侧导航轨。桌面端恒为 true，移动端 ≥900 才用。
bool isWideLayout(BuildContext context) =>
    isDesktopPlatform ||
    viewportWidth(context) >= WispMetrics.breakpointTwoColumn;

/// 会话列表 + 聊天是否并排。桌面端恒为 true，移动端 ≥900 才并排。
bool isConversationSplitLayout(BuildContext context) => isWideLayout(context);

/// 资料栏是否常驻（≥1200）。
bool isThreeColumnLayout(BuildContext context) =>
    viewportWidth(context) >= WispMetrics.breakpointThreeColumn;

/// <1200 时资料走浮层 / 抽屉。
bool isInspectorOverlay(BuildContext context) => !isThreeColumnLayout(context);

/// 内容最大宽度：只有设置、文件这类阅读型页面用，会话主场不受限。
const double kMaxContentWidth = 980;
