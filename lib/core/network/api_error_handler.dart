import 'package:dio/dio.dart';
import '../config/env_config.dart';

/// Extracts a clean, human-readable error message from an API exception.
String extractApiErrorMessage(
  dynamic error, {
  String fallback = 'An unexpected error occurred',
}) {
  if (error is DioException) {
    final responseData = error.response?.data;
    if (responseData is Map) {
      if (responseData['message'] != null &&
          responseData['message'].toString().trim().isNotEmpty) {
        return responseData['message'].toString().trim();
      }
      if (responseData['error'] != null) {
        final errVal = responseData['error'];
        if (errVal is String && errVal.trim().isNotEmpty) {
          if (responseData['details'] is List &&
              (responseData['details'] as List).isNotEmpty) {
            return '$errVal: ${(responseData['details'] as List).join(', ')}';
          }
          return errVal.trim();
        }
        if (errVal is Map && errVal['message'] != null) {
          return errVal['message'].toString().trim();
        }
      }
      if (responseData['details'] is List &&
          (responseData['details'] as List).isNotEmpty) {
        return (responseData['details'] as List).join(', ');
      }
    }
    final statusCode = error.response?.statusCode;
    if (statusCode == 400) {
      return 'Validation error. Please verify all required fields.';
    }
    if (statusCode == 401) {
      return 'Session expired or invalid login. Please sign in again.';
    }
    if (statusCode == 403) {
      if (responseData is Map && responseData['message'] != null) {
        return responseData['message'].toString().trim();
      }
      return 'Permission denied or account plan limit reached.';
    }
    if (statusCode == 404) {
      return 'The requested resource or user account was not found.';
    }
    if (statusCode != null && statusCode >= 500) {
      return 'Server error ($statusCode). Please try again later.';
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return 'Connection timed out connecting to backend (${EnvConfig.currentHost}). Please check your connection.';
    }
    if (error.type == DioExceptionType.connectionError) {
      return 'Unable to reach backend server at ${EnvConfig.currentHost}. Please check if the server is running or update IP in Settings.';
    }
  }
  if (error != null) {
    final str = error.toString();
    if (str.startsWith('Exception: ')) {
      return str.replaceFirst('Exception: ', '');
    }
    return str;
  }
  return fallback;
}
