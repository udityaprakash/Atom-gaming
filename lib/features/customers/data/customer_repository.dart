import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';

class CustomerWithStats {
  final Customer customer;
  final int totalVisits;
  final Duration totalDuration;
  final double totalSpent; // Cash collected
  final double outstandingDebt;
  final DateTime? lastVisit;

  const CustomerWithStats({
    required this.customer,
    required this.totalVisits,
    required this.totalDuration,
    required this.totalSpent,
    required this.outstandingDebt,
    this.lastVisit,
  });
}

class CustomerSessionSummary {
  final Session session;
  final String roomName;
  final String equipmentType;
  final double hourlyRateSnapshot;
  final Payment? payment;

  const CustomerSessionSummary({
    required this.session,
    required this.roomName,
    required this.equipmentType,
    required this.hourlyRateSnapshot,
    this.payment,
  });
}

class CustomerRepository {
  final AppDatabase _db;
  final _uuid = const Uuid();

  CustomerRepository(this._db);

  /// Fetches a single page of customers ONLY (no per-customer session stats queries).
  /// Customer gaming history and stats are loaded lazily when a customer is selected.
  /// When [maxCustomersCap] is provided, only the top [maxCustomersCap] customers are accessible.
  Future<List<Customer>> getCustomersPage({
    String? searchQuery,
    int limit = 25,
    int offset = 0,
    int? maxCustomersCap,
  }) async {
    if (maxCustomersCap != null && (maxCustomersCap <= 0 || offset >= maxCustomersCap)) {
      return const [];
    }

    final effectiveLimit = maxCustomersCap != null
        ? limit.clamp(0, maxCustomersCap - offset)
        : limit;
    if (effectiveLimit <= 0) return const [];

    final query = _db.select(_db.customers);
    if (maxCustomersCap != null) {
      final topIdsQuery = _db.selectOnly(_db.customers)
        ..addColumns([_db.customers.id])
        ..orderBy([OrderingTerm(expression: _db.customers.name, mode: OrderingMode.asc)])
        ..limit(maxCustomersCap);
      query.where((t) => t.id.isInQuery(topIdsQuery));
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final term = '%${searchQuery.trim().toLowerCase()}%';
      query.where((t) => t.name.lower().like(term) | t.phone.like(term));
    }
    query
      ..orderBy([(t) => OrderingTerm(expression: t.name, mode: OrderingMode.asc)])
      ..limit(effectiveLimit, offset: offset);
    return query.get();
  }

  /// Lightweight total customer count for quota checks.
  Future<int> getCustomersCount() async {
    final countExp = _db.customers.id.count();
    final query = _db.selectOnly(_db.customers)..addColumns([countExp]);
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  /// Streams all customers along with their calculated statistics
  Stream<List<CustomerWithStats>> watchCustomersWithStats({String? searchQuery}) {
    final query = _db.select(_db.customers);
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final term = '%${searchQuery.trim().toLowerCase()}%';
      query.where((t) => t.name.lower().like(term) | t.phone.like(term));
    }
    query.orderBy([(t) => OrderingTerm(expression: t.name, mode: OrderingMode.asc)]);

    return query.watch().asyncMap((customers) async {
      final result = <CustomerWithStats>[];
      for (final customer in customers) {
        final stats = await getCustomerStats(customer.id);
        result.add(CustomerWithStats(
          customer: customer,
          totalVisits: stats.totalVisits,
          totalDuration: stats.totalDuration,
          totalSpent: stats.totalSpent,
          outstandingDebt: stats.outstandingDebt,
          lastVisit: stats.lastVisit,
        ));
      }
      return result;
    });
  }

