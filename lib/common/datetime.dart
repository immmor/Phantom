import 'package:fl_clash/common/app_localizations.dart';

/// 解析服务端下发的 UTC 时间字符串（形如 `2026-12-09 12:00:00`，无时区标识）。
/// [DateTime.tryParse] 会把无时区字符串当本地时间解析，导致东八区显示早 8 小时。
DateTime? parseServerDate(String? value) {
  if (value == null || value.isEmpty) return null;
  var text = value.trim();
  if (!text.contains('T')) {
    text = text.replaceFirst(' ', 'T');
  }
  if (!text.endsWith('Z') && !RegExp(r'[+-]\d{2}:\d{2}$').hasMatch(text)) {
    text = '${text}Z';
  }
  return DateTime.tryParse(text)?.toLocal();
}

extension DateTimeExtension on DateTime {
  bool get isBeforeNow {
    return isBefore(DateTime.now());
  }

  bool isBeforeSecure(DateTime? dateTime) {
    if (dateTime == null) {
      return false;
    }
    return true;
  }

  String get lastUpdateTimeDesc {
    final currentDateTime = DateTime.now();
    final difference = currentDateTime.difference(this);
    final days = difference.inDays;
    if (days >= 365) {
      final years = (days / 365).floor();
      return appLocalizations.yearsAgo(years);
    }
    if (days >= 30) {
      final months = (days / 30).floor();
      return appLocalizations.monthsAgo(months);
    }
    if (days >= 1) {
      return appLocalizations.daysAgo(days);
    }
    final hours = difference.inHours;
    if (hours >= 1) {
      return appLocalizations.hoursAgo(hours);
    }
    final minutes = difference.inMinutes;
    if (minutes >= 1) {
      return appLocalizations.minutesAgo(minutes);
    }
    return appLocalizations.justNow;
  }

  String get show {
    return toString().substring(0, 10);
  }

  String get showFull {
    return toString().substring(0, 19);
  }

  String get showTime {
    return toString().substring(10, 19);
  }
}
