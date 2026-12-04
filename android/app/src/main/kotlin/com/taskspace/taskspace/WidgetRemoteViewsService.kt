package com.taskspace.taskspace

import android.content.Context
import android.content.Intent
import android.os.Binder
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import es.antonborri.home_widget.HomeWidgetPlugin

class WidgetRemoteViewsService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        val widgetKind = intent.getStringExtra(EXTRA_WIDGET_KIND) ?: KIND_TASKS
        return WidgetListRemoteViewsFactory(applicationContext, widgetKind)
    }

    companion object {
        const val EXTRA_WIDGET_KIND = "com.taskspace.taskspace.EXTRA_WIDGET_KIND"
        const val KIND_TASKS = "tasks"
        const val KIND_SCHEDULE = "schedule"
    }
}

private class WidgetListRemoteViewsFactory(
    private val context: Context,
    private val widgetKind: String,
) : RemoteViewsService.RemoteViewsFactory {
    @Volatile
    private var rows: List<WidgetRowData> = emptyList()

    override fun onCreate() {
        loadRows()
    }

    override fun onDataSetChanged() {
        loadRows()
    }

    override fun onDestroy() {
        rows = emptyList()
    }

    override fun getCount(): Int = rows.size

    override fun getViewAt(position: Int): RemoteViews {
        val snapshot = rows
        if (position < 0 || position >= snapshot.size) {
            return RemoteViews(context.packageName, R.layout.widget_list_row)
        }
        return WidgetSupport.buildRowRemoteViews(context, snapshot[position])
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount(): Int = 1

    override fun getItemId(position: Int): Long = position.toLong()

    override fun hasStableIds(): Boolean = true

    private fun loadRows() {
        val identityToken = Binder.clearCallingIdentity()
        try {
            val widgetData = HomeWidgetPlugin.getData(context)
            rows = when (widgetKind) {
                WidgetRemoteViewsService.KIND_SCHEDULE ->
                    ScheduleWidgetProvider.buildModel(context, widgetData).rows
                else ->
                    TasksWidgetProvider.buildModel(context, widgetData).rows
            }
        } finally {
            Binder.restoreCallingIdentity(identityToken)
        }
    }
}
