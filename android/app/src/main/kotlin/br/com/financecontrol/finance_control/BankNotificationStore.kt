package br.com.financecontrol.finance_control

import android.content.Context
import android.provider.Settings
import org.json.JSONArray
import org.json.JSONObject
import java.lang.ref.WeakReference
import java.util.UUID

/**
 * Armazenamento local em SharedPreferences para notificações bancárias capturadas
 * enquanto o app está aberto, em segundo plano ou fechado.
 */
object BankNotificationStore {
    private const val PREFS_NAME = "finance_control_bank_notifications"
    private const val KEY_QUEUE = "captured_queue_v1"
    private const val KEY_RECENT_FPS = "recent_fingerprints_v1"
    private const val KEY_CAPTURE_ENABLED = "capture_enabled_v1"
    private const val KEY_NOTIFY_ON_CAPTURE = "notify_on_capture_v1"
    private const val MAX_QUEUE_SIZE = 60
    private const val DEDUP_WINDOW_MS = 120_000L

    private val lock = Any()
    @Volatile
    private var liveListenerRef: WeakReference<(() -> Unit)>? = null

    fun setLiveListener(listener: (() -> Unit)?) {
        liveListenerRef = if (listener != null) WeakReference(listener) else null
    }

    fun notifyLiveListener() {
        liveListenerRef?.get()?.invoke()
    }

    fun hasNotificationListenerPermission(context: Context): Boolean {
        val enabled = Settings.Secure.getString(
            context.contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        val pkgPrefix = "${context.packageName}/"
        return enabled.split(':').any { entry ->
            val trimmed = entry.trim()
            trimmed.startsWith(pkgPrefix) || trimmed == context.packageName
        }
    }

    fun isCaptureEnabled(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getBoolean(KEY_CAPTURE_ENABLED, true)
    }

    fun setCaptureEnabled(context: Context, enabled: Boolean) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putBoolean(KEY_CAPTURE_ENABLED, enabled).apply()
    }

    fun isNotifyOnCaptureEnabled(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getBoolean(KEY_NOTIFY_ON_CAPTURE, true)
    }

    fun setNotifyOnCaptureEnabled(context: Context, enabled: Boolean) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putBoolean(KEY_NOTIFY_ON_CAPTURE, enabled).apply()
    }

    /**
     * Enfileira uma notificação bancária capturada com deduplicação de janela curta.
     * Retorna `true` se o item foi efetivamente adicionado como novo.
     */
    fun enqueueCapturedNotification(
        context: Context,
        packageName: String,
        appName: String,
        title: String,
        text: String,
        bigText: String,
        subText: String,
        postedAtMillis: Long,
    ): Boolean {
        val bodyForFp = if (bigText.isNotBlank()) bigText else text
        val fingerprint =
            "${packageName.trim().lowercase()}|${title.trim()}|${bodyForFp.trim()}"
        val now = if (postedAtMillis > 0L) postedAtMillis else System.currentTimeMillis()

        synchronized(lock) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

            val recentObj = runCatching {
                JSONObject(prefs.getString(KEY_RECENT_FPS, "{}") ?: "{}")
            }.getOrElse { JSONObject() }

            val cleanedRecent = JSONObject()
            val keys = recentObj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                val ts = recentObj.optLong(k, 0L)
                if (now - ts <= DEDUP_WINDOW_MS) {
                    cleanedRecent.put(k, ts)
                }
            }

            if (cleanedRecent.has(fingerprint)) {
                return false
            }
            cleanedRecent.put(fingerprint, now)

            val queue = runCatching {
                JSONArray(prefs.getString(KEY_QUEUE, "[]") ?: "[]")
            }.getOrElse { JSONArray() }

            val entry = JSONObject().apply {
                put("id", UUID.randomUUID().toString())
                put("packageName", packageName)
                put("appName", appName)
                put("title", title)
                put("text", text)
                put("bigText", bigText)
                put("subText", subText)
                put("postedAtMillis", now)
            }
            queue.put(entry)

            val trimmedQueue = JSONArray()
            val startIndex = (queue.length() - MAX_QUEUE_SIZE).coerceAtLeast(0)
            for (i in startIndex until queue.length()) {
                trimmedQueue.put(queue.getJSONObject(i))
            }

            prefs.edit()
                .putString(KEY_QUEUE, trimmedQueue.toString())
                .putString(KEY_RECENT_FPS, cleanedRecent.toString())
                .apply()

            return true
        }
    }

    fun peekQueuedCount(context: Context): Int {
        synchronized(lock) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val queue = runCatching {
                JSONArray(prefs.getString(KEY_QUEUE, "[]") ?: "[]")
            }.getOrElse { JSONArray() }
            return queue.length()
        }
    }

    fun consumeCapturedNotifications(context: Context): List<Map<String, Any>> {
        synchronized(lock) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val rawJson = prefs.getString(KEY_QUEUE, "[]") ?: "[]"
            val queue = runCatching { JSONArray(rawJson) }.getOrElse { JSONArray() }
            if (queue.length() == 0) return emptyList()

            val items = ArrayList<Map<String, Any>>(queue.length())
            for (i in 0 until queue.length()) {
                val obj = queue.optJSONObject(i) ?: continue
                items.add(
                    mapOf(
                        "id" to obj.optString("id"),
                        "packageName" to obj.optString("packageName"),
                        "appName" to obj.optString("appName"),
                        "title" to obj.optString("title"),
                        "text" to obj.optString("text"),
                        "bigText" to obj.optString("bigText"),
                        "subText" to obj.optString("subText"),
                        "postedAtMillis" to obj.optLong("postedAtMillis"),
                    ),
                )
            }

            prefs.edit().remove(KEY_QUEUE).apply()
            return items
        }
    }
}
