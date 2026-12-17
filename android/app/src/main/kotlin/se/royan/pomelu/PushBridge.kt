package se.royan.pomelu

import android.content.Context
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import org.json.JSONObject

/**
 * Push through Google (FCM) for the Pomelu Hermes plugin. Dart's
 * `ChannelPushBridge`: `register {newKey}` gives `{platform, token, key,
 * sandbox}` (null without the Firebase config or Play services), and the
 * events send `{type: token}` when FCM renews the token and `{type: shown,
 * bot}` when [PushService] has posted a bot's message. The key is this
 * phone's own (AES-256): the plugin seals each message with it, and only
 * [open] reads it. It is stored sealed by a non-exportable Android Keystore
 * key, as the sign-in is. A tap opens the bot's chat link, as any deep
 * link, so `launchBot` is always null here.
 */
object PushBridge {
    private const val TAG = "PushBridge"
    private const val PREFS = "pomelu.push"
    private const val SEALED_KEY = "sealedKey"
    private const val KEYSTORE = "AndroidKeyStore"
    private const val WRAP_ALIAS = "pomelu.push.key"
    private const val AES_GCM = "AES/GCM/NoPadding"
    private val main = Handler(Looper.getMainLooper())

    /** The app is on screen: it shows what comes itself. */
    @Volatile
    var foreground = false

    private var sink: EventChannel.EventSink? = null

    /** A build with the Firebase config. */
    private val configured: Boolean
        get() = BuildConfig.FIREBASE_APP_ID.isNotEmpty()

    /** Firebase up, for the app and for a process FCM starts to deliver. */
    fun start(context: Context) {
        if (!configured || FirebaseApp.getApps(context).isNotEmpty()) return
        val options = FirebaseOptions.Builder()
            .setApplicationId(BuildConfig.FIREBASE_APP_ID)
            .setApiKey(BuildConfig.FIREBASE_API_KEY)
            .setProjectId(BuildConfig.FIREBASE_PROJECT_ID)
            .setGcmSenderId(BuildConfig.FIREBASE_SENDER_ID)
            .build()
        FirebaseApp.initializeApp(context, options)
    }

    fun handler(context: Context) = MethodChannel.MethodCallHandler { call, result ->
        when (call.method) {
            "register" -> register(context, call.argument<Boolean>("newKey") == true, result)
            "launchBot" -> result.success(null)
            // Dart's `cancel` already removes the row: same id and tag.
            "clear" -> result.success(null)
            else -> result.notImplemented()
        }
    }

    val events = object : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            sink = events
        }

        override fun onCancel(arguments: Any?) {
            sink = null
        }
    }

    fun tokenChanged() {
        main.post { sink?.success(mapOf("type" to "token")) }
    }

    /** A running app must not ring for the same message again. */
    fun shown(bot: String) {
        main.post { sink?.success(mapOf("type" to "shown", "bot" to bot)) }
    }

    private fun register(context: Context, newKey: Boolean, result: MethodChannel.Result) {
        if (!configured) return result.success(null)
        try {
            start(context)
            val key = key(context, newKey)
            // Off until the user has push: no token for an app that never asked.
            FirebaseMessaging.getInstance().isAutoInitEnabled = true
            FirebaseMessaging.getInstance().token.addOnCompleteListener { task ->
                // `result` throws on a failed task, here outside the try.
                val token = if (task.isSuccessful) task.result else null
                if (token == null) {
                    Log.w(TAG, "no FCM token", task.exception)
                    result.success(null)
                } else {
                    result.success(
                        mapOf("platform" to "android", "token" to token, "key" to key, "sandbox" to false),
                    )
                }
            }
        } catch (e: Exception) {
            // No Play services, Firebase refused the config, or the Keystore failed.
            Log.w(TAG, "push unavailable", e)
            result.success(null)
        }
    }

    /** This phone's key (base64), made once, or anew for another account. */
    @Synchronized
    private fun key(context: Context, renew: Boolean): String {
        val raw = stored(context)?.takeUnless { renew }
            ?: ByteArray(32).also {
                SecureRandom().nextBytes(it)
                prefs(context).edit().putString(SEALED_KEY, seal(it)).apply()
            }
        try {
            return Base64.encodeToString(raw, Base64.NO_WRAP)
        } finally {
            raw.fill(0)
        }
    }

    /** The key, opened with the Keystore key; null when none is stored or it cannot be opened. */
    @Synchronized
    private fun stored(context: Context): ByteArray? {
        val sealed = prefs(context).getString(SEALED_KEY, null) ?: return null
        return try {
            val raw = Base64.decode(sealed, Base64.NO_WRAP)
            val cipher = Cipher.getInstance(AES_GCM)
            cipher.init(Cipher.DECRYPT_MODE, wrapKey(), GCMParameterSpec(128, raw, 0, 12))
            cipher.doFinal(raw, 12, raw.size - 12)
        } catch (e: Exception) {
            // The Keystore key is gone (credentials cleared) or the entry is damaged:
            // the next registration makes a new key.
            Log.w(TAG, "push key not opened", e)
            null
        }
    }

    /** `iv(12) || ciphertext || tag(16)`, base64, under the Keystore key. */
    private fun seal(raw: ByteArray): String {
        val cipher = Cipher.getInstance(AES_GCM)
        cipher.init(Cipher.ENCRYPT_MODE, wrapKey()) // the Keystore picks the IV
        return Base64.encodeToString(cipher.iv + cipher.doFinal(raw), Base64.NO_WRAP)
    }

    /**
     * AES-256 in the Android Keystore, which never hands it out. No user
     * authentication: a push must open while the phone is locked.
     */
    private fun wrapKey(): SecretKey {
        val store = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (store.getKey(WRAP_ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(WRAP_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /**
     * A message the plugin sealed: `{bot, title, body}`, a prompt's also
     * `{prompt, session?}`, or a prompt's end `{bot, settled}`; null when
     * this key cannot open it.
     */
    fun open(context: Context, sealed: String): Message? {
        val key = stored(context) ?: return null
        return try {
            val raw = Base64.decode(sealed, Base64.DEFAULT)
            val cipher = Cipher.getInstance(AES_GCM)
            cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, raw, 0, 12))
            val json = JSONObject(String(cipher.doFinal(raw, 12, raw.size - 12), Charsets.UTF_8))
            Message(
                json.getString("bot"),
                json.optString("title"),
                json.optString("body"),
                prompt = json.optString("prompt"),
                session = json.optString("session"),
                settled = json.optString("settled"),
            )
        } catch (e: Exception) {
            // Sealed for an old key (another account), or not ours.
            Log.w(TAG, "push not opened", e)
            null
        } finally {
            key.fill(0)
        }
    }

    data class Message(
        val bot: String,
        val title: String,
        val body: String,
        /** The question or approval this rings for; empty for a reply. */
        val prompt: String = "",
        /** The session it waits in; empty for the Bot Chat. */
        val session: String = "",
        /** A prompt that is no longer open: its row goes. */
        val settled: String = "",
    )
}
