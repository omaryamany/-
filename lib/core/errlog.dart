import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// سجل الأخطاء على الجهاز نفسه (من غير أي إرسال تلقائي).
/// المستخدم هو اللي بيبعته بنفسه من الإعدادات لو حب يبلّغ عن مشكلة.
class ErrLog {
  ErrLog._();
  static const version = '1.7.0';
  static File? _f;
  static final _buf = <String>[];

  static Future<void> init() async {
    try {
      _f = File('${(await getApplicationSupportDirectory()).path}/errors.log');
      if (_buf.isNotEmpty) {
        await _f!.writeAsString(_buf.join(), mode: FileMode.append, flush: true);
        _buf.clear();
      }
      // أقصى حجم ١٠٠ ك.ب: نحتفظ بالأحدث
      if (await _f!.exists() && await _f!.length() > 100 * 1024) {
        final s = await _f!.readAsString();
        await _f!.writeAsString(s.substring(s.length - 60 * 1024));
      }
    } catch (_) {}
  }

  static void add(String where, Object e, [StackTrace? st]) {
    final lines = (st?.toString() ?? '').split('\n').where((l) => l.trim().isNotEmpty).take(8).join('\n');
    final entry = '[${DateTime.now().toIso8601String()}] $where: $e\n$lines\n\n';
    debugPrint(entry);
    final f = _f;
    if (f == null) {
      _buf.add(entry);
      return;
    }
    unawaited(f.writeAsString(entry, mode: FileMode.append).catchError((_) => f));
  }

  static Future<String> read() async {
    try {
      if (_f != null && await _f!.exists()) return await _f!.readAsString();
    } catch (_) {}
    return '';
  }

  static Future<int> count() async => RegExp(r'^\[', multiLine: true).allMatches(await read()).length;

  static Future<void> clear() async {
    try {
      if (_f != null && await _f!.exists()) await _f!.writeAsString('');
    } catch (_) {}
  }

  /// مشاركة التقرير (واتساب/إيميل…) — المستخدم بيختار يبعته لمين
  static Future<void> share() async {
    final log = await read();
    final head = 'تقرير مشكلة — مُرتِّل $version\nAndroid ${Platform.operatingSystemVersion}\n\n';
    await Share.share(head + (log.isEmpty ? 'مفيش أخطاء مسجّلة.' : log), subject: 'تقرير مشكلة في مُرتِّل');
  }
}
