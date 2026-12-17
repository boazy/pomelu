package se.royan.pomelu

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * A bot's message by push (FCM, data only): opened with the phone's key and
 * posted as the bot's message row, the same id and tag Dart's
 * `NotificationPolicy.forMessage` uses, so a later one replaces it. Quiet
 * while the app is on screen, or while Stay connected holds a live socket:
 * the app posts then. With the socket down this posts and tells the app
 * ([PushBridge.shown]), so a message rings once.
 *
 * A question or approval the agent waits on ([PushBridge.Message.prompt])
 * posts under Dart's `NotificationPolicy.requestTag`, so the app's own row
 * for it replaces this one; its tap opens the session it waits in. It posts
 * also while Stay connected holds a socket: the app sees only the sessions
 * it has open. A settle ([PushBridge.Message.settled]) removes the row and
 * is remembered ([SettledPrompts]): FCM may deliver the question after it.
 */
class PushService : FirebaseMessagingService() {

    override fun onNewToken(token: String) = PushBridge.tokenChanged()

    override fun onMessageReceived(message: RemoteMessage) {
        val sealed = message.data["enc"] ?: return
        val opened = PushBridge.open(this, sealed) ?: return
        val notifications = NotificationManagerCompat.from(this)
        if (opened.settled.isNotEmpty()) {
            SettledPrompts.of(this).settle(opened.settled)
            val tag = promptTag(opened.settled)
            notifications.cancel(tag, stableHash(tag))
            return
        }
        if (PushBridge.foreground) return
        val prompt = opened.prompt.isNotEmpty()
        if (prompt && SettledPrompts.of(this).isSettled(opened.prompt)) return
        if (!prompt && ConnectionService.holdsSocket) return
        if (!notifications.areNotificationsEnabled()) return
        ensureChannel()
        val tag = if (prompt) promptTag(opened.prompt) else "message/${opened.bot}"
        val id = stableHash(tag)
        val link = Uri.Builder().scheme("pomelu").authority("chat")
            .appendQueryParameter("profile", opened.bot)
            .apply { if (opened.session.isNotEmpty()) appendQueryParameter("session", opened.session) }
            .build()
        val tap = PendingIntent.getActivity(
            this,
            id,
            Intent(Intent.ACTION_VIEW, link, this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val row = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_notify)
            .setContentTitle(opened.title.ifEmpty { opened.bot })
            .setContentText(opened.body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(opened.body))
            .setCategory(if (prompt) NotificationCompat.CATEGORY_REMINDER else NotificationCompat.CATEGORY_MESSAGE)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(tap)
            .build()
        try {
            notifications.notify(tag, id, row)
            // The app's message check counts replies, not questions.
            if (!prompt) PushBridge.shown(opened.bot)
        } catch (e: SecurityException) {
            Log.w(TAG, "the grant went between the check and the post", e)
        }
    }

    /** Dart makes it with its localized name; this is for a push before that. */
    private fun ensureChannel() {
        val manager = getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                getString(R.string.messages_channel_name),
                NotificationManager.IMPORTANCE_HIGH,
            ),
        )
    }

    companion object {
        private const val TAG = "PushService"

        /** `NotificationChannels.messages` in Dart. */
        private const val CHANNEL_ID = "hermes.messages"

        /** Dart's `NotificationPolicy.requestTag`. */
        fun promptTag(promptId: String) = "request/$promptId"

        /** Dart's `AppNotification.idFor`: the same 31-bit hash, never 0. */
        fun stableHash(text: String): Int {
            var hash = 0L
            for (unit in text) hash = (hash * 31 + unit.code) and 0x7fffffff
            return if (hash == 0L) 1 else hash.toInt()
        }
    }
}
