package com.tirtatama.kpspams

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATER_CHANNEL = "com.tirtatama.kpspams/app_updater"
        private const val BLUETOOTH_CHANNEL = "com.tirtatama.kpspams/bluetooth_helper"
        private const val REQ_BLUETOOTH_PERMS = 9042
    }

    private var pendingBluetoothPermResult: MethodChannel.Result? = null

    private fun requiredBluetoothPermissions(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.BLUETOOTH_SCAN
            )
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
    }

    private fun hasAllBluetoothPermissions(): Boolean {
        return requiredBluetoothPermissions().all { perm ->
            ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode == REQ_BLUETOOTH_PERMS) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingBluetoothPermResult?.success(granted)
            pendingBluetoothPermResult = null
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BLUETOOTH_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasBluetoothPermissions" -> {
                        result.success(hasAllBluetoothPermissions())
                    }

                    "requestBluetoothPermissions" -> {
                        if (hasAllBluetoothPermissions()) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        if (pendingBluetoothPermResult != null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        pendingBluetoothPermResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            requiredBluetoothPermissions(),
                            REQ_BLUETOOTH_PERMS
                        )
                    }

                    "openBluetoothSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_BLUETOOTH_SETTINGS).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("BT_SETTINGS_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getUpdateDir" -> {
                        try {
                            val dir = File(cacheDir, "updates")
                            if (!dir.exists()) {
                                dir.mkdirs()
                            } else {
                                // Bersihkan file APK update lama agar ruang tetap hemat
                                dir.listFiles()?.filter { it.name.endsWith(".apk") }?.forEach { it.delete() }
                            }
                            result.success(dir.absolutePath)
                        } catch (e: Exception) {
                            result.error("CACHE_DIR_ERROR", e.message, null)
                        }
                    }

                    "canInstallPackages" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(allowed)
                    }

                    "openInstallSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    }

                    "installApk" -> {
                        val filePath = call.argument<String>("path")
                        if (filePath.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Path file APK kosong.", null)
                            return@setMethodCallHandler
                        }

                        val apkFile = File(filePath)
                        if (!apkFile.exists() || apkFile.length() <= 0L) {
                            result.error("FILE_NOT_FOUND", "File APK hasil unduhan tidak ditemukan.", null)
                            return@setMethodCallHandler
                        }

                        // Android 8+ memerlukan izin "Instal aplikasi yang tidak dikenal" untuk paket ini
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            !packageManager.canRequestPackageInstalls()
                        ) {
                            val permIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(permIntent)
                            result.success("needs_permission")
                            return@setMethodCallHandler
                        }

                        try {
                            val apkUri: Uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                apkFile
                            )
                            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(apkUri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(installIntent)
                            result.success("started")
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.message ?: "Gagal membuka pemasang APK.", null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
