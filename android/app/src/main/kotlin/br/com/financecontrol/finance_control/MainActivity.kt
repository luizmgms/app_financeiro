package br.com.financecontrol.finance_control

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    companion object {
        private const val SHARE_CHANNEL = "br.com.financecontrol.finance_control/shared_receipt"
        private const val QUICK_ACTIONS_CHANNEL = "br.com.financecontrol.finance_control/quick_actions"
        private const val BANK_NOTIFICATIONS_CHANNEL = "br.com.financecontrol.finance_control/bank_notifications"
        const val ACTION_NEW_EXPENSE = "br.com.financecontrol.finance_control.ACTION_NEW_EXPENSE"
        const val ACTION_AI_CHAT = "br.com.financecontrol.finance_control.ACTION_AI_CHAT"
        const val ACTION_SEND_RECEIPT = "br.com.financecontrol.finance_control.ACTION_SEND_RECEIPT"
        const val ACTION_REVIEW_BANK_DRAFTS = "br.com.financecontrol.finance_control.ACTION_REVIEW_BANK_DRAFTS"
        const val EXTRA_QUICK_ACTION = "quick_action"
        private const val MAX_AI_BYTES = 4500 * 1024
        private const val MAX_RAW_READ_BYTES = 20 * 1024 * 1024
        private const val MAX_IMAGE_DIMENSION = 1600
    }

    private var sharedReceiptChannel: MethodChannel? = null
    private var quickActionsChannel: MethodChannel? = null
    private var bankNotificationsChannel: MethodChannel? = null
    private var pendingSharedReceipt: Map<String, Any>? = null
    private var pendingQuickAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) {
            pendingSharedReceipt = extractSharedReceipt(intent)
            pendingQuickAction = extractQuickAction(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)

        val sharedPayload = extractSharedReceipt(intent)
        if (sharedPayload != null) {
            val shareChannel = sharedReceiptChannel
            if (shareChannel != null) {
                shareChannel.invokeMethod("onSharedReceipt", sharedPayload)
            } else {
                pendingSharedReceipt = sharedPayload
            }
        }

        val quickAction = extractQuickAction(intent)
        if (quickAction != null) {
            val actionChannel = quickActionsChannel
            if (actionChannel != null) {
                actionChannel.invokeMethod("onQuickAction", quickAction)
            } else {
                pendingQuickAction = quickAction
            }
        }
    }

    override fun onDestroy() {
        BankNotificationStore.setLiveListener(null)
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        sharedReceiptChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SHARE_CHANNEL,
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeInitialSharedReceipt" -> {
                        val payload = pendingSharedReceipt
                        pendingSharedReceipt = null
                        result.success(payload)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        quickActionsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            QUICK_ACTIONS_CHANNEL,
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeInitialQuickAction" -> {
                        val action = pendingQuickAction
                        pendingQuickAction = null
                        result.success(action)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        bankNotificationsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BANK_NOTIFICATIONS_CHANNEL,
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getStatus" -> {
                        result.success(
                            mapOf(
                                "hasPermission" to BankNotificationStore.hasNotificationListenerPermission(applicationContext),
                                "captureEnabled" to BankNotificationStore.isCaptureEnabled(applicationContext),
                                "notifyOnCapture" to BankNotificationStore.isNotifyOnCaptureEnabled(applicationContext),
                                "queuedCount" to BankNotificationStore.peekQueuedCount(applicationContext),
                            ),
                        )
                    }
                    "consumePendingCapturedNotifications" -> {
                        val items = BankNotificationStore.consumeCapturedNotifications(applicationContext)
                        result.success(items)
                    }
                    "setCaptureEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        BankNotificationStore.setCaptureEnabled(applicationContext, enabled)
                        result.success(true)
                    }
                    "setNotifyOnCaptureEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        BankNotificationStore.setNotifyOnCaptureEnabled(applicationContext, enabled)
                        result.success(true)
                    }
                    "openNotificationListenerSettings" -> {
                        try {
                            val settingsIntent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(settingsIntent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "cancelDraftNotification" -> {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                        manager?.cancel(BankNotificationListenerService.DRAFT_NOTIFICATION_ID)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        BankNotificationStore.setLiveListener {
            runOnUiThread {
                bankNotificationsChannel?.invokeMethod("onPendingDraftsAvailable", null)
            }
        }
    }

    private fun extractQuickAction(intent: Intent?): String? {
        if (intent == null) return null
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) {
            return null
        }
        return when (intent.action) {
            ACTION_NEW_EXPENSE -> "new_expense"
            ACTION_AI_CHAT -> "ai_chat"
            ACTION_SEND_RECEIPT -> "send_receipt"
            ACTION_REVIEW_BANK_DRAFTS -> "review_bank_drafts"
            else -> when (intent.getStringExtra(EXTRA_QUICK_ACTION)?.trim()?.lowercase()) {
                "new_expense", "ai_chat", "send_receipt", "review_bank_drafts" ->
                    intent.getStringExtra(EXTRA_QUICK_ACTION)?.trim()?.lowercase()
                else -> null
            }
        }
    }

    private fun extractSharedReceipt(intent: Intent?): Map<String, Any>? {
        if (intent == null ||
            (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0 ||
            intent.action != Intent.ACTION_SEND
        ) {
            return null
        }

        val streamUri = resolveStreamUri(intent) ?: return null
        val rawName = resolveDisplayName(streamUri)
        val mimeType = resolveMimeType(streamUri, intent.type, rawName)

        return try {
            val rawBytes = readUriBytesWithLimit(streamUri, MAX_RAW_READ_BYTES)
                ?: return mapOf("error" to "O arquivo compartilhado excede o limite suportado para leitura.")

            if (rawBytes.isEmpty()) {
                return mapOf("error" to "Não foi possível ler o arquivo compartilhado.")
            }

            if (mimeType == "application/pdf") {
                if (rawBytes.size > MAX_AI_BYTES) {
                    return mapOf("error" to "O PDF compartilhado excede 4,5 MB. Escolha um comprovante menor.")
                }
                val fileName = ensureExtension(rawName, "pdf", "comprovante.pdf")
                return mapOf(
                    "bytes" to rawBytes,
                    "mimeType" to "application/pdf",
                    "fileName" to fileName,
                )
            }

            if (mimeType.startsWith("image/")) {
                val supportedDirect = setOf("image/jpeg", "image/png", "image/webp")
                if (supportedDirect.contains(mimeType) && rawBytes.size <= MAX_AI_BYTES) {
                    val defaultExt = when (mimeType) {
                        "image/png" -> "png"
                        "image/webp" -> "webp"
                        else -> "jpg"
                    }
                    val fileName = ensureExtension(rawName, defaultExt, "comprovante.$defaultExt")
                    return mapOf(
                        "bytes" to rawBytes,
                        "mimeType" to mimeType,
                        "fileName" to fileName,
                    )
                }

                val compressed = transcodeAndDownscaleImage(rawBytes)
                    ?: return mapOf("error" to "A imagem compartilhada excede 4,5 MB ou está em um formato incompatível.")
                val fileName = replaceOrAppendExtension(rawName, "jpg", "comprovante.jpg")
                return mapOf(
                    "bytes" to compressed,
                    "mimeType" to "image/jpeg",
                    "fileName" to fileName,
                )
            }

            mapOf("error" to "Formato não suportado ($mimeType). Compartilhe uma imagem (JPG, PNG, WEBP) ou PDF.")
        } catch (_: SecurityException) {
            mapOf("error" to "Sem permissão do sistema para ler o comprovante compartilhado.")
        } catch (_: Exception) {
            mapOf("error" to "Não foi possível carregar o comprovante compartilhado.")
        }
    }

    private fun resolveStreamUri(intent: Intent): Uri? {
        val extraUri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        }
        if (extraUri != null) return extraUri
        val clip = intent.clipData ?: return null
        return if (clip.itemCount > 0) clip.getItemAt(0).uri else null
    }

    private fun resolveDisplayName(uri: Uri): String {
        try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val value = cursor.getString(idx)?.trim()
                        if (!value.isNullOrEmpty()) return value
                    }
                }
            }
        } catch (_: Exception) {
            // Fallback para segmento da URI quando o provedor não expõe OpenableColumns.
        }
        val segment = uri.lastPathSegment?.substringAfterLast('/')?.trim()
        return if (!segment.isNullOrEmpty()) segment else "comprovante"
    }

    private fun resolveMimeType(uri: Uri, intentType: String?, fileName: String): String {
        val candidates = listOf(
            contentResolver.getType(uri),
            intentType,
        )
        for (candidate in candidates) {
            val normalized = candidate?.trim()?.lowercase() ?: continue
            if (normalized.isEmpty() || normalized == "*/*" || normalized == "application/octet-stream") {
                continue
            }
            if (normalized == "image/jpg") return "image/jpeg"
            if (normalized != "image/*") return normalized
        }

        val lower = fileName.lowercase()
        return when {
            lower.endsWith(".pdf") -> "application/pdf"
            lower.endsWith(".png") -> "image/png"
            lower.endsWith(".webp") -> "image/webp"
            lower.endsWith(".jpg") || lower.endsWith(".jpeg") -> "image/jpeg"
            candidates.any { it?.trim()?.lowercase()?.startsWith("image/") == true } -> "image/jpeg"
            else -> "application/octet-stream"
        }
    }

    private fun readUriBytesWithLimit(uri: Uri, maxBytes: Int): ByteArray? {
        val stream = contentResolver.openInputStream(uri) ?: return null
        stream.use { input ->
            val buffer = ByteArray(16 * 1024)
            val output = ByteArrayOutputStream()
            var total = 0
            while (true) {
                val read = input.read(buffer)
                if (read == -1) break
                total += read
                if (total > maxBytes) return null
                output.write(buffer, 0, read)
            }
            return output.toByteArray()
        }
    }

    private fun transcodeAndDownscaleImage(rawBytes: ByteArray): ByteArray? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(rawBytes, 0, rawBytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        var sampleSize = 1
        val maxSide = max(bounds.outWidth, bounds.outHeight)
        while ((maxSide / sampleSize) > MAX_IMAGE_DIMENSION * 2) {
            sampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
        val decoded = BitmapFactory.decodeByteArray(rawBytes, 0, rawBytes.size, decodeOpts)
            ?: return null

        val scaled = scaleBitmapIfNeeded(decoded)
        try {
            for (quality in intArrayOf(85, 70, 55)) {
                val out = ByteArrayOutputStream()
                scaled.compress(Bitmap.CompressFormat.JPEG, quality, out)
                val compressed = out.toByteArray()
                if (compressed.size <= MAX_AI_BYTES) {
                    return compressed
                }
            }
            return null
        } finally {
            if (scaled !== decoded) scaled.recycle()
            decoded.recycle()
        }
    }

    private fun scaleBitmapIfNeeded(bitmap: Bitmap): Bitmap {
        val maxSide = max(bitmap.width, bitmap.height)
        if (maxSide <= MAX_IMAGE_DIMENSION) return bitmap
        val ratio = MAX_IMAGE_DIMENSION.toFloat() / maxSide.toFloat()
        val targetW = max(1, (bitmap.width * ratio).roundToInt())
        val targetH = max(1, (bitmap.height * ratio).roundToInt())
        return Bitmap.createScaledBitmap(bitmap, targetW, targetH, true)
    }

    private fun ensureExtension(name: String, ext: String, fallback: String): String {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return fallback
        return if (trimmed.contains('.')) trimmed else "$trimmed.$ext"
    }

    private fun replaceOrAppendExtension(name: String, ext: String, fallback: String): String {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return fallback
        val dotIdx = trimmed.lastIndexOf('.')
        return if (dotIdx > 0) "${trimmed.substring(0, dotIdx)}.$ext" else "$trimmed.$ext"
    }
}
