package com.notifyme.wake_alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Dart side: lib/wake_alarm.dart. Registered in every Flutter engine, including the background service's. */
class WakeAlarmPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "wake_alarm")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val intervalMs = (call.argument<Number>("intervalMs") ?: 0).toLong()
                WakeAlarm.start(context, intervalMs)
                result.success(null)
            }
            "scheduleAt" -> {
                val atMs = (call.argument<Number>("atMs") ?: 0).toLong()
                WakeAlarm.scheduleAt(context, atMs)
                result.success(null)
            }
            "stop" -> {
                WakeAlarm.stop(context)
                result.success(null)
            }
            "release" -> {
                WakeAlarm.releaseWakeLock()
                result.success(null)
            }
            "canScheduleExact" -> result.success(WakeAlarm.canScheduleExact(context))
            "openExactAlarmSettings" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    context.startActivity(
                        Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${context.packageName}"))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    )
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }
}

/**
 * Repeating wake-up alarm. Each alarm takes a wake lock (so the phone stays
 * awake while the check runs) and schedules the next alarm. Android only
 * offers one-shot "while idle" alarms, so each alarm schedules the next.
 *
 * The next alarm is first set one interval ahead, as a fallback; the app then
 * usually moves it with [scheduleAt] (e.g. sooner in busy hours, later at
 * night). If the app never does, the chain carries on at the interval.
 */
object WakeAlarm {
    private const val PREFS = "wake_alarm"
    private const val KEY_INTERVAL = "interval_ms"

    /** Safety net: the wake lock is always released after this, even if the checks never report back. Room for several watches (each ~20-60 s). */
    private const val MAX_AWAKE_MS = 10 * 60 * 1000L

    private var wakeLock: PowerManager.WakeLock? = null

    fun start(context: Context, intervalMs: Long) {
        prefs(context).edit().putLong(KEY_INTERVAL, intervalMs).apply()
        scheduleNext(context, intervalMs)
    }

    fun stop(context: Context) {
        prefs(context).edit().remove(KEY_INTERVAL).apply()
        alarmManager(context).cancel(pendingIntent(context))
        releaseWakeLock()
    }

    /** Moves the next alarm to [atMs] (wall-clock millis). Does nothing once stopped. */
    fun scheduleAt(context: Context, atMs: Long) {
        if (prefs(context).getLong(KEY_INTERVAL, 0L) <= 0) return
        setAlarm(context, atMs)
    }

    fun canScheduleExact(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager(context).canScheduleExactAlarms()

    /** Called by [WakeAlarmReceiver] when an alarm fires or the phone restarts. */
    internal fun onAlarm(context: Context, isBoot: Boolean) {
        val intervalMs = prefs(context).getLong(KEY_INTERVAL, 0L)
        if (intervalMs <= 0) return // stopped
        if (!isBoot) acquireWakeLock(context)
        scheduleNext(context, intervalMs)
    }

    @Synchronized
    private fun acquireWakeLock(context: Context) {
        releaseWakeLock()
        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "notifyme:check").apply {
            setReferenceCounted(false)
            acquire(MAX_AWAKE_MS)
        }
    }

    @Synchronized
    fun releaseWakeLock() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    private fun scheduleNext(context: Context, intervalMs: Long) =
        setAlarm(context, System.currentTimeMillis() + intervalMs)

    /** One pending alarm at most: the same PendingIntent replaces any earlier one. */
    private fun setAlarm(context: Context, at: Long) {
        val am = alarmManager(context)
        if (canScheduleExact(context)) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pendingIntent(context))
        } else {
            // No "Alarms & reminders" permission: still wakes the phone, but Android may delay it.
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pendingIntent(context))
        }
    }

    private fun pendingIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, WakeAlarmReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun alarmManager(context: Context) = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}

class WakeAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        WakeAlarm.onAlarm(context, isBoot = intent.action == Intent.ACTION_BOOT_COMPLETED)
    }
}
