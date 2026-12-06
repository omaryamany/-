import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/player.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../group/group_khatma_screen.dart' show askName;

void openLive(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LiveHome()));

/// جلسات التسميع الصوتية: المُقرئ يفتح جلسة بكود، والطلاب يدخلوا يسمعوا،
/// والمُقرئ يدّي الكلمة لطالب يسمّع قدّام الكل — صوت بس، ومن غير حسابات.
class LiveHome extends StatelessWidget {
  const LiveHome({super.key});

  Future<void> _host(BuildContext context) async {
    final name = await askName(context);
    if (name == null || !context.mounted) return;
    final ctl = TextEditingController(text: 'حلقة تسميع');
    final title = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('جلسة تسميع جديدة'),
        content: TextField(controller: ctl, autofocus: true, maxLength: 40, decoration: const InputDecoration(labelText: 'اسم الجلسة')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('ابدأ')),
        ],
      ),
    );
    if (title == null || !context.mounted) return;
    try {
      final r = await Server.post('/api/rooms', {'title': title, 'host': name});
      if (!context.mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => LiveRoomScreen(code: r['code'] as String, hostKey: r['hostKey'] as String)));
    } on ServerError catch (e) {
      if (context.mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _join(BuildContext context) async {
    final ctl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('انضم لجلسة'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, letterSpacing: 6, fontWeight: FontWeight.w800),
          decoration: const InputDecoration(hintText: 'كود الجلسة'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim().toUpperCase()), child: const Text('دخول')),
        ],
      ),
    );
    if (code == null || code.isEmpty || !context.mounted) return;
    final name = await askName(context);
    if (name == null || !context.mounted) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => LiveRoomScreen(code: code)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('جلسات التسميع')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        HeroCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('حلقة تسميع على الهوا', style: t.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('المُقرئ يفتح جلسة ويبعت الكود للطلاب. الكل بيسمع، والمُقرئ يدّي الكلمة لطالب ورا طالب يسمّع قدّامه. صوت بس، من غير كاميرا ومن غير حسابات.',
                style: t.bodyMedium?.copyWith(color: Colors.white70)),
          ]),
        ),
        const SizedBox(height: 14),
        if (!Server.enabled)
          const EmptyView(icon: Icons.cloud_off_rounded, text: 'الميزة دي محتاجة اتصال بسيرفر مُرتِّل، وهتتفعّل قريب إن شاء الله.')
        else ...[
          SoftCard(
            onTap: () => _host(context),
            child: Row(children: [
              const Icon(Icons.record_voice_over_rounded, color: AppColors.turquoise, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('أنا المُقرئ: افتح جلسة', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  Text('هتاخد كود تبعته لطلابك', style: t.bodySmall),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          SoftCard(
            onTap: () => _join(context),
            child: Row(children: [
              const Icon(Icons.headset_mic_rounded, color: AppColors.turquoise, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('أنا طالب: ادخل بكود', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  Text('اكتب الكود اللي المُقرئ بعته', style: t.bodySmall),
                ]),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}

class LiveRoomScreen extends StatefulWidget {
  final String code;
  final String? hostKey;
  const LiveRoomScreen({super.key, required this.code, this.hostKey});
  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen> {
  final _room = Room(roomOptions: const RoomOptions(adaptiveStream: false, dynacast: false));
  EventsListener<RoomEvent>? _ev;
  String _title = '';
  bool _host = false;
  bool _connecting = true;
  String? _err;
  bool _micOn = false;
  bool _handUp = false;
  final Set<String> _hands = {};

  @override
  void initState() {
    super.initState();
    QuranPlayer.instance.stop();
    WakelockPlus.enable();
    _connect();
  }

  Future<void> _connect() async {
    try {
      final tok = await Server.post('/api/rooms/${widget.code}/token', {
        'name': await Server.name() ?? 'مستمع',
        'device': await Server.device(),
        if (widget.hostKey != null) 'hostKey': widget.hostKey,
      });
      _host = tok['host'] == true;
      _title = tok['title'] as String? ?? '';
      _ev = _room.createListener()
        ..on<DataReceivedEvent>(_onData)
        ..on<ParticipantPermissionsUpdatedEvent>((e) async {
          if (e.participant is LocalParticipant) {
            final can = e.permissions.canPublish;
            await _room.localParticipant?.setMicrophoneEnabled(can);
            if (mounted) {
              setState(() {
                _micOn = can;
                if (can) _handUp = false;
              });
              toast(context, can ? 'المُقرئ اداك الكلمة، ابدأ التسميع' : 'انتهى دورك، جزاك الله خيرًا');
            }
          }
        })
        ..on<ParticipantDisconnectedEvent>((e) => setState(() => _hands.remove(e.participant.identity)))
        ..on<RoomDisconnectedEvent>((_) {
          if (mounted && !_leaving) {
            toast(context, 'الجلسة انتهت');
            Navigator.pop(context);
          }
        });
      _room.addListener(_rebuild);
      await _room.connect(tok['url'] as String, tok['token'] as String);
      if (_host) {
        await _room.localParticipant?.setMicrophoneEnabled(true);
        _micOn = true;
      }
      if (mounted) setState(() => _connecting = false);
    } on ServerError catch (e) {
      if (mounted) setState(() => (_err = e.message, _connecting = false));
    } catch (e) {
      if (mounted) setState(() => (_err = 'تعذّر الاتصال بالجلسة. اتأكد من النت وجرّب تاني', _connecting = false));
    }
  }

  void _rebuild() => mounted ? setState(() {}) : null;

  void _onData(DataReceivedEvent e) {
    try {
      final m = jsonDecode(utf8.decode(e.data)) as Map;
      final who = e.participant?.identity;
      if (who == null) return;
      setState(() => m['hand'] == true ? _hands.add(who) : _hands.remove(who));
      if (_host && m['hand'] == true) toast(context, '${e.participant?.name ?? 'طالب'} رفع إيده');
    } catch (_) {}
  }

  Future<void> _raise() async {
    _handUp = !_handUp;
    await _room.localParticipant?.publishData(utf8.encode(jsonEncode({'hand': _handUp})), reliable: true);
    setState(() {});
  }

  Future<void> _floor(RemoteParticipant p, bool allow) async {
    try {
      await Server.post('/api/rooms/${widget.code}/floor', {'hostKey': widget.hostKey, 'identity': p.identity, 'allow': allow});
      setState(() => _hands.remove(p.identity));
    } on ServerError catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _toggleMic() async {
    _micOn = !_micOn;
    await _room.localParticipant?.setMicrophoneEnabled(_micOn);
    setState(() {});
  }

  bool _leaving = false;
  Future<void> _leave({bool end = false}) async {
    _leaving = true;
    if (end && widget.hostKey != null) {
      try {
        await Server.post('/api/rooms/${widget.code}/end', {'hostKey': widget.hostKey});
      } catch (_) {}
    }
    await _room.disconnect();
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    _room.removeListener(_rebuild);
    _ev?.dispose();
    _room.disconnect();
    _room.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final remotes = _room.remoteParticipants.values.toList()
      ..sort((a, b) => (_hands.contains(b.identity) ? 1 : 0).compareTo(_hands.contains(a.identity) ? 1 : 0));
    final hostP = remotes.where((p) => p.identity.startsWith('host-')).toList();
    final students = remotes.where((p) => !p.identity.startsWith('host-')).toList();
    final speakingNow = students.where((p) => p.permissions.canPublish).toList();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) async {
        if (did) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(_host ? 'إنهاء الجلسة؟' : 'تخرج من الجلسة؟'),
            content: _host ? const Text('الجلسة هتقفل عند كل الطلاب.') : null,
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(_host ? 'إنهاء' : 'خروج')),
            ],
          ),
        );
        if (ok == true) _leave(end: _host);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_title.isEmpty ? 'جلسة تسميع' : _title),
          actions: [
            IconButton(
              tooltip: 'ادعُ الطلاب',
              onPressed: () => Share.share('تعال نسمّع سوا في «$_title» على تطبيق مُرتِّل\nكود الجلسة: ${widget.code}\n${Server.shareLink('r', widget.code)}'),
              icon: const Icon(Icons.person_add_alt_1_rounded),
            ),
          ],
        ),
        body: _connecting
            ? const Center(child: CircularProgressIndicator())
            : _err != null
                ? EmptyView(icon: Icons.cloud_off_rounded, text: _err!)
                : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 110), children: [
                    SoftCard(
                      child: Row(children: [
                        const Icon(Icons.vpn_key_rounded, color: AppColors.turquoise),
                        const SizedBox(width: 10),
                        Expanded(child: Text('كود الجلسة: ${widget.code}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 2))),
                        Text('${remotes.length + 1} في الجلسة', style: t.bodySmall),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    if (!_host) ...[
                      SectionTitle(hostP.isEmpty ? 'المُقرئ لسه مادخلش' : 'المُقرئ'),
                      for (final p in hostP) _person(p, t, cs, host: true),
                    ],
                    if (speakingNow.isNotEmpty) ...[
                      const SectionTitle('بيسمّع دلوقتي'),
                      for (final p in speakingNow) _person(p, t, cs),
                    ],
                    SectionTitle(_host ? 'الطلاب' : 'الحاضرين'),
                    if (students.isEmpty) Text(_host ? 'ابعت الكود للطلاب علشان يدخلوا' : 'مفيش حد غيرك لسه', style: t.bodySmall),
                    for (final p in students.where((p) => !p.permissions.canPublish)) _person(p, t, cs),
                  ]),
        bottomNavigationBar: _connecting || _err != null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(children: [
                    if (_host || _micOn)
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: _micOn ? AppColors.turquoise : cs.surfaceContainerHighest, foregroundColor: _micOn ? Colors.white : cs.onSurface),
                          onPressed: _toggleMic,
                          icon: Icon(_micOn ? Icons.mic_rounded : Icons.mic_off_rounded),
                          label: Text(_micOn ? 'المايك شغال' : 'المايك مقفول'),
                        ),
                      )
                    else
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: _handUp ? AppColors.gold : null),
                          onPressed: _raise,
                          icon: const Icon(Icons.back_hand_rounded),
                          label: Text(_handUp ? 'إيدك مرفوعة… استنى دورك' : 'ارفع إيدك علشان تسمّع'),
                        ),
                      ),
                    const SizedBox(width: 10),
                    IconButton.filledTonal(
                      tooltip: _host ? 'إنهاء الجلسة' : 'خروج',
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.call_end_rounded, color: AppColors.rose),
                    ),
                  ]),
                ),
              ),
      ),
    );
  }

  Widget _person(RemoteParticipant p, TextTheme t, ColorScheme cs, {bool host = false}) {
    final hand = _hands.contains(p.identity);
    final talking = p.isSpeaking;
    final canTalk = p.permissions.canPublish;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: talking ? AppColors.turquoise : Colors.transparent, width: 3)),
            child: CircleAvatar(
              backgroundColor: host ? AppColors.gold.withValues(alpha: .25) : cs.primary.withValues(alpha: .12),
              child: Icon(host ? Icons.record_voice_over_rounded : Icons.person_rounded, color: host ? AppColors.gold : cs.primary),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name.isEmpty ? 'مستمع' : p.name, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              Text(
                host ? 'المُقرئ' : (canTalk ? (talking ? 'بيسمّع…' : 'معاه الكلمة') : (hand ? 'رفع إيده' : 'بيسمع')),
                style: t.bodySmall?.copyWith(color: hand ? AppColors.gold : null),
              ),
            ]),
          ),
          if (hand && !canTalk) const Icon(Icons.back_hand_rounded, color: AppColors.gold),
          if (_host && !host)
            canTalk
                ? TextButton(onPressed: () => _floor(p, false), child: const Text('اسحب الكلمة'))
                : FilledButton.tonal(onPressed: () => _floor(p, true), child: const Text('اديله الكلمة')),
        ]),
      ),
    );
  }
}
