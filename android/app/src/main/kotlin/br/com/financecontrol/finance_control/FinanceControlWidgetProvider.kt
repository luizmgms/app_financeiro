package br.com.financecontrol.finance_control

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews

/**
 * Widget nativo da tela inicial do Android com atalhos diretos para:
 * - Nova despesa
 * - Falar com a IA
 * - Enviar comprovante
 */
class FinanceControlWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(
                context.packageName,
                R.layout.widget_finance_quick_actions,
            )

            views.setOnClickPendingIntent(
                R.id.widget_header,
                buildLaunchPendingIntent(
                    context = context,
                    requestCode = 1000,
                    action = Intent.ACTION_MAIN,
                    quickAction = null,
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_new_expense,
                buildLaunchPendingIntent(
                    context = context,
                    requestCode = 1001,
                    action = MainActivity.ACTION_NEW_EXPENSE,
                    quickAction = "new_expense",
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_ai_chat,
                buildLaunchPendingIntent(
                    context = context,
                    requestCode = 1002,
                    action = MainActivity.ACTION_AI_CHAT,
                    quickAction = "ai_chat",
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_send_receipt,
                buildLaunchPendingIntent(
                    context = context,
                    requestCode = 1003,
                    action = MainActivity.ACTION_SEND_RECEIPT,
                    quickAction = "send_receipt",
                ),
            )

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private fun buildLaunchPendingIntent(
        context: Context,
        requestCode: Int,
        action: String,
        quickAction: String?,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            this.action = action
            if (action == Intent.ACTION_MAIN) {
                addCategory(Intent.CATEGORY_LAUNCHER)
            }
            if (quickAction != null) {
                putExtra(MainActivity.EXTRA_QUICK_ACTION, quickAction)
            }
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }

        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

        return PendingIntent.getActivity(context, requestCode, intent, flags)
    }
}
