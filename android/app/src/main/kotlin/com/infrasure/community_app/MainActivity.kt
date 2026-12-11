package com.infrasure.community_app

import android.app.ActivityManager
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
import android.os.Bundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.view.WindowManager
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

/**
 * UPI intent payments: lists the phone's UPI apps and hands a upi://pay link to the one the user picks.
 * Launcher icon per society: one activity-alias per brand, switched when the app goes to the background.
 * Biometric unlock (local_auth) needs a FragmentActivity; a keystore key per society notices new fingerprints / faces.
 */
class MainActivity : FlutterFragmentActivity() {
    private var pending: MethodChannel.Result? = null

    // The UPI app's answer comes back here (registered before the activity starts, as the Activity Result API needs).
    private val upiLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { res ->
        val r = pending ?: return@registerForActivityResult
        pending = null
        r.success(responseOf(res.data))
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "infrasure/upi").setMethodCallHandler { call, result ->
            when (call.method) {
                "listUpiApps" -> result.success(listUpiApps())
                "startPayment" -> startPayment(call.argument<String>("package"), call.argument<String>("uri"), result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "infrasure/biokey").setMethodCallHandler { call, result ->
            val id = call.argument<String>("id")
            if (id == null) {
                result.error("bad_request", "No society id", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "create" -> result.success(createBioKey(id))
                "state" -> result.success(bioKeyState(id))
                "delete" -> {
                    deleteBioKey(id)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "infrasure/launcher").setMethodCallHandler { call, result ->
            if (call.method == "setRecentsColor") {
                val color = (call.argument<Number>("color") ?: 0).toInt() or 0xFF000000.toInt() // the card must be opaque
                getSharedPreferences("launcher", MODE_PRIVATE).edit().putInt("recents", color).apply()
                applyRecentsColor()
                result.success(null)
            } else if (call.method == "setLauncherIcon") {
                val brand = call.argument<String>("brand").takeIf { it in LAUNCHER_BRANDS } ?: LAUNCHER_BRANDS[0]
                getSharedPreferences("launcher", MODE_PRIVATE).edit().putString("brand", brand).apply()
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    // --- biometric key: valid until the phone's fingerprints / faces change ---
    private fun keyAlias(id: String) = "infrasure_bio_$id"

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun createBioKey(id: String): Boolean = try {
        val spec = KeyGenParameterSpec.Builder(keyAlias(id), KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)
            .build()
        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(spec)
            generateKey()
        }
        true
    } catch (e: Exception) {
        false // no biometric enrolled, or no keystore: changes simply go unnoticed
    }

    /** "ok", "changed" (a fingerprint or face was added or removed since the key was made) or "missing". */
    private fun bioKeyState(id: String): String = try {
        val key = keyStore().getKey(keyAlias(id), null) as? SecretKey
        if (key == null) "missing" else {
            try {
                Cipher.getInstance("AES/GCM/NoPadding").init(Cipher.ENCRYPT_MODE, key)
                "ok"
            } catch (e: KeyPermanentlyInvalidatedException) {
                "changed"
            } catch (e: android.security.keystore.UserNotAuthenticatedException) {
                "ok" // usable once the user authenticates: the key is intact
            }
        }
    } catch (e: Exception) {
        "missing"
    }

    private fun deleteBioKey(id: String) {
        try {
            keyStore().deleteEntry(keyAlias(id))
        } catch (e: Exception) {
        }
    }

    // Switching launcher components while in front can restart the app on some phones; in the background it cannot be seen.
    // --- Recents: never the app's content (dues, names), a card in the society's colour instead ---
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(false)
        applyRecentsColor()
    }

    private fun applyRecentsColor() {
        if (Build.VERSION.SDK_INT < 33) return
        val prefs = getSharedPreferences("launcher", MODE_PRIVATE)
        if (!prefs.contains("recents")) return // the theme's colour until the app sends the brand's
        val c = prefs.getInt("recents", 0)
        setTaskDescription(
            ActivityManager.TaskDescription.Builder()
                .setBackgroundColor(c).setStatusBarColor(c).setNavigationBarColor(c).setPrimaryColor(c)
                .build(),
        )
    }

    // Before Android 13 the screenshot can't be turned off: while the app isn't in front it is secure, so Recents
    // shows a blank card (screenshots inside the app still work).
    override fun onPause() {
        super.onPause()
        if (Build.VERSION.SDK_INT < 33) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    override fun onResume() {
        super.onResume()
        if (Build.VERSION.SDK_INT < 33) window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    // True from Home / Recents until the app is back: only then may the launcher icon change.
    private var leaving = false

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        leaving = true
    }

    override fun onStart() {
        super.onStart()
        leaving = false
    }

    override fun onStop() {
        super.onStop()
        // Switching the icon ends this task, and with it any app opened from here: so only when the resident
        // leaves the app (Home, Recents, Back out), never while a UPI app is open to answer a payment.
        if ((!leaving && !isFinishing) || pending != null) return
        leaving = false
        // Nothing saved (new install, or storage cleared): the Infrasure icon.
        val want = getSharedPreferences("launcher", MODE_PRIVATE).getString("brand", null) ?: LAUNCHER_BRANDS[0]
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
            upiLauncher.launch(Intent(Intent.ACTION_VIEW, Uri.parse(uri)).setPackage(pkg))
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("no_app", e.message, null)
        }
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
        /** Activity-alias suffixes in the manifest; the first is the default. */
        private val LAUNCHER_BRANDS = listOf("Infrasure", "GreenMeadows", "Lakeview")
    }
}
