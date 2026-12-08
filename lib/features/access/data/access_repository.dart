import 'dart:convert';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../../auth/data/auth_repository.dart';
import '../../auth/models/auth_user.dart';
import '../models/access_entitlements.dart';

class AccessRepository {
  final AuthRepository _authRepository;
  final http.Client _client;
  final FlutterSecureStorage _secureStorage;
  final String _publicKeyPem;

  static const String _accessJwtKey = 'access_jwt';
  static const String _accessLastSyncKey = 'access_last_sync_at';
  static const String _accessIsManualKey = 'access_is_manual';
  static const String _maxSeenTimeKey = 'access_max_seen_epoch_sec';

  /// Hardcoded RSA-2048 public key matching backend ACCESS_JWT_PUBLIC_KEY.
  /// Only the backend holds the corresponding private key to sign RS256 tokens.
  static const String defaultPublicKeyPem = '''
-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAsm2mUVzmH1cEMFdLDXum
odob9nkwrirYxdeO2BzHpIXM8nrcqydXk8LjRT6sAn5XmclyMN6yonQp7vs0YMBR
uL4tItbFncPYyoRcL51FsSWcEN4OypO0ri40mkbQsGg+kzyv5MknP39CMx6OqWUf
BuWfRmQ7qcZ1SduTTD98ZcjYbyuixCbBvdjPqv+8OhPKOfXU8xcwzh0IFoZzkIgG
vT+H0vnB/6uvfhgsziK64pdnLA15K5ACLqlchRpzQzeqS580lL/LeIqwgwgmODDS
9X353veJpHlfRlCbeVXkh5lRep0OUfdLscXAyftD2NKaD9u5iV3YWPV1tkgP78QX
XQIDAQAB
-----END PUBLIC KEY-----''';

  AccessRepository(
    this._authRepository, [
    http.Client? client,
    FlutterSecureStorage? secureStorage,
    String? publicKeyPem,
  ])  : _client = client ?? http.Client(),
        _secureStorage = secureStorage ??
            const FlutterSecureStorage(aOptions: AndroidOptions()),
        _publicKeyPem = publicKeyPem ?? defaultPublicKeyPem;

  /// Cryptographically verifies an RS256 access JWT offline and enforces
  /// account binding, expiration, and clock-rollback protection.
  Future<AccessEntitlements> verifyAndDecodeAccessToken(
    String rawToken, {
    AuthUser? expectedUser,
    bool updateClockWatermark = true,
    DateTime? nowOverride,
    bool isManualFallback = false,
  }) async {
    var cleanToken = rawToken.trim();
    if (cleanToken.toLowerCase().startsWith('bearer ')) {
      cleanToken = cleanToken.substring(7).trim();
    }
    if (cleanToken.isEmpty) {
      throw Exception('Access token is empty.');
    }

    // Decode header first to strictly enforce RS256 (prevent alg=none / HS256 downgrade)
    final unverified = JWT.decode(cleanToken);
    if (unverified.header?['alg'] != 'RS256') {
      throw Exception('Invalid access token algorithm (RS256 required).');
    }

    // Verify RS256 signature + exp claim using hardcoded RSA public key
    final verified = JWT.verify(
      cleanToken,
      RSAPublicKey(_publicKeyPem),
      checkExpiresIn: true,
    );

    final payload = verified.payload;
    if (payload is! Map<String, dynamic>) {
      throw Exception('Invalid access token payload.');
    }

    final sub = payload['sub']?.toString();
    final email = payload['email']?.toString().trim().toLowerCase();

    // Account binding check (prevents copying another merchant's token)
    if (expectedUser != null) {
      if (sub != null && sub.isNotEmpty && sub != expectedUser.id) {
        throw Exception('Access token does not belong to this merchant account.');
      }
      if (email != null &&
          email.isNotEmpty &&
          email != expectedUser.email.trim().toLowerCase()) {
        throw Exception('Access token email does not match logged-in merchant.');
      }
    }

    // Parse iat / exp timestamps
    final iatSec = payload['iat'] is num ? (payload['iat'] as num).toInt() : null;
    final expSec = payload['exp'] is num ? (payload['exp'] as num).toInt() : null;
    if (expSec == null) {
      throw Exception('Access token is missing required expiration (exp).');
    }

    final now = nowOverride ?? DateTime.now();
    final nowEpochSec = now.millisecondsSinceEpoch ~/ 1000;
    if (nowEpochSec >= expSec) {
      throw Exception('Access token has expired.');
    }

    // Clock rollback protection (allow up to 5 min skew)
    final prevMaxRaw = await _secureStorage.read(key: _maxSeenTimeKey);
    final prevMaxSec = int.tryParse(prevMaxRaw ?? '') ?? 0;
    if (prevMaxSec > 0 && nowEpochSec < prevMaxSec - 300) {
      throw Exception(
        'Device clock appears out of sync. Please sync access online.',
      );
    }

    if (updateClockWatermark) {
      var nextMax = prevMaxSec;
      if (nowEpochSec > nextMax) nextMax = nowEpochSec;
      if (iatSec != null && iatSec > nextMax) nextMax = iatSec;
      await _secureStorage.write(
        key: _maxSeenTimeKey,
        value: nextMax.toString(),
      );
    }

    // Validate activity BEFORE setting limits or features
    final activity =
        payload['activity'] is bool ? payload['activity'] as bool : true;
    final issuedAt = iatSec != null
        ? DateTime.fromMillisecondsSinceEpoch(iatSec * 1000)
        : null;
    final expiresAt = DateTime.fromMillisecondsSinceEpoch(expSec * 1000);

    if (!activity) {
      return AccessEntitlements(
        activity: false,
        limits: const AccessLimits(),
        features: const {},
        subjectUserId: sub,
        subjectEmail: email,
        issuedAt: issuedAt,
        expiresAt: expiresAt,
        isVerified: true,
        isManualFallback: isManualFallback,
      );
    }

    // Parse limits & features (strictly deny-by-default)
    final rawLimits = payload['limits'] is Map<String, dynamic>
        ? payload['limits'] as Map<String, dynamic>
        : null;
    final limits = AccessLimits.fromJson(rawLimits);

    final Map<String, bool> parsedFeatures = {};
    final rawFeatures = payload['features'];
    if (rawFeatures is Map) {
      for (final key in FeatureKey.values) {
        parsedFeatures[key.keyName] = rawFeatures[key.keyName] == true;
      }
    }

    return AccessEntitlements(
      activity: true,
      limits: limits,
      features: parsedFeatures,
      subjectUserId: sub,
      subjectEmail: email,
      issuedAt: issuedAt,
      expiresAt: expiresAt,
      isVerified: true,
      isManualFallback: isManualFallback,
    );
  }

