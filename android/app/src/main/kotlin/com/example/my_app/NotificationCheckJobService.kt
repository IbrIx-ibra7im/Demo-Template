package com.ibrix.app

import android.app.job.JobParameters
import android.app.job.JobService
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class NotificationCheckJobService : JobService() {
    private var executor: ExecutorService? = null
    private val cancelled = AtomicBoolean(false)

    override fun onStartJob(params: JobParameters): Boolean {
        cancelled.set(false)
        val worker = Executors.newSingleThreadExecutor()
        executor = worker
        worker.execute {
            try {
                if (!cancelled.get()) {
                    NotificationHelper.checkAndNotify(applicationContext)
                }
            } catch (_: Exception) {
                // Silent background retry on the next scheduled window.
            } finally {
                if (!cancelled.get()) {
                    jobFinished(params, false)
                }
                worker.shutdown()
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        cancelled.set(true)
        executor?.shutdownNow()
        executor = null
        return true
    }
}
