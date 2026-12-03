import 'dart:convert';
import 'dart:io';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// 内置自签证书的唯一入口：接收端建 TLS 上下文、设置页显示指纹，都从这里取。
///
/// 为什么集中一处：证书是"加密能不能用"和"指纹显示得对不对"的共同前提，
/// 两边各读一份 assets 迟早会出现"开关显示已启用、实际还在明文"的错位。
class WispTls {
  const WispTls._();

  static const String certAsset = 'assets/certs/cert.pem';
  static const String keyAsset = 'assets/certs/key.pem';

  static Uint8List? _certPem;
  static Uint8List? _keyPem;
  static String? _fingerprint;

  /// 测试用：把运行期证书目录指到临时目录，避免依赖 path_provider 的通道。
  static Directory? testRuntimeRoot;

  static Future<Uint8List?> _load(String asset) async {
    try {
      final ByteData data = await rootBundle.load(asset);
      return data.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// 运行期生成的证书放在应用支持目录；安装包自带的证书仍优先使用。
  ///
  /// 之所以有这一层：安装包漏带 `assets/certs` 时，设置页不能只显示
  /// 「未找到证书」而没有修复动作。用户点「生成证书」后在这里落盘，
  /// 下一次启动也不需要重新生成。
  static Future<File?> _runtimeFile(String name) async {
    try {
      final Directory support =
          testRuntimeRoot ?? await getApplicationSupportDirectory();
      return File(
        '${support.path}${Platform.pathSeparator}certs'
        '${Platform.pathSeparator}$name',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> _loadPem(String name) async {
    final File? runtime = await _runtimeFile(name);
    if (runtime != null && await runtime.exists()) {
      try {
        return await runtime.readAsBytes();
      } catch (_) {
        // 读不到就回落到安装包资产。
      }
    }
    return _load('assets/certs/$name');
  }

  static void resetCache() {
    _certPem = null;
    _keyPem = null;
    _fingerprint = null;
  }

  /// 生成一张本机自签证书并落盘，返回是否成功。
  ///
  /// 只用于安装包漏带证书的修复路径；正常安装仍使用构建时内置的证书，
  /// 避免每次启动都生成新指纹、让两端重新互认。
  static Future<bool> generate() async {
    try {
      final AsymmetricKeyPair pair = CryptoUtils.generateRSAKeyPair();
      final RSAPrivateKey privateKey = pair.privateKey as RSAPrivateKey;
      final RSAPublicKey publicKey = pair.publicKey as RSAPublicKey;
      final String csr = X509Utils.generateRsaCsrPem(
        <String, String>{'CN': 'Wisp Local Transfer', 'O': 'Wisp'},
        privateKey,
        publicKey,
        san: <String>['localhost', '127.0.0.1'],
      );
      final String cert = X509Utils.generateSelfSignedCertificate(
        privateKey,
        csr,
        3650,
        sans: <String>['localhost', '127.0.0.1'],
      );
      final String key = CryptoUtils.encodeRSAPrivateKeyToPem(privateKey);

      final File? certFile = await _runtimeFile('cert.pem');
      final File? keyFile = await _runtimeFile('key.pem');
      if (certFile == null || keyFile == null) return false;
      await certFile.parent.create(recursive: true);
      await certFile.writeAsString(cert, flush: true);
      await keyFile.writeAsString(key, flush: true);
      resetCache();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 证书的 DER 部分（PEM 去掉头尾与换行后 base64 解码）。
  static Future<Uint8List?> certificateDer() async {
    final Uint8List? pem = _certPem ?? await _loadPem('cert.pem');
    if (pem == null) return null;
    _certPem = pem;
    try {
      final String body = utf8
          .decode(pem)
          .split(RegExp(r'\r?\n'))
          .map((String line) => line.trim())
          .where((String line) => !line.startsWith('-----') && line.isNotEmpty)
          .join();
      return base64Decode(body);
    } catch (_) {
      return null;
    }
  }

  /// SHA-256 指纹，形如 `F0:08:2B:…:B0`。
  ///
  /// 与 `openssl x509 -fingerprint -sha256` 的输出格式一致，
  /// 两端要对指纹时直接照着念即可。
  static Future<String?> fingerprint() async {
    final String? cached = _fingerprint;
    if (cached != null) return cached;
    final Uint8List? der = await certificateDer();
    if (der == null) return null;
    final String hex = sha256.convert(der).toString().toUpperCase();
    final List<String> pairs = <String>[];
    for (int i = 0; i + 1 < hex.length; i += 2) {
      pairs.add(hex.substring(i, i + 2));
    }
    _fingerprint = pairs.join(':');
    return _fingerprint;
  }

  /// 接收端用的 TLS 上下文。证书缺失或私钥不匹配时返回 null，
  /// 调用方据此退回明文 HTTP（设置页会如实显示，不假装安全）。
  static Future<SecurityContext?> context() async {
    final Uint8List? cert = _certPem ?? await _loadPem('cert.pem');
    final Uint8List? key = _keyPem ?? await _loadPem('key.pem');
    if (cert == null || key == null) return null;
    _certPem = cert;
    _keyPem = key;
    try {
      final SecurityContext context = SecurityContext(withTrustedRoots: false);
      context.useCertificateChainBytes(cert);
      context.usePrivateKeyBytes(key);
      return context;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // 对端证书校验
  //
  // 自签证书没法靠 CA 链验证，只能"证书哈希 == 对端在报文里声明的指纹"。
  // 这就是 LocalSend 的做法：`fingerprint` 是设备信息的一部分，两端各自算
  // 自己证书的 SHA-256，收到请求时互相比对。
  //
  // 不校验会怎样：同网段的任何人出示任意证书都能握手成功，等于把加密降级成
  // "防君子不防小人"——中间人换个证书就能读到全部文件名与内容。
  // ---------------------------------------------------------------------------

  /// 任意证书的紧凑指纹：64 位小写十六进制，与协议里的 `fingerprint` 同格式。
  static String compactFingerprint(X509Certificate cert) =>
      sha256.convert(cert.der).toString().toLowerCase();

  /// 把协议里的指纹归一化：去掉冒号与空白、转小写。
  ///
  /// 官方客户端发的是 64 位小写十六进制；本机设置页展示的是带冒号的大写
  /// （对齐 `openssl x509 -fingerprint -sha256` 的输出），两边都得能比。
  static String normalizeFingerprint(String raw) =>
      raw.replaceAll(RegExp(r'[:\s]'), '').toLowerCase();

  /// 证书是否与对端声明的 [claimed] 指纹一致。
  ///
  /// 返回 null 表示**无法判定**，调用方自己决定是放行还是拒绝，
  /// 别把"不知道"当成"通过"。三种情况返回 null：
  /// 1. 没有证书（走明文 HTTP，或服务端未请求客户端证书）；
  /// 2. 对端没上报指纹；
  /// 3. 上报的**不是证书指纹的形状**。
  ///
  /// 第 3 条是踩过坑才加的：协议 §2 规定"HTTPS 模式下指纹是证书的 SHA-256，
  /// HTTP 模式下是随机串"。Wisp 自己一直上报 32 位随机串（历史实现），
  /// 拿它去比 64 位证书哈希必然不等——1.0.20 因此把每台真实设备都判成
  /// "证书与声明不符"，设备被踢出列表，横幅每隔几秒刷一条。
  /// 现在只对 64 位十六进制的声明做比对，其余一律视为"设备 ID，不是证书声明"。
  static bool? certMatchesClaim(X509Certificate? cert, String? claimed) {
    if (cert == null) return null;
    final String expected = normalizeFingerprint(claimed ?? '');
    if (!_isSha256Hex(expected)) return null;
    return compactFingerprint(cert) == expected;
  }

  /// 是否是 64 位十六进制（SHA-256 的紧凑形式）。
  static bool _isSha256Hex(String value) =>
      value.length == 64 && RegExp(r'^[0-9a-f]{64}$').hasMatch(value);
}
