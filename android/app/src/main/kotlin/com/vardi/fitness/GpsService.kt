package com.vardi.fitness

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.IBinder
import android.os.Looper
import android.os.ResultReceiver
import android.net.Uri
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.util.concurrent.Executors
import org.json.JSONObject

internal object RunJournal {
    private val work = Executors.newSingleThreadExecutor()
    private fun file(context: Context, id: String): File {
        require(id.matches(Regex("[0-9]{1,20}")))
        return File(File(context.noBackupFilesDir, "run-spool").apply { mkdirs() }, "$id.jsonl")
    }
    fun write(context: Context, id: String, data: Map<String, Any?>, failed: () -> Unit) {
        work.execute {
            try {
                val target = file(context, id)
                if (target.length() >= 16L * 1024 * 1024) throw IllegalStateException("Journal full")
                target.appendText(JSONObject(data).toString() + "\n")
            } catch (_: Exception) { failed() }
        }
    }
    fun read(context: Context, id: String, reply: (List<Map<String, Any?>>) -> Unit) {
        work.execute {
            val rows = mutableListOf<Map<String, Any?>>()
            try {
                val target = file(context, id)
                if (target.exists()) target.forEachLine { line ->
                    if (rows.size >= 120000) return@forEachLine
                    try {
                        val value = JSONObject(line)
                        rows.add(value.keys().asSequence().associateWith { key ->
                            value.opt(key).takeUnless { it == JSONObject.NULL }
                        })
                    } catch (_: Exception) { /* A killed write may leave an incomplete final line. */ }
                }
            } catch (_: Exception) {}
            reply(rows)
        }
    }
    fun clear(context: Context, id: String) {
        work.execute { try { file(context,id).delete() } catch (_: Exception) {} }
    }
}

class GpsService : Service(), LocationListener {
    companion object {
        const val CHANNEL = "vardi_running"
        var activeId: String? = null
            private set
        var events: EventChannel.EventSink? = null
    }

    private lateinit var location: LocationManager
    private var id: String? = null
    private var failed = false
    private var wallOrigin = 0L
    private var elapsedOrigin = 0L

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        @Suppress("DEPRECATION")
        val reply = intent?.getParcelableExtra<ResultReceiver>("startReply")
        val requested=intent?.getStringExtra("id")
        if (requested == null || !requested.matches(Regex("[0-9]{1,20}"))) {
            reply?.send(0, null)
            stopSelf(startId)
            return START_NOT_STICKY
        }
        if (requested == id && activeId == requested && !failed) {
            reply?.send(1, null)
            return START_NOT_STICKY
        }
        id=requested
        activeId=requested
        failed=false
        wallOrigin = System.currentTimeMillis()
        elapsedOrigin = SystemClock.elapsedRealtimeNanos()
        location=getSystemService(LocationManager::class.java)
        val notification=notification()
        try {
            startForeground(21017, notification)
            if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED ||
                !location.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                failure("permission")
            } else {
                location.removeUpdates(this)
                location.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, this, Looper.getMainLooper())
            }
        } catch (_: SecurityException) { failure("permission") }
        catch (_: IllegalArgumentException) { failure("provider") }
        reply?.send(if (failed) 0 else 1, null)
        return START_NOT_STICKY
    }

    override fun onLocationChanged(fix: Location) {
        val current=id ?: return
        if (failed) return
        val age=(SystemClock.elapsedRealtimeNanos()-fix.elapsedRealtimeNanos)/1_000_000
        if (age !in 0L..15_000L) return
        if (fix.elapsedRealtimeNanos < elapsedOrigin) return
        val value=mapOf("id" to current, "la" to fix.latitude, "lo" to fix.longitude,
            "t" to wallOrigin + (fix.elapsedRealtimeNanos - elapsedOrigin) / 1_000_000,
            "clock" to wallOrigin + (SystemClock.elapsedRealtimeNanos() - elapsedOrigin) / 1_000_000,
            "a" to if (fix.hasAccuracy()) fix.accuracy.toDouble() else null,
            "speed" to if (fix.hasSpeed()) fix.speed.toDouble() else null)
        RunJournal.write(applicationContext, current, value) {
            android.os.Handler(Looper.getMainLooper()).post { if (id == current) failure("storage") }
        }
        events?.success(value)
    }

    override fun onProviderDisabled(provider: String) { if (provider==LocationManager.GPS_PROVIDER) failure("provider") }
    override fun onProviderEnabled(provider: String) {}
    @Deprecated("Old provider status callback")
    override fun onStatusChanged(provider: String?, status: Int, extras: android.os.Bundle?) {}

    private fun failure(reason: String) {
        if (failed) return
        failed=true
        events?.success(mapOf("id" to id,"error" to reason))
        stopSelf()
    }

    private fun notification(): Notification {
        val manager=getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(CHANNEL,getString(R.string.run_channel),NotificationManager.IMPORTANCE_LOW))
        }
        val tap=PendingIntent.getActivity(this,21017,Intent(Intent.ACTION_VIEW, Uri.parse("vardi://train/run"), this, MainActivity::class.java)
            .setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val builder=if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this,CHANNEL) else Notification.Builder(this)
        return builder.setSmallIcon(R.drawable.ic_vardi_notification).setContentTitle(getString(R.string.run_notification_title))
            .setContentText(getString(R.string.run_notification_text)).setContentIntent(tap)
            .setOngoing(true).setVisibility(Notification.VISIBILITY_PRIVATE).build()
    }

    override fun onDestroy() {
        if (::location.isInitialized) {
            try { location.removeUpdates(this) } catch (_: SecurityException) {
                // The user can revoke location while Android is stopping the service.
            }
        }
        if (activeId==id) activeId=null
        super.onDestroy()
    }
}
