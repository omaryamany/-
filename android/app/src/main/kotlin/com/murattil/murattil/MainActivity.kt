package com.murattil.murattil

import android.Manifest
import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// AudioServiceActivity (بدل FlutterActivity) عشان التلاوة تكمّل في الخلفية والشاشة مقفولة
class MainActivity : AudioServiceActivity() {
    private var pendingPerm: MethodChannel.Result? = null
    private val permCode = 4711

    private fun granted(p: String) = ContextCompat.checkSelfPermission(this, p) == PackageManager.PERMISSION_GRANTED

    /** حالة كل الأذونات اللي التطبيق محتاجها */
    private fun permStatus(): Map<String, Boolean> {
        val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        return mapOf(
            "notif" to NotificationManagerCompat.from(this).areNotificationsEnabled(),
            "exact" to (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()),
            "location" to granted(Manifest.permission.ACCESS_COARSE_LOCATION),
            "mic" to granted(Manifest.permission.RECORD_AUDIO),
            "battery" to (Build.VERSION.SDK_INT < 23 || pm.isIgnoringBatteryOptimizations(packageName)),
        )
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permCode) {
            val ok = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPerm?.success(ok)
            pendingPerm = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // الأذونات: الحالة، والطلب، وفتح صفحات الإعدادات
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "murattil/perm").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "status" -> result.success(permStatus())
                    "request" -> {
                        val p = when (call.argument<String>("p")) {
                            "notif" -> if (Build.VERSION.SDK_INT >= 33) Manifest.permission.POST_NOTIFICATIONS else null
                            "location" -> Manifest.permission.ACCESS_COARSE_LOCATION
                            "mic" -> Manifest.permission.RECORD_AUDIO
                            else -> null
                        }
                        if (p == null || granted(p)) {
                            result.success(p == null || granted(p))
                        } else {
                            pendingPerm?.success(false)
                            pendingPerm = result
                            ActivityCompat.requestPermissions(this, arrayOf(p), permCode)
                        }
                    }
                    "exact" -> {
                        if (Build.VERSION.SDK_INT >= 31) {
                            startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                        }
                        result.success(true)
                    }
                    "url" -> {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("u") ?: "")))
                        result.success(true)
                    }
                    "battery", "app" -> {
                        // صفحة التطبيق في الإعدادات: البطارية ← بدون قيود (والإشعارات لو اترفضت قبل كده)
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("perm", e.message, null)
            }
        }
        // الأذان: تجربة الصوت، الإيقاف، والجدولة
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "murattil/adhan").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "play" -> {
                        val i = Intent(this, AdhanService::class.java)
                            .setAction(AdhanService.ACTION_PLAY)
                            .putExtra("sound", call.argument<String>("sound") ?: "")
                            .putExtra("title", call.argument<String>("title") ?: "تجربة صوت الأذان")
                            .putExtra("body", call.argument<String>("body") ?: "")
                            .putExtra("volume", call.argument<Int>("volume") ?: 90)
                        ContextCompat.startForegroundService(this, i)
                        result.success(true)
                    }
                    "stop" -> {
                        stopService(Intent(this, AdhanService::class.java))
                        NotificationManagerCompat.from(this).cancel(AdhanService.NOTIF_ID)
                        result.success(true)
                    }
                    "widget" -> {
                        PrayerWidget.save(this, call.argument<String>("json") ?: "{}")
                        result.success(true)
                    }
                    "schedule" -> {
                        AdhanScheduler.schedule(this, call.argument<String>("items") ?: "[]")
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("adhan", e.message, null)
            }
        }
    }
}
