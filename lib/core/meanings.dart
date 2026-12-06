import 'dart:convert';

import 'package:flutter/services.dart';

import 'quran.dart';

/// كلمة غريبة في آية ومعناها
class WordMeaning {
  final String word;
  final String meaning;
  final int book; // 0 ابن الجوزي، 1 ابن الهائم
  const WordMeaning(this.word, this.meaning, this.book);
}

/// معاني الكلمات (غريب القرآن) من كتب تراثية — البيانات من «الموسوعة القرآنية» quranpedia.net.
/// موجودة جوه التطبيق (حوالي ميجا) وبتشتغل من غير نت.
class Meanings {
  Meanings._();
  static Map<String, dynamic>? _a;
  static List<String> books = const [];
  static Future<void>? _loading;

  static Future<void> _load() async {
    final raw = jsonDecode(await rootBundle.loadString('assets/quran/meanings.json')) as Map<String, dynamic>;
    books = (raw['books'] as List).cast<String>();
    _a = raw['a'] as Map<String, dynamic>;
  }

  static Future<void> ensure() => _loading ??= _load();

  static Future<List<WordMeaning>> of(int g) async {
    await ensure();
    final p = Quran.fromGlobal(g);
    final l = _a!['${p.surah}:${p.ayah}'] as List?;
    if (l == null) return const [];
    return l.map((e) => WordMeaning(e[0] as String, e[1] as String, e[2] as int)).toList();
  }
}
