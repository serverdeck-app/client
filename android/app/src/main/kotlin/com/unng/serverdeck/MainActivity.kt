package com.unng.serverdeck

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity: FlutterActivity() {
    private var bridge: AndroidBridge? = null
    private val pickerBoundary = "serverdeck.nextPickerCode"
    override fun onCreate(savedInstanceState: Bundle?) {
        savedInstanceState?.let { processPickerCodes.restore(it.getInt(pickerBoundary)) }
        super.onCreate(savedInstanceState)
    }
    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putInt(pickerBoundary, processPickerCodes.boundary())
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = AndroidBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    }
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridge?.cleanup(); bridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
    override fun onResume() { super.onResume(); bridge?.resumed = true }
    override fun onPause() { bridge?.resumed = false; super.onPause() }
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        if (!hasFocus) bridge?.windowFocusChanged(false)
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) bridge?.windowFocusChanged(true)
    }
    override fun onStop() { bridge?.hidden(); super.onStop() }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (bridge?.activityResult(requestCode, resultCode, data) != true) super.onActivityResult(requestCode, resultCode, data)
    }
}
