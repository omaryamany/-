import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/arabic.dart';
import '../../core/player.dart';
import '../../core/quran.dart';
import '../../core/theme.dart';

/// تسجيل التسميع وإرساله للمحفّظ (واتساب أو غيره) — التسجيل بيفضل على موبايلك
void openRecordSheet(BuildContext context, int surah, int from, int to) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    isDismissible: false,
    builder: (_) => _RecordSheet(surah: surah, from: from, to: to),
  );
}

class _RecordSheet extends StatefulWidget {
  final int surah, from, to;
  const _RecordSheet({required this.surah, required this.from, required this.to});
  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  final _rec = AudioRecorder();
  Timer? _t;
  int _secs = 0;
  bool _on = false;
  String? _path;
  String? _err;

  String get _label {
    final s = Quran.surah(widget.surah);
    final r = widget.from == widget.to ? 'الآية ${arDigits(widget.from)}' : 'الآيات ${arDigits(widget.from)}–${arDigits(widget.to)}';
    return 'سورة ${s.name} · $r';
  }

  Future<void> _start() async {
    try {
      if (!await _rec.hasPermission()) {
        setState(() => _err = 'محتاجين إذن الميكروفون علشان نسجّل');
        return;
      }
      QuranPlayer.instance.stop();
      final dir = await getTemporaryDirectory();
      final p = '${dir.path}/tasmee-${widget.surah}-${widget.from}-${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 22050, numChannels: 1), path: p);
      setState(() {
        _on = true;
        _secs = 0;
        _path = null;
        _err = null;
      });
      _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _secs++));
    } catch (e) {
      setState(() => _err = 'تعذّر تشغيل التسجيل');
    }
  }

  Future<void> _stop() async {
    _t?.cancel();
    final p = await _rec.stop();
    setState(() {
      _on = false;
      _path = p;
    });
  }

  Future<void> _share() async {
    final p = _path;
    if (p == null || !File(p).existsSync()) return;
    await Share.shareXFiles([XFile(p, mimeType: 'audio/mp4')], text: 'تسميعي: $_label\n(مسجّل من تطبيق مُرتِّل)');
  }

  @override
  void dispose() {
    _t?.cancel();
    _rec.dispose();
    super.dispose();
  }

  String _fmt(int s) => '${arDigits(s ~/ 60)}:${arDigits((s % 60).toString().padLeft(2, '0'))}';

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('سجّل تسميعك', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800), textAlign: TextAlign.center),
          Text(_label, style: t.bodyMedium, textAlign: TextAlign.center),
          const SizedBox(height: 18),
          Center(
            child: GestureDetector(
              onTap: _on ? _stop : _start,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: _on ? 110 : 96,
                height: _on ? 110 : 96,
                decoration: BoxDecoration(
                  color: _on ? AppColors.rose : cs.primary,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: (_on ? AppColors.rose : cs.primary).withValues(alpha: .35), blurRadius: _on ? 26 : 12)],
                ),
                child: Icon(_on ? Icons.stop_rounded : Icons.mic_rounded, color: Colors.white, size: 46),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(_on ? 'بيسجّل… ${_fmt(_secs)}' : (_path != null ? 'التسجيل جاهز (${_fmt(_secs)})' : 'اضغط وابدأ التلاوة من حفظك'),
              textAlign: TextAlign.center, style: t.titleSmall),
          if (_err != null) Text(_err!, textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: AppColors.rose)),
          const SizedBox(height: 16),
          if (_path != null && !_on)
            FilledButton.icon(onPressed: _share, icon: const Icon(Icons.send_rounded), label: const Text('ابعته لمحفّظك')),
          TextButton(onPressed: _on ? null : () => Navigator.pop(context), child: const Text('إغلاق')),
        ]),
      ),
    );
  }
}
