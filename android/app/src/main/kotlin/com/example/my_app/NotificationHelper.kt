package com.ibrix.app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL

object NotificationHelper {
    const val PREFS_NAME = "ibrix_bg_notifications"
    const val CHANNEL_ID_HIGH = "ibrix_github_notifications_v2"
    const val CHANNEL_ID_QUIET = "ibrix_github_notifications_quiet_v2"
    const val EXTRA_OPEN_NOTIFICATIONS = "open_notifications"
    const val JOB_ID = 4102
    private const val CHECK_INTERVAL_MS = 15L * 60L * 1000L
    private const val CONNECT_TIMEOUT_MS = 15000
    private const val READ_TIMEOUT_MS = 15000

    private const val KEY_URL = "url"
    private const val KEY_FALLBACK_URL = "fallback_url"
    private const val KEY_USER_AGENT = "user_agent"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_BG_ENABLED = "bg_enabled"
    private const val KEY_SHOW_ON_HOME = "show_on_home"
    private const val KEY_REPO_SLUG = "repo_slug"
    private const val KEY_KNOWN_IDS = "known_ids"
    private const val KEY_BG_SHOWN_IDS = "bg_shown_ids"
    private const val KEY_LAST_BG_CHECK = "last_bg_check"

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun areNotificationsAllowed(context: Context): Boolean {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val highChannel = NotificationChannel(
            CHANNEL_ID_HIGH,
            "إشعارات IBRIX",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "إشعارات وأخبار تطبيق IBRIX على الشاشة الرئيسية وشاشة القفل"
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            enableVibration(true)
            enableLights(true)
            setShowBadge(true)
            val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            setSound(
                soundUri,
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
        }
        manager.createNotificationChannel(highChannel)

        val quietChannel = NotificationChannel(
            CHANNEL_ID_QUIET,
            "إشعارات IBRIX (صامتة)",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "إشعارات تطبيق IBRIX دون إظهار منبثق على الشاشة الرئيسية"
            lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            setShowBadge(true)
        }
        manager.createNotificationChannel(quietChannel)
    }

    fun showNotification(
        context: Context,
        id: Int,
        title: String,
        body: String,
        showOnHomeScreen: Boolean? = null
    ): Boolean {
        if (!areNotificationsAllowed(context)) return false
        val p = prefs(context)
        val headsUp = showOnHomeScreen ?: p.getBoolean(KEY_SHOW_ON_HOME, true)

        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        ensureChannels(context)

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_OPEN_NOTIFICATIONS, true)
        }
        val pendingIntentFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getActivity(context, id, launchIntent, pendingIntentFlags)

        val channelId = if (headsUp) CHANNEL_ID_HIGH else CHANNEL_ID_QUIET
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

