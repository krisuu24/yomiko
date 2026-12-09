package com.krisuu24.yomiko

import android.app.Application

class YomikoApp : Application() {
    override fun onCreate() {
        super.onCreate()
        Store.init(this)
    }
}
