import 'package:flutter/material.dart';

import '../core/design/wisp_tokens.dart';
import '../services/desktop_service.dart';

/// 响应式断点：移动端只认窗口宽度；桌面端永远走侧栏宽布局。
///
/// 旧实现把桌面窄窗也切到「底部导航 + 单栏」，Windows 首次启动又给
/// 440×820 竖屏，结果桌面软件打开就是手机界面。桌面端不是放大的手机：
/// 原生层把最小宽度锁在 900（两栏下限），这里再加一道平台护栏，任何
/// 桌面窗口都不再进入底栏分支。
///   桌面 / ≥900 两栏（导航轨 54 + 会话列 337 + 聊天）
///   <900 仅移动端单栏（底部导航 50）
///
/// 资料面板**不再常驻**：对照稿的桌面壳只有三块（柜 + 列 + 聊天），
/// 右侧详情在 1.x 里是常驻第四栏，2.5.0 起一律走右侧浮层 / 抽屉，
/// 由聊天头的「联系人资料」打开。少一栏，聊天区就多 280 的宽度，
/// 「右侧那部分不协调」也就不存在了。
/// 平台判定只认 [DesktopService.platform] 一个源头：它读 dart:io 的
/// `Platform.isX`，并允许测试用 `debugSetDesktopPlatform` 注入。早年这里另走
/// `defaultTargetPlatform`，测试注入平台后组件仍按真机 OS 渲染，两边各说各话。
bool get isDesktopPlatform =>
    DesktopService.platform != DesktopPlatform.mobile;

double viewportWidth(BuildContext context) => MediaQuery.sizeOf(context).width;

/// 是否用左侧导航轨。桌面端恒为 true，移动端 ≥900 才用。
bool isWideLayout(BuildContext context) =>
    isDesktopPlatform ||
    viewportWidth(context) >= WispMetrics.breakpointTwoColumn;

/// 会话列表 + 聊天是否并排。桌面端恒为 true，移动端 ≥900 才并排。
bool isConversationSplitLayout(BuildContext context) => isWideLayout(context);

/// 内容最大宽度：只有设置、文件这类阅读型页面用，会话主场不受限。
const double kMaxContentWidth = 980;

/// 阅读型页面（文件 / 设置）正文列的统一最大宽度。
///
/// 原型稿 `.wrap` / `.page-head` 实测 760；WA-11 设置栏「分类栏 + 760 内容」
/// 同口径。文件页、设置页共用这一条，不再各自写 760 / 860。
const double kReadingContentWidth = 760;
