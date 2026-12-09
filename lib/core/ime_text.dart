/// 输入法相关的文本处理。
library;

import 'package:flutter/services.dart';

/// 把输入法"正在拼、还没上屏"的那一段从文本里摘掉。
///
/// 中文拼音每敲一个字母都会触发一次 `onChanged`，中间态是 `b`、`ba`、
/// `bao`…这类没有意义的串。直接拿整串当搜索词，用户还在挑字，列表就已经
/// 按一个不存在的词筛过了——表现为一直闪「没有匹配的会话」、命中数乱跳。
///
/// [TextEditingValue.composing] 非折叠时，`start`/`end` 圈出正在拼的那一段；
/// 摘掉它、只留已上屏内容，等于"拼字期间搜索词不变"，上屏那一刻才真的换词。
String committedText(TextEditingValue value) {
  final TextRange composing = value.composing;
  if (composing.isCollapsed ||
      !composing.isValid ||
      composing.end > value.text.length) {
    return value.text;
  }
  return value.text.substring(0, composing.start) +
      value.text.substring(composing.end);
}