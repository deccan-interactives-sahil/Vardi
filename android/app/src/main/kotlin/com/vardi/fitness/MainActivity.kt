package com.vardi.fitness

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Bundle
import android.os.ResultReceiver
import android.provider.CalendarContract
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.speech.tts.TextToSpeech
import android.util.Base64
import android.webkit.JavascriptInterface
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.security.KeyStore
import java.util.Locale
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private val io = Executors.newSingleThreadExecutor()
    private var fileResult: MethodChannel.Result? = null
    private var content: ByteArray? = null
    private var pendingLocation: Pair<String, MethodChannel.Result>? = null
    private var pendingReminder: (() -> Unit)? = null
    private var speech: TextToSpeech? = null
    private var speechReady=false
    private var migration: WebView? = null
    private val main=Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger,"com.vardi.fitness/device").setMethodCallHandler(::handle)
        EventChannel(engine.dartExecutor.binaryMessenger,"com.vardi.fitness/location").setStreamHandler(object: EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) { GpsService.events=sink }
            override fun onCancel(arguments: Any?) { GpsService.events=null }
        })
    }

    override fun onResume() {
        super.onResume()
        ReminderReceiver.restore(this)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "legacyProfile" -> result.success(legacyProfile())
                "legacySnapshot" -> migrate(result)
                "openFile" -> filePicker(result,null,null)
                "saveFile" -> filePicker(result,call.argument("bytes"),call.argument("name"))
                "runSpool" -> RunJournal.read(applicationContext,runId(call)) { main.post { result.success(it) } }
                "startRun" -> requestLocation(runId(call),result)
                "pauseRun" -> { pause(runId(call)); result.success(null) }
                "finishRun" -> {
                    val id=runId(call)
                    pause(id)
                    RunJournal.clear(applicationContext,id)
                    result.success(null)
                }
                "locationSettings" -> { startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS));result.success(null) }
                "speak" -> speak(call.argument<String>("message").orEmpty(),call.argument<String>("language") ?: "en",result)
                "browse" -> {
                    val link=Uri.parse(call.arguments as String)
                    require(link.scheme in setOf("https","mailto"))
                    startActivity(Intent(Intent.ACTION_VIEW,link));result.success(null)
                }
                "calendar" -> {
                    val start=call.argument<Number>("millis")!!.toLong()
                    startActivity(Intent(Intent.ACTION_INSERT,CalendarContract.Events.CONTENT_URI)
                        .putExtra(CalendarContract.Events.TITLE,call.argument<String>("title"))
                        .putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY,true)
                        .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME,start)
                        .putExtra(CalendarContract.EXTRA_EVENT_END_TIME,start+86_400_000L))
                    result.success(null)
                }
                "remind" -> remind(call,result)
                "restoreReminders" -> {
                    val entries = call.arguments as List<*>
                    for (entry in entries.take(250).filterIsInstance<Map<*, *>>()) {
                        try {
                            ReminderReceiver.schedule(this, entry["id"] as String,
                                entry["title"] as String, entry["date"] as String, replacePast = false)
                        } catch (_: Exception) {
                            // Past or malformed entries do not prevent the rest from being restored.
                        }
                    }
                    result.success(null)
                }
                "removeReminder" -> {
                    ReminderReceiver.cancel(this,call.arguments as String)
                    result.success(null)
                }
                "secureGrants" -> result.success(grants())
                "setSecureGrants" -> { storeGrants(call.arguments as String);result.success(null) }
                else -> result.notImplemented()
            }
        } catch (_: Exception) { result.error("device_action","The Android action could not complete",null) }
    }

    private fun runId(call: MethodCall): String = (call.arguments as String).also {
        require(it.matches(Regex("[0-9]{1,20}")))
    }

    private fun requestLocation(id: String,result: MethodChannel.Result) {
        if (pendingLocation != null) { result.success(false);return }
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED) {
            startRun(id,result);return
        }
        pendingLocation=id to result
        requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION),61)
    }
    private fun startRun(id: String, result: MethodChannel.Result) {
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)!=PackageManager.PERMISSION_GRANTED ||
            !getSystemService(LocationManager::class.java).isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            result.success(false);return
        }
        if (Build.VERSION.SDK_INT>=33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED &&
            !getPreferences(MODE_PRIVATE).getBoolean("requestedRunNotification",false)) {
            pendingLocation=id to result
            getPreferences(MODE_PRIVATE).edit().putBoolean("requestedRunNotification",true).apply()
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS),62)
            return
        }
        var answered = false
        val intent = Intent(this, GpsService::class.java).putExtra("id", id)
        val timeout = Runnable {
            if (!answered) {
                answered = true
                stopService(intent)
                result.success(false)
            }
        }
        val reply = object : ResultReceiver(main) {
            override fun onReceiveResult(code: Int, data: Bundle?) {
                if (answered) return
                answered = true
                main.removeCallbacks(timeout)
                result.success(code == 1)
            }
        }
        intent.putExtra("startReply", reply)
        try {
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
            main.postDelayed(timeout, 6_000)
        } catch (_: Exception) {
            answered = true
            result.success(false)
        }
    }
    private fun pause(id: String) {
        if (GpsService.activeId==id) stopService(Intent(this,GpsService::class.java))
    }
    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(code,permissions,grants)
        if (code==61 || code==62) {
            val (id,reply)=pendingLocation ?: return
            pendingLocation=null
            startRun(id,reply)
        } else if (code==63) {
            val answer=pendingReminder
            pendingReminder=null
            answer?.invoke()
        }
    }

    private fun remind(call: MethodCall,result: MethodChannel.Result) {
        val action={
            try {
                val allowed=Build.VERSION.SDK_INT<33||checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)==PackageManager.PERMISSION_GRANTED
                require(allowed)
                ReminderReceiver.schedule(this,call.argument<String>("id")!!,call.argument<String>("title")!!,
                    call.argument<String>("date")!!)
                result.success(null)
            } catch (_: Exception) { result.error("reminder","Notification permission or reminder time is unavailable",null) }
        }
        if (Build.VERSION.SDK_INT>=33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED) {
            if (pendingReminder!=null) { result.error("reminder","Notification request is already open",null);return }
            pendingReminder=action
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS),63)
        } else action()
    }

    private fun filePicker(result: MethodChannel.Result,bytes: ByteArray?,name: String?) {
        if (fileResult!=null) { result.error("picker","Another file action is open",null);return }
        require(bytes==null||bytes.size<=32*1024*1024)
        val exporting=bytes!=null
        val intent=Intent(if(exporting) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE).setType(if(exporting) "application/json" else "*/*")
        if (exporting) intent.putExtra(Intent.EXTRA_TITLE,name?.take(80) ?: "vardi-backup.json")
        fileResult=result
        content=bytes
        try { startActivityForResult(intent,if(exporting) 71 else 70) }
        catch (e: Exception) { fileResult=null;content=null;throw e }
    }

    override fun onActivityResult(code: Int,status: Int,data: Intent?) {
        super.onActivityResult(code,status,data)
        if (code!=70 && code!=71) return
        val result=fileResult ?: return
        val bytes=content
        fileResult=null
        content=null
        val uri=data?.data
        if (status!=Activity.RESULT_OK||uri==null){
            result.success(if (code==71) false else null)
            return
        }
        io.execute {
            try {
                val returned=if (code==71 && bytes!=null) {
                    contentResolver.openOutputStream(uri,"wt")!!.use { output -> output.write(bytes) }
                    true
                } else contentResolver.openInputStream(uri)!!.use { input ->
                    val output=ByteArrayOutputStream()
                    val buff=ByteArray(16384)
                    while (true) {
                        val n=input.read(buff)
                        if (n<0) break
                        require(output.size()+n<=32*1024*1024)
                        output.write(buff,0,n)
                    }
                    output.toByteArray()
                }
                main.post { result.success(returned) }
            } catch (_: Exception) { main.post { result.error("file","Could not read or write the backup",null) } }
        }
    }

    private fun legacyProfile(): String? {
        val value=getSharedPreferences("CapacitorStorage",MODE_PRIVATE).getString("vardi:state",null)
        return value?.takeIf { it.length<=32*1024*1024 }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun migrate(result: MethodChannel.Result) {
        if (migration!=null) { result.error("migration","Migration is already open",null); return }
        val previous=legacyProfile()
        // Data-only, disposable WebView to reach the previous install's origin-scoped IndexedDB.
        // It attaches no UI, loads no site or network resource, and removes its bridge on completion.
        val web=WebView(this)
        migration=web
        var completed=false
        fun complete(value: String?) {
            if (completed) return
            completed=true
            web.removeJavascriptInterface("VardiImport")
            web.destroy()
            migration=null
            result.success(value?.takeIf { it.length<=32*1024*1024 } ?: previous)
        }
        val shim=object {
            @JavascriptInterface fun ready(value: String?) { main.post { complete(value) } }
        }
        web.settings.javaScriptEnabled=true
        web.settings.domStorageEnabled=true
        web.settings.blockNetworkLoads=true
        web.settings.allowFileAccess=false
        web.settings.allowContentAccess=false
        web.addJavascriptInterface(shim,"VardiImport")
        web.webViewClient=object: WebViewClient() {
            override fun onPageFinished(view: WebView,url: String) {
                val fallback=if(previous!=null) org.json.JSONObject.quote(previous) else "null"
                val query="""
                  (async()=>{
                    const data = JSON.parse(localStorage.getItem('vardi:state') || $fallback);
                    if (!data) { VardiImport.ready(null);return; }
                    try {
                      const db=await new Promise((resolve,reject)=>{
                        const r=indexedDB.open('vardi-routes');
                        r.onupgradeneeded=()=>{r.transaction.abort();reject(new Error('missing'));};
                        r.onsuccess=()=>resolve(r.result);
                        r.onerror=()=>reject(r.error);
                      });
                      const store=db.transaction('routes','readonly').objectStore('routes');
                      await Promise.all((data.runs||[]).slice(0,10000).map(run=>new Promise(resolve=>{
                        if(!run.routeRef){resolve();return;}
                        const q=store.get(run.routeRef);
                        q.onsuccess=()=>{if(Array.isArray(q.result))run.route=q.result;resolve();};
                        q.onerror=()=>resolve();
                      })));
                      db.close();
                    } catch (_) {}
                    VardiImport.ready(JSON.stringify(data));
                  })().catch(()=>VardiImport.ready(null));
                """.trimIndent()
                view.evaluateJavascript(query,null)
            }
        }
        web.loadDataWithBaseURL("https://localhost/","<!doctype html><title>VARDI</title>","text/html","UTF-8",null)
        main.postDelayed({ complete(null) },12_000)
    }

    private fun speak(message: String, language: String,result: MethodChannel.Result) {
        require(message.length<=300)
        if (speech==null) {
            speech=TextToSpeech(this) { status ->
                speechReady=status==TextToSpeech.SUCCESS
                if(speechReady) say(message,language)
            }
        } else if (speechReady) say(message,language)
        result.success(null)
    }
    private fun say(message: String,language: String) {
        val tag=Locale.forLanguageTag(language).language
        val engine=speech ?: return
        val voice=engine.voices?.firstOrNull { !it.isNetworkConnectionRequired && it.locale.language==tag } ?: return
        engine.setVoice(voice)
        engine.speak(message,TextToSpeech.QUEUE_FLUSH,null,"vardi-cue")
    }

    private fun key(): SecretKey {
        val alias="vardi_play_grants_v1"
        val keys=KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        return (keys.getKey(alias,null) as? SecretKey) ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore").run {
            init(KeyGenParameterSpec.Builder(alias,KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
            generateKey()
        }
    }
    private fun grants(): String? {
        val prefs=getSharedPreferences("vardi_secure",MODE_PRIVATE)
        val iv=prefs.getString("iv",null) ?: return null
        val bytes=prefs.getString("cipher",null) ?: return null
        val cipher=Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE,key(),GCMParameterSpec(128,Base64.decode(iv,Base64.NO_WRAP)))
        return cipher.doFinal(Base64.decode(bytes,Base64.NO_WRAP)).toString(Charsets.UTF_8)
    }
    private fun storeGrants(value: String) {
        require(value.length<=12000)
        val cipher=Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE,key())
        val stored=getSharedPreferences("vardi_secure",MODE_PRIVATE).edit()
            .putString("iv",Base64.encodeToString(cipher.iv,Base64.NO_WRAP))
            .putString("cipher",Base64.encodeToString(cipher.doFinal(value.toByteArray()),Base64.NO_WRAP)).commit()
        check(stored)
    }

    override fun onDestroy() {
        speech?.shutdown()
        speech=null
        io.shutdown()
        super.onDestroy()
    }
}
