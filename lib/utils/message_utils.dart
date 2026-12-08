const Map<String, int> _httpMonths = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

final RegExp _isoTimezoneSuffix = RegExp(
  r'(?:Z|[+-]\d{2}:?\d{2})$',
  caseSensitive: false,
);

final RegExp _rfc1123Regex = RegExp(
  r'^(?:[A-Za-z]{3},\s*)?(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{2}):(\d{2}):(\d{2})(?:\s*(?:GMT|UTC))?$',
  caseSensitive: false,
);

int? parseIntId(dynamic value) {
  if (value is int) return value;
  return int.tryParse(value?.toString() ?? '');
}

/// Parses server or local message timestamps into a UTC [DateTime].
///
/// Naive timestamps (without `Z` or an explicit offset) are interpreted as UTC
/// so SQL/Python timestamps align with locally queued UTC ISO-8601 messages.
DateTime? parseServerDateTime(dynamic raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw.toUtc();

  if (raw is int) {
    final isMillis = raw.abs() >= 1000000000000;
    return DateTime.fromMillisecondsSinceEpoch(
      isMillis ? raw : raw * 1000,
      isUtc: true,
    );
  }

  final text = raw.toString().trim();
  if (text.isEmpty) return null;

  final numeric = int.tryParse(text);
  if (numeric != null) {
    final isMillis = numeric.abs() >= 1000000000000;
    return DateTime.fromMillisecondsSinceEpoch(
      isMillis ? numeric : numeric * 1000,
      isUtc: true,
    );
  }

  final isoParsed = DateTime.tryParse(text);
  if (isoParsed != null) {
    if (_isoTimezoneSuffix.hasMatch(text)) {
      return isoParsed.toUtc();
    }
    return DateTime.utc(
      isoParsed.year,
      isoParsed.month,
      isoParsed.day,
      isoParsed.hour,
      isoParsed.minute,
      isoParsed.second,
      isoParsed.millisecond,
      isoParsed.microsecond,
    );
  }

  final rfcMatch = _rfc1123Regex.firstMatch(text);
  if (rfcMatch != null) {
    final day = int.tryParse(rfcMatch.group(1)!);
    final month = _httpMonths[rfcMatch.group(2)!.toLowerCase()];
    final year = int.tryParse(rfcMatch.group(3)!);
    final hour = int.tryParse(rfcMatch.group(4)!);
    final minute = int.tryParse(rfcMatch.group(5)!);
    final second = int.tryParse(rfcMatch.group(6)!);

    if (day != null &&
        month != null &&
        year != null &&
        hour != null &&
        minute != null &&
        second != null) {
      return DateTime.utc(year, month, day, hour, minute, second);
    }
  }

  return null;
}

/// Normalizes a raw timestamp into canonical UTC ISO-8601 format.
String normalizeTimestampString(dynamic raw, {DateTime? fallback}) {
  final parsed =
      parseServerDateTime(raw) ?? (fallback ?? DateTime.now().toUtc());
  return parsed.toUtc().toIso8601String();
}

/// Compares two chat messages in strict chronological order (oldest first).
int compareMessagesChronologically(
  Map<String, dynamic> first,
  Map<String, dynamic> second,
) {
  final firstTime = parseServerDateTime(first['created_at']);
  final secondTime = parseServerDateTime(second['created_at']);

  if (firstTime != null && secondTime != null) {
    final timeOrder = firstTime.compareTo(secondTime);
    if (timeOrder != 0) return timeOrder;
  } else if (firstTime != null || secondTime != null) {
    return firstTime != null ? -1 : 1;
  } else {
    final rawFirst = first['created_at']?.toString() ?? '';
    final rawSecond = second['created_at']?.toString() ?? '';
    final textOrder = rawFirst.compareTo(rawSecond);
    if (textOrder != 0) return textOrder;
  }

  final firstId = parseIntId(first['id']);
  final secondId = parseIntId(second['id']);
  if (firstId != null && secondId != null && firstId != secondId) {
    if (firstId > 0 && secondId > 0) {
      return firstId.compareTo(secondId);
    }
    if (firstId < 0 && secondId < 0) {
      // Negative local IDs use -microseconds; larger absolute magnitude is newer.
      return secondId.compareTo(firstId);
    }
    return firstId > 0 ? -1 : 1;
  }

  final firstClientId = first['client_message_id']?.toString() ?? '';
  final secondClientId = second['client_message_id']?.toString() ?? '';
  return firstClientId.compareTo(secondClientId);
}

String formatMessageTime(dynamic raw) {
  final parsed = parseServerDateTime(raw)?.toLocal();
  if (parsed == null) return '';
  return '${parsed.hour.toString().padLeft(2, '0')}:'
      '${parsed.minute.toString().padLeft(2, '0')}';
}

String formatMessageDayLabel(DateTime localDate, {DateTime? now}) {
  final reference = (now ?? DateTime.now()).toLocal();
  // Compare date-only components in UTC so 23-hour spring-forward DST days
  // never truncate yesterday's delta to 0 days.
  final targetDay = DateTime.utc(
    localDate.year,
    localDate.month,
    localDate.day,
  );
  final today = DateTime.utc(reference.year, reference.month, reference.day);
  final difference = today.difference(targetDay).inDays;

  if (difference == 0) return 'Today';
  if (difference == 1) return 'Yesterday';

  const months = [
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
  final monthName = months[localDate.month - 1];
  if (localDate.year == reference.year) {
    return '$monthName ${localDate.day}';
  }
  return '$monthName ${localDate.day}, ${localDate.year}';
}
