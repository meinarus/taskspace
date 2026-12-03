package com.taskspace.taskspace

import android.app.PendingIntent
import android.content.Context
import android.net.Uri
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import java.util.Calendar
import java.util.Locale

internal data class WidgetRowIds(
    val containerId: Int,
    val titleId: Int,
    val metaId: Int,
    val badgeId: Int,
)

internal object WidgetSupport {
    fun launchAppIntent(context: Context, routeSegment: String): PendingIntent =
        HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("taskspace://widget/$routeSegment"),
        )

    fun bindRow(
        views: RemoteViews,
        ids: WidgetRowIds,
        title: String,
        meta: String,
        metaColor: Int,
        highlighted: Boolean = false,
        badgeText: String? = null,
        badgeBackgroundRes: Int = R.drawable.widget_badge_soft,
        badgeTextColor: Int? = null,
    ) {
        views.setViewVisibility(ids.containerId, View.VISIBLE)
        views.setInt(
            ids.containerId,
            "setBackgroundResource",
            if (highlighted) R.drawable.widget_row_highlight_background else R.drawable.widget_row_background,
        )
        views.setTextViewText(ids.titleId, title)
        views.setTextViewText(ids.metaId, meta)
        views.setTextColor(ids.metaId, metaColor)
        if (badgeText != null) {
            views.setViewVisibility(ids.badgeId, View.VISIBLE)
            views.setTextViewText(ids.badgeId, badgeText)
            views.setInt(ids.badgeId, "setBackgroundResource", badgeBackgroundRes)
            if (badgeTextColor != null) {
                views.setTextColor(ids.badgeId, badgeTextColor)
            }
        } else {
            views.setViewVisibility(ids.badgeId, View.GONE)
        }
    }

    fun hideRemainingRows(views: RemoteViews, rows: List<WidgetRowIds>, fromIndex: Int) {
        for (i in fromIndex until rows.size) {
            views.setViewVisibility(rows[i].containerId, View.GONE)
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
