package dev.like007.opora

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

private val msk: TimeZone = TimeZone.getTimeZone("Europe/Moscow")
private val berlin: TimeZone = TimeZone.getTimeZone("Europe/Berlin")

private fun at(tz: TimeZone, y: Int, mo: Int, d: Int, h: Int, mi: Int): Long =
    Calendar.getInstance(tz).apply {
        clear()
        set(y, mo - 1, d, h, mi, 0)
    }.timeInMillis

private fun weekly(id: String, minute: Int, days: Set<Int>) =
    ReminderSlot(id = id, minuteOfDay = minute, days = days)

class ReminderMathTest {
    @Test
    fun `weekly reminder later today`() {
        val s = weekly("r", 19 * 60, setOf(1, 3, 5))
        val now = at(msk, 2026, 3, 2, 18, 0)
        assertEquals(at(msk, 2026, 3, 2, 19, 0), ReminderMath.nextAt(listOf(s), now, msk))
    }

    @Test
    fun `exact time is not in the future`() {
        val s = weekly("r", 19 * 60, setOf(1, 3, 5))
        val now = at(msk, 2026, 3, 2, 19, 0)
        assertEquals(at(msk, 2026, 3, 4, 19, 0), ReminderMath.nextAt(listOf(s), now, msk))
    }

    @Test
    fun `week wraps from sunday to monday`() {
        val s = weekly("r", 8 * 60, setOf(1))
        val now = at(msk, 2026, 3, 8, 9, 0)
        assertEquals(at(msk, 2026, 3, 9, 8, 0), ReminderMath.nextAt(listOf(s), now, msk))
    }

    @Test
    fun `one-off in the future`() {
        val s = ReminderSlot("r", 10 * 60, on = "2026-3-10")
        val now = at(msk, 2026, 3, 9, 12, 0)
        assertEquals(at(msk, 2026, 3, 10, 10, 0), ReminderMath.nextAt(listOf(s), now, msk))
    }

    @Test
    fun `one-off in the past returns nothing`() {
        val s = ReminderSlot("r", 10 * 60, on = "2026-3-1")
        val now = at(msk, 2026, 3, 2, 9, 0)
        assertNull(ReminderMath.nextAt(listOf(s), now, msk))
    }

    @Test
    fun `earliest slot wins`() {
        val a = weekly("a", 21 * 60, setOf(1, 2, 3, 4, 5, 6, 7))
        val b = weekly("b", 8 * 60, setOf(3))
        // Вторник 22:00: у «a» ближайший срок среда 21:00, у «b» — среда 8:00, побеждает «b».
        val now = at(msk, 2026, 3, 3, 22, 0)
        assertEquals(at(msk, 2026, 3, 4, 8, 0), ReminderMath.nextAt(listOf(a, b), now, msk))
    }

    @Test
    fun `empty days never match and empty list has no next`() {
        val s = weekly("r", 600, emptySet())
        val now = at(msk, 2026, 3, 2, 18, 0)
        assertNull(ReminderMath.nextAt(listOf(s), now, msk))
        assertNull(ReminderMath.nextAt(emptyList(), now, msk))
    }

    @Test
    fun `dst keeps local time`() {
        val s = weekly("r", 8 * 60, setOf(1, 2, 3, 4, 5, 6, 7))
        val now = at(berlin, 2026, 3, 28, 9, 0)
        val next = ReminderMath.nextAt(listOf(s), now, berlin)
        assertEquals(at(berlin, 2026, 3, 29, 8, 0), next)
        val local = Calendar.getInstance(berlin).apply { timeInMillis = next!! }
        assertEquals(8, local.get(Calendar.HOUR_OF_DAY))
    }

    @Test
    fun `fires checks minute, day and done`() {
        val base = at(msk, 2026, 3, 2, 19, 0)
        val now = base + 60_000
        val s = weekly("r", 19 * 60, setOf(1))
        assertTrue(ReminderMath.fires(s, base, now, msk))
        assertFalse(ReminderMath.fires(weekly("r", 18 * 60, setOf(1)), base, now, msk))
        assertFalse(ReminderMath.fires(weekly("r", 19 * 60, setOf(2)), base, now, msk))
        assertFalse(ReminderMath.fires(s.copy(done = "2026-3-2"), base, now, msk))
        assertTrue(ReminderMath.fires(s.copy(done = "2026-3-1"), base, now, msk))
    }

    @Test
    fun `fires checks staleness and quiet period`() {
        val base = at(msk, 2026, 3, 2, 19, 0)
        val s = weekly("r", 19 * 60, setOf(1)).copy(everyMin = 45)
        assertTrue(ReminderMath.fires(s, base, base + 45 * 60_000, msk))
        assertFalse(ReminderMath.fires(s, base, base + 46 * 60_000, msk))
        assertTrue(ReminderMath.fires(s.copy(everyMin = 0), base, base + 10 * 3600_000, msk))
        assertFalse(ReminderMath.fires(s.copy(everyMin = 0, quietUntil = base + 1), base, base, msk))
        assertTrue(ReminderMath.fires(s.copy(everyMin = 0, quietUntil = base), base, base, msk))
    }

