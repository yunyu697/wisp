import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 输入草稿的本地存储：`peerKey → 还没发出去的那段文字`。
///
/// 单独一个 key，不塞进 [MessageService] 的会话 JSON，也不塞进设置：
/// 草稿是"随手写了一半"的临时态，写一次就整份覆盖，和聊天记录的增长节奏
/// 完全不同，混在一起会让每次按键都序列化整段聊天历史。
class DraftService {
  static const String _key = 'wisp.drafts.v1';

  /// 单个草稿的字数上限，和协议里单条消息的上限一致（超了反正也发不出去）。
  static const int draftLimit = 32 * 1024;

  /// 最多保留多少条草稿：按最近写入的顺序淘汰最旧的。
  static const int keepLimit = 20;

  Future<Map<String, String>> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_key);
    if (raw == null) return <String, String>{};
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return <String, String>{};
      final Map<String, String> out = <String, String>{};
      decoded.forEach((String key, Object? value) {
        if (key.trim().isEmpty || value is! String) return;
        if (value.trim().isEmpty) return;
        out[key] = value;
      });
      return out;
    } on FormatException {
      // 存坏了就当没有：草稿丢了可以重打，启动挂掉不行。
      return <String, String>{};
    }
  }

  Future<void> save(Map<String, String> drafts) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (drafts.isEmpty) {
      await prefs.remove(_key);
      return;
    }
    // 只保留最后写入的几条（Map 保持插入顺序，写入时会把该 key 挪到末尾）。
    final List<MapEntry<String, String>> entries = drafts.entries.toList();
    final Iterable<MapEntry<String, String>> kept =
        entries.length <= keepLimit ? entries : entries.sublist(entries.length - keepLimit);
    final Map<String, String> out = <String, String>{
      for (final MapEntry<String, String> entry in kept)
        entry.key: entry.value.length > draftLimit
            ? entry.value.substring(0, draftLimit)
            : entry.value,
    };
    await prefs.setString(_key, jsonEncode(out));
  }
}