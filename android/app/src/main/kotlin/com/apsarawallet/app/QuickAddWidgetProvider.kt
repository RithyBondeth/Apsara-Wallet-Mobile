package com.apsarawallet.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import kotlin.math.ceil

class QuickAddWidgetProvider : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == Intent.ACTION_LOCALE_CHANGED || intent.action == EXPIRE_AMOUNT) {
            val manager = AppWidgetManager.getInstance(context)
            val provider = ComponentName(context, QuickAddWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(provider)
            if (ids.isNotEmpty()) onUpdate(context, manager, ids)
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val snapshot = readSnapshot(context)
        val metrics = context.resources.displayMetrics
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.createFromAsset(
                context.assets,
                "flutter_assets/assets/google_fonts/Ubuntu-Medium.ttf"
            )
            textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 11f, metrics)
        }
        val views = RemoteViews(context.packageName, R.layout.quick_add_widget).apply {
            setOnClickPendingIntent(R.id.quick_add_expense, launch(context, "expense"))
            setOnClickPendingIntent(R.id.quick_add_income, launch(context, "income"))
            // The launcher inflates RemoteViews in a restricted context. Draw
            // the custom font here and keep the action's spoken label on its view.
            paint.color = context.getColor(R.color.quick_add_expense_text)
            setLabel(
                R.id.quick_add_expense_label,
                R.id.quick_add_expense_preview,
                label(context.getString(R.string.quick_add_widget_expense), paint, metrics.densityDpi)
            )
            paint.color = context.getColor(R.color.quick_add_income_text)
            setLabel(
                R.id.quick_add_income_label,
                R.id.quick_add_income_preview,
                label(context.getString(R.string.quick_add_widget_income), paint, metrics.densityDpi)
            )
            setViewVisibility(R.id.quick_add_emblem, if (snapshot == null) View.VISIBLE else View.GONE)
            setViewVisibility(R.id.quick_add_amount_panel, if (snapshot == null) View.GONE else View.VISIBLE)
            if (snapshot != null) {
                paint.color = context.getColor(R.color.quick_add_amount_label)
                paint.textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 10f, metrics)
                setImageViewBitmap(
                    R.id.quick_add_amount_label,
                    label(snapshot.label, paint, metrics.densityDpi)
                )
                paint.color = context.getColor(R.color.quick_add_income_text)
                paint.textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 18f, metrics)
                setImageViewBitmap(
                    R.id.quick_add_amount_value,
                    label(snapshot.amount, paint, metrics.densityDpi)
                )
                setContentDescription(R.id.quick_add_amount_panel, "${snapshot.label}, ${snapshot.amount}")
            }
        }
        manager.updateAppWidget(ids, views)
        scheduleExpiration(context, snapshot?.expiresAt)
    }

    override fun onDisabled(context: Context) {
        scheduleExpiration(context, null)
    }

    private fun RemoteViews.setLabel(imageId: Int, previewId: Int, bitmap: Bitmap) {
        setImageViewBitmap(imageId, bitmap)
        setViewVisibility(imageId, View.VISIBLE)
        setViewVisibility(previewId, View.GONE)
    }

    private fun label(text: String, paint: Paint, density: Int): Bitmap {
        val bounds = paint.fontMetricsInt
        val bitmap = Bitmap.createBitmap(
            ceil(paint.measureText(text)).toInt() + 4,
            bounds.bottom - bounds.top + 4,
            Bitmap.Config.ARGB_8888
        )
        bitmap.density = density
        Canvas(bitmap).drawText(text, 2f, 2f - bounds.top, paint)
        return bitmap
    }

    private fun launch(context: Context, type: String): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("apsarawallet://add-transaction/$type"))
            .setClass(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE)
    }

    companion object {
        private const val AMOUNT_PREFS = "apsara.widget.amount"
        private const val EXPIRE_AMOUNT = "com.apsarawallet.app.widget.EXPIRE_AMOUNT"

        private data class Snapshot(val label: String, val amount: String, val expiresAt: Long?)

        private fun readSnapshot(context: Context): Snapshot? {
            val prefs = context.getSharedPreferences(AMOUNT_PREFS, Context.MODE_PRIVATE)
            val label = prefs.getString("label", null) ?: return null
            val amount = prefs.getString("amount", null) ?: return null
            val expiresAt = prefs.getLong("expiresAt", 0).takeIf { it > 0 }
            if (expiresAt != null && expiresAt <= System.currentTimeMillis()) {
                prefs.edit().clear().apply()
                return null
            }
            return Snapshot(label, amount, expiresAt)
        }

        fun updateDisplay(context: Context, label: String?, amount: String?, expiresAt: Long?): Boolean {
            val prefs = context.getSharedPreferences(AMOUNT_PREFS, Context.MODE_PRIVATE)
            val editor = prefs.edit().clear()
            if (label != null && amount != null) {
                editor.putString("label", label).putString("amount", amount)
                if (expiresAt != null) editor.putLong("expiresAt", expiresAt)
            }
            if (!editor.commit()) return false

            val manager = AppWidgetManager.getInstance(context)
            val provider = ComponentName(context, QuickAddWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(provider)
            if (ids.isNotEmpty()) QuickAddWidgetProvider().onUpdate(context, manager, ids)
            return true
        }

        private fun scheduleExpiration(context: Context, expiresAt: Long?) {
            val alarms = context.getSystemService(AlarmManager::class.java) ?: return
            val intent = Intent(context, QuickAddWidgetProvider::class.java).setAction(EXPIRE_AMOUNT)
            val pending = PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_IMMUTABLE)
            if (expiresAt == null) {
                alarms.cancel(pending)
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC, expiresAt, pending)
            }
        }

        fun requestPin(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false

            val manager = AppWidgetManager.getInstance(context)
            return manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(
                    ComponentName(context, QuickAddWidgetProvider::class.java),
                    null,
                    null
                )
        }
    }
}
