package de.kirchnerm.hielos

import android.content.Context
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import java.util.concurrent.TimeUnit

/**
 * Hintergrund-Aktualisierung: Plan neu laden, Hinweise neu einplanen, Widgets neu zeichnen.
 * Android entscheidet selbst, wann genau – etwa alle drei Stunden, nur mit Netz.
 */
class BackgroundRefresh(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val ok = ScheduleStore.get(applicationContext).refresh()
        Hints.reschedule(applicationContext)
        return if (ok) Result.success() else Result.retry()
    }

    companion object {
        private const val NAME = "refresh"

        fun enqueue(context: Context) {
            val request = PeriodicWorkRequestBuilder<BackgroundRefresh>(3, TimeUnit.HOURS)
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .build()
            WorkManager.getInstance(context)
                .enqueueUniquePeriodicWork(NAME, ExistingPeriodicWorkPolicy.KEEP, request)
        }
    }
}
