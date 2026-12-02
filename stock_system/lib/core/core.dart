import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Central error type for the app.
class AppError implements Exception {
  final String message;
  final String? prefix;
  final dynamic cause;

  AppError(this.message, {this.prefix, this.cause});

  @override
  String toString() => prefix != null ? '$prefix: $message' : message;
}

/// Convenience wrapper for error context.
class Errors {
  static AppError wrap(dynamic error, [String? prefix]) {
    final msg = error.toString();
    return AppError(msg, prefix: prefix ?? 'Error');
  }
}

/// Application-wide logging helper.
class AppLogger {
  static void debug(dynamic message, {String? tag}) {
    debugPrint('[${tag ?? 'App'}] $message');
  }

  static void error(dynamic message, {String? tag, Object? error, StackTrace? stackTrace}) {
    final s = stackTrace ?? StackTrace.current;
    debugPrint('[${tag ?? 'Error'}] $message\n$error\n$s');
  }

  static void warning(dynamic message, {String? tag}) {
    debugPrint('[${tag ?? 'Warning'}] $message');
  }
}

/// Application-wide constants.
class AppConstants {
  static const String appName = 'Stock System';
  static const Duration shortDuration = Duration(milliseconds: 1500);
  static const Duration mediumDuration = Duration(seconds: 3);
  static const Duration longDuration = Duration(seconds: 10);
}

/// Extension methods for common types.
extension StringExtensions on String {
  /// Safe truncation with ellipsis.
  String truncate(int maxLength) {
    if (length <= maxLength) return this;
    if (maxLength <= 0) return '';
    return '${substring(0, maxLength - 1)}…';
  }

  /// Format an integer string with thousand separators, keeping the sign.
  /// Non-numeric input formats as `0`.
  String formatQuantity() =>
      (int.tryParse(replaceAll(',', '')) ?? 0).formatQuantity();
}

extension IntExtensions on int {
  /// Format with thousand separators, keeping the sign: `-1234567` → `-1,234,567`.
  String formatQuantity() {
    final digits = abs().toString().replaceAllMapped(
          RegExp(r'\d(?=(\d{3})+$)'),
          (m) => '${m.group(0)},',
        );
    return isNegative ? '-$digits' : digits;
  }
}

/// Base enum type.
abstract class EnumBase {
  const EnumBase();
  @override
  String toString() => runtimeType.toString().split('.').last;
}

/// JSON serialization helpers.
class Json {
  static String encode(Map<String, dynamic> map) => jsonEncode(map);
  static Map<String, dynamic> decode(String source) => jsonDecode(source) as Map<String, dynamic>;
}