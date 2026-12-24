import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/contact.dart';
import '../models/device.dart';

/// 联系人簿：按 fingerprint 持久化的身份层。
///
/// `AppState.devices` 是 60 秒 TTL 的在线表，离线即消失；这里存的是
/// 「和谁真有过往来」。换一个局域网之后设备重新出现，靠 [Contact.id] 挂回
/// 原来的会话，聊天记录不会按 IP 分裂。
///
/// **发现不等于认识**：只被搜索到的设备留在「附近设备」，不写这里；
/// 收发过消息、传完过一次文件，或用户手动「保留」，才进联系人簿。
/// 老设备没有 fingerprint 时同样不入簿：它们只开「未保留」会话，不保证跨网络
/// 归并，避免把 A 的文件错挂到 B 名下。
class ContactBook {
  static const String _key = 'wisp.contacts.v1';

  /// 自动归档的门槛。归档只移出主列表，记录不删。
  static const Duration archiveAfter = Duration(days: 30);

  static final RegExp _ipv4 = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');

  /// 能否当联系人主键：必须是稳定标识（证书 fingerprint），不能是地址。
  ///
  /// 只有 IP 的老会话按 IP 当 key，把地址写进联系人簿就等于「按地址认人」，
  /// 换一台设备接着用同一个 IP 会把两条记录并错。
  static bool isStableId(String id) {
    final String value = id.trim();
    if (value.isEmpty) return false;
    if (_ipv4.hasMatch(value)) return false;
    if (value.contains(':')) return false; // IPv6 同样是地址
    return true;
  }

  Future<List<Contact>> load() async {
    final String? raw;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      raw = prefs.getString(_key);
    } on MissingPluginException {
      // 纯 widget / golden 测试没有平台插件；读不到就当空簿，别炸掉界面。
      return <Contact>[];
    }
    if (raw == null || raw.isEmpty) return <Contact>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return <Contact>[];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(Contact.fromJson)
          .where((Contact c) => c.id.trim().isNotEmpty)
          .toList();
    } on FormatException {
      return <Contact>[];
    }
  }

  Future<void> save(List<Contact> contacts) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _key, jsonEncode(contacts.map((Contact c) => c.toJson()).toList()));
    } on MissingPluginException {
      // noqa: SWALLOW 身份层落盘失败不能打断设备发现 / 文件传输这条主链路，
      // 下一次成功写入时会把当前内存里的全量联系人补上。
    }
  }

  /// 一次真实往来（收发消息、传完一次文件）都要调：刷新这台联系人的可变属性。
  /// 返回是否新增了联系人，方便调用方决定要不要落盘。
  ///
  /// 注意：**设备发现不要调这里**。发现只进 devices，「附近设备」够用了；
  /// 一发现就入簿会让联系人页塞满从没说过话的设备。
  static bool upsert(
    List<Contact> contacts,
    WispDevice device, {
    DateTime? now,
  }) {
    final String id = device.fingerprint.trim();
    if (id.isEmpty) return false;
    final DateTime stamp = now ?? DateTime.now();
    for (final Contact contact in contacts) {
      if (contact.id == id) {
        contact.noteSeen(device, stamp);
        // 归档过的设备重新往来就回到列表里，但记录一直都在。
        // 回到归档前的状态：手工归档的「保留」联系人不能降级成「未保留」。
        if (contact.isArchived) {
          final ContactState? previous = contact.stateBeforeArchive;
          contact.state = previous == null || previous == ContactState.archived
              ? ContactState.temporary
              : previous;
          contact.stateBeforeArchive = null;
        }
        return false;
      }
    }
    contacts.add(Contact(
      id: id,
      alias: device.alias,
      kind: device.kind,
      firstSeen: stamp,
      lastActive: stamp,
    )..noteIp(device.ip));
    return true;
  }

  /// 启动巡检：把「没有往来记录、又没被保留」的临时联系人移进归档。
  ///
  /// [keepIds] 是还有会话/往来痕迹的 id：**真实会话永不自动归档**，
  /// 否则聊过一次的人会在 30 天后无声消失，用户只会觉得记录丢了。
  /// 用户手动保留的联系人同样永不自动归档。
  static int archiveIdle(
    List<Contact> contacts,
    DateTime now, {
    Set<String> keepIds = const <String>{},
  }) {
    int changed = 0;
    for (final Contact contact in contacts) {
      if (!contact.isTemporary) continue;
      if (keepIds.contains(contact.id)) continue;
      if (now.difference(contact.lastActive) < archiveAfter) continue;
      contact.state = ContactState.archived;
      changed += 1;
    }
    return changed;
  }

  static Contact? byId(List<Contact> contacts, String id) {
    for (final Contact contact in contacts) {
      if (contact.id == id) return contact;
    }
    return null;
  }
}
