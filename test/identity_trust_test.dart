import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wisp/services/disk_space.dart';
import 'package:wisp/services/settings_service.dart';
import 'package:wisp/services/tls_service.dart';
import 'package:wisp/services/trust_store.dart';

/// 2.7.0 的身份层：每台设备独立证书 + 声明即证书哈希 + TOFU 固定。
void main() {
  group('独立证书', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('wisp-cert');
      WispTls.testRuntimeRoot = dir;
      WispTls.resetCache();
    });

    tearDown(() {
      WispTls.testRuntimeRoot = null;
      WispTls.resetCache();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('首次启动生成设备证书，来源标成 device', () async {
      expect(await WispTls.ensureDeviceCertificate(), WispCertSource.device);
      final File cert = File('${dir.path}${Platform.pathSeparator}certs'
          '${Platform.pathSeparator}cert.pem');
      final File key = File('${dir.path}${Platform.pathSeparator}certs'
          '${Platform.pathSeparator}key.pem');
      expect(cert.existsSync(), isTrue);
      expect(key.existsSync(), isTrue);
      expect(await WispTls.context(), isNotNull);
    });

    test('第二次启动复用同一张，指纹不变（别每次启动都换身份）', () async {
      await WispTls.ensureDeviceCertificate();
      final String? first = await WispTls.fingerprint();
      WispTls.resetCache();
      expect(await WispTls.ensureDeviceCertificate(), WispCertSource.device);
      final String? second = await WispTls.fingerprint();
      expect(first, isNotNull);
      expect(second, first);
    });

    test('指纹是 64 位十六进制（协议里 fingerprint 的形状）', () async {
      await WispTls.ensureDeviceCertificate();
      final String compact =
          WispTls.normalizeFingerprint((await WispTls.fingerprint())!);
      expect(WispSettings.isSha256Fingerprint(compact), isTrue,
          reason: '对端只有在形状是 64 位十六进制时才会拿它去比证书');
      expect(compact, hasLength(64));
    });

    test('cert/key 残缺时重新生成，而不是带着坏文件启动', () async {
      await WispTls.ensureDeviceCertificate();
      final File key = File('${dir.path}${Platform.pathSeparator}certs'
          '${Platform.pathSeparator}key.pem');
      key.writeAsStringSync('-----BEGIN PRIVATE KEY-----\nbroken\n');
      WispTls.resetCache();
      expect(await WispTls.ensureDeviceCertificate(), WispCertSource.device);
      expect(await WispTls.context(), isNotNull);
    });
  });

  group('设置迁移', () {
    test('老配置的 32 位随机串搬进 deviceId，fingerprint 留空等证书重算', () {
      final WispSettings s = WispSettings.fromJson(<String, dynamic>{
        'alias': '旧设备',
        'fingerprint': '42df24cbe1a07d3f9b6c8e5a2d4f1b73',
      });
      expect(s.deviceId, '42df24cbe1a07d3f9b6c8e5a2d4f1b73');
      expect(s.fingerprint, isEmpty, reason: '旧的随机串不是证书哈希');
      expect(s.hasCertFingerprint, isFalse);
    });

    test('已经是证书哈希的配置原样保留（小写化）', () {
      final String hex = 'A' * 64;
      final WispSettings s = WispSettings.fromJson(<String, dynamic>{
        'fingerprint': hex,
      });
      expect(s.fingerprint, 'a' * 64);
      expect(s.hasCertFingerprint, isTrue);
    });

    test('copyWith 能改写指纹，落盘后读回一致', () {
      final WispSettings s = WispSettings.defaults()
          .copyWith(fingerprint: 'c' * 64, deviceId: 'd' * 32);
      final WispSettings back = WispSettings.fromJson(s.toJson());
      expect(back.fingerprint, 'c' * 64);
      expect(back.deviceId, 'd' * 32);
    });
  });

  group('TOFU 固定', () {
    final String fpA = 'a' * 64;
    final String fpB = 'b' * 64;

    Map<String, PinnedPeer> pinsWith(String alias, String ip, String fp) =>
        <String, PinnedPeer>{
          PeerTrust.keyOf(alias, ip): PinnedPeer(
            alias: alias,
            ip: ip,
            fingerprint: fp,
            pinnedAtMs: 1,
          ),
        };

    test('第一次见到：unknown，放行后固定', () {
      final TrustCheck check = PeerTrust.check(
        alias: 'Mac',
        ip: '192.168.1.2',
        claimed: fpA,
        pins: <String, PinnedPeer>{},
      );
      expect(check.verdict, TrustVerdict.unknown);
      expect(check.pinned, isNull);
    });

    test('指纹一致：trusted', () {
      expect(
        PeerTrust.check(
          alias: 'Mac',
          ip: '192.168.1.2',
          claimed: fpA,
          pins: pinsWith('Mac', '192.168.1.2', fpA),
        ).verdict,
        TrustVerdict.trusted,
      );
    });

    test('同一位置换了证书：changed（必须问，不能默默发）', () {
      expect(
        PeerTrust.check(
          alias: 'Mac',
          ip: '192.168.1.2',
          claimed: fpB,
          pins: pinsWith('Mac', '192.168.1.2', fpA),
        ).verdict,
        TrustVerdict.changed,
      );
    });

    test('换了 IP 不误判：同别名不同地址各算一台', () {
      expect(
        PeerTrust.check(
          alias: 'Mac',
          ip: '192.168.1.9',
          claimed: fpB,
          pins: pinsWith('Mac', '192.168.1.2', fpA),
        ).verdict,
        TrustVerdict.unknown,
      );
    });

    test('老客户端的 32 位随机串不参与比对', () {
      expect(
        PeerTrust.check(
          alias: 'Mac',
          ip: '192.168.1.2',
          claimed: 'b' * 32,
          pins: pinsWith('Mac', '192.168.1.2', fpA),
        ).verdict,
        TrustVerdict.trusted,
        reason: '协议允许非证书哈希的声明，判成 changed 会把老设备全挡在门外',
      );
    });

    test('固定表落盘坏掉时当空表，不误拦', () {
      expect(PinnedPeer.fromJson(<String, dynamic>{'fingerprint': 'x'}), isNull);
      expect(PinnedPeer.fromJson('not a map'), isNull);
    });
  });

  group('空间预检判定', () {
    test('够用返回 0', () {
      expect(DiskSpace.shortfall(needed: 100, free: 1 << 30), 0);
    });

    test('差多少就报多少（扣掉 64 MiB 预留）', () {
      final int? gap = DiskSpace.shortfall(
        needed: 200 << 20,
        free: 100 << 20,
      );
      // 可用 100 MiB，预留 64 MiB → 实际能用 36 MiB，还差 164 MiB。
      expect(gap, (200 << 20) - (36 << 20));
    });

    test('读不到可用空间就不判断', () {
      expect(DiskSpace.shortfall(needed: 1, free: null), isNull);
    });

    test('路径不存在时返回 null，不当成 0（0 会把每次接收都判成装不下）', () {
      final Directory missing = Directory(
          '${Directory.systemTemp.path}${Platform.pathSeparator}wisp-not-there-2f9c');
      expect(DiskSpace.freeBytes(missing.path), completion(isNull));
    }, skip: !Platform.isWindows);

    test('Windows 真实读数与系统自带口径对得上', () async {
      final Directory dir = await Directory.systemTemp.createTemp('wisp-free');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final int? free = await DiskSpace.freeBytes(dir.path);
      expect(free, isNotNull, reason: 'Windows 用 GetDiskFreeSpaceExW，必须能读出来');
      expect(free, greaterThan(1 << 20));

      // 拿系统自己的口径核一遍：只看量级与单位，不追求逐字节相等
      // （同一块盘上测试本身也在写，还会被配额/压缩影响）。
      final String drive = dir.path.substring(0, 1);
      final ProcessResult probe = await Process.run('powershell.exe', <String>[
        '-NoProfile',
        '-Command',
        "[int64](Get-PSDrive '$drive').Free",
      ]);
      if (probe.exitCode != 0) return;
      final int? sysFree = int.tryParse('${probe.stdout}'.trim());
      if (sysFree == null) return;
      expect((free! - sysFree).abs(), lessThan(2 << 30),
          reason: '本机读数 $free 与系统口径 $sysFree 差太多，说明取到的不是可用空间');
    }, skip: !Platform.isWindows);
  });
}
