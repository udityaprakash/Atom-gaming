import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  Rooms,
  Customers,
  Games,
  Sessions,
  SessionSegments,
  SessionExtensions,
  Payments,
  SessionEvents,
  AppSettings,
  Reservations,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? e]) : super(e ?? _openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(sessions, sessions.controllerCount);
        await m.addColumn(sessionSegments, sessionSegments.controllerCount);
      }
      if (from < 3) {
        await m.createTable(games);
        await m.addColumn(sessions, sessions.gameId);
        await m.addColumn(sessionSegments, sessionSegments.gameId);
      }
    },
  );

  /// Completely wipes all operational app data and re-seeds fresh rooms.
  /// Used when a user logs in with a different email than previously.
  Future<void> wipeAllUserData() async {
    await delete(payments).go();
    await delete(sessionEvents).go();
    await delete(sessionExtensions).go();
    await delete(sessionSegments).go();
    await delete(reservations).go();
    await delete(sessions).go();
    await delete(rooms).go();
    await delete(customers).go();
    await delete(games).go();

    // Remove operational settings while preserving identity tokens
    await (delete(appSettings)
          ..where((t) => t.key.isNotIn([
                'last_logged_in_email',
                'auth_token',
                'auth_user',
                'is_logged_in',
              ])))
        .go();

    // Re-seed default rooms
    const uuid = Uuid();
    final now = DateTime.now();
    await into(rooms).insert(RoomsCompanion.insert(
      id: uuid.v4(),
      roomName: 'Room 01',
      equipmentType: 'PS5',
      controllerCount: const Value(2),
      hourlyRate: 150.0,
      status: const Value('AVAILABLE'),
      description: const Value('Sony PlayStation 5 with 2 DualSense controllers & 4K OLED display'),
      createdAt: now,
      updatedAt: now,
    ));
    await into(rooms).insert(RoomsCompanion.insert(
      id: uuid.v4(),
      roomName: 'Room 02',
      equipmentType: 'PS5',
      controllerCount: const Value(4),
      hourlyRate: 200.0,
      status: const Value('AVAILABLE'),
      description: const Value('Sony PlayStation 5 with 4 DualSense controllers for multiplayer'),
      createdAt: now,
      updatedAt: now,
    ));
    await into(rooms).insert(RoomsCompanion.insert(
      id: uuid.v4(),
      roomName: 'Room 03',
      equipmentType: 'PS4',
      controllerCount: const Value(2),
      hourlyRate: 100.0,
      status: const Value('AVAILABLE'),
      description: const Value('Sony PlayStation 4 Pro with 2 DualShock 4 controllers'),
      createdAt: now,
      updatedAt: now,
    ));
    await into(rooms).insert(RoomsCompanion.insert(
      id: uuid.v4(),
      roomName: 'Room 04',
      equipmentType: 'Gaming PC',
      controllerCount: const Value(1),
      hourlyRate: 120.0,
      status: const Value('AVAILABLE'),
      description: const Value('Custom Gaming Rig: RTX 4070, 240Hz monitor & mechanical peripherals'),
      createdAt: now,
      updatedAt: now,
    ));
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'atom.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
