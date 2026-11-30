package com.taskspace.taskspace

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

class ScheduleWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val rowIds = listOf(
            WidgetRowIds(R.id.schedule_item_1, R.id.schedule_item_1_title, R.id.schedule_item_1_meta, R.id.schedule_item_1_badge),
            WidgetRowIds(R.id.schedule_item_2, R.id.schedule_item_2_title, R.id.schedule_item_2_meta, R.id.schedule_item_2_badge),
            WidgetRowIds(R.id.schedule_item_3, R.id.schedule_item_3_title, R.id.schedule_item_3_meta, R.id.schedule_item_3_badge),
            WidgetRowIds(R.id.schedule_item_4, R.id.schedule_item_4_title, R.id.schedule_item_4_meta, R.id.schedule_item_4_badge),
        )

        val now = Calendar.getInstance()
        val todayIso = WidgetSupport.isoWeekday(now)
        val nowMinutes = now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE)

        val payloadJson = widgetData.getString("schedule_widget_payload", null)
        val daysObject = payloadJson?.let { runCatching { JSONObject(it).optJSONObject("days") }.getOrNull() }

        var selectedDayIso = todayIso
        var selectedEntries = daysObject?.optJSONArray(todayIso.toString())
        var isToday = true

        val hasRemainingToday = hasClassesAfter(selectedEntries, nowMinutes)
        if (!hasRemainingToday && daysObject != null) {
            for (offset in 1..6) {
                val candidateIso = ((todayIso - 1 + offset) % 7) + 1
                val candidateEntries = daysObject.optJSONArray(candidateIso.toString())
                if (candidateEntries != null && candidateEntries.length() > 0) {
                    selectedDayIso = candidateIso
                    selectedEntries = candidateEntries
                    isToday = false
                    break
                }
            }
        }

        val entryCount = selectedEntries?.length() ?: 0
        val dayName = WidgetSupport.weekdayName(selectedDayIso)
        val subtitle = when {
            entryCount == 0 -> "Today · $dayName"
            isToday -> "Today · $dayName"
            else -> "Next · $dayName"
        }

        val secondaryColor = context.getColor(R.color.widget_text_secondary)
        val accentColor = context.getColor(R.color.widget_accent)
        val onAccentColor = context.getColor(R.color.widget_on_accent)
        val softBadgeFg = context.getColor(R.color.widget_badge_soft_fg)
        val launchIntent = WidgetSupport.launchAppIntent(context, "schedule")

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.schedule_widget)
            views.setOnClickPendingIntent(R.id.schedule_widget_root, launchIntent)
            views.setOnClickPendingIntent(R.id.schedule_widget_open_button, launchIntent)
            views.setTextViewText(R.id.schedule_widget_subtitle, subtitle)

            if (entryCount == 0) {
                views.setViewVisibility(R.id.schedule_widget_empty, View.VISIBLE)
                WidgetSupport.hideRemainingRows(views, rowIds, 0)
            } else {
                views.setViewVisibility(R.id.schedule_widget_empty, View.GONE)
                val visibleCount = minOf(entryCount, rowIds.size)
                var markedNext = false
                for (i in 0 until visibleCount) {
                    val item = selectedEntries!!.getJSONObject(i)
                    val subject = item.optString("subject", "")
                    val startMinutes = item.optInt("startMinutes", 0)
                    val endMinutes = item.optInt("endMinutes", 0)
                    val location = item.optString("location", "")
                    val inProgress = isToday && startMinutes <= nowMinutes && nowMinutes < endMinutes
                    val isUpcomingNext = !inProgress && !markedNext && (!isToday || startMinutes > nowMinutes)
                    if (isUpcomingNext) markedNext = true

                    val timeRange =
                        "${WidgetSupport.formatMinutes(context, startMinutes)} – ${WidgetSupport.formatMinutes(context, endMinutes)}"
                    val metaParts = mutableListOf(timeRange)
                    if (location.isNotEmpty()) metaParts.add(location)

                    WidgetSupport.bindRow(
                        views = views,
                        ids = rowIds[i],
                        title = subject,
                        meta = metaParts.joinToString(" · "),
                        metaColor = if (inProgress) accentColor else secondaryColor,
                        highlighted = inProgress,
                        badgeText = when {
                            inProgress -> "NOW"
                            isUpcomingNext -> "NEXT"
                            else -> null
                        },
                        badgeBackgroundRes = if (inProgress) R.drawable.widget_badge_solid else R.drawable.widget_badge_soft,
                        badgeTextColor = if (inProgress) onAccentColor else softBadgeFg,
                    )
                }
                WidgetSupport.hideRemainingRows(views, rowIds, visibleCount)
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private fun hasClassesAfter(entries: JSONArray?, nowMinutes: Int): Boolean {
        if (entries == null || entries.length() == 0) return false
        for (i in 0 until entries.length()) {
            val entry = entries.optJSONObject(i) ?: continue
            if (entry.optInt("endMinutes", 0) > nowMinutes) return true
        }
        return false
    }
}
