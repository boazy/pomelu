package se.royan.pomelu

import android.content.Context

/**
 * Prompts whose settle push arrived, kept so that their question push, if
 * FCM delivers it later, posts nothing. FCM does not keep the order of
 * delivery, so a question can arrive after its settle and would bring the
 * row back. A settle is kept for [KEEP_MS], longer than the relay's message
 * expiry (24 h), after which FCM drops the question anyway; at most [MAX]
 * are kept. Persisted, so a settle still counts after the process dies.
 */
class SettledPrompts(private val store: Store, private val now: () -> Long = System::currentTimeMillis) {

    /** Where the list lives: one string. */
    interface Store {
        fun read(): String?
        fun write(value: String)
    }

    /** Records that [promptId] is no longer open. */
    @Synchronized
    fun settle(promptId: String) {
        if (promptId.isEmpty()) return
        val kept = live().filterKeys { it != promptId }.toMutableMap()
        kept[promptId] = now()
        val newest = kept.entries.sortedByDescending { it.value }.take(MAX)
        store.write(newest.joinToString("\n") { "${it.value} ${it.key}" })
    }

    /** Whether a settle for [promptId] arrived within [KEEP_MS]. */
    @Synchronized
    fun isSettled(promptId: String): Boolean = promptId in live()

    private fun live(): Map<String, Long> {
        val oldest = now() - KEEP_MS
        val entries = mutableMapOf<String, Long>()
        for (line in store.read().orEmpty().lineSequence()) {
            val space = line.indexOf(' ')
            if (space <= 0) continue
            val at = line.substring(0, space).toLongOrNull() ?: continue
            if (at >= oldest) entries[line.substring(space + 1)] = at
        }
        return entries
    }

    companion object {
        const val KEEP_MS = 48L * 60 * 60 * 1000
        const val MAX = 200

        private const val PREFS = "pomelu.prompts"
        private const val KEY = "settled"

        fun of(context: Context): SettledPrompts {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            return SettledPrompts(
                object : Store {
                    override fun read() = prefs.getString(KEY, null)
                    // commit: the process may end right after this push.
                    override fun write(value: String) {
                        prefs.edit().putString(KEY, value).commit()
                    }
                },
            )
        }
    }
}
