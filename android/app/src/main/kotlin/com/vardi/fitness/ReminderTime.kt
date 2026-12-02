package com.vardi.fitness

import java.util.Calendar
import java.util.TimeZone

internal object ReminderTime {
    private const val grace = 3L * 60 * 60 * 1_000

    fun trigger(date: String, zone: TimeZone = TimeZone.getDefault()): Long {
        require(date.matches(Regex("[0-9]{4}-[0-9]{2}-[0-9]{2}")))
        val (year, month, day) = date.split("-").map(String::toInt)
        return Calendar.getInstance(zone).apply {
            clear()
            isLenient = false
            set(year, month - 1, day, 9, 0)
            timeInMillis
            add(Calendar.DATE, -1)
        }.timeInMillis
    }

    fun restoreAt(trigger: Long, now: Long): Long? =
        if (trigger >= now - grace) maxOf(trigger, now + 1_000) else null
}
