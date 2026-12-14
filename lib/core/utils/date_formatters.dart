/// Lightweight, deterministic date/time formatters with zero locale package drift.
abstract final class DateFormatters {
  static const List<String> _weekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> _months = [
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

  static String formatTime12h(DateTime local) {
    final hour24 = local.hour;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    return '$hour12:$minute $period';
  }

  static String formatDayAndTime(DateTime local, DateTime nowLocal) {
    if (isSameCalendarDay(local, nowLocal)) {
      return 'Today, ${formatTime12h(local)}';
    }
    final tomorrow = DateTime(nowLocal.year, nowLocal.month, nowLocal.day + 1);
    if (isSameCalendarDay(local, tomorrow)) {
      return 'Tomorrow, ${formatTime12h(local)}';
    }
    final weekday = _weekdays[local.weekday - 1];
    final daysAway = DateTime(local.year, local.month, local.day)
        .difference(DateTime(nowLocal.year, nowLocal.month, nowLocal.day))
        .inDays;
    if (daysAway > 1 && daysAway < 7) {
      return '$weekday, ${formatTime12h(local)}';
    }
    final month = _months[local.month - 1];
    return '$weekday, $month ${local.day} · ${formatTime12h(local)}';
  }

  static String formatCompactDue(DateTime local, DateTime nowLocal) {
    final diff = local.difference(nowLocal);
    if (diff.isNegative) {
      final overdue = nowLocal.difference(local);
      if (overdue.inMinutes < 60) {
        final mins = overdue.inMinutes < 1 ? 1 : overdue.inMinutes;
        return 'Overdue ${mins}m';
      }
      if (overdue.inHours < 24) {
        return 'Overdue ${overdue.inHours}h';
      }
      return 'Overdue ${overdue.inDays}d';
    }

    if (diff.inMinutes < 60) {
      final mins = diff.inMinutes < 1 ? 1 : diff.inMinutes;
      return 'Due in ${mins}m';
    }
    if (diff.inHours < 6) {
      final hours = diff.inHours;
      final remMins = diff.inMinutes % 60;
      return remMins == 0
          ? 'Due in ${hours}h'
          : 'Due in ${hours}h ${remMins}m';
    }
    return formatDayAndTime(local, nowLocal);
  }

  static String formatDurationMinutes(int minutes) {
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final rem = minutes % 60;
    return rem == 0 ? '${hours}h' : '${hours}h ${rem}m';
  }

  static bool isSameCalendarDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}
