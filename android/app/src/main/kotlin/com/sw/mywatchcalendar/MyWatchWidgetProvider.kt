package com.sw.mywatchcalendar

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Binder
import android.os.Build
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import java.net.HttpURLConnection
import java.net.URL

class MyWatchWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_layout)

            val serviceIntent = Intent(context, MyWatchWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }

            views.setRemoteAdapter(R.id.widget_list_view, serviceIntent)
            views.setEmptyView(R.id.widget_list_view, R.id.widget_empty_view)

            val clickIntent = Intent(context, MainActivity::class.java).apply {
                action = "es.antonborri.home_widget.action.LAUNCH"
            }

            val clickPendingIntent = PendingIntent.getActivity(
                context,
                appWidgetId,
                clickIntent,
                pendingFlags
            )
            views.setPendingIntentTemplate(R.id.widget_list_view, clickPendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        if (appWidgetIds.isNotEmpty()) {
            appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetIds, R.id.widget_list_view)
        }
    }
}

class MyWatchWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return MyWatchWidgetFactory(this.applicationContext)
    }
}

class MyWatchWidgetFactory(private val context: Context) : RemoteViewsService.RemoteViewsFactory {
    private var episodes = JSONArray()

    private fun loadEpisodes() {
        val identityToken = Binder.clearCallingIdentity()
        try {
            val widgetData = HomeWidgetPlugin.getData(context)
            val jsonString = widgetData.getString("widget_towatch_data", "[]")
            episodes = if (!jsonString.isNullOrBlank()) {
                JSONArray(jsonString)
            } else {
                JSONArray()
            }
        } catch (e: Exception) {
            episodes = JSONArray()
        } finally {
            Binder.restoreCallingIdentity(identityToken)
        }
    }

    override fun onCreate() {
        loadEpisodes()
    }

    override fun onDataSetChanged() {
        loadEpisodes()
    }

    override fun getViewAt(position: Int): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_list_item)
        if (position < 0 || position >= episodes.length()) return views

        try {
            val episode = episodes.getJSONObject(position)

            val seriesId = episode.optString("series_id", "")
            val episodeId = episode.optString("episode_id", "")

            views.setTextViewText(
                R.id.item_series_title,
                episode.optString("series_title", "")
            )

            val season = episode.optInt("season_number", 0).toString().padStart(2, '0')
            val epNum = episode.optInt("episode_number", 0).toString().padStart(2, '0')
            val epLeft = episode.optInt("episodes_left", 0)

            val seasonEpText = if (epLeft > 0) {
                "S$season ~ E$epNum  +$epLeft"
            } else {
                "S$season ~ E$epNum"
            }
            views.setTextViewText(R.id.item_season_episode, seasonEpText)

            // Attach click deep link before network image loading so an image failure never breaks navigation
            if (seriesId.isNotEmpty() && episodeId.isNotEmpty() && seriesId != "error_id") {
                val fillInIntent = Intent().apply {
                    data = Uri.parse("mywatch://episode?seriesId=$seriesId&episodeId=$episodeId")
                }
                views.setOnClickFillInIntent(R.id.item_root, fillInIntent)
            }

            val urlString = episode.optString("poster_url", "")
            val bitmap = if (urlString.isNotEmpty() && urlString != "null") {
                fetchBitmap(urlString)
            } else {
                null
            }
            views.setImageViewBitmap(R.id.item_poster, bitmap)
        } catch (_: Exception) {
        }

        return views
    }

    private fun fetchBitmap(urlString: String): Bitmap? {
        var connection: HttpURLConnection? = null
        return try {
            connection = (URL(urlString).openConnection() as HttpURLConnection).apply {
                connectTimeout = 4000
                readTimeout = 4000
                doInput = true
                connect()
            }
            connection.inputStream.use { stream ->
                BitmapFactory.decodeStream(stream)
            }
        } catch (_: Exception) {
            null
        } finally {
            connection?.disconnect()
        }
    }

    override fun onDestroy() {
        episodes = JSONArray()
    }

    override fun getCount(): Int = episodes.length()
    override fun getLoadingView(): RemoteViews? = null
    override fun getViewTypeCount(): Int = 1

    override fun getItemId(position: Int): Long {
        val ep = episodes.optJSONObject(position) ?: return position.toLong()
        val key = "${ep.optString("series_id")}:${ep.optString("episode_id")}:${ep.optInt("episodes_left")}"
        return key.hashCode().toLong()
    }

    override fun hasStableIds(): Boolean = false
}