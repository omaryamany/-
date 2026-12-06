import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// سطر في مصحف المدينة: كلمات بخط الصفحة أو عنوان سورة (h) أو بسملة (b)
class MadinahLine {
  final int n;
  final String k;

  /// كل عنصر = كلمة (رمز أو أكتر: الكلمة + علامة الوقف) أو علامة نهاية آية
  final List<String> words;

  /// رقم الآية العام لكل كلمة
  final List<int> ayat;

  /// ١ لو الكلمة دي علامة نهاية الآية (الدائرة برقمها)
  final List<int> ends;
  final int surah;
  const MadinahLine(this.n, this.k, this.words, this.ayat, this.ends, this.surah);
  bool get isText => k == 't';
}

/// بيقسّم رموز السطر لكلمات حسب عدد رموز كل كلمة (w)
List<String> _splitWords(String c, List<int> w) {
  final runes = c.runes.toList();
  final out = <String>[];
  var i = 0;
  for (final n in w) {
    out.add(String.fromCharCodes(runes.sublist(i, i + n)));
    i += n;
  }
  return out;
}

/// مصحف المدينة (خطوط مجمع الملك فهد QCF V1): ١٥ سطر في الصفحة بنفس تقسيم المطبوع.
/// التخطيط والخطوط (٦٠٤ خط) جوه التطبيق نفسه — بيشتغل من أول فتحة ومن غير نت.
class MushafPack {
  MushafPack._();

  /// رموز البسملة في خط الصفحة الأولى
  static const basmala = [0xFB51, 0xFB52, 0xFB53, 0xFB54];

  static List<List<MadinahLine>>? _layout;
  static Future<void>? _loadingLayout;
  static final Map<int, Future<bool>> _fonts = {};

  static String family(int page) => 'qcf$page';

  static Future<void> _loadLayout() async {
    final raw = jsonDecode(await rootBundle.loadString('assets/quran/mushaf-v1.json')) as Map;
    _layout = (raw['pages'] as List).map((pg) {
      return ((pg as Map)['l'] as List).map((l) {
        final m = l as Map;
        final k = m['k'] as String;
        if (k == 't') {
          final words = _splitWords(m['c'] as String, (m['w'] as List).cast<int>());
          return MadinahLine(m['n'] as int, k, words, (m['a'] as List).cast<int>(), (m['e'] as List).cast<int>(), 0);
        }
        return MadinahLine(m['n'] as int, k, const [], const [], const [], (m['s'] ?? 0) as int);
      }).toList();
    }).toList();
  }

  static Future<List<MadinahLine>> page(int p) async {
    if (_layout == null) {
      _loadingLayout ??= _loadLayout();
      await _loadingLayout;
    }
    return _layout![p - 1];
  }

  /// تحميل خط الصفحة في محرّك الخطوط (مرة واحدة لكل صفحة).
  /// أول ٣ صفحات جوه التطبيق؛ الباقي بيتنزّل مرة واحدة ويتحفظ على الجهاز (التطبيق أصغر بـ٥٥ ميجا).
  static Future<bool> loadFont(int p) {
    return _fonts.putIfAbsent(p, () async {
      try {
        final bytes = await MushafFonts.bytes(p);
        if (bytes == null) {
          _fonts.remove(p);
          return false;
        }
        final loader = FontLoader(family(p))..addFont(Future.value(bytes));
        await loader.load();
        return true;
      } catch (e) {
        debugPrint('mushaf font p$p: $e');
        _fonts.remove(p);
        return false;
      }
    });
  }

  /// تجهيز الصفحة: التخطيط + خطها + خط الصفحة الأولى (للبسملة)
  static Future<(List<MadinahLine>, bool)> prepare(int p) async {
    final lines = await page(p);
    final ok = await loadFont(p) && await loadFont(1);
    return (lines, ok);
  }

