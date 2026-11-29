import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atom/core/database/app_database.dart';
import 'package:atom/features/auth/data/auth_repository.dart';
import 'package:atom/features/auth/models/auth_user.dart';

void main() {
  group('Auth & Data Retention Rules Tests', () {
    late AppDatabase db;

    setUp(() {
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

    test('4. JSON Parsing: Handles integer id from Postgres serial without type cast error', () {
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
        'isActive': true,
        'createdAt': '2026-11-29T12:00:00Z',
        'updatedAt': '2026-11-29T12:00:00Z',
      };

      final user = AuthUser.fromJson(jsonMap);
      expect(user.id, equals('101'));
      expect(user.ownerName, equals('Marcus Fenix'));
      expect(user.address.latitude, equals(34.0522));

      final sessionMap = {
        'token': 'jwt-sample',
        'tokenType': 'Bearer',
        'expiresIn': 86400, // Integer seconds
      };
      final session = AuthSession.fromJson(sessionMap);
      expect(session.expiresIn, equals('86400'));
    });
  });
}
