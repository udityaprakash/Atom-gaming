import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pointycastle/export.dart' as pc;
import 'package:atom/core/database/app_database.dart';
import 'package:atom/features/access/data/access_repository.dart';
import 'package:atom/features/access/models/access_entitlements.dart';
import 'package:atom/features/auth/data/auth_repository.dart';
import 'package:atom/features/auth/models/auth_user.dart';

/// Helper to generate an RSA-2048 keypair in PEM format for unit testing.
({RSAPrivateKey privateKey, RSAPublicKey publicKey, String publicPem})
    _generateTestRsaKeypair() {
  final secureRandom = pc.FortunaRandom();
  final seedSource = Random.secure();
  final seeds = List<int>.generate(32, (_) => seedSource.nextInt(256));
  secureRandom.seed(pc.KeyParameter(Uint8List.fromList(seeds)));

  final keyGen = pc.RSAKeyGenerator()
    ..init(pc.ParametersWithRandom(
      pc.RSAKeyGeneratorParameters(BigInt.parse('65537'), 2048, 64),
      secureRandom,
    ));

  final pair = keyGen.generateKeyPair();
  final priv = pair.privateKey;
  final pub = pair.publicKey;

  final rsaPrivateKey = RSAPrivateKey.raw(priv);
  final rsaPublicKey = RSAPublicKey.raw(pub);
  final publicPem = _encodeRsaPublicKeyPkcs1Pem(pub);

  return (
    privateKey: rsaPrivateKey,
    publicKey: rsaPublicKey,
    publicPem: publicPem,
  );
}

List<int> _derLength(int length) {
  if (length < 128) return [length];
  final bytes = <int>[];
  var v = length;
  while (v > 0) {
    bytes.insert(0, v & 0xff);
    v >>= 8;
  }
  return [0x80 | bytes.length, ...bytes];
}

