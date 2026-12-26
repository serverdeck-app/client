package com.unng.serverdeck

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import java.lang.ref.WeakReference

// Custom Tabs fallback. Never start a new Flutter runtime or forward an
// untrusted URI to Flutter routes. The server requires the private half too.
class AuthReturnActivity : Activity() {
    companion object {
        private var target: WeakReference<AndroidBridge>? = null
        internal fun watch(bridge: AndroidBridge) { target = WeakReference(bridge) }
        internal fun clear(bridge: AndroidBridge) {
            if (target?.get() === bridge) target = null
        }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        if (state == null && intent.action == Intent.ACTION_VIEW) {
            target?.get()?.receiveLogin(intent.dataString, false)
        }
        finish()
    }
}
