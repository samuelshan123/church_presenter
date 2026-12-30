package com.example.church_presenter

import android.content.Context
import android.net.wifi.WifiManager
import io.flutter.plugin.common.MethodChannel

/**
 * Lets the app hear multicast, which Android otherwise drops to save power.
 * Displays use it to ask where `present.local` is (`mdns_responder.dart`).
 */
class MulticastLockController(context: Context, private val channel: MethodChannel) {
    private val lock =
        (context.applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager)
            ?.createMulticastLock("church_presenter")
            ?.apply { setReferenceCounted(false) }

    fun start() {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "acquire" -> {
                    lock?.acquire()
                    result.success(null)
                }
                "release" -> {
                    release()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun stop() {
        channel.setMethodCallHandler(null)
        release()
    }

    private fun release() {
        if (lock?.isHeld == true) lock.release()
    }
}
