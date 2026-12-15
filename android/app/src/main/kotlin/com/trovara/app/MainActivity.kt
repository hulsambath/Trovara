package com.trovara.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var billingHandler: PlayBillingHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PlayBillingHandler.CHANNEL_NAME,
        )
        val handler = PlayBillingHandler(this, channel)
        billingHandler = handler
        channel.setMethodCallHandler(handler)
    }

    override fun onDestroy() {
        billingHandler?.dispose()
        billingHandler = null
        super.onDestroy()
    }
}
