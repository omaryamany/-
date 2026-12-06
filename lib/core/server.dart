import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// اتصال سيرفر مُرتِّل (الختمة الجماعية وجلسات التسميع) — من غير حسابات.
/// العنوان بيتحدد وقت البناء: --dart-define=SERVER_URL=https://...
class Server {
  Server._();
  static const url = String.fromEnvironment('SERVER_URL');
  static bool get enabled => url.isNotEmpty;

  static String? _device;

  /// معرّف عشوائي للجهاز (مش مربوط بأي بيانات شخصية) علشان نعرف مين حاجز الجزء
  static Future<String> device() async {
    if (_device != null) return _device!;
    final p = await SharedPreferences.getInstance();
    var d = p.getString('device.id');
    if (d == null) {
      final r = Random.secure();
      d = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await p.setString('device.id', d);
    }
    return _device = d;
  }

  static Future<String?> name() async => (await SharedPreferences.getInstance()).getString('my.name');
  static Future<void> setName(String n) async => (await SharedPreferences.getInstance()).setString('my.name', n.trim());

  static Future<Map<String, dynamic>> get(String path) => _send(http.get(Uri.parse('$url$path')));

  static Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) =>
      _send(http.post(Uri.parse('$url$path'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body)));

  static Future<Map<String, dynamic>> _send(Future<http.Response> f) async {
    final http.Response r;
    try {
      r = await f.timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const ServerError('مفيش اتصال بالنت، أو السيرفر مش متاح دلوقتي');
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw const ServerError('رد غير متوقع من السيرفر');
    }
    if (r.statusCode >= 400) throw ServerError((j['error'] ?? 'حصل خطأ') as String);
    return j;
  }

  static String shareLink(String kind, String code) => '$url/$kind/$code';
}

class ServerError implements Exception {
  final String message;
  const ServerError(this.message);
  @override
  String toString() => message;
}
