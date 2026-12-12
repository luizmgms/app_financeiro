package br.com.financecontrol.finance_control

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Escuta notificações de apps bancários e carteiras digitais localmente no Android,
 * enfileirando apenas eventos com indício de movimentação financeira (PIX / cartão / débito).
 */
class BankNotificationListenerService : NotificationListenerService() {
    companion object {
        const val DRAFT_CHANNEL_ID = "finance_control_bank_drafts"
        const val DRAFT_NOTIFICATION_ID = 4102

        private val BLOCKED_PACKAGE_PREFIXES = listOf(
            "com.whatsapp",
            "org.telegram",
            "com.instagram",
            "com.facebook",
            "com.discord",
            "com.snapchat",
            "com.zhiliaoapp.musically",
            "com.ss.android.ugc",
            "com.twitter",
            "com.x.android",
            "com.google.android.gm",
            "com.microsoft.office.outlook",
            "com.yahoo.mobile",
            "com.google.android.youtube",
            "com.spotify",
            "com.netflix",
            "com.android.chrome",
            "org.mozilla",
            "com.android.systemui",
            "com.android.vending",
            "com.google.android.gms",
        )

        private val KNOWN_BANK_PACKAGE_PREFIXES = listOf(
            "com.nu.production",
            "com.itau",
            "com.bradesco",
            "com.santander",
            "br.com.bb",
            "br.com.gabba.caixa",
            "com.caixa",
            "br.com.intermedium",
            "com.c6bank",
            "com.btg",
            "br.com.xp",
            "com.picpay",
            "com.mercadopago",
            "br.com.uol.ps",
            "com.pagseguro",
            "br.com.neon",
            "br.com.original",
            "br.com.sicredi",
            "br.com.sicoob",
            "br.com.banrisul",
            "br.com.safra",
            "com.digio",
            "br.com.rico",
            "com.willbank",
            "br.com.agibank",
            "br.com.bancopan",
            "com.transferwise",
            "com.nomad",
            "com.stone",
            "br.com.stone",
            "com.infinitepay",
            "com.google.android.apps.walletnfcrel",
            "com.samsung.android.spay",
            "com.samsung.android.samsungpay",
        )

        private val KNOWN_BANK_PACKAGE_KEYWORDS = listOf(
            "nubank",
            "itau",
            "bradesco",
            "santander",
            "intermedium",
            "c6bank",
            "btg",
            "picpay",
            "mercadopago",
            "pagbank",
            "pagseguro",
            "sicredi",
            "sicoob",
            "banrisul",
            "safra",
            "willbank",
            "digio",
            "neon",
            "caixa",
        )

        private val MONEY_REGEX = Regex("""(?:r\$\s*)?\d{1,3}(?:\.\d{3})*,\d{2}|\br\$\s*\d+(?:[.,]\d{2})?""", RegexOption.IGNORE_CASE)
        private val STRONG_TX_PHRASE_REGEX = Regex(
            """(compra\s+aprovada|compra\s+no\s+cr[eé]dito|compra\s+no\s+d[eé]bito|pix\s+recebido|pix\s+enviado|transfer[eê]ncia\s+pix|pix\s+realizado|voc[eê]\s+recebeu|voc[eê]\s+enviou|pagamento\s+efetuado|pagamento\s+aprovado|passou\s+no\s+cart[aã]o|cart[aã]o\s+final)""",
            RegexOption.IGNORE_CASE,
        )
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val pkg = sbn.packageName?.trim().orEmpty()
        if (pkg.isEmpty() || pkg == packageName) return
        if (!BankNotificationStore.isCaptureEnabled(applicationContext)) return

        val notification = sbn.notification ?: return
        val flags = notification.flags
        if ((flags and Notification.FLAG_ONGOING_EVENT) != 0 ||
            (flags and Notification.FLAG_FOREGROUND_SERVICE) != 0
        ) {
            return
        }

        val extras = notification.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim().orEmpty()

        val effectiveBody = if (bigText.length >= text.length && bigText.isNotEmpty()) bigText else text
        if (title.isEmpty() && effectiveBody.isEmpty()) return

        // Evita capturar notificações agrupadoras sem conteúdo real.
        if ((flags and Notification.FLAG_GROUP_SUMMARY) != 0 && !MONEY_REGEX.containsMatchIn("$title $effectiveBody")) {
            return
        }

        if (isBlockedPackage(pkg)) return

        val combined = "$title $effectiveBody $subText"
        val isKnownBankPkg = isKnownBankPackage(pkg)
        if (isKnownBankPkg) {
            val hasMoneyOrPhrase = MONEY_REGEX.containsMatchIn(combined) ||
                STRONG_TX_PHRASE_REGEX.containsMatchIn(combined)
            if (!hasMoneyOrPhrase) return
        } else {
            val hasMoney = combined.contains("r$", ignoreCase = true) && MONEY_REGEX.containsMatchIn(combined)
            val hasPhrase = STRONG_TX_PHRASE_REGEX.containsMatchIn(combined)
            if (!hasMoney || !hasPhrase) return
        }

        val appName = resolveAppLabel(pkg)
        val enqueued = BankNotificationStore.enqueueCapturedNotification(
            context = applicationContext,
            packageName = pkg,
            appName = appName,
            title = title,
            text = text,
            bigText = bigText,
            subText = subText,
            postedAtMillis = sbn.postTime,
        )

        if (enqueued) {
            BankNotificationStore.notifyLiveListener()
            maybePostDraftReminderNotification(appName, title, effectiveBody)
        }
    }

