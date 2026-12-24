package com.makanmana.makan_mana

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    private var shareChannel: MethodChannel? = null

    /** Teks yang dikongsi ke aplikasi, disimpan sehingga Dart mengambilnya. */
    private var sharedText: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannels()
        // Skrin yang dibina semula (contohnya selepas putaran) membawa intent
        // lama; jangan simpan pautan yang sama sekali lagi.
        if (savedInstanceState == null) sharedText = readSharedText(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val text = readSharedText(intent) ?: return
        sharedText = text
        shareChannel?.invokeMethod("sharedTextReady", null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "makanmana/notif_settings").setMethodCallHandler { call, result ->
            when (call.method) {
                "openNotificationSettings" -> {
                    openNotificationSettings()
                    result.success(null)
                }
                "getTimezone" -> result.success(TimeZone.getDefault().id)
                else -> result.notImplemented()
            }
        }
        shareChannel = MethodChannel(messenger, "makanmana/share_intake").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeSharedText" -> {
                        result.success(sharedText)
                        sharedText = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        shareChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun readSharedText(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND || intent.type != "text/plain") return null
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        return intent.getStringExtra(Intent.EXTRA_TEXT)?.take(MAX_SHARED_TEXT)
    }

    private fun openNotificationSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null),
            )
        }
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        getSystemService(NotificationManager::class.java).createNotificationChannels(
            listOf(
                NotificationChannel(
                    "makanmana_activity",
                    "Aktiviti MakanMana",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
                NotificationChannel(
                    "makanmana_important",
                    "Penting",
                    NotificationManager.IMPORTANCE_HIGH,
                ),
            ),
        )
    }

    private companion object {
        const val MAX_SHARED_TEXT = 8192
    }
}
