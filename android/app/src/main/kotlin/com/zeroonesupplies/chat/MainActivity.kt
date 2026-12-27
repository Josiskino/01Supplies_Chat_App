package com.zeroonesupplies.chat

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine = obtainEngine(context)
    override fun shouldDestroyEngineWithHost(): Boolean = false
    companion object {
        private const val ENGINE_ID = "01support-main"
        @Synchronized fun obtainEngine(context: Context): FlutterEngine {
            val cache = FlutterEngineCache.getInstance()
            cache.get(ENGINE_ID)?.let { return it }
            val app = context.applicationContext
            val engine = FlutterEngine(app)
            MethodChannel(engine.dartExecutor.binaryMessenger, "com.zeroonesupplies.chat/maps")
                .setMethodCallHandler { call, result ->
                    if (call.method != "openGoogleMaps") {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                    val url = call.arguments as? String
                    val uri = url?.let(Uri::parse)
                    if (uri == null || (uri.scheme != "https" && uri.scheme != "http")) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val intent = Intent(Intent.ACTION_VIEW, uri)
                        .setPackage("com.google.android.apps.maps")
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    try {
                        app.startActivity(intent)
                        result.success(true)
                    } catch (_: ActivityNotFoundException) {
                        result.success(false)
                    } catch (_: SecurityException) {
                        result.success(false)
                    }
                }
            VoiceFileTranscriber(app).install(engine.dartExecutor.binaryMessenger)
            ChatSoundPlayer(app).install(engine.dartExecutor.binaryMessenger)
            cache.put(ENGINE_ID, engine)
            engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
            return engine
        }
    }

}
