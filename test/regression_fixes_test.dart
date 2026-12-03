import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wisp/models/contact.dart';
import 'package:wisp/models/device.dart';
import 'package:wisp/services/tls_service.dart';
import 'package:wisp/state/app_state.dart';
import 'package:wisp/ui/wechat_metrics.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('取消归档恢复归档前的「保留」，不降级成未保留', () async {
    final AppState state = AppState();
    state.contacts.add(Contact(
      id: 'fp-kept',
      alias: '保留过的设备',
      kind: DeviceKind.desktop,
      state: ContactState.kept,
    ));

    await state.archiveContact('fp-kept');
    expect(state.contacts.single.state, ContactState.archived);
    expect(state.contacts.single.stateBeforeArchive, ContactState.kept);

    await state.archiveContact('fp-kept', archive: false);
    expect(state.contacts.single.state, ContactState.kept);
    expect(state.contacts.single.stateBeforeArchive, isNull);
  });

  test('归档前状态随联系人 JSON 持久化', () {
    final Contact contact = Contact(
      id: 'fp-json',
      alias: 'JSON 设备',
      kind: DeviceKind.desktop,
      state: ContactState.archived,
      stateBeforeArchive: ContactState.kept,
    );
    final Contact restored = Contact.fromJson(contact.toJson());
    expect(restored.state, ContactState.archived);
    expect(restored.stateBeforeArchive, ContactState.kept);
  });

  test('置顶未保留联系人会同时转为保留，避免被自动归档', () async {
    final AppState state = AppState();
    state.contacts.add(Contact(
      id: 'fp-temp',
      alias: '临时设备',
      kind: DeviceKind.mobile,
    ));

    await state.pinContact('fp-temp', true);
    expect(state.contacts.single.pinned, isTrue);
    expect(state.contacts.single.state, ContactState.kept);
  });

  test('联系人索引触控格不小于 24×24', () {
    expect(WechatMetrics.indexBar, greaterThanOrEqualTo(24));
    expect(WechatMetrics.indexBarRow, greaterThanOrEqualTo(24));
  });

  test('运行期生成的自签证书能被 TLS 上下文加载', () async {
    final Directory dir = await Directory.systemTemp.createTemp('wisp-tls');
    addTearDown(() {
      WispTls.testRuntimeRoot = null;
      WispTls.resetCache();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    WispTls.testRuntimeRoot = dir;
    WispTls.resetCache();

    expect(await WispTls.generate(), isTrue, reason: '证书生成应成功');
    final File certFile = File('${dir.path}${Platform.pathSeparator}certs'
        '${Platform.pathSeparator}cert.pem');
    expect(certFile.existsSync(), isTrue);
    expect(await WispTls.fingerprint(), isNotNull);
    expect(await WispTls.context(), isNotNull,
        reason: '生成的 cert/key 必须能喂给 SecurityContext');
  });
}