    private fun isBlockedPackage(pkg: String): Boolean {
        val lower = pkg.lowercase()
        return BLOCKED_PACKAGE_PREFIXES.any { lower.startsWith(it) }
    }

    private fun isKnownBankPackage(pkg: String): Boolean {
        val lower = pkg.lowercase()
        return KNOWN_BANK_PACKAGE_PREFIXES.any { lower.startsWith(it) } ||
            KNOWN_BANK_PACKAGE_KEYWORDS.any { lower.contains(it) }
    }

    private fun resolveAppLabel(pkg: String): String {
        return try {
            val appInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getApplicationInfo(pkg, PackageManager.ApplicationInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                packageManager.getApplicationInfo(pkg, 0)
            }
            packageManager.getApplicationLabel(appInfo).toString().trim().ifEmpty { pkg }
        } catch (_: Exception) {
            pkg
        }
    }

    private fun maybePostDraftReminderNotification(
        appName: String,
        title: String,
        body: String,
    ) {
        if (!BankNotificationStore.isNotifyOnCaptureEnabled(applicationContext)) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !manager.areNotificationsEnabled()) {
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val existing = manager.getNotificationChannel(DRAFT_CHANNEL_ID)
            if (existing == null) {
                val channel = NotificationChannel(
                    DRAFT_CHANNEL_ID,
                    "Rascunhos bancários detectados",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "Avisa quando uma compra no cartão ou PIX é detectada para confirmar em 1 toque."
                }
                manager.createNotificationChannel(channel)
            }
        }

        val launchIntent = Intent(applicationContext, MainActivity::class.java).apply {
            action = MainActivity.ACTION_REVIEW_BANK_DRAFTS
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getActivity(
            applicationContext,
            1004,
            launchIntent,
            pendingFlags,
        )

        val preview = body.ifEmpty { title }.take(120)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(applicationContext, DRAFT_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(applicationContext)
        }

        builder
            .setSmallIcon(R.drawable.ic_action_receipt)
            .setColor(0xFF0F766E.toInt())
            .setContentTitle("Movimentação detectada ($appName)")
            .setContentText("Toque para confirmar: $preview")
            .setStyle(Notification.BigTextStyle().bigText("Toque para confirmar com 1 toque no Finance Control:\n$preview"))
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)

        manager.notify(DRAFT_NOTIFICATION_ID, builder.build())
    }
}
