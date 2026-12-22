package com.remiapp.remi

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.Locale
import org.json.JSONObject

/**
 * Widget de Remi: SOLO cantidades ("3 para hoy · 2 vencidos") y un botón (+).
 * Se ve aunque Remi esté bloqueado: nunca títulos, nombres ni montos.
 *
 * La app guarda (lib/notify/widget_counts.dart) `{"AAAA-MM-DD": [hoy, vencidos]}`
 * para 30 días; aquí se elige el día de hoy. Cambia de día solo con una alarma
 * a medianoche (que no despierta el celular) y, de respaldo, con
 * updatePeriodMillis; el sistema también lo redibuja al reiniciar.
 */
class RemiWidgetProvider : AppWidgetProvider() {

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_NEW_DAY,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(
                    ComponentName(context, RemiWidgetProvider::class.java),
                )
                if (ids.isNotEmpty()) onUpdate(context, manager, ids)
            }
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, views(context))
        }
        scheduleNewDay(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        alarms(context)?.cancel(newDayIntent(context))
    }

    private fun views(context: Context): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.remi_widget)
        val line = todayLine(context)
        views.setTextViewText(R.id.remi_widget_counts, line)
        views.setOnClickPendingIntent(R.id.remi_widget_root, openIntent(context))
        views.setOnClickPendingIntent(
            R.id.remi_widget_add,
            HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse(NEW_URI),
            ),
        )
        return views
    }

    /** El texto de hoy, o "Abre Remi para ver tu día" sin datos o pasado el plazo. */
    private fun todayLine(context: Context): String {
        val unknown = context.getString(R.string.remi_widget_unknown)
        return try {
            val data = HomeWidgetPlugin.getData(context).getString(DATA_KEY, null)
                ?: return unknown
            val counts = JSONObject(data).optJSONArray(todayKey()) ?: return unknown
            val today = counts.getInt(0)
            val overdue = counts.getInt(1)
            if (today == 0 && overdue == 0) {
                context.getString(R.string.remi_widget_empty)
            } else {
                var line = context.getString(R.string.remi_widget_today, today)
                if (overdue > 0) {
                    val id = if (overdue == 1) {
                        R.string.remi_widget_overdue_one
                    } else {
                        R.string.remi_widget_overdue_many
                    }
                    line += " · " + context.getString(id, overdue)
                }
                line
            }
        } catch (e: Exception) {
            unknown
        }
    }

    private fun todayKey(): String {
        val now = GregorianCalendar()
        return String.format(
            Locale.US,
            "%04d-%02d-%02d",
            now.get(Calendar.YEAR),
            now.get(Calendar.MONTH) + 1,
            now.get(Calendar.DAY_OF_MONTH),
        )
    }

    /** Tocar el widget solo abre (o trae al frente) Remi. */
    private fun openIntent(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun alarms(context: Context): AlarmManager? =
        context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager

    private fun newDayIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, RemiWidgetProvider::class.java).setAction(ACTION_NEW_DAY),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    /** Alarma a las 00:00:05 de mañana. RTC: suena al despertar la pantalla. */
    private fun scheduleNewDay(context: Context) {
        val alarms = alarms(context) ?: return
        val at = GregorianCalendar().apply {
            add(Calendar.DAY_OF_MONTH, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 5)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val intent = newDayIntent(context)
        try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
                alarms.setExact(AlarmManager.RTC, at, intent)
            } else {
                alarms.set(AlarmManager.RTC, at, intent)
            }
        } catch (e: SecurityException) {
            alarms.set(AlarmManager.RTC, at, intent)
        }
    }

    private companion object {
        const val ACTION_NEW_DAY = "com.remiapp.remi.widget.NUEVO_DIA"

        // Los mismos que en lib/notify (kWidgetDataKey y kWidgetNewUri).
        const val DATA_KEY = "remi_counts"
        const val NEW_URI = "remi://widget/nuevo"
    }
}
