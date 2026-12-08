import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../../../core/database/app_database.dart';
import '../models/auth_user.dart';

class AuthRepository {
  final AppDatabase _db;
  final http.Client _client;
  final FlutterSecureStorage _secureStorage;

  static const String baseUrl = 'https://atom-gaming-backend.vercel.app/api/v1/auth';
  static const String _tokenStorageKey = 'auth_token';
  static const String _deviceIdStorageKey = 'device_id';
  static const Uuid _uuid = Uuid();

  AuthRepository(
    this._db, [
    http.Client? client,
    FlutterSecureStorage? secureStorage,
  ])  : _client = client ?? http.Client(),
        _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
            );

  /// Returns a persistent random UUID v4 for this device installation.
  Future<String> getOrCreateDeviceId() async {
    final existing = await getStoredDeviceId();
    if (existing != null) {
      return existing;
    }
    final generated = _uuid.v4();
    await _secureStorage.write(key: _deviceIdStorageKey, value: generated);
    return generated;
  }

  /// Reads the stored device UUID from secure storage without generating a new one.
  Future<String?> getStoredDeviceId() async {
    final existing = await _secureStorage.read(key: _deviceIdStorageKey);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing.trim();
    }
    return null;
  }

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

  /// Parse user, optional auth session, and optional OTP timer from signup/login responses.
  Future<({AuthUser user, AuthSession? auth, OtpTimer? otpTimer, bool isVerified, String message})>
      _parseAuthFlowResponse(Map<String, dynamic> data, String defaultMessage) async {
    final resData = data['data'] as Map<String, dynamic>;
    final user = AuthUser.fromJson(resData['user'] as Map<String, dynamic>);

    final Map<String, dynamic>? authMap = resData['auth'] is Map<String, dynamic>
        ? resData['auth'] as Map<String, dynamic>
        : (resData['token'] != null ? {'token': resData['token']} : null);
    final auth = (authMap != null && (authMap['token']?.toString().isNotEmpty ?? false))
        ? AuthSession.fromJson(authMap)
        : null;

    OtpTimer? otpTimer;
    if (resData['otpTimer'] is Map<String, dynamic>) {
      otpTimer = OtpTimer.fromJson(resData['otpTimer'] as Map<String, dynamic>);
    } else if (resData['expiresInSeconds'] != null ||
        resData['expiresAt'] != null ||
        resData['expiresInMinutes'] != null) {
      otpTimer = OtpTimer.fromJson(resData);
    }

    final message = data['message'] as String? ?? defaultMessage;
    final isVerifiedAndAuthenticated = user.verified && auth != null && auth.token.isNotEmpty;

    if (isVerifiedAndAuthenticated) {
      await _handleLoginDataRetention(user.email, auth.token, user);
    }

    return (
      user: user,
      auth: auth,
      otpTimer: otpTimer,
      isVerified: isVerifiedAndAuthenticated,
      message: message,
    );
  }

  /// Signup a new merchant
  Future<({AuthUser user, AuthSession? auth, OtpTimer? otpTimer, bool isVerified, String message})> signup({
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
    final deviceId = await getOrCreateDeviceId();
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
      'device_id': deviceId,
    };

    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode == 200 || response.statusCode == 201) {
      return _parseAuthFlowResponse(data, 'Account created successfully');
    } else {
      throw Exception(_extractErrorMessage(data, response.statusCode));
    }
  }

  /// Login existing merchant
  Future<({AuthUser user, AuthSession? auth, OtpTimer? otpTimer, bool isVerified, String message})> login({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse('$baseUrl/login');
    final deviceId = await getOrCreateDeviceId();
    final payload = {
      'email': email.trim().toLowerCase(),
      'password': password,
      'device_id': deviceId,
    };

    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode == 200) {
      return _parseAuthFlowResponse(data, 'Login successful');
    } else {
      throw Exception(_extractErrorMessage(data, response.statusCode));
    }
  }

  /// Verify email OTP and store returned Bearer JWT token
  Future<({AuthUser user, AuthSession auth, String message})> verifyOtp({
    required String email,
    required String otp,
  }) async {
    final uri = Uri.parse('$baseUrl/verify-otp');
    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim().toLowerCase(),
        'otp': otp.trim(),
      }),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) {
      final resData = data['data'] as Map<String, dynamic>;
      final user = AuthUser.fromJson(resData['user'] as Map<String, dynamic>);
      final authMap = resData['auth'] is Map<String, dynamic>
          ? resData['auth'] as Map<String, dynamic>
          : {'token': resData['token'] ?? ''};
      final auth = AuthSession.fromJson(authMap);
      if (auth.token.isEmpty) {
        throw Exception('Verification succeeded, but no auth token was returned.');
      }
      final message = data['message'] as String? ?? 'Email verified successfully.';

      await _handleLoginDataRetention(user.email, auth.token, user);
      return (user: user, auth: auth, message: message);
    } else {
      throw Exception(_extractErrorMessage(data, response.statusCode));
    }
  }

  /// Resend email verification OTP
  Future<({OtpTimer otpTimer, String message})> resendOtp(String email) async {
    final uri = Uri.parse('$baseUrl/resend-otp');
    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email.trim().toLowerCase()}),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) {
      final resData = data['data'] is Map<String, dynamic>
          ? data['data'] as Map<String, dynamic>
          : <String, dynamic>{};
      final otpTimer = OtpTimer.fromJson(resData);
      final message = data['message'] as String? ?? 'Verification OTP resent successfully.';
      return (otpTimer: otpTimer, message: message);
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

    // Persist login state and user metadata; store Bearer token in hardware-backed secure storage
    await _setSetting('last_logged_in_email', normalizedCurrent);
    await _saveToken(token);
    await _setSetting('auth_user', jsonEncode(user.toJson()));
    await _setSetting('is_logged_in', 'true');
  }

  Future<void> _saveToken(String token) async {
    await _secureStorage.write(key: _tokenStorageKey, value: token);
    // Remove any legacy plaintext copy from SQLite
    await _removeSetting(_tokenStorageKey);
  }

  Future<void> _deleteToken() async {
    await _secureStorage.delete(key: _tokenStorageKey);
    await _removeSetting(_tokenStorageKey);
  }

  /// Send OTP to merchant email for password reset
  Future<({OtpTimer? otpTimer, String message})> forgotPassword(String email) async {
    final uri = Uri.parse('$baseUrl/forgot-password');
    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email.trim().toLowerCase()}),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) {
      final resData = data['data'] is Map<String, dynamic>
          ? data['data'] as Map<String, dynamic>
          : <String, dynamic>{};
      final otpTimer = (resData['expiresInSeconds'] != null ||
              resData['expiresAt'] != null ||
              resData['expiresInMinutes'] != null)
          ? OtpTimer.fromJson(resData)
          : null;
      final message = data['message'] as String? ?? 'Password reset OTP has been sent successfully.';
      return (otpTimer: otpTimer, message: message);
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

  /// Fetch merchant profile from backend along with the backend response message
  Future<({AuthUser user, String message})?> getMeWithMessage() async {
    final token = await getStoredToken();
    if (token == null || token.isEmpty) return null;

    final uri = Uri.parse('$baseUrl/me');
    final response = await _client.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) {
      final user = AuthUser.fromJson((data['data'] as Map<String, dynamic>)['user'] as Map<String, dynamic>);
      await _setSetting('auth_user', jsonEncode(user.toJson()));
      final message = data['message'] as String? ?? 'Merchant profile refreshed.';
      return (user: user, message: message);
    } else {
      throw Exception(_extractErrorMessage(data, response.statusCode));
    }
  }

  /// Fetch merchant profile from backend (silent background helper)
  Future<AuthUser?> getMe() async {
    try {
      final res = await getMeWithMessage();
      return res?.user;
    } catch (_) {
      return null;
    }
  }

  /// Check whether user is currently logged in locally
  Future<bool> isLoggedIn() async {
    final status = await _getSetting('is_logged_in');
    final token = await getStoredToken();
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

  /// Retrieve locally stored auth token from encrypted secure storage
  /// (and transparently migrate any legacy SQLite token if present).
  Future<String?> getStoredToken() async {
    final secureToken = await _secureStorage.read(key: _tokenStorageKey);
    if (secureToken != null && secureToken.isNotEmpty) {
      return secureToken;
    }

    final legacyToken = await _getSetting(_tokenStorageKey);
    if (legacyToken != null && legacyToken.isNotEmpty) {
      await _saveToken(legacyToken);
      return legacyToken;
    }
    return null;
  }

  /// Retrieve last logged in email
  Future<String?> getLastLoggedInEmail() async {
    return await _getSetting('last_logged_in_email');
  }

  /// Logout merchant:
  /// - Notify backend /logout with Bearer token + stored device_id (never generates a new UUID)
  /// - Clear active auth session AND all cached access control data from encrypted storage
  /// - DO NOT wipe local operational database!
  /// - KEEPS last_logged_in_email & device_id!
  Future<void> logout() async {
    try {
      final token = await getStoredToken();
      final deviceId = await getStoredDeviceId();
      if (token != null && token.isNotEmpty && deviceId != null) {
        final uri = Uri.parse('$baseUrl/logout');
        await _client.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'device_id': deviceId}),
        );
      }
    } catch (e) {
      debugPrint('Remote logout notice: $e');
    }

    await _clearLocalSession();
    debugPrint('User logged out. Auth & access data cleared; database preserved.');
  }

  /// Request permanent account deactivation/deletion (DELETE /api/v1/auth/account).
  Future<String> deleteAccount() async {
    final token = await getStoredToken();
    if (token == null || token.isEmpty) {
      throw Exception('Not authenticated.');
    }

    final uri = Uri.parse('$baseUrl/account');
    final response = await _client.delete(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) {
      final message = data['message'] as String? ??
          'Account deactivated and deletion confirmation email sent.';
      await _clearLocalSession();
      return message;
    } else {
      throw Exception(_extractErrorMessage(data, response.statusCode));
    }
  }

  Future<void> _clearLocalSession() async {
    await _deleteToken();
    await _secureStorage.delete(key: 'access_jwt');
    await _secureStorage.delete(key: 'access_last_sync_at');
    await _secureStorage.delete(key: 'access_is_manual');
    await _removeSetting('auth_user');
    await _setSetting('is_logged_in', 'false');
  }
}
