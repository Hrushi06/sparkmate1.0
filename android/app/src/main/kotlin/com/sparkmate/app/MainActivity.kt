package com.sparkmate.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentResolver
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannels()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Back on the main tabs sends the app to the background instead of
        // finishing the activity, so the user comes back to the same tab.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sparkmate/app")
            .setMethodCallHandler { call, result ->
                if (call.method == "moveTaskToBack") {
                    moveTaskToBack(true)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    /**
     * Push notifications (sent by Cloud Functions) name one of these
     * channels. Each plays the short SparkMate tone (res/raw/spark_notify).
     * A channel's sound can't change after it is created, so a new sound
     * needs new channel ids.
     */
    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        val tone = Uri.parse(
            "${ContentResolver.SCHEME_ANDROID_RESOURCE}://$packageName/${R.raw.spark_notify}"
        )
        val toneAttrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val channels = listOf(
            Triple("messages", "Messages", "New chat messages"),
            Triple("matches", "Matches", "When you get a new match"),
            Triple("likes", "Likes", "Likes and super likes"),
            Triple("views", "Profile views", "When someone views your profile"),
            Triple("pulse", "Daily Pulse", "When today's Pulse goes live"),
            Triple("high_importance_channel", "General", "Other notifications"),
        )
        for ((id, name, description) in channels) {
            val channel = NotificationChannel(id, name, NotificationManager.IMPORTANCE_HIGH).apply {
                this.description = description
                setSound(tone, toneAttrs)
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 120, 80, 120)
            }
            manager.createNotificationChannel(channel)
        }
    }
}