    @Test
    fun `fires one-off only on its date`() {
        val s = ReminderSlot("r", 10 * 60, on = "2026-3-10")
        val at10 = at(msk, 2026, 3, 10, 10, 0)
        assertTrue(ReminderMath.fires(s, at10, at10, msk))
        val at11 = at(msk, 2026, 3, 11, 10, 0)
        assertFalse(ReminderMath.fires(s, at11, at11, msk))
        val otherMinute = at(msk, 2026, 3, 10, 10, 1)
        assertFalse(ReminderMath.fires(s, otherMinute, otherMinute, msk))
    }

    @Test
    fun `unfinished workout reminder fires only while the draft can be resumed`() {
        // One-off at 10:30, x = 330 minutes until the draft expires (last mark at 10:00, 6-hour window).
        val base = at(msk, 2026, 3, 2, 10, 30)
        val s = ReminderSlot("@active", minuteOfDay = 10 * 60 + 30, on = "2026-3-2", everyMin = 330)
        assertEquals(base, ReminderMath.nextAt(listOf(s), at(msk, 2026, 3, 2, 10, 0), msk))
        assertTrue(ReminderMath.fires(s, base, base + 60_000, msk))
        // Exactly x minutes late still fires: the draft is resumable until the last second of the window.
        assertTrue(ReminderMath.fires(s, base, base + 330 * 60_000, msk))
        assertFalse(ReminderMath.fires(s, base, base + 331 * 60_000, msk))
        val late = at(msk, 2026, 3, 2, 10, 31)
        assertFalse(ReminderMath.fires(s, late, late, msk))
        assertNull(ReminderMath.nextAt(listOf(s), at(msk, 2026, 3, 2, 10, 30), msk))
    }

    @Test
    fun `recurring from a future date starts on that date`() {
        val s = ReminderSlot("test", 10 * 60, days = (1..7).toSet(), from = "2026-3-10")
        val now = at(msk, 2026, 3, 9, 12, 0)
        assertEquals(at(msk, 2026, 3, 10, 10, 0), ReminderMath.nextAt(listOf(s), now, msk))
    }

    @Test
    fun `recurring from repeats daily and skips a passed time`() {
        val s = ReminderSlot("test", 10 * 60, days = (1..7).toSet(), from = "2026-3-1")
        val exact = at(msk, 2026, 3, 10, 10, 0)
        assertEquals(at(msk, 2026, 3, 11, 10, 0), ReminderMath.nextAt(listOf(s), exact, msk))
        val late = at(msk, 2026, 3, 10, 10, 30)
        assertEquals(at(msk, 2026, 3, 11, 10, 0), ReminderMath.nextAt(listOf(s), late, msk))
        val before = at(msk, 2026, 3, 10, 9, 0)
        assertEquals(exact, ReminderMath.nextAt(listOf(s), before, msk))
    }

    @Test
    fun `recurring from respects weekdays`() {
        // 10 March 2026 is Tuesday; the slot wants Mondays only, so the first Monday after from is 16 March.
        val s = ReminderSlot("test", 10 * 60, days = setOf(1), from = "2026-3-10")
        val now = at(msk, 2026, 3, 9, 12, 0)
        assertEquals(at(msk, 2026, 3, 16, 10, 0), ReminderMath.nextAt(listOf(s), now, msk))
        val empty = s.copy(days = emptySet())
        assertNull(ReminderMath.nextAt(listOf(empty), now, msk))
    }

    @Test
    fun `recurring fires only from the start date and repeats every day`() {
        val s = ReminderSlot("test", 10 * 60, days = (1..7).toSet(), from = "2026-3-10")
        val before = at(msk, 2026, 3, 9, 10, 0)
        assertFalse(ReminderMath.fires(s, before, before + 60_000, msk))
        val first = at(msk, 2026, 3, 10, 10, 0)
        assertTrue(ReminderMath.fires(s, first, first + 60_000, msk))
        assertFalse(ReminderMath.fires(s.copy(done = "2026-3-10"), first, first + 60_000, msk))
        val nextDay = at(msk, 2026, 3, 11, 10, 0)
        assertTrue(ReminderMath.fires(s, nextDay, nextDay + 60_000, msk))
        val wrongMinute = at(msk, 2026, 3, 11, 10, 1)
        assertFalse(ReminderMath.fires(s, wrongMinute, wrongMinute, msk))
    }

    @Test
    fun `recurring from keeps local time across dst`() {
        val s = ReminderSlot("test", 8 * 60, days = (1..7).toSet(), from = "2026-3-28")
        val now = at(berlin, 2026, 3, 27, 9, 0)
        val first = ReminderMath.nextAt(listOf(s), now, berlin)
        assertEquals(at(berlin, 2026, 3, 28, 8, 0), first)
        val second = ReminderMath.nextAt(listOf(s), first!! + 1, berlin)
        assertEquals(at(berlin, 2026, 3, 29, 8, 0), second)
        val local = Calendar.getInstance(berlin).apply { timeInMillis = second!! }
        assertEquals(8, local.get(Calendar.HOUR_OF_DAY))
        val atNextDay = at(berlin, 2026, 3, 29, 8, 0)
        assertTrue(ReminderMath.fires(s, atNextDay, atNextDay + 60_000, berlin))
    }

    @Test
    fun `weekday numbers match Dart`() {
        val monday = Calendar.getInstance(msk).apply { timeInMillis = at(msk, 2026, 3, 2, 12, 0) }
        val sunday = Calendar.getInstance(msk).apply { timeInMillis = at(msk, 2026, 3, 8, 12, 0) }
        assertEquals(1, ReminderMath.weekday(monday))
        assertEquals(7, ReminderMath.weekday(sunday))
    }
}
