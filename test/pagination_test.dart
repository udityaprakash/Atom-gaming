import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atom/core/constants/app_constants.dart';
import 'package:atom/core/database/app_database.dart';
import 'package:atom/features/customers/data/customer_repository.dart';
import 'package:atom/features/sessions/data/session_repository.dart';

void main() {
  group('25-Item Pagination & Lazy Customer Loading Tests', () {
    late AppDatabase db;
    late CustomerRepository customerRepo;
    late SessionRepository sessionRepo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      customerRepo = CustomerRepository(db);
      sessionRepo = SessionRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('1. Customer Directory getCustomersPage paginates 25 items per page and filters by search', () async {
      final now = DateTime.now();
      for (int i = 1; i <= 32; i++) {
        final padded = i.toString().padLeft(2, '0');
        await db.into(db.customers).insert(CustomersCompanion.insert(
              id: 'cust-$padded',
              name: 'Gamer $padded',
              phone: Value('90000000$padded'),
              createdAt: now,
              updatedAt: now,
            ));
      }

      expect(await customerRepo.getCustomersCount(), equals(32));

      final page1 = await customerRepo.getCustomersPage(limit: 25, offset: 0);
      expect(page1.length, equals(25));
      expect(page1.first.name, equals('Gamer 01'));
      expect(page1.last.name, equals('Gamer 25'));

      final page2 = await customerRepo.getCustomersPage(limit: 25, offset: 25);
      expect(page2.length, equals(7));
      expect(page2.first.name, equals('Gamer 26'));
      expect(page2.last.name, equals('Gamer 32'));

      final searchPage = await customerRepo.getCustomersPage(
        searchQuery: 'Gamer 3',
        limit: 25,
        offset: 0,
      );
      expect(searchPage.length, equals(3)); // Gamer 30, 31, 32
    });

    test('2. Unpaid Sessions getUnpaidSessionsPage paginates 25 items per page', () async {
      final now = DateTime.now();
      await db.into(db.rooms).insert(RoomsCompanion.insert(
            id: 'room-1',
            roomName: 'PS5-01',
            equipmentType: 'PS5',
            hourlyRate: 200,
            createdAt: now,
            updatedAt: now,
          ));

      for (int i = 1; i <= 30; i++) {
        final sid = 'unpaid-$i';
        final ended = now.subtract(Duration(minutes: 31 - i));
        await db.into(db.sessions).insert(SessionsCompanion.insert(
              id: sid,
              status: const Value(AppConstants.sessionCompleted),
              startedAt: ended.subtract(const Duration(hours: 1)),
              scheduledEndAt: ended,
              endedAt: Value(ended),
              totalDurationSeconds: const Value(3600),
              totalAmount: Value(100.0 + i),
              paymentStatus: const Value(AppConstants.paymentUnpaid),
              createdAt: ended,
            ));
        await db.into(db.sessionSegments).insert(SessionSegmentsCompanion.insert(
              id: 'seg-$sid',
              sessionId: sid,
              roomId: 'room-1',
              startedAt: ended.subtract(const Duration(hours: 1)),
              endedAt: Value(ended),
              hourlyRateSnapshot: 200,
              amount: Value(100.0 + i),
            ));
      }

      final page1 = await sessionRepo.getUnpaidSessionsPage(limit: 25, offset: 0);
      expect(page1.length, equals(25));
      expect(page1.first.session.id, equals('unpaid-30')); // Most recent first

      final page2 = await sessionRepo.getUnpaidSessionsPage(limit: 25, offset: 25);
      expect(page2.length, equals(5));
      expect(page2.last.session.id, equals('unpaid-1'));
    });

    test('3. Session History getSessionHistoryPage paginates 25 items and filters in SQL by room & search', () async {
      final now = DateTime.now();
      await db.into(db.rooms).insert(RoomsCompanion.insert(
            id: 'room-a',
            roomName: 'Arena A',
            equipmentType: 'PS5',
            hourlyRate: 200,
            createdAt: now,
            updatedAt: now,
          ));
      await db.into(db.rooms).insert(RoomsCompanion.insert(
            id: 'room-b',
            roomName: 'Arena B',
            equipmentType: 'PC',
            hourlyRate: 150,
            createdAt: now,
            updatedAt: now,
          ));
      await db.into(db.customers).insert(CustomersCompanion.insert(
            id: 'c-vip',
            name: 'Zack VIP',
            phone: const Value('9988776655'),
            createdAt: now,
            updatedAt: now,
          ));

      for (int i = 1; i <= 30; i++) {
        final sid = 'hist-$i';
        final started = now.subtract(Duration(hours: 31 - i));
        final ended = started.add(const Duration(minutes: 45));
        final isVip = i <= 3;
        final roomId = i.isEven ? 'room-b' : 'room-a';

        await db.into(db.sessions).insert(SessionsCompanion.insert(
              id: sid,
              customerId: Value(isVip ? 'c-vip' : null),
              status: const Value(AppConstants.sessionCompleted),
              startedAt: started,
              scheduledEndAt: ended,
              endedAt: Value(ended),
              totalDurationSeconds: const Value(2700),
              totalAmount: const Value(150.0),
              paymentStatus: Value(
                i % 5 == 0 ? AppConstants.paymentUnpaid : AppConstants.paymentPaid,
              ),
              createdAt: started,
            ));
        await db.into(db.sessionSegments).insert(SessionSegmentsCompanion.insert(
              id: 'seg-$sid',
              sessionId: sid,
              roomId: roomId,
              startedAt: started,
              endedAt: Value(ended),
              hourlyRateSnapshot: 200,
              amount: const Value(150.0),
            ));
      }

      // Full history pages
      final page1 = await sessionRepo.getSessionHistoryPage(limit: 25, offset: 0);
      expect(page1.length, equals(25));
      expect(page1.first.session.id, equals('hist-30'));

      final page2 = await sessionRepo.getSessionHistoryPage(limit: 25, offset: 25);
      expect(page2.length, equals(5));
      expect(page2.last.session.id, equals('hist-1'));

      // SQL-level room filter
      final roomBList = await sessionRepo.getSessionHistoryPage(
        roomId: 'room-b',
        limit: 25,
        offset: 0,
      );
      expect(roomBList.length, equals(15));
      expect(roomBList.every((item) => item.rooms.any((r) => r.id == 'room-b')), isTrue);

      // SQL-level search filter
      final vipSearch = await sessionRepo.getSessionHistoryPage(
        searchQuery: 'zack',
        limit: 25,
        offset: 0,
      );
      expect(vipSearch.length, equals(3));
    });

    test('4. Customer Profile getCustomerSessionsPage paginates 25 items and getCustomerStats aggregates in SQL', () async {
      final now = DateTime.now();
      await db.into(db.rooms).insert(RoomsCompanion.insert(
            id: 'room-cp',
            roomName: 'PS5 VIP',
            equipmentType: 'PS5',
            hourlyRate: 250,
            createdAt: now,
            updatedAt: now,
          ));
      await db.into(db.customers).insert(CustomersCompanion.insert(
            id: 'cust-vip',
            name: 'Heavy Gamer',
            phone: const Value('9111222333'),
            createdAt: now,
            updatedAt: now,
          ));

      for (int i = 1; i <= 29; i++) {
        final sid = 'csess-$i';
        final started = now.subtract(Duration(hours: 30 - i));
        final ended = started.add(const Duration(minutes: 60));
        final isPaid = i <= 25;
        await db.into(db.sessions).insert(SessionsCompanion.insert(
              id: sid,
              customerId: const Value('cust-vip'),
              status: const Value(AppConstants.sessionCompleted),
              startedAt: started,
              scheduledEndAt: ended,
              endedAt: Value(ended),
              totalDurationSeconds: const Value(3600),
              totalAmount: const Value(200.0),
              paymentStatus: Value(
                  isPaid ? AppConstants.paymentPaid : AppConstants.paymentUnpaid),
              createdAt: started,
            ));
        await db.into(db.sessionSegments).insert(SessionSegmentsCompanion.insert(
              id: 'cseg-$sid',
              sessionId: sid,
              roomId: 'room-cp',
              startedAt: started,
              endedAt: Value(ended),
              hourlyRateSnapshot: 250,
              amount: const Value(200.0),
            ));
      }

      final stats = await customerRepo.getCustomerStats('cust-vip');
      expect(stats.totalVisits, equals(29));
      expect(stats.totalDuration, equals(const Duration(hours: 29)));
      expect(stats.totalSpent, equals(25 * 200.0));
      expect(stats.outstandingDebt, equals(4 * 200.0));

      final page1 = await customerRepo.getCustomerSessionsPage(
        customerId: 'cust-vip',
        limit: 25,
        offset: 0,
      );
      expect(page1.length, equals(25));
      expect(page1.first.session.id, equals('csess-29'));

      final page2 = await customerRepo.getCustomerSessionsPage(
        customerId: 'cust-vip',
        limit: 25,
        offset: 25,
      );
      expect(page2.length, equals(4));
      expect(page2.last.session.id, equals('csess-1'));
    });

    test('5. maxCustomersCap caps Customer Directory & autocomplete to top N customers', () async {
      final now = DateTime.now();
      for (int i = 1; i <= 25; i++) {
        final padded = i.toString().padLeft(2, '0');
        await db.into(db.customers).insert(CustomersCompanion.insert(
              id: 'cap-cust-$padded',
              name: 'Player $padded',
              phone: Value('80000000$padded'),
              createdAt: now,
              updatedAt: now,
            ));
      }

      final top20 = await customerRepo.getCustomersPage(
        limit: 25,
        offset: 0,
        maxCustomersCap: 20,
      );
      expect(top20.length, equals(20));
      expect(top20.last.name, equals('Player 20'));

      // Player 24 is beyond top 20 and must not appear in autocomplete
      final searchBeyond = await customerRepo.searchCustomers(
        'Player 24',
        maxCustomersCap: 20,
      );
      expect(searchBeyond, isEmpty);

      final searchAllowed = await customerRepo.searchCustomers(
        'Player 19',
        maxCustomersCap: 20,
      );
      expect(searchAllowed.length, equals(1));
    });

    test('6. stopSessionsOnBlockedRooms auto-stops sessions beyond maxRooms and marks UNPAID', () async {
      final now = DateTime.now();
      for (int i = 1; i <= 5; i++) {
        await db.into(db.rooms).insert(RoomsCompanion.insert(
              id: 'r-$i',
              roomName: 'Room 0$i',
              equipmentType: 'PS5',
              hourlyRate: 200,
              status: const Value(AppConstants.statusOccupied),
              createdAt: now,
              updatedAt: now,
            ));
      }

      // Active session on Room 01 (allowed under maxRooms=4)
      await db.into(db.sessions).insert(SessionsCompanion.insert(
            id: 'sess-allowed',
            status: const Value(AppConstants.sessionActive),
            startedAt: now.subtract(const Duration(minutes: 30)),
            scheduledEndAt: now.add(const Duration(minutes: 30)),
            createdAt: now,
          ));
      await db.into(db.sessionSegments).insert(SessionSegmentsCompanion.insert(
            id: 'seg-allowed',
            sessionId: 'sess-allowed',
            roomId: 'r-1',
            startedAt: now.subtract(const Duration(minutes: 30)),
            hourlyRateSnapshot: 200,
          ));

      // Active session on Room 05 (blocked under maxRooms=4)
      await db.into(db.sessions).insert(SessionsCompanion.insert(
            id: 'sess-blocked',
            status: const Value(AppConstants.sessionActive),
            startedAt: now.subtract(const Duration(minutes: 45)),
            scheduledEndAt: now.add(const Duration(minutes: 15)),
            createdAt: now,
          ));
      await db.into(db.sessionSegments).insert(SessionSegmentsCompanion.insert(
            id: 'seg-blocked',
            sessionId: 'sess-blocked',
            roomId: 'r-5',
            startedAt: now.subtract(const Duration(minutes: 45)),
            hourlyRateSnapshot: 200,
          ));

      final stoppedCount = await sessionRepo.stopSessionsOnBlockedRooms(4);
      expect(stoppedCount, equals(1));

      final allowedSess = await (db.select(db.sessions)
            ..where((t) => t.id.equals('sess-allowed')))
          .getSingle();
      expect(allowedSess.status, equals(AppConstants.sessionActive));

      final blockedSess = await (db.select(db.sessions)
            ..where((t) => t.id.equals('sess-blocked')))
          .getSingle();
      expect(blockedSess.status, equals(AppConstants.sessionCompleted));
      expect(blockedSess.paymentStatus, equals(AppConstants.paymentUnpaid));

      final freedRoom = await (db.select(db.rooms)
            ..where((t) => t.id.equals('r-5')))
          .getSingle();
      expect(freedRoom.status, equals(AppConstants.statusAvailable));
    });
  });
}
