package com.vardi.fitness

import java.time.Instant
import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ReminderTimeTest {
    @Test fun reminderUsesPreviousCivilDayAcrossTimeZones() {
        val date = "2026-03-09"
        assertEquals(Instant.parse("2026-03-08T03:30:00Z").toEpochMilli(),
            ReminderTime.trigger(date, TimeZone.getTimeZone("Asia/Kolkata")))
        assertEquals(Instant.parse("2026-03-08T13:00:00Z").toEpochMilli(),
            ReminderTime.trigger(date, TimeZone.getTimeZone("America/New_York")))
    }

    @Test fun restoreRetainsUpcomingAndRecentlyMissedAlarms() {
        val now = 60_000_000L
        assertEquals(now + 60_000L, ReminderTime.restoreAt(now + 60_000L, now))
        assertEquals(now + 1_000L, ReminderTime.restoreAt(now - 60_000L, now))
        assertNull(ReminderTime.restoreAt(now - 12_000_000L, now))
    }

    @Test(expected = IllegalArgumentException::class)
    fun invalidDatesAreRejected() {
        ReminderTime.trigger("2026-02-31", TimeZone.getTimeZone("UTC"))
    }
}
