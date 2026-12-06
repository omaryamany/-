import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/quran.dart';
import '../../core/arabic.dart';
import 'hifz_screen.dart';

/// وحدة مراجعة: الآيات المحفوظة من سورة واحدة على صفحة واحدة من المصحف
class ReviewUnit {
  final int surah, page, from, to;
  const ReviewUnit(this.surah, this.page, this.from, this.to);
  String get key => '$surah:$page';
}

/// حالة المراجعة لكل وحدة (تكرار متباعد مبسّط على طريقة SM-2)
class ReviewCard {
  int interval; // أيام
  double ease;
  int reps;
  String due; // yyyy-m-d
  int lapses;
  ReviewCard({this.interval = 0, this.ease = 2.3, this.reps = 0, required this.due, this.lapses = 0});
  Map<String, dynamic> toJson() => {'i': interval, 'e': ease, 'r': reps, 'd': due, 'l': lapses};
  factory ReviewCard.fromJson(Map j) => ReviewCard(
        interval: (j['i'] ?? 0) as int,
        ease: ((j['e'] ?? 2.3) as num).toDouble(),
        reps: (j['r'] ?? 0) as int,
        due: (j['d'] ?? dayKey(DateTime.now())) as String,
        lapses: (j['l'] ?? 0) as int,
      );
}

enum Grade { hard, good, easy }

/// «حافظ»: جدول المراجعة — كل صفحة محفوظة ليها ميعاد مراجعة بيبعد كل ما تثبت
class ReviewStore extends ChangeNotifier {
  ReviewStore._();
  static final ReviewStore instance = ReviewStore._();
  SharedPreferences? _p;
  final Map<String, ReviewCard> cards = {};
  final Set<String> days = {}; // أيام فيها مراجعة (للسلسلة)

  Future<void> load() async {
    if (_p != null) return;
    final p = _p = await SharedPreferences.getInstance();
    await HifzStore.instance.load();
    try {
      final m = jsonDecode(p.getString('review.v1') ?? '{}') as Map;
      for (final e in ((m['c'] ?? {}) as Map).entries) {
        cards[e.key as String] = ReviewCard.fromJson(e.value as Map);
      }
      days.addAll(((m['days'] ?? []) as List).cast<String>());
    } catch (_) {}
    HifzStore.instance.addListener(_sync);
    _sync();
  }

  /// الصفحات اللي اتحفظت جديد: أول مراجعة ليها بكرة
  void _sync() {
    var changed = false;
    final tomorrow = dayKey(DateTime.now().add(const Duration(days: 1)));
    for (final u in units()) {
      if (!cards.containsKey(u.key)) {
        cards[u.key] = ReviewCard(due: tomorrow);
        changed = true;
      }
    }
    if (changed) _save();
    notifyListeners();
  }

  void _save() => _p?.setString('review.v1', jsonEncode({'c': cards.map((k, v) => MapEntry(k, v.toJson())), 'days': days.toList()}));

  static DateTime _parse(String k) {
    final p = k.split('-').map(int.parse).toList();
    return DateTime(p[0], p[1], p[2]);
  }

  /// كل وحدات المراجعة من المحفوظ
  List<ReviewUnit> units() {
    final out = <ReviewUnit>[];
    final h = HifzStore.instance;
    for (final e in h.done.entries) {
      final s = Quran.surah(e.key);
      final byPage = <int, List<int>>{};
      for (final a in e.value) {
        byPage.putIfAbsent(Quran.pageOf(s.start + a - 1), () => []).add(a);
      }
      for (final pe in byPage.entries) {
        out.add(ReviewUnit(e.key, pe.key, pe.value.reduce(math.min), pe.value.reduce(math.max)));
      }
    }
    out.sort((a, b) => a.page != b.page ? a.page.compareTo(b.page) : a.surah.compareTo(b.surah));
    return out;
  }

  ReviewCard cardOf(String key) => cards[key] ?? ReviewCard(due: dayKey(DateTime.now()));

  int daysUntil(ReviewUnit u) => daysBetween(DateTime.now(), _parse(cardOf(u.key).due));

  /// المطلوب مراجعته النهارده (والمتأخر)، الأقدم أولًا
  List<ReviewUnit> due() {
    final l = units().where((u) => daysUntil(u) <= 0).toList();
    l.sort((a, b) => daysUntil(a).compareTo(daysUntil(b)));
    return l;
  }

  /// الجاي خلال أسبوع
  List<ReviewUnit> upcoming() {
    final l = units().where((u) => daysUntil(u) > 0 && daysUntil(u) <= 7).toList();
    l.sort((a, b) => daysUntil(a).compareTo(daysUntil(b)));
    return l;
  }

  /// صحة السورة في الخريطة: عدد الصفحات المتأخرة
  int overdueIn(int surah) => units().where((u) => u.surah == surah && daysUntil(u) < 0).length;

  /// يرجّع عدد الأيام لحد المراجعة الجاية
  int rate(ReviewUnit u, Grade g) {
    final c = cardOf(u.key);
    switch (g) {
      case Grade.hard:
        c.lapses++;
        c.interval = 1;
        c.ease = math.max(1.3, c.ease - .2);
      case Grade.good:
        c.interval = c.reps == 0 ? 1 : (c.interval <= 1 ? 3 : (c.interval * c.ease).round());
      case Grade.easy:
        c.interval = c.reps == 0 ? 3 : (c.interval * c.ease * 1.35).round().clamp(4, 400);
        c.ease = math.min(3.0, c.ease + .1);
    }
    c.interval = c.interval.clamp(1, 400);
    c.reps++;
    c.due = dayKey(DateTime.now().add(Duration(days: c.interval)));
    cards[u.key] = c;
    days.add(dayKey(DateTime.now()));
    HifzStore.instance.review(u.surah);
    _save();
    notifyListeners();
    return c.interval;
  }

  /// أيام متتالية فيها مراجعة (لحد النهارده أو امبارح)
  int get streak {
    var d = DateTime.now();
    if (!days.contains(dayKey(d))) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (days.contains(dayKey(d))) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }
}
