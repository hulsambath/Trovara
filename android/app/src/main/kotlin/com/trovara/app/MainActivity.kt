package com.trovara.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var billingHandler: PlayBillingHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val handler = PlayBillingHandler(this)
        billingHandler = handler
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PlayBillingHandler.CHANNEL_NAME,
        ).setMethodCallHandler(handler)
    }

    override fun onDestroy() {
        billingHandler?.dispose()
        billingHandler = null
        super.onDestroy()
    }
}
