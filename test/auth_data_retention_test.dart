import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atom/core/database/app_database.dart';
import 'package:atom/features/auth/data/auth_repository.dart';
import 'package:atom/features/auth/models/auth_user.dart';

void main() {
  group('Auth & Data Retention Rules Tests', () {
    late AppDatabase db;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test('1. On Logout: Local operational database data is NOT deleted', () async {
      // Seed a custom room and customer
      final now = DateTime.now();
      await db.into(db.rooms).insert(RoomsCompanion.insert(
            id: 'room-101',
            roomName: 'VIP Lounge',
            equipmentType: 'PS5',
            hourlyRate: 300,
            createdAt: now,
            updatedAt: now,
          ));

      await db.into(db.customers).insert(CustomersCompanion.insert(
            id: 'cust-1',
            name: 'Alex Gamer',
            phone: const Value('9876543210'),
            createdAt: now,
            updatedAt: now,
          ));

      final repo = AuthRepository(db);
      await repo.logout();

      // Ensure room and customer still exist
      final rooms = await db.select(db.rooms).get();
      final customers = await db.select(db.customers).get();

      expect(rooms.length, equals(1));
      expect(rooms.first.roomName, equals('VIP Lounge'));
      expect(customers.length, equals(1));
      expect(customers.first.name, equals('Alex Gamer'));
    });

    test('2. On Login with SAME email: Data is preserved and NOT wiped', () async {
      final now = DateTime.now();
      // Record initial email
      await db.into(db.appSettings).insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'last_logged_in_email',
              value: 'merchant@atom.com',
              updatedAt: now,
            ),
          );

      // Seed custom room
      await db.into(db.rooms).insert(RoomsCompanion.insert(
            id: 'custom-room-1',
            roomName: 'Custom Arena',
            equipmentType: 'PC',
            hourlyRate: 250,
            createdAt: now,
            updatedAt: now,
          ));

      // Mock client that returns success for merchant@atom.com
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'status': 'success',
            'data': {
              'user': {
                'id': 'usr-1',
                'ownerName': 'John',
                'shopName': 'Atom Arena',
                'email': 'merchant@atom.com',
                'phoneNumber': '9999999999',
                'address': {
                  'verbalAddress': '123 Main St',
                  'latitude': 12.9716,
                  'longitude': 77.5946,
                },
                'role': 'OWNER',
                'isVerified': true,
              },
              'token': 'mock-jwt-token-same-email',
            }
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final repo = AuthRepository(db, mockClient);
      final result = await repo.login(email: 'merchant@atom.com', password: 'password123');

      expect(result.user.email, equals('merchant@atom.com'));

      // Check room still exists (NOT wiped)
      final rooms = await db.select(db.rooms).get();
      expect(rooms.any((r) => r.id == 'custom-room-1'), isTrue);
    });

    test('3. On Login with DIFFERENT email: Old user data is completely wiped and re-seeded', () async {
      final now = DateTime.now();
      // Record previous merchant's email
      await db.into(db.appSettings).insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'last_logged_in_email',
              value: 'previous_owner@atom.com',
              updatedAt: now,
            ),
          );

      // Seed old merchant's custom room
      await db.into(db.rooms).insert(RoomsCompanion.insert(
            id: 'old-merchant-room',
            roomName: 'Old Merchant Arena',
            equipmentType: 'Xbox',
            hourlyRate: 180,
            createdAt: now,
            updatedAt: now,
          ));

      // Mock client for a new merchant
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'status': 'success',
            'data': {
              'user': {
                'id': 'usr-2',
                'ownerName': 'New Owner',
                'shopName': 'New Gaming Zone',
                'email': 'new_owner@atom.com',
                'phoneNumber': '8888888888',
                'address': {
                  'verbalAddress': '456 Tech Park',
                  'latitude': 28.7041,
                  'longitude': 77.1025,
                },
                'role': 'OWNER',
                'isVerified': true,
              },
              'token': 'mock-jwt-token-new-email',
            }
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final repo = AuthRepository(db, mockClient);
      final result = await repo.login(email: 'new_owner@atom.com', password: 'password123');

      expect(result.user.email, equals('new_owner@atom.com'));

      // Check old room was wiped
      final rooms = await db.select(db.rooms).get();
      expect(rooms.any((r) => r.id == 'old-merchant-room'), isFalse);

      // Fresh default rooms exist (4 default rooms re-seeded)
      expect(rooms.length, equals(4));

      // Last logged in email is updated
      final lastEmail = await repo.getLastLoggedInEmail();
      expect(lastEmail, equals('new_owner@atom.com'));
    });

    test('4. JSON Parsing: Handles integer id, verified flag, and OtpTimer', () {
      final jsonMap = {
        'id': 101, // Integer id from Postgres SERIAL
        'ownerName': 'Marcus Fenix',
        'shopName': 'Sera Gaming',
        'email': 'marcus@sera.com',
        'phoneNumber': '1234567890',
        'address': {
          'verbalAddress': 'Jacinto Plateau',
          'latitude': 34.0522,
          'longitude': -118.2437,
        },
        'verified': true,
        'isActive': true,
        'createdAt': '2026-11-29T12:00:00Z',
        'updatedAt': '2026-11-29T12:00:00Z',
      };

      final user = AuthUser.fromJson(jsonMap);
      expect(user.id, equals('101'));
      expect(user.ownerName, equals('Marcus Fenix'));
      expect(user.verified, isTrue);
      expect(user.address.latitude, equals(34.0522));

      final sessionMap = {
        'token': 'jwt-sample',
        'tokenType': 'Bearer',
        'expiresIn': 86400, // Integer seconds
      };
      final session = AuthSession.fromJson(sessionMap);
      expect(session.expiresIn, equals('86400'));

      final timer = OtpTimer.fromJson({
        'expiresInMinutes': 10,
        'expiresInSeconds': 600,
        'expiresAt': '2026-12-01T06:28:00.000Z',
      });
      expect(timer.expiresInMinutes, equals(10));
      expect(timer.expiresInSeconds, equals(600));
      expect(timer.expiresAt, isNotNull);
    });

    test('5. Unverified Signup returns otpTimer, isVerified=false, and does not persist login', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, endsWith('/signup'));
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 201,
            'message': 'Account created. Verification OTP sent to email.',
            'data': {
              'user': {
                'id': 42,
                'ownerName': 'Alice Walker',
                'shopName': 'Walker Lounge',
                'email': 'alice@walker.com',
                'phoneNumber': '+1-555-0199',
                'address': {
                  'verbalAddress': '120 Market St',
                  'latitude': 37.7937,
                  'longitude': -122.3965,
                },
                'verified': false,
                'isActive': true,
              },
              'otpTimer': {
                'expiresInMinutes': 10,
                'expiresInSeconds': 600,
                'expiresAt': '2026-12-01T06:28:00.000Z',
              },
            },
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      final repo = AuthRepository(db, mockClient);
      final result = await repo.signup(
        ownerName: 'Alice Walker',
        shopName: 'Walker Lounge',
        email: 'alice@walker.com',
        phoneNumber: '+1-555-0199',
        verbalAddress: '120 Market St',
        latitude: 37.7937,
        longitude: -122.3965,
        password: 'Password@123',
      );

      expect(result.isVerified, isFalse);
      expect(result.auth, isNull);
      expect(result.otpTimer, isNotNull);
      expect(result.otpTimer!.expiresInSeconds, equals(600));
      expect(await repo.isLoggedIn(), isFalse);
      expect(await repo.getStoredToken(), isNull);
    });

    test('6. Unverified Login returns otpTimer, isVerified=false, and does not wipe DB before OTP verification', () async {
      final now = DateTime.now();
      await db.into(db.appSettings).insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'last_logged_in_email',
              value: 'prev@atom.com',
              updatedAt: now,
            ),
          );
      await db.into(db.rooms).insert(RoomsCompanion.insert(
            id: 'keep-until-verified',
            roomName: 'Preserved Room',
            equipmentType: 'PS5',
            hourlyRate: 200,
            createdAt: now,
            updatedAt: now,
          ));

      final mockClient = MockClient((request) async {
        expect(request.url.path, endsWith('/login'));
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'Email not verified. Verification OTP sent.',
            'data': {
              'user': {
                'id': 77,
                'ownerName': 'Unverified User',
                'shopName': 'Arena X',
                'email': 'unverified@atom.com',
                'phoneNumber': '9999999999',
                'address': {
                  'verbalAddress': 'MG Road',
                  'latitude': 12.9,
                  'longitude': 77.6,
                },
                'verified': false,
                'isActive': true,
              },
              'otpTimer': {
                'expiresInMinutes': 10,
                'expiresInSeconds': 600,
                'expiresAt': '2026-12-01T06:28:00.000Z',
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final repo = AuthRepository(db, mockClient);
      final result = await repo.login(email: 'unverified@atom.com', password: 'Password@123');

      expect(result.isVerified, isFalse);
      expect(result.auth, isNull);
      expect(result.otpTimer?.expiresInMinutes, equals(10));
      expect(await repo.isLoggedIn(), isFalse);

      // Local room from previous user should NOT be wiped yet because OTP hasn't been verified
      final rooms = await db.select(db.rooms).get();
      expect(rooms.any((r) => r.id == 'keep-until-verified'), isTrue);
    });

    test('7. verifyOtp stores Bearer token and wipes old user data when verified email differs', () async {
      final now = DateTime.now();
      await db.into(db.appSettings).insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'last_logged_in_email',
              value: 'old@atom.com',
              updatedAt: now,
            ),
          );
      await db.into(db.rooms).insert(RoomsCompanion.insert(
            id: 'old-room',
            roomName: 'Old Room',
            equipmentType: 'PC',
            hourlyRate: 150,
            createdAt: now,
            updatedAt: now,
          ));

      final mockClient = MockClient((request) async {
        expect(request.url.path, endsWith('/verify-otp'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['email'], equals('alice@walker.com'));
        expect(body['otp'], equals('492817'));

        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'Email verified successfully.',
            'data': {
              'user': {
                'id': 42,
                'ownerName': 'Alice Walker',
                'shopName': 'Walker Lounge',
                'email': 'alice@walker.com',
                'phoneNumber': '+1-555-0199',
                'address': {
                  'verbalAddress': '120 Market St',
                  'latitude': 37.7937,
                  'longitude': -122.3965,
                },
                'verified': true,
                'isActive': true,
              },
              'auth': {
                'token': 'verified-bearer-jwt',
                'expiresIn': 'never',
                'tokenType': 'Bearer',
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final repo = AuthRepository(db, mockClient);
      final result = await repo.verifyOtp(email: 'alice@walker.com', otp: '492817');

      expect(result.user.verified, isTrue);
      expect(result.auth.token, equals('verified-bearer-jwt'));
      expect(await repo.isLoggedIn(), isTrue);
      expect(await repo.getStoredToken(), equals('verified-bearer-jwt'));
      expect(await repo.getLastLoggedInEmail(), equals('alice@walker.com'));

      final rooms = await db.select(db.rooms).get();
      expect(rooms.any((r) => r.id == 'old-room'), isFalse);
    });

    test('8. resendOtp & forgotPassword parse OtpTimer and message', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/resend-otp')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'message': 'Verification OTP resent.',
              'data': {
                'email': 'alice@walker.com',
                'expiresInMinutes': 10,
                'expiresInSeconds': 600,
                'expiresAt': '2026-12-01T06:28:00.000Z',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'Reset OTP sent.',
            'data': {
              'email': 'alice@walker.com',
              'verified': false,
              'expiresInMinutes': 15,
              'expiresInSeconds': 900,
              'expiresAt': '2026-12-01T06:33:00.000Z',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final repo = AuthRepository(db, mockClient);
      final resend = await repo.resendOtp('alice@walker.com');
      expect(resend.message, equals('Verification OTP resent.'));
      expect(resend.otpTimer.expiresInSeconds, equals(600));

      final forgot = await repo.forgotPassword('alice@walker.com');
      expect(forgot.message, equals('Reset OTP sent.'));
      expect(forgot.otpTimer?.expiresInMinutes, equals(15));
      expect(forgot.otpTimer?.expiresInSeconds, equals(900));
    });

    test('9. Token Security: Bearer token is stored in FlutterSecureStorage, not SQLite, and legacy tokens migrate', () async {
      final now = DateTime.now();
      // Seed a legacy plaintext token in SQLite
      await db.into(db.appSettings).insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'auth_token',
              value: 'legacy-sqlite-jwt',
              updatedAt: now,
            ),
          );

      const storage = FlutterSecureStorage();
      final repo = AuthRepository(db, null, storage);

      // Reading migrates legacy token into secure storage and removes SQLite row
      final migrated = await repo.getStoredToken();
      expect(migrated, equals('legacy-sqlite-jwt'));
      expect(await storage.read(key: 'auth_token'), equals('legacy-sqlite-jwt'));
      final sqliteRow = await (db.select(db.appSettings)..where((t) => t.key.equals('auth_token'))).getSingleOrNull();
      expect(sqliteRow, isNull);

      // Logout removes token from both secure storage and SQLite
      await repo.logout();
      expect(await repo.getStoredToken(), isNull);
      expect(await storage.read(key: 'auth_token'), isNull);
    });

    test('10. Device ID: Generates persistent UUID v4 and sends device_id on signup, login, and logout', () async {
      final List<Map<String, dynamic>> capturedRequests = [];

      final mockClient = MockClient((request) async {
        final body = request.body.isNotEmpty
            ? jsonDecode(request.body) as Map<String, dynamic>
            : <String, dynamic>{};
        capturedRequests.add({
          'path': request.url.path,
          'body': body,
          'auth': request.headers['Authorization'],
        });

        if (request.url.path.endsWith('/signup')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 201,
              'message': 'OTP sent',
              'data': {
                'user': {
                  'id': 10,
                  'ownerName': 'Test',
                  'shopName': 'Shop',
                  'email': 'test@atom.com',
                  'phoneNumber': '9999999999',
                  'address': {'verbalAddress': 'Addr', 'latitude': 12.0, 'longitude': 77.0},
                  'verified': false,
                },
                'otpTimer': {'expiresInMinutes': 10, 'expiresInSeconds': 600},
              },
            }),
            201,
          );
        }

        if (request.url.path.endsWith('/login')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'message': 'Login ok',
              'data': {
                'user': {
                  'id': 10,
                  'ownerName': 'Test',
                  'shopName': 'Shop',
                  'email': 'test@atom.com',
                  'phoneNumber': '9999999999',
                  'address': {'verbalAddress': 'Addr', 'latitude': 12.0, 'longitude': 77.0},
                  'verified': true,
                },
                'auth': {'token': 'session-jwt-10', 'tokenType': 'Bearer', 'expiresIn': 'never'},
              },
            }),
            200,
          );
        }

        return http.Response(
          jsonEncode({'success': true, 'statusCode': 200, 'message': 'Logged out'}),
          200,
        );
      });

      final repo = AuthRepository(db, mockClient);
      await repo.signup(
        ownerName: 'Test',
        shopName: 'Shop',
        email: 'test@atom.com',
        phoneNumber: '9999999999',
        verbalAddress: 'Addr',
        latitude: 12.0,
        longitude: 77.0,
        password: 'Password@1',
      );
      await repo.login(email: 'test@atom.com', password: 'Password@1');
      await repo.logout();

      expect(capturedRequests.length, equals(3));
      final uuidRegex = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$', caseSensitive: false);

      final signupDeviceId = (capturedRequests[0]['body'] as Map)['device_id'] as String?;
      final loginDeviceId = (capturedRequests[1]['body'] as Map)['device_id'] as String?;
      final logoutDeviceId = (capturedRequests[2]['body'] as Map)['device_id'] as String?;

      expect(signupDeviceId, matches(uuidRegex));
      expect(loginDeviceId, equals(signupDeviceId));
      expect(logoutDeviceId, equals(signupDeviceId));
      expect(capturedRequests[2]['auth'], equals('Bearer session-jwt-10'));
      // Device ID remains persisted in secure storage after logout
      expect(await repo.getStoredDeviceId(), equals(signupDeviceId));
    });

    test('11. Delete Account: Calls DELETE /api/v1/auth/account with Bearer token and clears local session', () async {
      FlutterSecureStorage.setMockInitialValues({
        'auth_token': 'delete-me-jwt',
        'access_jwt': 'cached-access-jwt',
      });

      String? capturedMethod;
      String? capturedPath;
      String? capturedAuth;

      final mockClient = MockClient((request) async {
        capturedMethod = request.method;
        capturedPath = request.url.path;
        capturedAuth = request.headers['Authorization'];
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'Account deactivated and deletion confirmation email sent.',
            'data': {'email': 'alice@atom.com', 'isActive': false},
          }),
          200,
        );
      });

      final repo = AuthRepository(db, mockClient);
      final msg = await repo.deleteAccount();

      expect(capturedMethod, equals('DELETE'));
      expect(capturedPath, endsWith('/account'));
      expect(capturedAuth, equals('Bearer delete-me-jwt'));
      expect(msg, equals('Account deactivated and deletion confirmation email sent.'));
      expect(await repo.getStoredToken(), isNull);
      expect(await const FlutterSecureStorage().read(key: 'access_jwt'), isNull);
    });
  });
}
