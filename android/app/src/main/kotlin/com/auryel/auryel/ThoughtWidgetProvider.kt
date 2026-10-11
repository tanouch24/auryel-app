package com.auryel.auryel

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Widget « Pensée du jour » (11/10/2026) : pensée + ciel du jour. Le texte est écrit par l'app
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
                // Horoscope daté (`sky_day`, AAAA-MM-JJ) : masqué s'il n'est pas du jour.
                val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
                val skyText = widgetData.getString("sky_text", null)
                    ?.takeIf { widgetData.getString("sky_day", null) == today }
                if (skyText.isNullOrBlank()) {
                    setViewVisibility(R.id.sky_block, View.GONE)
                } else {
                    setViewVisibility(R.id.sky_block, View.VISIBLE)
                    setTextViewText(
                        R.id.sky_label,
                        widgetData.getString("sky_label", null) ?: "TON CIEL DU JOUR",
                    )
                    setTextViewText(R.id.sky_text, skyText)
                }
                val launch = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
                setOnClickPendingIntent(R.id.thought_root, launch)
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
