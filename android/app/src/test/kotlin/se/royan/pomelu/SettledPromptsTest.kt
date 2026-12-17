package se.royan.pomelu

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SettledPromptsTest {

    private class MemoryStore : SettledPrompts.Store {
        var value: String? = null
        override fun read() = value
        override fun write(value: String) {
            this.value = value
        }
    }

    private var clock = 1_000_000L
    private val store = MemoryStore()
    private fun prompts() = SettledPrompts(store) { clock }

    @Test
    fun `a question delivered after its settle is dropped, also after the process died`() {
        prompts().settle("apr-1")
        // A new process: the same store, a new instance.
        val restarted = prompts()
        assertTrue(restarted.isSettled("apr-1"))
        assertFalse(restarted.isSettled("apr-2"))
    }

    @Test
    fun `a settle counts until FCM would have dropped the question`() {
        prompts().settle("clr-1")
        clock += 24L * 60 * 60 * 1000
        assertTrue(prompts().isSettled("clr-1"))
        clock += SettledPrompts.KEEP_MS
        assertFalse(prompts().isSettled("clr-1"))
    }

    @Test
    fun `old settles go, and the newest are kept up to the cap`() {
        val p = prompts()
        p.settle("old")
        clock += SettledPrompts.KEEP_MS + 1
        p.settle("new")
        assertFalse(store.value!!.contains("old"))
        for (i in 0 until SettledPrompts.MAX + 5) {
            clock += 1
            p.settle("p$i")
        }
        assertTrue(store.value!!.lines().size == SettledPrompts.MAX)
        assertFalse(p.isSettled("p0"))
        assertTrue(p.isSettled("p${SettledPrompts.MAX + 4}"))
    }

    @Test
    fun `a garbled store is read as empty`() {
        store.value = "x\nnot-a-time apr-1\n\n42"
        assertFalse(prompts().isSettled("apr-1"))
        prompts().settle("apr-1")
        assertTrue(prompts().isSettled("apr-1"))
    }
}