  /// تحميل مسبق للصفحات اللي جنب الصفحة الحالية — التقليب يبقى فوري
  static void warmAround(int p) {
    for (final x in [p - 1, p + 1, p + 2]) {
      if (x >= 1 && x <= 604) loadFont(x);
    }
  }
}


/// خطوط صفحات المصحف: جوه التطبيق (أول ٣ صفحات) أو على الجهاز أو تنزيل من النت.
class MushafFonts {
  MushafFonts._();
  static const bundled = 3;
  static const _sources = [
    'https://static.qurancdn.com/fonts/quran/hafs/v1/ttf/p{p}.ttf',
    'https://raw.githubusercontent.com/omaryamany/-/qcf/p{p}.ttf',
  ];

  /// تقدّم تنزيل المصحف كامل: null = مفيش تنزيل شغال
  static final progress = ValueNotifier<double?>(null);
  static final ready = ValueNotifier<int>(0);
  static bool _cancel = false;
  static Directory? _dir;
  static final Map<int, Future<Uint8List?>> _inflight = {};

  static Future<Directory> _folder() async {
    if (_dir != null) return _dir!;
    final d = Directory('${(await getApplicationSupportDirectory()).path}/qcf');
    if (!await d.exists()) await d.create(recursive: true);
    return _dir = d;
  }

  static Future<File> _file(int p) async => File('${(await _folder()).path}/p$p.ttf');

  static Future<bool> has(int p) async {
    if (p <= bundled) return true;
    final f = await _file(p);
    return await f.exists() && await f.length() > 1000;
  }

  /// عدد الصفحات الجاهزة من غير نت
  static Future<int> count() async {
    var n = bundled;
    final d = await _folder();
    await for (final e in d.list()) {
      if (e is File && e.path.endsWith('.ttf') && await e.length() > 1000) n++;
    }
    ready.value = n.clamp(0, 604);
    return ready.value;
  }

  static Future<ByteData?> bytes(int p) async {
    if (p <= bundled) return rootBundle.load('assets/qcf/p$p.ttf');
    final f = await _file(p);
    if (await f.exists() && await f.length() > 1000) {
      final b = await f.readAsBytes();
      return ByteData.view(b.buffer);
    }
    final b = await _download(p);
    return b == null ? null : ByteData.view(b.buffer);
  }

  static Future<Uint8List?> _download(int p) {
    return _inflight.putIfAbsent(p, () async {
      try {
        for (final src in _sources) {
          try {
            final r = await http.get(Uri.parse(src.replaceAll('{p}', '$p'))).timeout(const Duration(seconds: 25));
            if (r.statusCode == 200 && r.bodyBytes.length > 1000) {
              final f = await _file(p);
              final tmp = File('${f.path}.part');
              await tmp.writeAsBytes(r.bodyBytes, flush: true);
              await tmp.rename(f.path);
              ready.value = (ready.value + 1).clamp(0, 604);
              return r.bodyBytes;
            }
          } catch (_) {}
        }
        return null;
      } finally {
        _inflight.remove(p);
      }
    });
  }

  /// تنزيل المصحف كامل في الخلفية (٤ صفحات مع بعض) — بيكمل من مكان ما وقف
  static Future<bool> downloadAll() async {
    if (progress.value != null) return false;
    _cancel = false;
    final missing = <int>[];
    for (var p = bundled + 1; p <= 604; p++) {
      if (!await has(p)) missing.add(p);
    }
    if (missing.isEmpty) {
      await count();
      return true;
    }
    var done = 0, failed = 0;
    progress.value = 0;
    final queue = List<int>.from(missing);
    Future<void> worker() async {
      while (queue.isNotEmpty && !_cancel) {
        final p = queue.removeLast();
        if (await _download(p) == null) failed++;
        done++;
        progress.value = done / missing.length;
      }
    }
    await Future.wait(List.generate(4, (_) => worker()));
    progress.value = null;
    await count();
    return failed == 0 && !_cancel;
  }

  static void cancel() => _cancel = true;
}
