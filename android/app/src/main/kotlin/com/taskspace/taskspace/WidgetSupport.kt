package com.taskspace.taskspace

import android.app.ActivityOptions
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import java.util.Calendar
import java.util.Locale

internal data class WidgetRowData(
    val title: String,
    val meta: String,
    val metaColor: Int,
    val highlighted: Boolean = false,
    val badgeText: String? = null,
    val badgeBackgroundRes: Int = R.drawable.widget_badge_soft,
    val badgeTextColor: Int? = null,
)

internal object WidgetSupport {
    fun launchAppIntent(context: Context, routeSegment: String): PendingIntent =
        HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("taskspace://widget/$routeSegment"),
        )

    private fun launchListTemplateIntent(context: Context, routeSegment: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION
            data = Uri.parse("taskspace://widget/$routeSegment")
        }
        val requestCode = when (routeSegment) {
            "tasks" -> 1001
            "schedule" -> 1002
            else -> 1000
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            flags = flags or PendingIntent.FLAG_MUTABLE
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            return PendingIntent.getActivity(context, requestCode, intent, flags)
        }
        val options = ActivityOptions.makeBasic()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            options.setPendingIntentCreatorBackgroundActivityStartMode(
                ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED,
            )
        } else {
            @Suppress("DEPRECATION")
            options.pendingIntentBackgroundActivityStartMode =
                ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED
        }
        return PendingIntent.getActivity(context, requestCode, intent, flags, options.toBundle())
    }

    fun buildRowRemoteViews(context: Context, row: WidgetRowData): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_list_row)
        views.setInt(
            R.id.widget_row_root,
            "setBackgroundResource",
            if (row.highlighted) R.drawable.widget_row_highlight_background else R.drawable.widget_row_background,
        )
        views.setTextViewText(R.id.widget_row_title, row.title)
        views.setTextViewText(R.id.widget_row_meta, row.meta)
        views.setTextColor(R.id.widget_row_meta, row.metaColor)
        if (row.badgeText != null) {
            views.setViewVisibility(R.id.widget_row_badge, View.VISIBLE)
            views.setTextViewText(R.id.widget_row_badge, row.badgeText)
            views.setInt(R.id.widget_row_badge, "setBackgroundResource", row.badgeBackgroundRes)
            if (row.badgeTextColor != null) {
                views.setTextColor(R.id.widget_row_badge, row.badgeTextColor)
            }
        } else {
            views.setViewVisibility(R.id.widget_row_badge, View.GONE)
        }
        views.setOnClickFillInIntent(R.id.widget_row_root, Intent())
        return views
    }

    fun updateListWidget(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        views: RemoteViews,
        listViewId: Int,
        emptyViewId: Int,
        widgetKind: String,
        routeSegment: String,
        rows: List<WidgetRowData>,
    ) {
        views.setEmptyView(listViewId, emptyViewId)
        views.setPendingIntentTemplate(listViewId, launchListTemplateIntent(context, routeSegment))

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val builder = RemoteViews.RemoteCollectionItems.Builder()
                .setHasStableIds(true)
                .setViewTypeCount(1)
            for ((index, row) in rows.withIndex()) {
                builder.addItem(index.toLong(), buildRowRemoteViews(context, row))
            }
            views.setRemoteAdapter(listViewId, builder.build())
            appWidgetManager.updateAppWidget(appWidgetId, views)
        } else {
            val serviceIntent = Intent(context, WidgetRemoteViewsService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                putExtra(WidgetRemoteViewsService.EXTRA_WIDGET_KIND, widgetKind)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }
            @Suppress("DEPRECATION")
            views.setRemoteAdapter(listViewId, serviceIntent)
            appWidgetManager.updateAppWidget(appWidgetId, views)
            @Suppress("DEPRECATION")
            appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetId, listViewId)
        }
    }

    fun isoWeekday(calendar: Calendar): Int =
        when (calendar.get(Calendar.DAY_OF_WEEK)) {
            Calendar.MONDAY -> 1
            Calendar.TUESDAY -> 2
            Calendar.WEDNESDAY -> 3
            Calendar.THURSDAY -> 4
            Calendar.FRIDAY -> 5
            Calendar.SATURDAY -> 6
            Calendar.SUNDAY -> 7
            else -> 1
        }

    fun weekdayName(isoDay: Int): String =
        when (isoDay) {
            1 -> "Monday"
            2 -> "Tuesday"
            3 -> "Wednesday"
            4 -> "Thursday"
            5 -> "Friday"
            6 -> "Saturday"
            7 -> "Sunday"
            else -> ""
        }

    fun formatMinutes(context: Context, totalMinutes: Int): String {
        val hour24 = (totalMinutes / 60).coerceIn(0, 23)
        val minute = (totalMinutes % 60).coerceIn(0, 59)
        if (DateFormat.is24HourFormat(context)) {
            return String.format(Locale.getDefault(), "%02d:%02d", hour24, minute)
        }
        val period = if (hour24 < 12) "AM" else "PM"
        val hour12 = when {
            hour24 == 0 -> 12
            hour24 > 12 -> hour24 - 12
            else -> hour24
        }
        return String.format(Locale.getDefault(), "%d:%02d %s", hour12, minute, period)
    }
}
