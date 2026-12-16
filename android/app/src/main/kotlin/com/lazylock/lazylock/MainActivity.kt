package com.lazylock.lazylock

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.lazylock/system_events"
    private var methodChannel: MethodChannel? = null
    private var timezoneReceiver: BroadcastReceiver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            if (call.method == "isScreenInteractive") {
                val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                result.success(pm.isInteractive && !km.isKeyguardLocked)
            } else {
                result.notImplemented()
            }
        }

        timezoneReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action == Intent.ACTION_TIMEZONE_CHANGED) {
                    methodChannel?.invokeMethod("onTimezoneChanged", null)
                }
            }
        }
        registerReceiver(
            timezoneReceiver,
            IntentFilter(Intent.ACTION_TIMEZONE_CHANGED),
        )
    }

    override fun onDestroy() {
        timezoneReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: IllegalArgumentException) {
            }
        }
        timezoneReceiver = null
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        super.onDestroy()
    }
}
