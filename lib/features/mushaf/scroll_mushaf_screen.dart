import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/arabic.dart';
import '../../core/quran.dart';
import '../../core/store.dart';
import '../../core/theme.dart';
import 'sheets.dart';
import 'meanings_sheet.dart';
import 'tafsir_sheet.dart';

Future<void> openScrollMushaf(BuildContext context, {int? page}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScrollMushafScreen(startPage: page)));

/// المصحف بالتمرير: النص متصل صفحة ورا صفحة (بنفس تقسيم صفحات مصحف المدينة)،
/// والمستخدم يكبّر الخط ويشغّل تمرير تلقائي بالسرعة اللي تناسبه
class ScrollMushafScreen extends StatefulWidget {
  final int? startPage;
  const ScrollMushafScreen({super.key, this.startPage});
  @override
  State<ScrollMushafScreen> createState() => _ScrollMushafScreenState();
}

class _ScrollMushafScreenState extends State<ScrollMushafScreen> {
  final _items = ItemScrollController();
  final _offsets = ScrollOffsetController();
  final _positions = ItemPositionsListener.create();
  SharedPreferences? _p;

  late int _page = widget.startPage ?? AppStore.instance.lastPage;
  double _font = 24;
  int _speed = 3; // ١..١٠
  bool _auto = false;
  bool _chrome = true;
  bool _ready = false;
  Timer? _timer;

  static const _tick = Duration(milliseconds: 60);

  /// بكسل في الثانية لكل مستوى سرعة
  double get _pxPerSec => 6.0 + (_speed - 1) * 7.0;

  @override
  void initState() {
    super.initState();
    _positions.itemPositions.addListener(_onScroll);
    SharedPreferences.getInstance().then((p) {
      _p = p;
      setState(() {
        _font = (p.getDouble('scroll.font') ?? 24).clamp(18, 40);
        _speed = (p.getInt('scroll.speed') ?? 3).clamp(1, 10);
      });
    });
    if (AppStore.instance.keepAwake) WakelockPlus.enable();
    Quran.preloadAll().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _positions.itemPositions.removeListener(_onScroll);
    WakelockPlus.disable();
    AppStore.instance.savePosition(_page);
    super.dispose();
  }

