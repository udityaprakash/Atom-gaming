import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../core/database/app_database.dart';
import '../models/auth_user.dart';

class AuthRepository {
  final AppDatabase _db;
  final http.Client _client;

  static const String baseUrl = 'https://atom-gaming-backend.vercel.app/api/v1/auth';

  AuthRepository(this._db, [http.Client? client]) : _client = client ?? http.Client();

  // Database helper: Read setting
  Future<String?> _getSetting(String key) async {
    final entry = await (_db.select(_db.appSettings)..where((t) => t.key.equals(key))).getSingleOrNull();
    return entry?.value;
  }

  // Database helper: Set setting
  Future<void> _setSetting(String key, String value) async {
    await _db.into(_db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: key,
            value: value,
            updatedAt: DateTime.now(),
          ),
        );
  }

  // Database helper: Remove setting
  Future<void> _removeSetting(String key) async {
    await (_db.delete(_db.appSettings)..where((t) => t.key.equals(key))).go();
  }

  String _extractErrorMessage(Map<String, dynamic> data, int statusCode) {
    String msg = data['message'] as String? ?? 'Request failed with status $statusCode';
    if (data['errors'] is List && (data['errors'] as List).isNotEmpty) {
      final err = (data['errors'] as List).first;
      if (err is Map && err['message'] != null) {
        msg = '$msg: ${err['message']}';
      }
    }
    return msg;
  }

  /// Signup a new merchant
  Future<({AuthUser user, AuthSession auth, String message})> signup({
    required String ownerName,
    required String shopName,
    required String email,
    required String phoneNumber,
    required String verbalAddress,
    required double latitude,
    required double longitude,
    required String password,
  }) async {
    final uri = Uri.parse('$baseUrl/signup');
    final payload = {
      'ownerName': ownerName.trim(),
      'shopName': shopName.trim(),
      'email': email.trim().toLowerCase(),
      'phoneNumber': phoneNumber.trim(),
      'address': {
        'verbalAddress': verbalAddress.trim(),
        'latitude': latitude,
        'longitude': longitude,
      },
      'password': password,
    };

    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode == 200 || response.statusCode == 201) {
      final resData = data['data'] as Map<String, dynamic>;
      final user = AuthUser.fromJson(resData['user'] as Map<String, dynamic>);
      final authMap = resData['auth'] is Map<String, dynamic>
          ? resData['auth'] as Map<String, dynamic>
          : {'token': resData['token'] ?? ''};
      final auth = AuthSession.fromJson(authMap);
      final message = data['message'] as String? ?? 'Account created successfully';

      await _handleLoginDataRetention(user.email, auth.token, user);
      return (user: user, auth: auth, message: message);
    } else {
      throw Exception(_extractErrorMessage(data, response.statusCode));
    }
  }

  /// Login existing merchant
  Future<({AuthUser user, AuthSession auth, String message})> login({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse('$baseUrl/login');
    final payload = {
      'email': email.trim().toLowerCase(),
      'password': password,
    };

    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode == 200) {
      final resData = data['data'] as Map<String, dynamic>;
      final user = AuthUser.fromJson(resData['user'] as Map<String, dynamic>);
      final authMap = resData['auth'] is Map<String, dynamic>
          ? resData['auth'] as Map<String, dynamic>
          : {'token': resData['token'] ?? ''};
      final auth = AuthSession.fromJson(authMap);
      final message = data['message'] as String? ?? 'Login successful';

      await _handleLoginDataRetention(user.email, auth.token, user);
      return (user: user, auth: auth, message: message);
    } else {
      throw Exception(_extractErrorMessage(data, response.statusCode));
    }
  }

  /// Handle database wipe vs retention logic:
  /// - If login ID/email is DIFFERENT from previous user: wipe app data completely!
  /// - If login ID/email is SAME: preserve all app data!
  Future<void> _handleLoginDataRetention(String currentEmail, String token, AuthUser user) async {
    final normalizedCurrent = currentEmail.trim().toLowerCase();
    final lastEmail = await _getSetting('last_logged_in_email');

    if (lastEmail != null && lastEmail.trim().isNotEmpty && lastEmail.trim().toLowerCase() != normalizedCurrent) {
      debugPrint('Detected different login email ($normalizedCurrent vs $lastEmail). Wiping all local data...');
      await _db.wipeAllUserData();
    } else {
      debugPrint('Same or initial login email ($normalizedCurrent). Preserving local data.');
    }

    // Persist login state and user metadata
    await _setSetting('last_logged_in_email', normalizedCurrent);
    await _setSetting('auth_token', token);
    await _setSetting('auth_user', jsonEncode(user.toJson()));
    await _setSetting('is_logged_in', 'true');
  }

  /// Send OTP to merchant email for password reset
  Future<String> forgotPassword(String email) async {
    final uri = Uri.parse('$baseUrl/forgot-password');
    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email.trim().toLowerCase()}),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) {
      return data['message'] as String? ?? 'Password reset OTP has been sent successfully.';
    } else {
      throw Exception(_extractErrorMessage(data, response.statusCode));
    }
  }

  /// Reset password using OTP
  Future<String> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final uri = Uri.parse('$baseUrl/reset-password');
    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim().toLowerCase(),
        'otp': otp.trim(),
        'newPassword': newPassword,
      }),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) {
      return data['message'] as String? ?? 'Password has been reset successfully.';
    } else {
      throw Exception(_extractErrorMessage(data, response.statusCode));
    }
  }

  /// Fetch merchant profile from backend
  Future<AuthUser?> getMe() async {
    final token = await _getSetting('auth_token');
    if (token == null || token.isEmpty) return null;

    final uri = Uri.parse('$baseUrl/me');
    final response = await _client.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final user = AuthUser.fromJson((data['data'] as Map<String, dynamic>)['user'] as Map<String, dynamic>);
      await _setSetting('auth_user', jsonEncode(user.toJson()));
      return user;
    }
    return null;
  }

  /// Check whether user is currently logged in locally
  Future<bool> isLoggedIn() async {
    final status = await _getSetting('is_logged_in');
    final token = await _getSetting('auth_token');
    return status == 'true' && token != null && token.isNotEmpty;
  }

  /// Retrieve locally cached user profile
  Future<AuthUser?> getStoredUser() async {
    final userJson = await _getSetting('auth_user');
    if (userJson != null && userJson.isNotEmpty) {
      try {
        return AuthUser.fromJson(jsonDecode(userJson) as Map<String, dynamic>);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Retrieve locally stored auth token
  Future<String?> getStoredToken() async {
    return await _getSetting('auth_token');
  }

  /// Retrieve last logged in email
  Future<String?> getLastLoggedInEmail() async {
    return await _getSetting('last_logged_in_email');
  }

  /// Logout merchant:
  /// - Clear active auth session
  /// - DO NOT wipe local database!
  /// - KEEPS last_logged_in_email!
  Future<void> logout() async {
    await _removeSetting('auth_token');
    await _removeSetting('auth_user');
    await _setSetting('is_logged_in', 'false');
    debugPrint('User logged out. Database preserved.');
  }
}
