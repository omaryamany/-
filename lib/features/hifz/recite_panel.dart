import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/arabic.dart';
import '../../core/player.dart';
import '../../core/quran.dart';
import '../../core/recite_match.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';

/// التسميع: المستخدم يقرأ المقطع بصوته، والتطبيق يتابعه كلمة بكلمة —
/// الكلمة الصح بتظهر، ولو فيه كلمة غلط أو ناقصة بيقوله فين.
class RecitePanel extends StatefulWidget {
  final int surah, from, to;

  /// لما التسميع كله يطلع صح
  final VoidCallback? onPerfect;

  /// لما المستخدم يوقف التسميع قبل ما يكمّل صح: عدد الكلمات الغلط/المنسية
  final ValueChanged<int>? onMistakes;
  const RecitePanel({super.key, required this.surah, required this.from, required this.to, this.onPerfect, this.onMistakes});
  @override
  State<RecitePanel> createState() => _RecitePanelState();
}

class _RecitePanelState extends State<RecitePanel> {
  static final _stt = SpeechToText();
  static bool _inited = false;
  static String? _locale;

  List<ExpectedWord> _expected = [];
  final List<String> _finals = [];
  String _partial = '';
  bool _active = false;
  bool _hide = true;
  MatchResult? _r;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadExpected();
  }

  @override
  void didUpdateWidget(RecitePanel old) {
    super.didUpdateWidget(old);
    if (old.surah != widget.surah || old.from != widget.from || old.to != widget.to) {
      _stop();
      _reset();
      _loadExpected();
    }
  }

  @override
  void dispose() {
    _active = false;
    _stt.cancel();
    super.dispose();
  }

  Future<void> _loadExpected() async {
    final simple = await Quran.simpleText();
    final out = <ExpectedWord>[];
    final start = Quran.surah(widget.surah).start;
    for (var a = widget.from; a <= widget.to; a++) {
      for (final w in simple[start + a - 2].split(RegExp(r'\s+'))) {
        final n = normalizeWord(w);
        if (n.isNotEmpty) out.add(ExpectedWord(w, n, a));
      }
    }
    if (mounted) setState(() => _expected = out);
  }

  void _reset() {
    _finals.clear();
    _partial = '';
    _r = null;
    _error = null;
  }

  Future<bool> _init() async {
    if (_inited) return true;
    _inited = await _stt.initialize(onError: _onError, onStatus: _onStatus);
    if (_inited) {
      final locales = await _stt.locales();
      String? pick(String p) {
        for (final l in locales) {
          if (l.localeId.toLowerCase().replaceAll('-', '_').startsWith(p)) return l.localeId;
        }
        return null;
      }

      _locale = pick('ar_eg') ?? pick('ar_sa') ?? pick('ar');
    }
    return _inited;
  }

  void _onError(SpeechRecognitionError e) {
    // «مفيش كلام» عادي وسط التسميع: نكمّل نسمع
    if (e.errorMsg == 'error_no_match' || e.errorMsg == 'error_speech_timeout') return;
    if (mounted) setState(() => _error = 'التعرف على الصوت وقف (${e.errorMsg}) — اضغط الميكروفون تاني');
  }

  void _onStatus(String s) {
    // التعرف بيقف لوحده بعد سكوت قصير: نرجّعه طول ما التسميع شغال
    if ((s == 'done' || s == 'notListening') && _active && mounted) {
      Future.delayed(const Duration(milliseconds: 250), () {
        if (_active && mounted && !_stt.isListening) _listen();
      });
    }
  }

  Future<void> _start() async {
    if (QuranPlayer.instance.active) await QuranPlayer.instance.stop();
    if (!await _init()) {
      setState(() => _error = 'التعرف على الصوت مش متاح. اسمح بالميكروفون، وتأكد إن تطبيق Google موجود ومحدّث.');
      return;
    }
    setState(() {
      _reset();
      _active = true;
    });
    HapticFeedback.mediumImpact();
    await _listen();
  }

  Future<void> _listen() async {
    try {
      await _stt.listen(
        onResult: _onResult,
        localeId: _locale,
        listenFor: const Duration(minutes: 3),
        pauseFor: const Duration(seconds: 6),
        listenOptions: SpeechListenOptions(partialResults: true, listenMode: ListenMode.dictation, cancelOnError: false),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذّر تشغيل الميكروفون');
    }
  }

  void _onResult(SpeechRecognitionResult r) {
    if (!_active) return;
    if (r.finalResult) {
      if (r.recognizedWords.trim().isNotEmpty) _finals.add(r.recognizedWords);
      _partial = '';
    } else {
      _partial = r.recognizedWords;
    }
    final heard = normalizeWords([..._finals, _partial].join(' '));
    final res = matchRecitation(_expected, heard);
    setState(() => _r = res);
    if (res.complete) {
      _stop();
      HapticFeedback.heavyImpact();
      widget.onPerfect?.call();
    }
  }

  Future<void> _stop() async {
    final wasActive = _active;
    _active = false;
    await _stt.stop();
    if (mounted) setState(() {});
    final r = _r;
    if (wasActive && r != null && !r.complete && r.reached > 0) {
      var n = 0;
      for (var i = 0; i < r.reached && i < r.states.length; i++) {
        if (r.states[i] == WordState.wrong || r.states[i] == WordState.missing) n++;
      }
      widget.onMistakes?.call(n);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final r = _r;
    final err = r?.firstError;
    String? verdict;
    Color color = cs.onSurfaceVariant;
    if (r != null && r.complete) {
      verdict = 'ما شاء الله! التسميع صحيح ✓';
      color = AppColors.turquoise;
    } else if (err != null) {
      final w = _expected[err];
      final heard = r!.heard[err];
      verdict = r.states[err] == WordState.missing
          ? 'نسيت كلمة «${w.text}» في الآية ${arDigits(w.ayah)}'
          : 'عندك خطأ في كلمة «${w.text}» في الآية ${arDigits(w.ayah)}${heard != null ? ' — اتسمعت «$heard»' : ''}';
      color = AppColors.rose;
    } else if (r != null && r.reached > 0) {
      verdict = 'تمام، كمّل… (${arDigits(r.reached)} من ${arDigits(_expected.length)} كلمة)';
      color = AppColors.turquoise;
    }

    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.record_voice_over_rounded, color: AppColors.turquoise),
          const SizedBox(width: 8),
          Expanded(child: Text('سمّع لنفسك', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          FilterChip(
            label: const Text('إخفاء الآيات'),
            selected: _hide,
            showCheckmark: false,
            onSelected: (v) => setState(() => _hide = v),
          ),
        ]),
        const SizedBox(height: 4),
        Text('اضغط الميكروفون واقرأ من الآية ${arDigits(widget.from)} للآية ${arDigits(widget.to)}. الكلمات بتظهر وانت بتقرأ، ولو فيه غلط هقولك فين.',
            style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.6)),
        const SizedBox(height: 10),
        // الكلمات: الصح بلون، الغلط بالأحمر، اللي لسه مخفية أو باهتة
        if (_expected.isNotEmpty)
          Wrap(
            alignment: WrapAlignment.start,
            spacing: 6,
            runSpacing: 2,
            children: [
              for (var i = 0; i < _expected.length; i++) _word(i, cs),
            ],
          ),
        if (verdict != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
            child: Text(verdict, style: t.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w700)),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: t.bodySmall?.copyWith(color: AppColors.rose)),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _active ? AppColors.rose : AppColors.turquoise),
              onPressed: _expected.isEmpty ? null : (_active ? _stop : _start),
              icon: Icon(_active ? Icons.stop_rounded : Icons.mic_rounded),
              label: Text(_active ? 'إيقاف التسميع' : (r == null ? 'ابدأ التسميع' : 'سمّع تاني')),
            ),
          ),
          if (_active) ...[
            const SizedBox(width: 10),
            const _Pulse(),
          ],
        ]),
        const SizedBox(height: 6),
        Text('بيقارن الكلمات بس (مش التشكيل ولا أحكام التجويد)، والتعرف على الصوت من خدمة جوجل.',
            style: t.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
      ]),
    );
  }

  Widget _word(int i, ColorScheme cs) {
    final st = _r?.states[i] ?? WordState.pending;
    final w = _expected[i];
    final reached = (_r?.reached ?? 0) > i;
    Color c;
    switch (st) {
      case WordState.ok:
        c = AppColors.turquoise;
      case WordState.wrong:
      case WordState.missing:
        c = AppColors.rose;
      case WordState.pending:
        c = cs.onSurface.withValues(alpha: .35);
    }
    final hidden = _hide && !reached;
    return Container(
      decoration: st == WordState.wrong || st == WordState.missing
          ? BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.rose, width: 2)))
          : null,
      child: Text(
        hidden ? '•••' : w.text,
        style: AppTheme.quran(size: 21, height: 1.9, color: c),
      ),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse();
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: .3, end: 1.0).animate(_c),
      child: const Icon(Icons.graphic_eq_rounded, color: AppColors.rose, size: 30),
    );
  }
}
