package com.krisuu24.yomiko

import android.app.Application
import java.io.File

class YomikoApp : Application() {
    override fun onCreate() {
        super.onCreate()
        installCrashHandler()
        Store.init(this)
        reportLastCrash()
    }

    /** Writes the stack trace of an uncaught exception to a file before the process dies, so the next start can put it in the log. */
    private fun installCrashHandler() {
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, e ->
            try {
                File(filesDir, "last-crash.txt").writeText(
                    "time: ${nowIso()}\nthread: ${thread.name}\n${e.stackTraceToString().take(6000)}"
                )
            } catch (_: Throwable) {
            }
            previous?.uncaughtException(thread, e)
        }
    }

    private fun reportLastCrash() {
        val f = File(filesDir, "last-crash.txt")
        if (!f.exists()) return
        try {
            val text = f.readText()
            val first = text.lineSequence().firstOrNull { it.contains("Exception") || it.contains("Error") } ?: "The app crashed"
            AppLog.add("error", "crash", "Yomiko crashed last time: ${first.take(200)}", operation = "uncaught", details = text)
            Store.message = "Yomiko crashed last time – the details are in Settings → Logs."
        } catch (_: Throwable) {
        }
        f.delete()
    }
}
