package com.taskspace.taskspace

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class TasksWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val rowIds = listOf(
            WidgetRowIds(R.id.tasks_item_1, R.id.tasks_item_1_title, R.id.tasks_item_1_meta),
            WidgetRowIds(R.id.tasks_item_2, R.id.tasks_item_2_title, R.id.tasks_item_2_meta),
            WidgetRowIds(R.id.tasks_item_3, R.id.tasks_item_3_title, R.id.tasks_item_3_meta),
            WidgetRowIds(R.id.tasks_item_4, R.id.tasks_item_4_title, R.id.tasks_item_4_meta),
        )

        val nowMs = System.currentTimeMillis()
        val payloadJson = widgetData.getString("tasks_widget_payload", null)
        val rootJson = payloadJson?.let { runCatching { JSONObject(it) }.getOrNull() }
        val itemsJson = rootJson?.optJSONArray("items")
        val itemCount = itemsJson?.length() ?: 0
        val totalActive = rootJson?.optInt("totalActiveCount", itemCount) ?: 0

        var overdueCount = 0
        if (itemsJson != null) {
            for (i in 0 until itemsJson.length()) {
                val item = itemsJson.optJSONObject(i) ?: continue
                if (!item.isNull("dueEpochMs") && item.optLong("dueEpochMs") < nowMs) {
                    overdueCount++
                }
            }
        }
        val storedOverdue = rootJson?.optInt("overdueCount", 0) ?: 0
        val effectiveOverdue = maxOf(overdueCount, storedOverdue)

        val subtitle = when {
            totalActive == 0 -> "No upcoming tasks"
            effectiveOverdue > 0 -> "$effectiveOverdue overdue · $totalActive active"
            totalActive == 1 -> "1 active task"
            else -> "$totalActive active tasks"
        }

        val timePattern = if (DateFormat.is24HourFormat(context)) "EEE, MMM d · HH:mm" else "EEE, MMM d · h:mm a"
        val dateFormat = SimpleDateFormat(timePattern, Locale.getDefault())
        val secondaryColor = context.getColor(R.color.widget_text_secondary)
        val errorColor = context.getColor(R.color.widget_error)
        val launchIntent = WidgetSupport.launchAppIntent(context, "tasks")

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.tasks_widget)
            views.setOnClickPendingIntent(R.id.tasks_widget_root, launchIntent)
            views.setOnClickPendingIntent(R.id.tasks_widget_open_button, launchIntent)
            views.setTextViewText(R.id.tasks_widget_subtitle, subtitle)

            if (itemCount == 0) {
                views.setViewVisibility(R.id.tasks_widget_empty, View.VISIBLE)
                WidgetSupport.hideRemainingRows(views, rowIds, 0)
            } else {
                views.setViewVisibility(R.id.tasks_widget_empty, View.GONE)
                val visibleCount = minOf(itemCount, rowIds.size)
                for (i in 0 until visibleCount) {
                    val item = itemsJson!!.getJSONObject(i)
                    val title = item.optString("title", "")
                    val priority = item.optString("priority", "")
                    val subject = if (item.isNull("subject")) "" else item.optString("subject", "")
                    val hasDue = !item.isNull("dueEpochMs")
                    val dueMs = if (hasDue) item.optLong("dueEpochMs") else 0L
                    val isOverdue = hasDue && dueMs < nowMs

                    val metaParts = mutableListOf<String>()
                    if (hasDue) {
                        val formattedDue = dateFormat.format(Date(dueMs))
                        metaParts.add(if (isOverdue) "Overdue · $formattedDue" else formattedDue)
                    } else {
                        metaParts.add("No deadline")
                    }
                    if (subject.isNotEmpty()) {
                        metaParts.add(subject)
                    } else if (priority.isNotEmpty()) {
                        metaParts.add("$priority priority")
                    }

                    WidgetSupport.bindRow(
                        views = views,
                        ids = rowIds[i],
                        title = title,
                        meta = metaParts.joinToString(" · "),
                        metaColor = if (isOverdue) errorColor else secondaryColor,
                    )
                }
                WidgetSupport.hideRemainingRows(views, rowIds, visibleCount)
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