  /// Calculates real-time statistics for a specific customer using SQL aggregates.
  Future<CustomerWithStats> getCustomerStats(String customerId) async {
    final customer = await (_db.select(_db.customers)
          ..where((t) => t.id.equals(customerId)))
        .getSingle();

    final countExp = _db.sessions.id.count();
    final durSumExp = _db.sessions.totalDurationSeconds.sum();
    final lastVisitExp = _db.sessions.startedAt.max();

    final baseRow = await (_db.selectOnly(_db.sessions)
          ..addColumns([countExp, durSumExp, lastVisitExp])
          ..where(_db.sessions.customerId.equals(customerId)))
        .getSingle();

    final totalVisits = baseRow.read(countExp) ?? 0;
    final totalDurationSeconds = baseRow.read(durSumExp) ?? 0;
    final lastVisit = baseRow.read(lastVisitExp);

    double totalSpent = 0.0;
    double outstandingDebt = 0.0;

    if (totalVisits > 0) {
      final sumAmountExp = _db.sessions.totalAmount.sum();
      final groupedRows = await (_db.selectOnly(_db.sessions)
            ..addColumns([_db.sessions.paymentStatus, sumAmountExp])
            ..where(_db.sessions.customerId.equals(customerId))
            ..groupBy([_db.sessions.paymentStatus]))
          .get();

      for (final row in groupedRows) {
        final status = row.read(_db.sessions.paymentStatus);
        final sum = row.read(sumAmountExp) ?? 0.0;
        if (status == AppConstants.paymentPaid) {
          totalSpent = sum;
        } else if (status == AppConstants.paymentUnpaid) {
          outstandingDebt = sum;
        }
      }
    }

    return CustomerWithStats(
      customer: customer,
      totalVisits: totalVisits,
      totalDuration: Duration(seconds: totalDurationSeconds),
      totalSpent: totalSpent,
      outstandingDebt: outstandingDebt,
      lastVisit: lastVisit,
    );
  }

  /// Fetches a paginated slice of historical sessions for a customer using batched lookups.
  Future<List<CustomerSessionSummary>> getCustomerSessionsPage({
    required String customerId,
    int limit = 25,
    int offset = 0,
  }) async {
    final sessions = await (_db.select(_db.sessions)
          ..where((t) => t.customerId.equals(customerId))
          ..orderBy([
            (t) => OrderingTerm(expression: t.startedAt, mode: OrderingMode.desc)
          ])
          ..limit(limit, offset: offset))
        .get();

    if (sessions.isEmpty) return const [];

    final sessionIds = sessions.map((s) => s.id).toList();

    final segments = await (_db.select(_db.sessionSegments)
          ..where((t) => t.sessionId.isIn(sessionIds))
          ..orderBy([
            (t) => OrderingTerm(expression: t.startedAt, mode: OrderingMode.desc)
          ]))
        .get();
    final latestSegBySession = <String, SessionSegment>{};
    for (final seg in segments) {
      latestSegBySession.putIfAbsent(seg.sessionId, () => seg);
    }

    final roomIds =
        latestSegBySession.values.map((s) => s.roomId).toSet().toList();
    final rooms = roomIds.isEmpty
        ? const <Room>[]
        : await (_db.select(_db.rooms)..where((t) => t.id.isIn(roomIds))).get();
    final roomById = {for (final r in rooms) r.id: r};

    final payments = await (_db.select(_db.payments)
          ..where((t) => t.sessionId.isIn(sessionIds))
          ..orderBy([
            (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc)
          ]))
        .get();
    final latestPayBySession = <String, Payment>{};
    for (final p in payments) {
      latestPayBySession.putIfAbsent(p.sessionId, () => p);
    }

    return sessions.map((s) {
      final seg = latestSegBySession[s.id];
      final room = seg != null ? roomById[seg.roomId] : null;
      return CustomerSessionSummary(
        session: s,
        roomName: room?.roomName ?? 'Gaming Room',
        equipmentType: room?.equipmentType ?? 'Console',
        hourlyRateSnapshot: seg?.hourlyRateSnapshot ?? 0.0,
        payment: latestPayBySession[s.id],
      );
    }).toList();
  }

  /// Fetches all historical sessions for a given customer with room details
  Future<List<CustomerSessionSummary>> getCustomerSessions(String customerId) async {
    return getCustomerSessionsPage(
      customerId: customerId,
      limit: 100000,
      offset: 0,
    );
  }

