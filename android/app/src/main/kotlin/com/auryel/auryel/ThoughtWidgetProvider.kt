package com.auryel.auryel

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Widget « Pensée du jour » (11/10/2026). Le texte est écrit par l'app
 * (HomeWidget.saveWidgetData) ; toucher le widget ouvre Auryel.
 */
class ThoughtWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.thought_widget).apply {
                setTextViewText(
                    R.id.thought_text,
                    widgetData.getString("thought_text", null)
                        ?: "Ouvre Auryel pour découvrir ta pensée du jour.",
                )
                setTextViewText(
                    R.id.thought_moon,
                    widgetData.getString("thought_moon", null) ?: "",
                )
                setTextViewText(
                    R.id.thought_guide,
                    widgetData.getString("thought_guide", null) ?: "Auryel",
                )
                val launch = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
                setOnClickPendingIntent(R.id.thought_root, launch)
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
