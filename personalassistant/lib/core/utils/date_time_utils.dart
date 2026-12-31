import 'package:flutter/material.dart' show TimeOfDay, DayPeriod;

/// Date and time utilities for Personal Assistant - Kutty.
///
/// Responsibilities:
/// - Current date and time helpers
/// - Date and time formatting
/// - Greeting based on local time
/// - Date comparison
/// - Alarm and reminder date calculations
/// - Duration formatting
/// - Time parsing and validation
/// - Relative date labels
///
/// This utility uses Flutter's TimeOfDay value type and works offline.

abstract final class DateTimeUtils {
  DateTimeUtils._();

  // ---------------------------------------------------------------------------
  // CURRENT DATE AND TIME
  // ---------------------------------------------------------------------------

  /// Returns the current local date and time.
  static DateTime now() => DateTime.now();

  /// Returns today's date at midnight.
  static DateTime today() {
    final DateTime current = now();
    return DateTime(current.year, current.month, current.day);
  }

  /// Returns tomorrow's date at midnight.
  static DateTime tomorrow() => today().add(const Duration(days: 1));

  /// Returns yesterday's date at midnight.
  static DateTime yesterday() => today().subtract(const Duration(days: 1));

  /// Returns the beginning of a given date.
  static DateTime startOfDay(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  /// Returns the final representable millisecond of a given date.
  static DateTime endOfDay(DateTime date) {
    return DateTime(
      date.year,
      date.month,
      date.day,
      23,
      59,
      59,
      999,
    );
  }

  /// Returns the beginning of the current month.
  static DateTime startOfMonth([DateTime? date]) {
    final DateTime value = date ?? now();
    return DateTime(value.year, value.month);
  }

  /// Returns the beginning of the next month.
  static DateTime startOfNextMonth([DateTime? date]) {
    final DateTime value = date ?? now();
    return DateTime(value.year, value.month + 1);
  }

  // ---------------------------------------------------------------------------
  // DATE AND TIME COMPARISON
  // ---------------------------------------------------------------------------

  /// Checks whether two dates fall on the same calendar day.
  static bool isSameDay(DateTime first, DateTime second) {
    return first.year == second.year &&
        first.month == second.month &&
        first.day == second.day;
  }

  /// Checks whether the supplied date is today.
  static bool isToday(DateTime date) {
    return isSameDay(date, now());
  }

  /// Checks whether the supplied date is tomorrow.
  static bool isTomorrow(DateTime date) {
    return isSameDay(date, tomorrow());
  }

  /// Checks whether the supplied date is yesterday.
  static bool isYesterday(DateTime date) {
    return isSameDay(date, yesterday());
  }

  /// Checks whether a date is before today.
  static bool isPastDate(DateTime date) {
    return startOfDay(date).isBefore(today());
  }

  /// Checks whether a date is after today.
  static bool isFutureDate(DateTime date) {
    return startOfDay(date).isAfter(today());
  }

  /// Checks whether a date and time have already passed.
  static bool isPastDateTime(DateTime dateTime) {
    return dateTime.isBefore(now());
  }

  /// Checks whether a date and time are in the future.
  static bool isFutureDateTime(DateTime dateTime) {
    return dateTime.isAfter(now());
  }

  /// Checks whether two date-times represent the same calendar month.
  static bool isSameMonth(DateTime first, DateTime second) {
    return first.year == second.year && first.month == second.month;
  }

  /// Checks whether two date-times represent the same calendar year.
  static bool isSameYear(DateTime first, DateTime second) {
    return first.year == second.year;
  }

  // ---------------------------------------------------------------------------
  // GREETINGS
  // ---------------------------------------------------------------------------

  /// Returns a greeting based on the current local time.
  ///
  /// 05:00 - 11:59 : Good morning
  /// 12:00 - 16:59 : Good afternoon
  /// 17:00 - 20:59 : Good evening
  /// 21:00 - 04:59 : Good night
  static String getGreeting([DateTime? dateTime]) {
    final DateTime value = dateTime ?? now();
    final int hour = value.hour;

    if (hour >= 5 && hour < 12) {
      return 'Good morning';
    }

    if (hour >= 12 && hour < 17) {
      return 'Good afternoon';
    }

    if (hour >= 17 && hour < 21) {
      return 'Good evening';
    }

    return 'Good night';
  }

  /// Returns a greeting followed by the user's name.
  static String getPersonalizedGreeting(
      String userName, {
        DateTime? dateTime,
      }) {
    final String greeting = getGreeting(dateTime);
    final String name = userName.trim();

    if (name.isEmpty) {
      return '$greeting!';
    }

    return '$greeting, $name!';
  }

  // ---------------------------------------------------------------------------
  // DATE FORMATTING
  // ---------------------------------------------------------------------------

  static const List<String> _shortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static const List<String> _fullMonths = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _shortWeekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> _fullWeekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static String _twoDigits(int value) {
    return value.toString().padLeft(2, '0');
  }

  /// Formats date as DD/MM/YYYY.
  static String formatDate(DateTime date) {
    return '${_twoDigits(date.day)}/'
        '${_twoDigits(date.month)}/'
        '${date.year}';
  }

  /// Formats date as YYYY-MM-DD.
  ///
  /// Useful for database date keys.
  static String formatDateForDatabase(DateTime date) {
    return '${date.year}-'
        '${_twoDigits(date.month)}-'
        '${_twoDigits(date.day)}';
  }

  /// Formats date as DD MMM YYYY.
  static String formatShortDate(DateTime date) {
    return '${_twoDigits(date.day)} '
        '${_shortMonths[date.month - 1]} '
        '${date.year}';
  }

  /// Formats date as DD Month YYYY.
  static String formatLongDate(DateTime date) {
    return '${date.day} '
        '${_fullMonths[date.month - 1]} '
        '${date.year}';
  }

  /// Formats weekday and date.
  static String formatWeekdayDate(DateTime date) {
    return '${_fullWeekdays[date.weekday - 1]}, '
        '${formatShortDate(date)}';
  }

  /// Returns the short weekday name.
  static String getShortWeekday(DateTime date) {
    return _shortWeekdays[date.weekday - 1];
  }

  /// Returns the full weekday name.
  static String getFullWeekday(DateTime date) {
    return _fullWeekdays[date.weekday - 1];
  }

  /// Returns the full month name.
  static String getMonthName(DateTime date) {
    return _fullMonths[date.month - 1];
  }

  /// Returns the short month name.
  static String getShortMonthName(DateTime date) {
    return _shortMonths[date.month - 1];
  }

  // ---------------------------------------------------------------------------
  // TIME FORMATTING
  // ---------------------------------------------------------------------------

  /// Formats time in 24-hour format (HH:mm).
  static String formatTime24Hour(DateTime dateTime) {
    return '${_twoDigits(dateTime.hour)}:'
        '${_twoDigits(dateTime.minute)}';
  }

  /// Formats time in 12-hour format (hh:mm AM/PM).
  static String formatTime12Hour(DateTime dateTime) {
    final int hour = dateTime.hour % 12 == 0
        ? 12
        : dateTime.hour % 12;

    final String period = dateTime.hour < 12 ? 'AM' : 'PM';

    return '${_twoDigits(hour)}:'
        '${_twoDigits(dateTime.minute)} '
        '$period';
  }

  /// Formats a date and time together.
  static String formatDateTime(
      DateTime dateTime, {
        bool use24HourFormat = false,
      }) {
    final String formattedTime = use24HourFormat
        ? formatTime24Hour(dateTime)
        : formatTime12Hour(dateTime);

    return '${formatShortDate(dateTime)}, $formattedTime';
  }

  /// Formats a date and time for a history entry.
  static String formatHistoryDateTime(
      DateTime dateTime, {
        bool use24HourFormat = false,
      }) {
    if (isToday(dateTime)) {
      final String time = use24HourFormat
          ? formatTime24Hour(dateTime)
          : formatTime12Hour(dateTime);

      return 'Today, $time';
    }

    if (isYesterday(dateTime)) {
      final String time = use24HourFormat
          ? formatTime24Hour(dateTime)
          : formatTime12Hour(dateTime);

      return 'Yesterday, $time';
    }

    return formatDateTime(
      dateTime,
      use24HourFormat: use24HourFormat,
    );
  }

  // ---------------------------------------------------------------------------
  // RELATIVE DATE LABELS
  // ---------------------------------------------------------------------------

  /// Returns Today, Tomorrow, Yesterday or a formatted date.
  static String getRelativeDateLabel(DateTime date) {
    if (isToday(date)) {
      return 'Today';
    }

    if (isTomorrow(date)) {
      return 'Tomorrow';
    }

    if (isYesterday(date)) {
      return 'Yesterday';
    }

    return formatShortDate(date);
  }

  /// Returns a readable relative time.
  ///
  /// Examples:
  /// - Just now
  /// - 5 minutes ago
  /// - In 2 hours
  /// - Yesterday
  static String getRelativeTime(DateTime dateTime) {
    final Duration difference = dateTime.difference(now());
    final Duration absoluteDifference = difference.abs();

    if (absoluteDifference.inSeconds < 60) {
      return 'Just now';
    }

    if (absoluteDifference.inMinutes < 60) {
      final int minutes = absoluteDifference.inMinutes;
      return difference.isNegative
          ? '$minutes minute${minutes == 1 ? '' : 's'} ago'
          : 'In $minutes minute${minutes == 1 ? '' : 's'}';
    }

    if (absoluteDifference.inHours < 24) {
      final int hours = absoluteDifference.inHours;
      return difference.isNegative
          ? '$hours hour${hours == 1 ? '' : 's'} ago'
          : 'In $hours hour${hours == 1 ? '' : 's'}';
    }

    if (isYesterday(dateTime)) {
      return 'Yesterday';
    }

    if (isTomorrow(dateTime)) {
      return 'Tomorrow';
    }

    final int days = absoluteDifference.inDays;

    return difference.isNegative
        ? '$days day${days == 1 ? '' : 's'} ago'
        : 'In $days day${days == 1 ? '' : 's'}';
  }

  // ---------------------------------------------------------------------------
  // DURATION FORMATTING
  // ---------------------------------------------------------------------------

  /// Formats a duration as HH:mm:ss.
  static String formatDuration(Duration duration) {
    final int totalSeconds = duration.inSeconds.abs();

    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;
    final int seconds = totalSeconds % 60;

    final String formatted =
        '${_twoDigits(hours)}:'
        '${_twoDigits(minutes)}:'
        '${_twoDigits(seconds)}';

    return duration.isNegative ? '-$formatted' : formatted;
  }

  /// Formats a duration as mm:ss when below one hour,
  /// otherwise HH:mm:ss.
  static String formatTimerDuration(Duration duration) {
    final int totalSeconds = duration.inSeconds.abs();

    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;
    final int seconds = totalSeconds % 60;

    if (hours > 0) {
      return '${_twoDigits(hours)}:'
          '${_twoDigits(minutes)}:'
          '${_twoDigits(seconds)}';
    }

    return '${_twoDigits(minutes)}:'
        '${_twoDigits(seconds)}';
  }

  /// Returns a human-readable duration.
  static String formatReadableDuration(Duration duration) {
    final int totalSeconds = duration.inSeconds.abs();

    if (totalSeconds < 60) {
      return '$totalSeconds second${totalSeconds == 1 ? '' : 's'}';
    }

    if (totalSeconds < 3600) {
      final int minutes = totalSeconds ~/ 60;
      final int seconds = totalSeconds % 60;

      if (seconds == 0) {
        return '$minutes minute${minutes == 1 ? '' : 's'}';
      }

      return '$minutes minute${minutes == 1 ? '' : 's'} '
          '$seconds second${seconds == 1 ? '' : 's'}';
    }

    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;

    if (minutes == 0) {
      return '$hours hour${hours == 1 ? '' : 's'}';
    }

    return '$hours hour${hours == 1 ? '' : 's'} '
        '$minutes minute${minutes == 1 ? '' : 's'}';
  }

  // ---------------------------------------------------------------------------
  // ALARM HELPERS
  // ---------------------------------------------------------------------------

  /// Creates the next occurrence of a daily alarm.
  ///
  /// If today's alarm time has already passed, returns tomorrow's occurrence.
  static DateTime getNextAlarmTime({
    required int hour,
    required int minute,
    DateTime? from,
  }) {
    if (!_isValidTime(hour, minute)) {
      throw ArgumentError('Invalid alarm time.');
    }

    final DateTime current = from ?? now();

    DateTime alarm = DateTime(
      current.year,
      current.month,
      current.day,
      hour,
      minute,
    );

    if (!alarm.isAfter(current)) {
      alarm = alarm.add(const Duration(days: 1));
    }

    return alarm;
  }

  /// Creates an alarm occurrence on a specified date.
  static DateTime createDateTime({
    required DateTime date,
    required int hour,
    required int minute,
  }) {
    if (!_isValidTime(hour, minute)) {
      throw ArgumentError('Invalid time.');
    }

    return DateTime(
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    );
  }

  /// Creates a reminder date from a number of days from today.
  static DateTime addDays(int days, {DateTime? from}) {
    return (from ?? now()).add(Duration(days: days));
  }

  /// Creates a date by adding months while keeping the day within
  /// the destination month's valid range.
  static DateTime addMonths(int months, {DateTime? from}) {
    final DateTime current = from ?? now();

    final DateTime firstOfTargetMonth = DateTime(
      current.year,
      current.month + months,
      1,
    );

    final int lastDay = DateTime(
      firstOfTargetMonth.year,
      firstOfTargetMonth.month + 1,
      0,
    ).day;

    final int targetDay =
    current.day > lastDay ? lastDay : current.day;

    return DateTime(
      firstOfTargetMonth.year,
      firstOfTargetMonth.month,
      targetDay,
      current.hour,
      current.minute,
      current.second,
      current.millisecond,
      current.microsecond,
    );
  }

  // ---------------------------------------------------------------------------
  // TIME PARSING AND VALIDATION
  // ---------------------------------------------------------------------------

  /// Validates a 24-hour clock time.
  static bool _isValidTime(int hour, int minute) {
    return hour >= 0 &&
        hour <= 23 &&
        minute >= 0 &&
        minute <= 59;
  }

  /// Parses common 12-hour or 24-hour time formats.
  ///
  /// Supported:
  /// - 06:30
  /// - 18:30
  /// - 6:30 AM
  /// - 6:30 PM
  /// - 6 AM
  /// - 6 PM
  ///
  /// Returns null when parsing fails.
  static TimeOfDay? parseTime(String input) {
    final String value = input.trim().toUpperCase();

    if (value.isEmpty) {
      return null;
    }

    final RegExpMatch? match = RegExp(
      r'^(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?$',
    ).firstMatch(value);

    if (match == null) {
      return null;
    }

    int hour = int.parse(match.group(1)!);
    final int minute = int.tryParse(match.group(2) ?? '0') ?? 0;
    final String? period = match.group(3);

    if (minute < 0 || minute > 59) {
      return null;
    }

    if (period != null) {
      if (hour < 1 || hour > 12) {
        return null;
      }

      if (period == 'AM') {
        hour = hour == 12 ? 0 : hour;
      } else {
        hour = hour == 12 ? 12 : hour + 12;
      }
    } else if (hour < 0 || hour > 23) {
      return null;
    }

    return TimeOfDay(hour: hour, minute: minute);
  }

  /// Converts a TimeOfDay into a DateTime on the supplied date.
  static DateTime timeOfDayToDateTime(
      TimeOfDay time, {
        DateTime? date,
      }) {
    final DateTime base = date ?? now();

    return DateTime(
      base.year,
      base.month,
      base.day,
      time.hour,
      time.minute,
    );
  }

  /// Converts a TimeOfDay to 24-hour HH:mm.
  static String timeOfDayTo24Hour(TimeOfDay time) {
    return '${_twoDigits(time.hour)}:'
        '${_twoDigits(time.minute)}';
  }

  /// Converts a TimeOfDay to 12-hour hh:mm AM/PM.
  static String timeOfDayTo12Hour(TimeOfDay time) {
    final int hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final String period = time.period == DayPeriod.am ? 'AM' : 'PM';

    return '${_twoDigits(hour)}:'
        '${_twoDigits(time.minute)} '
        '$period';
  }

  // ---------------------------------------------------------------------------
  // DATE RANGE HELPERS
  // ---------------------------------------------------------------------------

  /// Returns the number of calendar days between two dates.
  ///
  /// The result is positive when [second] is later than [first].
  static int calendarDaysBetween(DateTime first, DateTime second) {
    final DateTime firstDate = DateTime(
      first.year,
      first.month,
      first.day,
    );

    final DateTime secondDate = DateTime(
      second.year,
      second.month,
      second.day,
    );

    return secondDate.difference(firstDate).inDays;
  }

  /// Checks whether a date is inside an inclusive date range.
  static bool isWithinDateRange({
    required DateTime date,
    required DateTime start,
    required DateTime end,
  }) {
    final DateTime value = startOfDay(date);
    final DateTime rangeStart = startOfDay(start);
    final DateTime rangeEnd = startOfDay(end);

    if (rangeEnd.isBefore(rangeStart)) {
      return false;
    }

    return !value.isBefore(rangeStart) &&
        !value.isAfter(rangeEnd);
  }

  /// Returns the number of days in a month.
  static int daysInMonth(int year, int month) {
    if (month < 1 || month > 12) {
      throw ArgumentError.value(month, 'month', 'Must be between 1 and 12.');
    }

    return DateTime(year, month + 1, 0).day;
  }

  /// Checks whether the given year is a leap year.
  static bool isLeapYear(int year) {
    return year % 400 == 0 || (year % 4 == 0 && year % 100 != 0);
  }

  // ---------------------------------------------------------------------------
  // DATABASE HELPERS
  // ---------------------------------------------------------------------------

  /// Converts a DateTime into a local ISO-8601 string for local storage.
  ///
  /// This preserves the local offset in the resulting string.
  static String toDatabaseDateTime(DateTime dateTime) {
    return dateTime.toIso8601String();
  }

  /// Parses a stored ISO-8601 date-time.
  ///
  /// Returns null if the stored value is invalid.
  static DateTime? fromDatabaseDateTime(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }

    return DateTime.tryParse(value.trim());
  }

  /// Returns a local DateTime from a UTC timestamp.
  static DateTime fromUtcTimestamp(DateTime utcDateTime) {
    return utcDateTime.toLocal();
  }

  /// Converts a local DateTime to UTC before storing or transmitting it.
  static DateTime toUtc(DateTime localDateTime) {
    return localDateTime.toUtc();
  }
}