  Future<String> createCustomer({
    required String name,
    String? phone,
    String? notes,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now();

    await _db.into(_db.customers).insert(
          CustomersCompanion(
            id: Value(id),
            name: Value(name.trim()),
            phone: Value(phone?.trim()),
            notes: Value(notes?.trim()),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );

    return id;
  }

  Future<void> updateCustomer({
    required String id,
    required String name,
    String? phone,
    String? notes,
  }) async {
    final now = DateTime.now();
    await (_db.update(_db.customers)..where((t) => t.id.equals(id))).write(
      CustomersCompanion(
        name: Value(name.trim()),
        phone: Value(phone?.trim()),
        notes: Value(notes?.trim()),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> deleteCustomer(String id) async {
    await _db.transaction(() async {
      // Unlink customer from all historical sessions so they become Guest User sessions
      // and financial / audit logs are preserved without foreign key violations.
      await (_db.update(_db.sessions)..where((t) => t.customerId.equals(id))).write(
        const SessionsCompanion(customerId: Value(null)),
      );

      // Delete customer record from directory
      await (_db.delete(_db.customers)..where((t) => t.id.equals(id))).go();
    });
  }

  /// Searches customers matching name or phone substring (for autocomplete).
  /// When [maxCustomersCap] is set, only searches within the top [maxCustomersCap] customers.
  Future<List<Customer>> searchCustomers(
    String query, {
    int? maxCustomersCap,
  }) async {
    final clean = query.trim().toLowerCase();
    if (clean.isEmpty) return [];
    if (maxCustomersCap != null && maxCustomersCap <= 0) return [];

    final term = '%$clean%';
    final q = _db.select(_db.customers);
    if (maxCustomersCap != null) {
      final topIdsQuery = _db.selectOnly(_db.customers)
        ..addColumns([_db.customers.id])
        ..orderBy([OrderingTerm(expression: _db.customers.name, mode: OrderingMode.asc)])
        ..limit(maxCustomersCap);
      q.where((t) => t.id.isInQuery(topIdsQuery));
    }
    q
      ..where((t) => t.name.lower().like(term) | t.phone.like(term))
      ..orderBy([(t) => OrderingTerm(expression: t.name, mode: OrderingMode.asc)])
      ..limit(10);
    return q.get();
  }

  /// Finds customer by exact phone number
  Future<Customer?> findCustomerByPhone(String phone) async {
    final clean = phone.trim();
    if (clean.isEmpty) return null;
    return (_db.select(_db.customers)..where((t) => t.phone.equals(clean))).getSingleOrNull();
  }

  /// Finds customer by exact name (case-insensitive)
  Future<Customer?> findCustomerByName(String name) async {
    final clean = name.trim().toLowerCase();
    if (clean.isEmpty) return null;
    return (_db.select(_db.customers)..where((t) => t.name.lower().equals(clean))).getSingleOrNull();
  }

  /// Finds or creates a customer. Updates missing phone number if newly provided.
  Future<String> upsertCustomer({
    required String name,
    String? phone,
    String? notes,
  }) async {
    final cleanName = name.trim();
    final cleanPhone = phone?.trim();

    // 1. Check by phone first if provided
    Customer? existing;
    if (cleanPhone != null && cleanPhone.isNotEmpty) {
      existing = await findCustomerByPhone(cleanPhone);
    }

    // 2. If not found by phone, check by name
    if (existing == null && cleanName.isNotEmpty) {
      existing = await findCustomerByName(cleanName);
    }

    final now = DateTime.now();

    if (existing != null) {
      final matched = existing;
      // If customer exists but had no phone (or user updated phone), update it
      if (cleanPhone != null && cleanPhone.isNotEmpty && (matched.phone == null || matched.phone!.isEmpty)) {
        await (_db.update(_db.customers)..where((t) => t.id.equals(matched.id))).write(
          CustomersCompanion(
            phone: Value(cleanPhone),
            updatedAt: Value(now),
          ),
        );
      }
      return matched.id;
    }

    // 3. Create new customer
    final newId = _uuid.v4();
    await _db.into(_db.customers).insert(
          CustomersCompanion(
            id: Value(newId),
            name: Value(cleanName.isNotEmpty ? cleanName : 'Customer ${cleanPhone ?? ""}'),
            phone: Value(cleanPhone),
            notes: Value(notes?.trim()),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    return newId;
  }
}
