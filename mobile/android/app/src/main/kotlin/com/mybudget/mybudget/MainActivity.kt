package com.mybudget.mybudget

import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "mybudget/notification_detection"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                val detectionAvailable = isDetectionAvailable()
                if (call.method == "isAvailable") {
                    result.success(detectionAvailable)
                    return@setMethodCallHandler
                }
                if (!detectionAvailable) {
                    result.error("UNAVAILABLE", "La détection est réservée à la version directe.", null)
                    return@setMethodCallHandler
                }
                val prefs = getSharedPreferences(NotificationDetectionService.PREFS, MODE_PRIVATE)
                when (call.method) {
                    "isAccessGranted" -> result.success(isListenerAccessGranted())
                    "openSettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "getEnabled" -> result.success(prefs.getBoolean("enabled", false))
                    "setEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        prefs.edit().putBoolean("enabled", enabled).apply()
                        result.success(true)
                    }
                    "getSelectedPackages" -> result.success(
                        prefs.getStringSet("selected_packages", emptySet())?.toList() ?: emptyList<String>()
                    )
                    "setSelectedPackages" -> {
                        val packages = call.argument<List<String>>("packages") ?: emptyList()
                        prefs.edit().putStringSet("selected_packages", packages.toSet()).apply()
                        result.success(true)
                    }
                    "listApps" -> result.success(listLaunchableApps())
                    "getCandidates" -> result.success(
                        prefs.getString("candidates", "[]") ?: "[]"
                    )
                    "dismissCandidate" -> {
                        val id = call.argument<String>("id")
                        NotificationDetectionService.dismissCandidate(this, id)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun isDetectionAvailable(): Boolean = try {
        packageManager.getServiceInfo(
            ComponentName(this, NotificationDetectionService::class.java),
            0
        )
        true
    } catch (_: Exception) {
        false
    }

    private fun isListenerAccessGranted(): Boolean = try {
        val manager = getSystemService(NotificationManager::class.java)
        manager.isNotificationListenerAccessGranted(
            ComponentName(this, NotificationDetectionService::class.java)
        )
    } catch (_: Exception) {
        false
    }

    private fun listLaunchableApps(): List<Map<String, String>> {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return packageManager.queryIntentActivities(intent, 0)
            .map { it.activityInfo }
            .filter { it.packageName != packageName }
            .distinctBy { it.packageName }
            .map { mapOf("package" to it.packageName, "label" to it.loadLabel(packageManager).toString()) }
            .sortedBy { it["label"]?.lowercase() }
    }
}