  /// Loads and verifies any cached access token from FlutterSecureStorage.
  /// Returns defaults (all locked) if missing, tampered, or expired.
  Future<({AccessEntitlements entitlements, DateTime? lastSyncedAt})>
      loadCachedEntitlements({AuthUser? currentUser}) async {
    try {
      final token = await _secureStorage.read(key: _accessJwtKey);
      if (token == null || token.isEmpty) {
        return (
          entitlements: AccessEntitlements.defaults(),
          lastSyncedAt: null,
        );
      }

      final isManual =
          (await _secureStorage.read(key: _accessIsManualKey)) == 'true';
      final lastSyncRaw = await _secureStorage.read(key: _accessLastSyncKey);
      final lastSyncedAt =
          lastSyncRaw != null ? DateTime.tryParse(lastSyncRaw) : null;

      final entitlements = await verifyAndDecodeAccessToken(
        token,
        expectedUser: currentUser,
        isManualFallback: isManual,
      );

      return (entitlements: entitlements, lastSyncedAt: lastSyncedAt);
    } catch (e) {
      debugPrint('Cached access token rejected: $e');
      return (
        entitlements: AccessEntitlements.defaults(),
        lastSyncedAt: null,
      );
    }
  }

  /// Fetches a fresh RS256 access JWT from GET /api/v1/auth/access-info?time=<epoch>.
  Future<({AccessEntitlements entitlements, String message, DateTime syncedAt})>
      fetchAndVerifyFromBackend({AuthUser? currentUser}) async {
    final authToken = await _authRepository.getStoredToken();
    if (authToken == null || authToken.isEmpty) {
      throw Exception('Not authenticated.');
    }

    final epochSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final uri =
        Uri.parse('${AuthRepository.baseUrl}/access-info?time=$epochSec');
    final response = await _client.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $authToken',
      },
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) {
      final resData = data['data'] as Map<String, dynamic>? ?? {};
      final accessJwt = resData['token']?.toString() ?? '';
      final entitlements = await verifyAndDecodeAccessToken(
        accessJwt,
        expectedUser: currentUser,
        isManualFallback: false,
      );

      final syncedAt = DateTime.now();
      await _secureStorage.write(key: _accessJwtKey, value: accessJwt);
      await _secureStorage.write(
        key: _accessLastSyncKey,
        value: syncedAt.toIso8601String(),
      );
      await _secureStorage.write(key: _accessIsManualKey, value: 'false');

      final message = data['message'] as String? ??
          'Access permissions synced successfully.';
      return (entitlements: entitlements, message: message, syncedAt: syncedAt);
    } else {
      final msg = data['message'] as String? ??
          'Failed to fetch access permissions (${response.statusCode})';
      throw Exception(msg);
    }
  }

  /// Fallback mode: verifies and stores a manually pasted RS256 access token
  /// when the backend is unreachable or under maintenance.
  Future<({AccessEntitlements entitlements, String message, DateTime syncedAt})>
      applyManualAccessToken(
    String rawToken, {
    AuthUser? currentUser,
  }) async {
    var cleanToken = rawToken.trim();
    if (cleanToken.toLowerCase().startsWith('bearer ')) {
      cleanToken = cleanToken.substring(7).trim();
    }

    final entitlements = await verifyAndDecodeAccessToken(
      cleanToken,
      expectedUser: currentUser,
      isManualFallback: true,
    );

    final syncedAt = DateTime.now();
    await _secureStorage.write(key: _accessJwtKey, value: cleanToken);
    await _secureStorage.write(
      key: _accessLastSyncKey,
      value: syncedAt.toIso8601String(),
    );
    await _secureStorage.write(key: _accessIsManualKey, value: 'true');

    return (
      entitlements: entitlements,
      message: 'Offline access token verified and activated.',
      syncedAt: syncedAt,
    );
  }

  /// Clears stored access JWT on logout or account switch.
  Future<void> clearAccessCache() async {
    await _secureStorage.delete(key: _accessJwtKey);
    await _secureStorage.delete(key: _accessLastSyncKey);
    await _secureStorage.delete(key: _accessIsManualKey);
  }
}
