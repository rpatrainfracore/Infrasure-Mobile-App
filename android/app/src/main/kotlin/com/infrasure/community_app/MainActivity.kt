package com.infrasure.community_app

import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * UPI intent payments: lists the phone's UPI apps and hands a upi://pay link to the one the user picks.
 * Launcher icon per society: one activity-alias per brand, switched when the app goes to the background.
 */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "infrasure/upi").setMethodCallHandler { call, result ->
            when (call.method) {
                "listUpiApps" -> result.success(listUpiApps())
                "startPayment" -> startPayment(call.argument<String>("package"), call.argument<String>("uri"), result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "infrasure/launcher").setMethodCallHandler { call, result ->
            if (call.method == "setLauncherIcon") {
                val brand = call.argument<String>("brand").takeIf { it in LAUNCHER_BRANDS } ?: LAUNCHER_BRANDS[0]
                getSharedPreferences("launcher", MODE_PRIVATE).edit().putString("brand", brand).apply()
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    // Switching launcher components while in front can restart the app on some phones; in the background it cannot be seen.
    override fun onStop() {
        super.onStop()
        val want = getSharedPreferences("launcher", MODE_PRIVATE).getString("brand", null) ?: return
        val pkg = MainActivity::class.java.name.substringBeforeLast('.')
        // The wanted entry first, so there is never a moment without a launcher icon.
        for (b in LAUNCHER_BRANDS.sortedBy { it != want }) {
            val cn = ComponentName(this, "$pkg.Launcher$b")
            val on = when (packageManager.getComponentEnabledSetting(cn)) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
                else -> b == LAUNCHER_BRANDS[0] // the manifest default: only Infrasure
            }
            if (on != (b == want)) {
                val state = if (b == want) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                packageManager.setComponentEnabledSetting(cn, state, PackageManager.DONT_KILL_APP)
            }
        }
    }

    private fun upiApps(): List<ResolveInfo> {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("upi://pay"))
        return if (Build.VERSION.SDK_INT >= 33) {
            packageManager.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.queryIntentActivities(intent, 0)
        }
    }

    private fun listUpiApps(): List<Map<String, Any?>> = upiApps()
        .distinctBy { it.activityInfo.packageName }
        .map { mapOf("package" to it.activityInfo.packageName, "label" to it.loadLabel(packageManager).toString(), "icon" to iconPng(it.loadIcon(packageManager))) }
        .sortedBy { (it["label"] as String).lowercase() }

    /** The app icon as a small PNG (96 px), or null if it cannot be drawn. */
    private fun iconPng(d: Drawable): ByteArray? = try {
        val size = 96
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, size, size)
        d.draw(Canvas(bmp))
        ByteArrayOutputStream().use { out ->
            bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
            bmp.recycle()
            out.toByteArray()
        }
    } catch (e: Exception) {
        null
    }

    private fun startPayment(pkg: String?, uri: String?, result: MethodChannel.Result) {
        // Only payment links built by the app, only to an installed UPI app.
        if (pkg == null || uri == null || !uri.startsWith("upi://pay?") || upiApps().none { it.activityInfo.packageName == pkg }) {
            result.error("bad_request", "Not a UPI app or not a UPI payment link", null)
            return
        }
        pending?.success(null) // an earlier payment that never reported back counts as not completed
        pending = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(Intent(Intent.ACTION_VIEW, Uri.parse(uri)).setPackage(pkg), UPI_REQUEST)
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("no_app", e.message, null)
        }
    }

    @Deprecated("Activity result API is not available on FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != UPI_REQUEST) return
        val r = pending ?: return
        pending = null
        r.success(responseOf(data))
    }

    /** The app's "response" extra; some apps send the fields as separate extras instead, so those are joined the same way. */
    private fun responseOf(data: Intent?): String? {
        val extras = data?.extras ?: return null
        extras.getString("response")?.let { return it }
        val parts = extras.keySet().mapNotNull { k ->
            @Suppress("DEPRECATION")
            val v = extras.get(k)
            if (v is String) "$k=${Uri.encode(v)}" else null
        }
        return if (parts.isEmpty()) null else parts.joinToString("&")
    }

    companion object {
        private const val UPI_REQUEST = 4251

        /** Activity-alias suffixes in the manifest; the first is the default. */
        private val LAUNCHER_BRANDS = listOf("Infrasure", "GreenMeadows", "Lakeview")
    }
}
