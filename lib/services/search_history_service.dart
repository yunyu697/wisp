import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 最近搜过的词：列表页搜索框聚焦时给出来，省得同一个词每回都重敲。
///
/// 单独一个 key，和草稿分开：草稿是「写了一半的话」，这里是「找过的词」，
/// 生命周期不同（草稿跟会话同生共死、这个词表跨会话复用），混在一起
/// 会让任何一侧的淘汰策略变得难以解释。
class SearchHistoryService {
  static const String _key = 'wisp.search.history.v1';

  /// 留几条：够用即可，多了把列表顶下去反而更碍事。
  static const int keepLimit = 8;

  Future<List<String>> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_key);
    if (raw == null) return <String>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return <String>[];
      return <String>[
        for (final Object? item in decoded)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ].take(keepLimit).toList();
    } on FormatException {
      // 存坏了当没有：历史搜词丢了不影响任何数据。
      return <String>[];
    }
  }

  Future<void> save(List<String> words) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (words.isEmpty) {
      await prefs.remove(_key);
      return;
    }
    await prefs.setString(_key, jsonEncode(words.take(keepLimit).toList()));
  }
}