List<int> _derInteger(BigInt value) {
  var hex = value.toRadixString(16);
  if (hex.length.isOdd) hex = '0$hex';
  final bytes = <int>[
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
  if (bytes.isEmpty || (bytes.first & 0x80) != 0) {
    bytes.insert(0, 0x00);
  }
  return [0x02, ..._derLength(bytes.length), ...bytes];
}

String _encodeRsaPublicKeyPkcs1Pem(pc.RSAPublicKey pub) {
  final seqBody = [
    ..._derInteger(pub.modulus!),
    ..._derInteger(pub.exponent!),
  ];
  final der = Uint8List.fromList([0x30, ..._derLength(seqBody.length), ...seqBody]);
  final b64 = base64.encode(der);
  return '-----BEGIN RSA PUBLIC KEY-----\n$b64\n-----END RSA PUBLIC KEY-----';
}

void main() {
  group('RS256 Access Control Tests', () {
    late AppDatabase db;
    late ({RSAPrivateKey privateKey, RSAPublicKey publicKey, String publicPem})
        keys;
    late AuthUser testUser;

    setUpAll(() {
      keys = _generateTestRsaKeypair();
    });

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({'auth_token': 'session-jwt'});
      db = AppDatabase(NativeDatabase.memory());
      testUser = AuthUser(
        id: '42',
        ownerName: 'Alice',
        shopName: 'Alice Arena',
        email: 'alice@atom.com',
        phoneNumber: '9999999999',
        address: MerchantAddress(
          verbalAddress: '123 Main',
          latitude: 12.0,
          longitude: 77.0,
        ),
        verified: true,
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('1. Default entitlements are deny-by-default (all false, base limits)', () {
      final defaults = AccessEntitlements.defaults();
      expect(defaults.limits.maxRooms, equals(4));
      expect(defaults.limits.maxCustomers, equals(20));
      expect(defaults.limits.maxGames, equals(5));
      for (final key in FeatureKey.values) {
        expect(defaults.isEnabled(key), isFalse);
      }
    });

    test('2. Valid RS256 token unlocks explicitly enabled features and limits, rest stay false', () async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final jwt = JWT(
        {
          'sub': '42',
          'email': 'alice@atom.com',
          'iat': nowSec,
          'exp': nowSec + 3600,
          'limits': {'maxRooms': 25, 'maxCustomers': 500, 'maxGames': 50},
          'features': {
            'analytics': true,
            'roomTransfer': true,
            'dataExport': false,
          },
        },
      ).sign(keys.privateKey, algorithm: JWTAlgorithm.RS256);

      final repo = AccessRepository(
        AuthRepository(db),
        null,
        const FlutterSecureStorage(),
        keys.publicPem,
      );

      final ent = await repo.verifyAndDecodeAccessToken(
        jwt,
        expectedUser: testUser,
      );

      expect(ent.isVerified, isTrue);
      expect(ent.limits.maxRooms, equals(25));
      expect(ent.limits.maxCustomers, equals(500));
      expect(ent.limits.maxGames, equals(50));
      expect(ent.isEnabled(FeatureKey.analytics), isTrue);
      expect(ent.isEnabled(FeatureKey.roomTransfer), isTrue);
      expect(ent.isEnabled(FeatureKey.dataExport), isFalse);
      // Omitted features default strictly to false
      expect(ent.isEnabled(FeatureKey.reservations), isFalse);
      expect(ent.isEnabled(FeatureKey.securityPin), isFalse);
    });

    test('3. Rejects tampered payload, wrong user sub, HS256 downgrade, and expired tokens', () async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final repo = AccessRepository(
        AuthRepository(db),
        null,
        const FlutterSecureStorage(),
        keys.publicPem,
      );

      // Tampered payload
      final validJwt = JWT({
        'sub': '42',
        'email': 'alice@atom.com',
        'iat': nowSec,
        'exp': nowSec + 3600,
        'features': {'analytics': false},
      }).sign(keys.privateKey, algorithm: JWTAlgorithm.RS256);

      final parts = validJwt.split('.');
      final tamperedPayload = base64Url.encode(utf8.encode(jsonEncode({
        'sub': '42',
        'email': 'alice@atom.com',
        'iat': nowSec,
        'exp': nowSec + 3600,
        'features': {'analytics': true},
      }))).replaceAll('=', '');
      final tamperedJwt = '${parts[0]}.$tamperedPayload.${parts[2]}';

      await expectLater(
        repo.verifyAndDecodeAccessToken(tamperedJwt, expectedUser: testUser),
        throwsException,
      );

      // Wrong user sub
      final otherUserJwt = JWT({
        'sub': '999',
        'email': 'other@atom.com',
        'iat': nowSec,
        'exp': nowSec + 3600,
        'features': {'analytics': true},
      }).sign(keys.privateKey, algorithm: JWTAlgorithm.RS256);

      await expectLater(
        repo.verifyAndDecodeAccessToken(otherUserJwt, expectedUser: testUser),
        throwsException,
      );

      // HS256 algorithm downgrade attempt
      final hs256Jwt = JWT({
        'sub': '42',
        'email': 'alice@atom.com',
        'iat': nowSec,
        'exp': nowSec + 3600,
      }).sign(SecretKey('some-secret'), algorithm: JWTAlgorithm.HS256);

      await expectLater(
        repo.verifyAndDecodeAccessToken(hs256Jwt, expectedUser: testUser),
        throwsException,
      );

      // Expired token
      final expiredJwt = JWT({
        'sub': '42',
        'email': 'alice@atom.com',
        'iat': nowSec - 7200,
        'exp': nowSec - 60,
      }).sign(keys.privateKey, algorithm: JWTAlgorithm.RS256);

      await expectLater(
        repo.verifyAndDecodeAccessToken(expiredJwt, expectedUser: testUser),
        throwsException,
      );
    });

    test('4. Rejects device clock rollback when offline', () async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final jwt = JWT({
        'sub': '42',
        'email': 'alice@atom.com',
        'iat': nowSec,
        'exp': nowSec + 86400,
        'features': {'analytics': true},
      }).sign(keys.privateKey, algorithm: JWTAlgorithm.RS256);

      final repo = AccessRepository(
        AuthRepository(db),
        null,
        const FlutterSecureStorage(),
        keys.publicPem,
      );

      // First verification records max seen timestamp
      await repo.verifyAndDecodeAccessToken(jwt, expectedUser: testUser);

      // Rolling device clock back by 2 hours should be rejected
      final rolledBackTime = DateTime.now().subtract(const Duration(hours: 2));
      await expectLater(
        repo.verifyAndDecodeAccessToken(
          jwt,
          expectedUser: testUser,
          nowOverride: rolledBackTime,
        ),
        throwsException,
      );
    });

    test('5. fetchAndVerifyFromBackend & applyManualAccessToken persist verified entitlements', () async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final cloudJwt = JWT({
        'sub': '42',
        'email': 'alice@atom.com',
        'iat': nowSec,
        'exp': nowSec + 3600,
        'limits': {'maxRooms': 15, 'maxCustomers': 100, 'maxGames': 20},
        'features': {'analytics': true, 'reservations': true},
      }).sign(keys.privateKey, algorithm: JWTAlgorithm.RS256);

      final mockClient = MockClient((request) async {
        expect(request.url.path, endsWith('/access-info'));
        final timeParam = int.tryParse(request.url.queryParameters['time'] ?? '');
        expect(timeParam, isNotNull);
        expect(timeParam!, greaterThan(nowSec - 600));
        expect(request.headers['Authorization'], equals('Bearer session-jwt'));
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'Access permissions token issued successfully.',
            'data': {
              'token': cloudJwt,
              'algorithm': 'RS256',
              'expiresIn': '7d',
              'tokenType': 'Bearer',
            },
          }),
          200,
        );
      });

      final authRepo = AuthRepository(db, mockClient);
      final repo = AccessRepository(
        authRepo,
        mockClient,
        const FlutterSecureStorage(),
        keys.publicPem,
      );

      final fetched = await repo.fetchAndVerifyFromBackend(currentUser: testUser);
      expect(fetched.entitlements.isEnabled(FeatureKey.analytics), isTrue);
      expect(fetched.entitlements.isEnabled(FeatureKey.reservations), isTrue);
      expect(fetched.entitlements.isManualFallback, isFalse);

      // Cached load works offline
      final cached = await repo.loadCachedEntitlements(currentUser: testUser);
      expect(cached.entitlements.limits.maxRooms, equals(15));
      expect(cached.entitlements.isEnabled(FeatureKey.analytics), isTrue);

      // Manual fallback token overrides cache
      final manualJwt = JWT({
        'sub': '42',
        'email': 'alice@atom.com',
        'iat': nowSec,
        'exp': nowSec + 7200,
        'limits': {'maxRooms': 99, 'maxCustomers': 999, 'maxGames': 99},
        'features': {'securityPin': true, 'dataExport': true},
      }).sign(keys.privateKey, algorithm: JWTAlgorithm.RS256);

      final manual = await repo.applyManualAccessToken(
        'Bearer $manualJwt',
        currentUser: testUser,
      );
      expect(manual.entitlements.isManualFallback, isTrue);
      expect(manual.entitlements.limits.maxRooms, equals(99));
      expect(manual.entitlements.isEnabled(FeatureKey.securityPin), isTrue);
      expect(manual.entitlements.isEnabled(FeatureKey.dataExport), isTrue);
    });

    test('6. activity=false revokes access and forces all features false & base limits', () async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final revokedJwt = JWT({
        'sub': '42',
        'email': 'alice@atom.com',
        'iat': nowSec,
        'exp': nowSec + 3600,
        'activity': false,
        'limits': {'maxRooms': 99, 'maxCustomers': 999, 'maxGames': 99},
        'features': {'analytics': true, 'reservations': true},
      }).sign(keys.privateKey, algorithm: JWTAlgorithm.RS256);

      final repo = AccessRepository(
        AuthRepository(db),
        null,
        const FlutterSecureStorage(),
        keys.publicPem,
      );

      final ent = await repo.verifyAndDecodeAccessToken(
        revokedJwt,
        expectedUser: testUser,
      );

      expect(ent.activity, isFalse);
      expect(ent.isRevoked, isTrue);
      expect(ent.limits.maxRooms, equals(4));
      expect(ent.isEnabled(FeatureKey.analytics), isFalse);
      expect(ent.isEnabled(FeatureKey.reservations), isFalse);
    });
  });
}
