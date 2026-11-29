package com.barouba.pointage_mobile

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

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
                enableVibration(true)
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }
}
