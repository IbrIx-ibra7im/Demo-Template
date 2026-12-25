package com.ibrix.app

import android.Manifest
import android.app.DownloadManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import android.webkit.CookieManager
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.net.URLConnection

class MainActivity : FlutterActivity() {
    private val downloadChannel = "ibrix/downloads"
    private val updateChannel = "com.ibrix.app/update"
    private val notificationsChannel = "com.ibrix.app/notifications"
    private val notificationChannelId = "ibrix_github_notifications"
    private val permissionRequestCode = 741
    private val notificationPermissionRequestCode = 742
    private var pendingDownload: Pair<String, String>? = null
    private var pendingResult: MethodChannel.Result? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, downloadChannel)
            .setMethodCallHandler { call, result ->
                if (call.method != "download") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val url = call.argument<String>("url")
                val fileName = call.argument<String>("fileName")
                if (url.isNullOrBlank() || fileName.isNullOrBlank()) {
                    result.error("invalid_download", "A URL and filename are required.", null)
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
                    checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
                    PackageManager.PERMISSION_GRANTED
                ) {
                    pendingDownload = Pair(url, fileName)
                    pendingResult = result
                    requestPermissions(
                        arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                        permissionRequestCode
                    )
                    return@setMethodCallHandler
                }
                enqueueDownload(url, fileName, result)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updateChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "validateApk" -> {
                        val path = call.argument<String>("path")
                        val expectedVersionCode =
                            call.argument<Number>("versionCode")?.toLong()
                        if (path.isNullOrBlank() || expectedVersionCode == null) {
                            result.error("invalid_apk", "APK path and version are required.", null)
                        } else {
                            validateApk(path, expectedVersionCode, result)
                        }
                    }
                    "canRequestInstallPackages" -> {
                        result.success(
                            Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                                packageManager.canRequestPackageInstalls()
                        )
                    }
                    "openInstallPermissionSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val intent = android.content.Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, notificationsChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPermission" -> requestNotificationPermission(result)
                    "areNotificationsEnabled" -> result.success(areNotificationsAllowed())
                    "show" -> {
                        val id = call.argument<Int>("id") ?: (System.currentTimeMillis() % Int.MAX_VALUE).toInt()
                        val title = call.argument<String>("title")
                        val body = call.argument<String>("body")
                        if (title.isNullOrBlank() || body.isNullOrBlank()) {
                            result.error("invalid_notification", "Title and body are required.", null)
                        } else {
                            showSystemNotification(id, title, body, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == notificationPermissionRequestCode) {
            val permissionResult = pendingNotificationPermissionResult
            pendingNotificationPermissionResult = null
            permissionResult?.success(
                grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
            )
            return
        }
        if (requestCode != permissionRequestCode) return
        val download = pendingDownload
        val result = pendingResult
        pendingDownload = null
        pendingResult = null
        if (download == null || result == null) return
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            enqueueDownload(download.first, download.second, result)
        } else {
            result.error("permission_denied", "Storage permission was denied.", null)
        }
    }

    private fun enqueueDownload(url: String, fileName: String, result: MethodChannel.Result) {
        try {
            val request = DownloadManager.Request(Uri.parse(url))
                .setTitle(fileName)
                .setDescription("Downloading with IBRIX")
                .setNotificationVisibility(
                    DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED
                )
                .setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, fileName)
                .setAllowedOverMetered(true)
                .setAllowedOverRoaming(false)
            URLConnection.guessContentTypeFromName(fileName)?.let(request::setMimeType)
            CookieManager.getInstance().getCookie(url)?.let {
                request.addRequestHeader("Cookie", it)
            }
            val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            val downloadId = manager.enqueue(request)
            Toast.makeText(this, "IBRIX: Download started", Toast.LENGTH_SHORT).show()
            result.success(downloadId)
        } catch (error: Exception) {
            result.error("download_failed", error.localizedMessage, null)
        }
    }

    private fun validateApk(
        path: String,
        expectedVersionCode: Long,
        result: MethodChannel.Result
    ) {
        try {
            val file = File(path)
            if (!file.isFile) {
                result.error("file_missing", "The APK file does not exist.", null)
                return
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                PackageManager.GET_SIGNING_CERTIFICATES
            } else {
                @Suppress("DEPRECATION")
                PackageManager.GET_SIGNATURES
            }
            val apkInfo = packageManager.getPackageArchiveInfo(path, flags)
                ?: run {
                    result.error("invalid_apk", "The APK could not be parsed.", null)
                    return
                }
            if (apkInfo.packageName != packageName) {
                result.error(
                    "application_id_mismatch",
                    "The APK belongs to a different application.",
                    null
                )
                return
            }
            val apkVersionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                apkInfo.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                apkInfo.versionCode.toLong()
            }
            val installedInfo = packageManager.getPackageInfo(packageName, flags)
            val installedVersionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                installedInfo.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                installedInfo.versionCode.toLong()
            }
            if (apkVersionCode != expectedVersionCode ||
                apkVersionCode <= installedVersionCode
            ) {
                result.error(
                    "version_code_mismatch",
                    "The APK version code is unexpected or not newer.",
                    null
                )
                return
            }
            val matchesSigningCertificate = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val apkSigningInfo = apkInfo.signingInfo
                    ?: throw IllegalArgumentException("APK signing information is missing.")
                val installedSigningInfo = installedInfo.signingInfo
                    ?: throw IllegalArgumentException("Installed signing information is missing.")
                val apkCertificates = if (apkSigningInfo.hasMultipleSigners()) {
                    apkSigningInfo.apkContentsSigners
                } else {
                    apkSigningInfo.signingCertificateHistory
                }
                val installedCertificates = if (installedSigningInfo.hasMultipleSigners()) {
                    installedSigningInfo.apkContentsSigners
                } else {
                    installedSigningInfo.signingCertificateHistory
                }
                certificateDigests(apkCertificates).intersect(
                    certificateDigests(installedCertificates)
                ).isNotEmpty()
            } else {
                @Suppress("DEPRECATION")
                val apkSignatures = apkInfo.signatures ?: emptyArray()
                @Suppress("DEPRECATION")
                val installedSignatures = installedInfo.signatures ?: emptyArray()
                certificateDigests(apkSignatures).intersect(
                    certificateDigests(installedSignatures)
                ).isNotEmpty()
            }
            if (!matchesSigningCertificate) {
                result.error(
                    "signature_mismatch",
                    "The APK signing certificate does not match the installed app.",
                    null
                )
                return
            }
            result.success(true)
        } catch (error: Exception) {
            result.error(
                "invalid_apk",
                error.localizedMessage ?: "APK validation failed.",
                null
            )
        }
    }

    private fun areNotificationsAllowed(): Boolean {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(areNotificationsAllowed())
            return
        }
        pendingNotificationPermissionResult?.success(false)
        pendingNotificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            notificationPermissionRequestCode
        )
    }

    private fun ensureNotificationChannel(manager: NotificationManager) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                notificationChannelId,
                "إشعارات IBRIX",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "إشعارات وأخبار تطبيق IBRIX"
            }
            manager.createNotificationChannel(channel)
        }
    }

    private fun showSystemNotification(
        id: Int,
        title: String,
        body: String,
        result: MethodChannel.Result
    ) {
        try {
            if (!areNotificationsAllowed()) {
                result.success(false)
                return
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            ensureNotificationChannel(manager)
            val launchIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntentFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pendingIntent = PendingIntent.getActivity(this, id, launchIntent, pendingIntentFlags)
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(this, notificationChannelId)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(this)
            }
            val notification = builder
                .setSmallIcon(R.drawable.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()
            manager.notify(id, notification)
            result.success(true)
        } catch (error: Exception) {
            result.error("notification_failed", error.localizedMessage, null)
        }
    }

    private fun certificateDigests(signatures: Array<Signature>): Set<String> =
        signatures.map { signature ->
            MessageDigest.getInstance("SHA-256")
                .digest(signature.toByteArray())
                .joinToString("") { byte -> "%02x".format(byte) }
        }.toSet()
}
