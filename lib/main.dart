import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'app.dart';
import 'core/errlog.dart';
import 'core/hijri.dart';
import 'core/khatma.dart';
import 'core/prayer.dart';
import 'core/quran.dart';
import 'core/reminders.dart';
import 'core/seasonal.dart';
import 'core/store.dart';
import 'core/widget_sync.dart';

/// خطوة تهيئة مش أساسية: لو فشلت (جهاز غريب أو صلاحية ناقصة) التطبيق يكمّل يفتح عادي
Future<void> _safe(String what, Future<void> Function() f) async {
  try {
    await f();
  } catch (e, st) {
    ErrLog.add('init $what', e, st);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // أي خطأ بيتسجّل على الجهاز (المستخدم يبعته بنفسه من الإعدادات لو حب)
  final prev = FlutterError.onError;
  FlutterError.onError = (d) {
    ErrLog.add('flutter', d.exception, d.stack);
    prev?.call(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    ErrLog.add('async', e, st);
    return true;
  };
  await _safe('errlog', ErrLog.init);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // التلاوة بتكمّل في الخلفية والشاشة مقفولة، مع أزرار تحكم في الإشعار
  await _safe('audio', () => JustAudioBackground.init(
        androidNotificationChannelId: 'com.murattil.quran.audio',
        androidNotificationChannelName: 'تلاوة القرآن',
        androidNotificationOngoing: true,
        androidNotificationIcon: 'drawable/ic_stat_murattil',
      ));
  await Quran.init();
  await _safe('hizb', Hizb.init);
  await AppStore.instance.load();
  await _safe('khatma', KhatmaStore.instance.load);
  await _safe('reminders', Reminders.instance.init);
  await _safe('hijri', Hijri.load);
  await _safe('prayer', PrayerStore.instance.load);
  runApp(const MurattilApp());
  // بعد ما الواجهة تفتح: تذكيرات المواسم وبيانات الويدجت
  unawaited(Seasonal.reschedule());
  unawaited(HomeWidgetSync.update());
}
