package com.barouba.pointage_mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin

class MainActivity : FlutterFragmentActivity() {

    private var antiFraudGuard: AntiFraudGuard? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createUrgentAlertsChannel()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val guard = AntiFraudGuard(applicationContext).also { antiFraudGuard = it }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.barouba.watillo/anti_fraud"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startGnssMonitor" -> {
                    guard.startGnssMonitor()
                    result.success(true)
                }
                "stopGnssMonitor" -> {
                    guard.stopGnssMonitor()
                    result.success(true)
                }
                "inspectLocationAndIntegrity" -> {
                    val sampleFresh = call.argument<Boolean>("sampleFreshLocations") ?: false
                    guard.inspectAsync(sampleFresh) { report ->
                        result.success(report)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.barouba.watillo/feedback"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "playSuccessChime" -> {
                    playPremiumSuccessChime()
                    result.success(true)
                }
                "openExternalUrl" -> {
                    val rawUrl = call.argument<String>("url") ?: ""
                    if (rawUrl.startsWith("http://") || rawUrl.startsWith("https://")) {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(rawUrl)).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Throwable) {
                            result.error("OPEN_URL_FAILED", e.message, null)
                        }
                    } else {
                        result.error("INVALID_URL", "URL invalide", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun playPremiumSuccessChime() {
        Thread {
            try {
                val sampleRate = 44100
                val durationMs = 340
                val numSamples = (sampleRate * durationMs) / 1000
                val samples = ShortArray(numSamples)
                for (i in 0 until numSamples) {
                    val t = i.toDouble() / sampleRate
                    val note1Env = exp(-t * 14.0)
                    val note2Start = 0.105
                    val note2Env = if (t >= note2Start) exp(-(t - note2Start) * 11.0) else 0.0
                    // Double note cristalline ascendante (Mi5 -> Si5)
                    val s1 = sin(2.0 * PI * 659.25 * t) * note1Env
                    val s2 = if (t >= note2Start) sin(2.0 * PI * 987.77 * (t - note2Start)) * note2Env else 0.0
                    val mixed = ((s1 * 0.48 + s2 * 0.52) * 18000.0).toInt().coerceIn(-32767, 32767)
                    samples[i] = mixed.toShort()
                }
                val track = AudioTrack.Builder()
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    )
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setSampleRate(sampleRate)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build()
                    )
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .setBufferSizeInBytes(samples.size * 2)
                    .build()
                track.write(samples, 0, samples.size)
                track.play()
                Thread.sleep(durationMs.toLong() + 80L)
                track.release()
            } catch (_: Throwable) {
                // Ignorer proprement si le périphérique audio est muet/occupé
            }
        }.start()
    }

    override fun onDestroy() {
        antiFraudGuard?.stopGnssMonitor()
        super.onDestroy()
    }

    private fun createUrgentAlertsChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "pointagepro_urgent_alerts",
                "Alertes & Annonces Direction",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Notifications push prioritaires de la direction Watillo"
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                enableVibration(true)
                enableLights(true)
                setShowBadge(true)
                setBypassDnd(true)
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }
}