  void _onScroll() {
    final v = _positions.itemPositions.value.where((x) => x.itemTrailingEdge > 0.05);
    if (v.isEmpty) return;
    final top = v.reduce((a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b);
    final p = top.index + 1;
    if (p != _page) setState(() => _page = p);
  }

  void _toggleAuto() {
    setState(() => _auto = !_auto);
    _timer?.cancel();
    if (_auto) {
      _chrome = false;
      _timer = Timer.periodic(_tick, (_) {
        _offsets.animateScroll(offset: _pxPerSec * _tick.inMilliseconds / 1000, duration: _tick);
        if (_page >= Quran.totalPages) {
          final last = _positions.itemPositions.value.where((x) => x.index == Quran.totalPages - 1);
          if (last.isNotEmpty && last.first.itemTrailingEdge <= 1.0) _toggleAuto();
        }
      });
    }
  }

  void _setSpeed(int s) {
    setState(() => _speed = s.clamp(1, 10));
    _p?.setInt('scroll.speed', _speed);
  }

  void _setFont(double f) {
    setState(() => _font = f.clamp(18, 40));
    _p?.setDouble('scroll.font', _font);
  }

  void _goTo() {
    showIndexSheet(context, onPick: (g) {
      if (_auto) _toggleAuto();
      _items.jumpTo(index: Quran.pageOf(g) - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final pal = MushafPalette.of(store.mushafTheme, Theme.of(context).brightness);
    final t = Theme.of(context).textTheme;
    final surah = Quran.surahOfPage(_page);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (pal.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: pal.paper),
      child: Scaffold(
        backgroundColor: pal.paper,
        body: Stack(children: [
          Positioned.fill(
            child: SafeArea(
              child: !_ready
                  ? const Center(child: CircularProgressIndicator())
                  : GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => setState(() => _chrome = !_chrome),
                child: ScrollablePositionedList.builder(
                  itemCount: Quran.totalPages,
                  initialScrollIndex: (_page - 1).clamp(0, Quran.totalPages - 1),
                  itemScrollController: _items,
                  scrollOffsetController: _offsets,
                  itemPositionsListener: _positions,
                  padding: const EdgeInsets.only(top: 64, bottom: 120),
                  itemBuilder: (context, i) => _PageText(page: i + 1, pal: pal, font: _font),
                ),
              ),
            ),
          ),
          // الشريط اللي فوق
          AnimatedPositioned(
            duration: const Duration(milliseconds: 200),
            top: _chrome ? 0 : -120,
            left: 0,
            right: 0,
            child: Container(
              color: pal.paper.withValues(alpha: .97),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
                  child: Row(children: [
                    IconButton(onPressed: () => Navigator.maybePop(context), icon: Icon(Icons.arrow_back_rounded, color: pal.ink)),
                    Expanded(
                      child: InkWell(
                        onTap: _goTo,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text('سورة ${surah.name}', style: t.titleMedium?.copyWith(color: pal.ink, fontWeight: FontWeight.w800)),
                          Text('صفحة ${arDigits(_page)} · الجزء ${arDigits(Quran.juzOfPage(_page))}', style: t.bodySmall?.copyWith(color: pal.ink.withValues(alpha: .6))),
                        ]),
                      ),
                    ),
                    IconButton(tooltip: 'تصغير الخط', onPressed: () => _setFont(_font - 2), icon: Icon(Icons.text_decrease_rounded, color: pal.ink)),
                    IconButton(tooltip: 'تكبير الخط', onPressed: () => _setFont(_font + 2), icon: Icon(Icons.text_increase_rounded, color: pal.ink)),
                  ]),
                ),
              ),
            ),
          ),
          // التحكم في التمرير التلقائي (ظاهر دايمًا تحت)
          Positioned(
            left: 12,
            right: 12,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(6, 4, 14, 4),
                decoration: BoxDecoration(
                  color: AppColors.pineDeep.withValues(alpha: .94),
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 14, offset: const Offset(0, 6))],
                ),
                child: Row(children: [
                  IconButton(
                    tooltip: _auto ? 'إيقاف التمرير' : 'تمرير تلقائي',
                    onPressed: _toggleAuto,
                    icon: Icon(_auto ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, color: AppColors.goldLight, size: 40),
                  ),
                  IconButton(
                    tooltip: 'أبطأ',
                    onPressed: _speed > 1 ? () => _setSpeed(_speed - 1) : null,
                    icon: const Icon(Icons.remove_rounded, color: Colors.white),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: AppColors.turquoise,
                        thumbColor: Colors.white,
                        inactiveTrackColor: Colors.white24,
                        valueIndicatorColor: AppColors.turquoise,
                      ),
                      child: Slider(
                        value: _speed.toDouble(),
                        min: 1,
                        max: 10,
                        divisions: 9,
                        label: 'السرعة ${arDigits(_speed)}',
                        onChanged: (v) => _setSpeed(v.round()),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'أسرع',
                    onPressed: _speed < 10 ? () => _setSpeed(_speed + 1) : null,
                    icon: const Icon(Icons.add_rounded, color: Colors.white),
                  ),
                  Text(arDigits(_speed), style: t.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// صفحة من المصحف كنص متصل: عنوان السورة لو بتبدأ فيها، والآيات بأرقامها، وفاصل برقم الصفحة
class _PageText extends StatelessWidget {
  final int page;
  final MushafPalette pal;
  final double font;
  const _PageText({required this.page, required this.pal, required this.font});

  List<(int, int, String)> _load() {
    final r = Quran.pageRange(page);
    final out = <(int, int, String)>[];
    for (var g = r.start; g <= r.end; g++) {
      final p = Quran.fromGlobal(g);
      var text = Quran.ayahTextCached(g) ?? '';
      // البسملة في أول السورة بتتعرض لوحدها فوق
      if (p.ayah == 1 && p.surah != 1 && p.surah != 9) {
        final parts = text.split(' ');
        if (parts.length > 4 && parts[0].endsWith('سْمِ')) text = parts.skip(4).join(' ');
      }
      out.add((p.surah, p.ayah, text));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ayat = _load();
    final blocks = <Widget>[];
    var spans = <InlineSpan>[];
    void flush() {
      if (spans.isEmpty) return;
      blocks.add(GestureDetectorText(spans: spans, font: font, pal: pal));
      spans = [];
    }

    for (final (s, a, text) in ayat) {
      if (a == 1) {
        flush();
        blocks.add(_SurahHead(surah: s, pal: pal, font: font));
      }
      spans.add(TextSpan(text: '$text '));
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: GestureDetector(
          onTap: () => showTafsir(context, Quran.toGlobal(s, a)),
          onLongPress: () => showMeanings(context, Quran.toGlobal(s, a)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text('﴿${arDigits(a)}﴾', textScaler: TextScaler.noScaling, style: AppTheme.quran(size: font * .82, color: pal.number, height: 1)),
          ),
        ),
      ));
      spans.add(const TextSpan(text: ' '));
    }
    flush();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ...blocks,
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Expanded(child: Divider(color: pal.ink.withValues(alpha: .15))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(arDigits(page), style: t.labelMedium?.copyWith(color: pal.ink.withValues(alpha: .5), fontWeight: FontWeight.w700)),
            ),
            Expanded(child: Divider(color: pal.ink.withValues(alpha: .15))),
          ]),
        ),
      ]),
    );
  }
}

/// فقرة آيات (الضغط المطوّل على رقم الآية بيفتح التفسير)
class GestureDetectorText extends StatelessWidget {
  final List<InlineSpan> spans;
  final double font;
  final MushafPalette pal;
  const GestureDetectorText({super.key, required this.spans, required this.font, required this.pal});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(children: spans),
      textAlign: TextAlign.justify,
      textScaler: TextScaler.noScaling,
      style: AppTheme.quran(size: font, height: 2.05, color: pal.ink),
    );
  }
}

class _SurahHead extends StatelessWidget {
  final int surah;
  final MushafPalette pal;
  final double font;
  const _SurahHead({required this.surah, required this.pal, required this.font});

  @override
  Widget build(BuildContext context) {
    final s = Quran.surah(surah);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: pal.banner,
            border: Border.all(color: pal.ink.withValues(alpha: .5)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 2),
              decoration: BoxDecoration(color: pal.paper, borderRadius: BorderRadius.circular(40), border: Border.all(color: pal.ink.withValues(alpha: .4))),
              child: Text('سورة ${s.name}', textScaler: TextScaler.noScaling, style: AppTheme.quran(size: font * .9, color: pal.ink, height: 1.5)),
            ),
          ),
        ),
        if (surah != 1 && surah != 9)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ', textScaler: TextScaler.noScaling, style: AppTheme.quran(size: font, color: pal.ink, height: 1.8)),
          ),
      ]),
    );
  }
}
