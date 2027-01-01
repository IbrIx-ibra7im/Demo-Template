package com.ibrix.app

import android.Manifest
import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.Settings
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.WebView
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
    private val ttsChannelName = "com.ibrix.app/tts"
    private val permissionRequestCode = 741
    private val notificationPermissionRequestCode = 742
    private var pendingDownload: Pair<String, String>? = null
    private var pendingResult: MethodChannel.Result? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var pendingOpenNotifications = false
    private var webTtsHelper: WebTtsHelper? = null
    private var ttsChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
        if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) == 0) {
            WebView.setWebContentsDebuggingEnabled(false)
        }
        if (intent?.getBooleanExtra(NotificationHelper.EXTRA_OPEN_NOTIFICATIONS, false) == true) {
            pendingOpenNotifications = true
        }
    }

    override fun onResume() {
        super.onResume()
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra(NotificationHelper.EXTRA_OPEN_NOTIFICATIONS, false)) {
            pendingOpenNotifications = true
        }
    }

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
                        if (path.isNullOrBlank()) {
                            result.error("invalid_apk", "APK path is required.", null)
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
                    "areNotificationsEnabled" ->
                        result.success(NotificationHelper.areNotificationsAllowed(this))
                    "openNotificationSettings" -> {
                        openNotificationSettings()
                        result.success(null)
                    }
                    "openBatterySettings" -> {
                        openBatteryOptimizationSettings()
                        result.success(null)
                    }
                    "syncBackgroundConfig" -> {
                        val scheduled = NotificationHelper.syncConfig(
                            context = this,
                            url = call.argument<String>("url"),
                            fallbackUrl = call.argument<String>("fallbackUrl"),
                            userAgent = call.argument<String>("userAgent"),
                            enabled = call.argument<Boolean>("enabled") ?: true,
                            backgroundEnabled = call.argument<Boolean>("backgroundEnabled") ?: true,
                            showOnHomeScreen = call.argument<Boolean>("showOnHomeScreen") ?: true,
                            repoSlug = call.argument<String>("repoSlug"),
                            knownIds = call.argument<List<String>>("knownIds")
                        )
                        result.success(scheduled)
                    }
                    "isBackgroundScheduled" ->
                        result.success(NotificationHelper.isJobScheduled(this))
                    "getBackgroundShownIds" ->
                        result.success(NotificationHelper.getBackgroundShownIds(this))
                    "getLastBackgroundCheck" -> {
                        val millis = NotificationHelper.getLastBackgroundCheck(this)
                        result.success(if (millis > 0L) millis else null)
                    }
                    "consumeOpenNotificationsIntent" -> {
                        val shouldOpen = pendingOpenNotifications
                        pendingOpenNotifications = false
                        result.success(shouldOpen)
                    }
                    "show" -> {
                        val id = call.argument<Int>("id")
                            ?: (System.currentTimeMillis() % Int.MAX_VALUE).toInt()
                        val title = call.argument<String>("title")
                        val body = call.argument<String>("body")
                        val showOnHomeScreen = call.argument<Boolean>("showOnHomeScreen")
                        if (title.isNullOrBlank() || body.isNullOrBlank()) {
                            result.error("invalid_notification", "Title and body are required.", null)
                        } else {
                            try {
                                val shown = NotificationHelper.showNotification(
                                    this,
                                    id,
                                    title,
                                    body,
                                    showOnHomeScreen
                                )
                                result.success(shown)
                            } catch (error: Exception) {
                                result.error("notification_failed", error.localizedMessage, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        val createdTtsChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ttsChannelName)
        ttsChannel = createdTtsChannel
        webTtsHelper = WebTtsHelper(this) { utteranceId, event ->
            createdTtsChannel.invokeMethod(
                "onTtsEvent",
                mapOf("id" to utteranceId, "event" to event)
            )
        }
        createdTtsChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "speak" -> {
                    val id = call.argument<String>("id") ?: System.currentTimeMillis().toString()
                    val text = call.argument<String>("text") ?: ""
                    val lang = call.argument<String>("lang") ?: ""
                    val rate = call.argument<Number>("rate")?.toFloat() ?: 1.0f
                    val pitch = call.argument<Number>("pitch")?.toFloat() ?: 1.0f
                    val volume = call.argument<Number>("volume")?.toFloat() ?: 1.0f
                    val ok = webTtsHelper?.speak(id, text, lang, rate, pitch, volume) ?: false
                    result.success(ok)
                }
                "stop" -> {
                    webTtsHelper?.stop()
                    result.success(null)
                }
                "getVoices" -> {
                    result.success(webTtsHelper?.getVoices() ?: emptyList<Map<String, Any>>())
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        webTtsHelper?.dispose()
        webTtsHelper = null
        ttsChannel = null
        super.onDestroy()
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
        expectedVersionCode: Long?,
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
            if ((expectedVersionCode != null && apkVersionCode != expectedVersionCode) ||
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

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(NotificationHelper.areNotificationsAllowed(this))
            return
        }
        pendingNotificationPermissionResult?.success(false)
        pendingNotificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            notificationPermissionRequestCode
        )
    }

    private fun openNotificationSettings() {
        try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
            } else {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                }
            }
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (_: Exception) {
            try {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(fallback)
            } catch (_: Exception) {
                // Ignore if settings activity cannot be opened on device.
            }
        }
    }

    private fun openBatteryOptimizationSettings() {
        try {
            val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (_: Exception) {
            try {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(fallback)
            } catch (_: Exception) {
                // Ignore if settings activity cannot be opened on device.
            }
        }
    }

    private fun certificateDigests(signatures: Array<Signature>): Set<String> =
        signatures.map { signature ->
            MessageDigest.getInstance("SHA-256")
                .digest(signature.toByteArray())
                .joinToString("") { byte -> "%02x".format(byte) }
        }.toSet()
}
