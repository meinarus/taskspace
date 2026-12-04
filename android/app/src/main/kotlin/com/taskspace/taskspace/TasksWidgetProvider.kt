package com.taskspace.taskspace

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.text.format.DateFormat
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
        val model = buildModel(context, widgetData)
        val launchIntent = WidgetSupport.launchAppIntent(context, "tasks")

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.tasks_widget)
            views.setOnClickPendingIntent(R.id.tasks_widget_root, launchIntent)
            views.setOnClickPendingIntent(R.id.tasks_widget_open_button, launchIntent)
            views.setOnClickPendingIntent(R.id.tasks_widget_empty, launchIntent)
            views.setTextViewText(R.id.tasks_widget_subtitle, model.subtitle)

            WidgetSupport.updateListWidget(
                context = context,
                appWidgetManager = appWidgetManager,
                appWidgetId = appWidgetId,
                views = views,
                listViewId = R.id.tasks_widget_list,
                emptyViewId = R.id.tasks_widget_empty,
                widgetKind = WidgetRemoteViewsService.KIND_TASKS,
                routeSegment = "tasks",
                rows = model.rows,
            )
        }
    }

    internal data class WidgetModel(
        val subtitle: String,
        val rows: List<WidgetRowData>,
    )

    companion object {
        internal fun buildModel(context: Context, widgetData: SharedPreferences): WidgetModel {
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

            if (itemsJson == null || itemCount == 0) {
                return WidgetModel(subtitle = subtitle, rows = emptyList())
            }

            val timePattern = if (DateFormat.is24HourFormat(context)) "EEE, MMM d · HH:mm" else "EEE, MMM d · h:mm a"
            val dateFormat = SimpleDateFormat(timePattern, Locale.getDefault())
            val secondaryColor = context.getColor(R.color.widget_text_secondary)
            val errorColor = context.getColor(R.color.widget_error)
            val softBadgeFg = context.getColor(R.color.widget_badge_soft_fg)

            val rows = ArrayList<WidgetRowData>(itemCount)
            for (i in 0 until itemCount) {
                val item = itemsJson.optJSONObject(i) ?: continue
                val title = item.optString("title", "")
                val priority = item.optString("priority", "")
                val subject = if (item.isNull("subject")) "" else item.optString("subject", "")
                val hasDue = !item.isNull("dueEpochMs")
                val dueMs = if (hasDue) item.optLong("dueEpochMs") else 0L
                val isOverdue = hasDue && dueMs < nowMs
                val isHigh = priority.equals("High", ignoreCase = true)

                val metaParts = mutableListOf<String>()
                if (subject.isNotEmpty()) metaParts.add(subject)
                if (hasDue) {
                    metaParts.add(dateFormat.format(Date(dueMs)))
                } else {
                    metaParts.add("No deadline")
                }

                val badge = when {
                    isOverdue -> "OVERDUE"
                    isHigh -> "PRIORITY"
                    else -> null
                }

                rows.add(
                    WidgetRowData(
                        title = title,
                        meta = metaParts.joinToString(" · "),
                        metaColor = if (isOverdue) errorColor else secondaryColor,
                        highlighted = isOverdue || isHigh,
                        badgeText = badge,
                        badgeBackgroundRes = R.drawable.widget_badge_soft,
                        badgeTextColor = softBadgeFg,
                    ),
                )
            }

            return WidgetModel(subtitle = subtitle, rows = rows)
        }
    }
}