        builder
            .setSmallIcon(R.drawable.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setVisibility(
                if (headsUp) Notification.VISIBILITY_PUBLIC else Notification.VISIBILITY_PRIVATE
            )

        if (headsUp) {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_HIGH)
            @Suppress("DEPRECATION")
            builder.setDefaults(Notification.DEFAULT_ALL)
        } else {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_LOW)
        }

        manager.notify(id, builder.build())
        return true
    }

    fun syncConfig(
        context: Context,
        url: String?,
        fallbackUrl: String?,
        userAgent: String?,
        enabled: Boolean,
        backgroundEnabled: Boolean,
        showOnHomeScreen: Boolean,
        repoSlug: String?,
        knownIds: List<String>?
    ): Boolean {
        val p = prefs(context)
        val previousRepo = p.getString(KEY_REPO_SLUG, null)
        val editor = p.edit()

        if (!url.isNullOrBlank()) editor.putString(KEY_URL, url)
        if (!fallbackUrl.isNullOrBlank()) editor.putString(KEY_FALLBACK_URL, fallbackUrl)
        if (!userAgent.isNullOrBlank()) editor.putString(KEY_USER_AGENT, userAgent)
        editor.putBoolean(KEY_ENABLED, enabled)
        editor.putBoolean(KEY_BG_ENABLED, backgroundEnabled)
        editor.putBoolean(KEY_SHOW_ON_HOME, showOnHomeScreen)

        if (!repoSlug.isNullOrBlank()) {
            editor.putString(KEY_REPO_SLUG, repoSlug)
            if (previousRepo != null && previousRepo != repoSlug) {
                editor.remove(KEY_BG_SHOWN_IDS)
            }
        }
        if (knownIds != null) {
            val cleaned = knownIds.map { it.trim() }.filter { it.isNotEmpty() }.toSet()
            editor.putStringSet(KEY_KNOWN_IDS, cleaned)
        }
        editor.apply()

        if (showOnHomeScreen) {
            ensureChannels(context)
        }

        return if (enabled && backgroundEnabled) {
            schedulePeriodicCheck(context)
        } else {
            cancelPeriodicCheck(context)
            false
        }
    }

    fun schedulePeriodicCheck(context: Context, force: Boolean = false): Boolean {
        val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        if (!force && isJobScheduled(context)) {
            return true
        }
        val component = ComponentName(context, NotificationCheckJobService::class.java)
        val jobInfo = JobInfo.Builder(JOB_ID, component)
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setPeriodic(CHECK_INTERVAL_MS)
            .setPersisted(true)
            .build()
        return scheduler.schedule(jobInfo) == JobScheduler.RESULT_SUCCESS
    }

    fun cancelPeriodicCheck(context: Context) {
        val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        scheduler.cancel(JOB_ID)
    }

    fun isJobScheduled(context: Context): Boolean {
        val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        return scheduler.allPendingJobs.any { it.id == JOB_ID }
    }

    fun getBackgroundShownIds(context: Context): List<String> {
        val ids = prefs(context).getStringSet(KEY_BG_SHOWN_IDS, emptySet()) ?: emptySet()
        return ids.toList()
    }

    fun getLastBackgroundCheck(context: Context): Long {
        return prefs(context).getLong(KEY_LAST_BG_CHECK, 0L)
    }

    fun checkAndNotify(context: Context) {
        val p = prefs(context)
        val enabled = p.getBoolean(KEY_ENABLED, true)
        val bgEnabled = p.getBoolean(KEY_BG_ENABLED, true)
        val showOnHome = p.getBoolean(KEY_SHOW_ON_HOME, true)
        if (!enabled || !bgEnabled || !areNotificationsAllowed(context)) return

        val url = p.getString(KEY_URL, null)
        val fallbackUrl = p.getString(KEY_FALLBACK_URL, null)
        val userAgent = p.getString(KEY_USER_AGENT, "IBRIX-App-Updater") ?: "IBRIX-App-Updater"
        if (url.isNullOrBlank()) return

        val rawJson = downloadManifestText(url, fallbackUrl, userAgent) ?: return
        val currentVersion = try {
            @Suppress("DEPRECATION")
            context.packageManager.getPackageInfo(context.packageName, 0).versionName
        } catch (_: Exception) {
            null
        }

        val items = parseNotifications(rawJson, currentVersion)
        val knownIds = p.getStringSet(KEY_KNOWN_IDS, emptySet())?.toSet() ?: emptySet()
        val bgShownIds = p.getStringSet(KEY_BG_SHOWN_IDS, emptySet())?.toMutableSet() ?: mutableSetOf()

        val newlyArrived = items.filter { it.id !in knownIds && it.id !in bgShownIds }
        val now = System.currentTimeMillis()
        if (newlyArrived.isNotEmpty()) {
            for (item in newlyArrived.take(3)) {
                val notifId = item.id.hashCode() and 0x7fffffff
                showNotification(context, notifId, item.title, item.body, showOnHome)
            }
            bgShownIds.addAll(newlyArrived.map { it.id })
            p.edit()
                .putStringSet(KEY_BG_SHOWN_IDS, bgShownIds)
                .putLong(KEY_LAST_BG_CHECK, now)
                .apply()
        } else {
            p.edit().putLong(KEY_LAST_BG_CHECK, now).apply()
        }
    }

    private fun downloadManifestText(
        primaryUrl: String,
        fallbackUrl: String?,
        userAgent: String
    ): String? {
        try {
            val text = httpGet(primaryUrl, userAgent, "application/json")
            if (!text.isNullOrBlank()) return text
        } catch (_: Exception) {
            // Fall through to GitHub Contents API fallback.
        }

        if (fallbackUrl.isNullOrBlank()) return null
        return try {
            val apiPayload = httpGet(fallbackUrl, userAgent, "application/vnd.github+json")
                ?: return null
            val obj = JSONObject(apiPayload)
            val content = obj.optString("content", "").replace("\n", "").trim()
            if (content.isEmpty()) return null
            String(Base64.decode(content, Base64.DEFAULT), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    private fun httpGet(urlString: String, userAgent: String, accept: String): String? {
        var connection: HttpURLConnection? = null
        return try {
            connection = (URL(urlString).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = CONNECT_TIMEOUT_MS
                readTimeout = READ_TIMEOUT_MS
                setRequestProperty("Accept", accept)
                setRequestProperty("User-Agent", userAgent)
                setRequestProperty("Cache-Control", "no-cache")
            }
            if (connection.responseCode != HttpURLConnection.HTTP_OK) return null
            BufferedReader(InputStreamReader(connection.inputStream, Charsets.UTF_8)).use {
                it.readText()
            }
        } finally {
            connection?.disconnect()
        }
    }

    private data class ParsedItem(
        val id: String,
        val title: String,
        val body: String,
        val createdAt: String
    )

    private fun parseNotifications(rawJson: String, currentVersion: String?): List<ParsedItem> {
        val parsed = try {
            JSONTokener(rawJson).nextValue()
        } catch (_: Exception) {
            return emptyList()
        }
        val array: JSONArray = when (parsed) {
            is JSONArray -> parsed
            is JSONObject -> parsed.optJSONArray("notifications") ?: return emptyList()
            else -> return emptyList()
        }

        val seen = mutableSetOf<String>()
        val result = mutableListOf<ParsedItem>()
        for (i in 0 until array.length()) {
            val obj = array.optJSONObject(i) ?: continue
            val id = obj.optString("id", "").trim()
            val title = obj.optString("title", "").trim()
            val body = obj.optString("body", "").trim()
            if (id.isEmpty() || title.isEmpty() || body.isEmpty()) continue
            if (!seen.add(id)) continue

            if (!currentVersion.isNullOrBlank()) {
                val minV = obj.optString("minVersion", "").trim()
                val maxV = obj.optString("maxVersion", "").trim()
                if (minV.isNotEmpty() && isNewerVersion(minV, currentVersion)) continue
                if (maxV.isNotEmpty() && isNewerVersion(currentVersion, maxV)) continue
            }

            val createdAt = obj.optString("createdAt", "").trim()
            result.add(ParsedItem(id, title, body, createdAt))
        }

        result.sortByDescending { it.createdAt }
        return result
    }

    private fun isNewerVersion(candidate: String, current: String): Boolean {
        val a = parseVersionParts(candidate) ?: return false
        val b = parseVersionParts(current) ?: return false
        val length = maxOf(a.size, b.size)
        for (i in 0 until length) {
            val av = a.getOrElse(i) { 0 }
            val bv = b.getOrElse(i) { 0 }
            if (av != bv) return av > bv
        }
        return false
    }

    private fun parseVersionParts(raw: String): List<Int>? {
        val cleaned = raw.trim().removePrefix("v").removePrefix("V").split("+", "-")[0].trim()
        if (cleaned.isEmpty()) return null
        return try {
            cleaned.split(".").map { it.toInt() }
        } catch (_: NumberFormatException) {
            null
        }
    }
}
