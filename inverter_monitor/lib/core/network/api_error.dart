import 'package:dio/dio.dart';

/// Converts a raw exception (usually a DioException) into a short, friendly
/// message suitable for showing in the UI, instead of a stack-trace dump.
String friendlyError(Object e) {
  if (e is DioException) {
    final code = e.response?.statusCode;
    if (code == 401 || code == 403) {
      return 'Server rejected the request ($code). Check your API key in Settings.';
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Server timed out. Check the backend URL in Settings.';
      case DioExceptionType.connectionError:
        return "Can't reach the server. Check the URL and your connection.";
      case DioExceptionType.badCertificate:
        return 'TLS certificate problem reaching the server.';
      case DioExceptionType.badResponse:
        return 'Server error${code != null ? ' ($code)' : ''}. Please try again.';
      default:
        return 'Network error. Check Settings and try again.';
    }
  }
  return 'Something went wrong: $e';
}
