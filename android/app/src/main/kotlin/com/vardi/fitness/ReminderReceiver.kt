package com.vardi.fitness

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import org.json.JSONObject

class ReminderReceiver : BroadcastReceiver() {
    companion object {
        private const val channel = "vardi_dates"
        private const val fire = "com.vardi.fitness.RECRUITMENT_REMINDER"

        private fun preferences(context: Context) =
            context.getSharedPreferences("recruitment_alarms", Context.MODE_PRIVATE)

        private fun operation(context: Context, id: String): PendingIntent {
            val intent = Intent(context, ReminderReceiver::class.java)
                .setAction(fire)
                .setData(Uri.Builder().scheme("vardi-reminder").authority("local").appendPath(id).build())
            return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }

        private fun deliveries(context: Context) =
            context.getSharedPreferences("recruitment_deliveries", Context.MODE_PRIVATE)

        fun schedule(context: Context, id: String, title: String, date: String, replacePast: Boolean = true) {
            require(id.isNotBlank() && id.length <= 250 && title.isNotBlank() && title.length <= 200)
            if (deliveries(context).getString(id, null) == date) return
            val at = ReminderTime.trigger(date)
            if (at <= System.currentTimeMillis()) {
                if (replacePast) cancel(context, id)
                error("Reminder date has passed")
            }
            val entry = JSONObject().put("title", title).put("date", date)
            check(preferences(context).edit().putString(id, entry.toString()).commit())
            setAlarm(context, id, at)
        }

        private fun setAlarm(context: Context, id: String, at: Long) {
            context.getSystemService(AlarmManager::class.java)
                .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation(context, id))
        }

        fun cancel(context: Context, id: String) {
            deliveries(context).edit().remove(id).apply()
            check(preferences(context).edit().remove(id).commit())
            context.getSystemService(AlarmManager::class.java).cancel(operation(context, id))
            context.getSystemService(NotificationManager::class.java).cancel(id, 1)
        }

        fun restore(context: Context) {
            val now = System.currentTimeMillis()
            for ((id, raw) in preferences(context).all) {
                val date = runCatching { JSONObject(raw as String).getString("date") }.getOrNull()
                val trigger = date?.let { runCatching { ReminderTime.trigger(it) }.getOrNull() }
                if (trigger == null || deliveries(context).getString(id, null) == date) {
                    preferences(context).edit().remove(id).apply()
                    continue
                }
                val at = ReminderTime.restoreAt(trigger, now)
                if (at == null) {
                    preferences(context).edit().remove(id).apply()
                } else {
                    // Transient platform failures leave the record in place for the next restore.
                    runCatching { setAlarm(context, id, at) }
                }
            }
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != fire) {
            if (intent.action in setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
                    Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED)) restore(context)
            return
        }
        val id = intent.data?.lastPathSegment ?: return
        val saved = preferences(context).getString(id, null) ?: return
        val entry = runCatching { JSONObject(saved) }.getOrNull() ?: return
        val date = entry.optString("date")
        val at = runCatching { ReminderTime.trigger(date) }.getOrNull() ?: return
        val now = System.currentTimeMillis()
        if (deliveries(context).getString(id, null) == date || ReminderTime.restoreAt(at, now) == null) {
            preferences(context).edit().remove(id).apply()
            return
        }
        if (at > now) {
            setAlarm(context, id, at)
            return
        }
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
            NotificationChannel(channel, context.getString(R.string.calendar_channel), NotificationManager.IMPORTANCE_DEFAULT)
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channel) else Notification.Builder(context)
        val open = PendingIntent.getActivity(
            context, 42, Intent(Intent.ACTION_VIEW, Uri.parse("vardi://prepare/calendar"), context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        try {
            manager.notify(id, 1, builder.setSmallIcon(R.drawable.ic_vardi_notification)
                .setContentTitle(context.getString(R.string.calendar_notification_title))
                .setContentText(entry.getString("title"))
                .setVisibility(Notification.VISIBILITY_PRIVATE).setContentIntent(open).setAutoCancel(true).build())
            deliveries(context).edit().putString(id, date).apply()
            preferences(context).edit().remove(id).apply()
        } catch (_: SecurityException) {
            // Android notification settings may have changed before delivery.
        }
    }
}
