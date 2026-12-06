import 'package:drift/drift.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';

class AnalyticsOverviewData {
  final double totalBilledRevenue;
  final double actualCashCollected;
  final double outstandingUnpaid;
  final int totalSessions;
  final Duration averageSessionDuration;
  final double averageTicketSize;

  const AnalyticsOverviewData({
    required this.totalBilledRevenue,
    required this.actualCashCollected,
    required this.outstandingUnpaid,
    required this.totalSessions,
    required this.averageSessionDuration,
    required this.averageTicketSize,
  });
}

class RoomAnalyticsMetric {
  final String roomId;
  final String roomName;
  final String equipmentType;
  final int sessionCount;
  final double totalBilledAmount;
  final Duration totalOccupiedDuration;
  final Duration averageDuration;
  final double occupancyPercentage;

  const RoomAnalyticsMetric({
    required this.roomId,
    required this.roomName,
    required this.equipmentType,
    required this.sessionCount,
    required this.totalBilledAmount,
    required this.totalOccupiedDuration,
    required this.averageDuration,
    required this.occupancyPercentage,
  });
}

class DailyRevenueDataPoint {
  final DateTime date;
  final double billedAmount;
  final double cashCollected;

  const DailyRevenueDataPoint({
    required this.date,
    required this.billedAmount,
    required this.cashCollected,
  });
}

class EquipmentRevenueShare {
  final String equipmentType;
  final double totalRevenue;
  final int sessionCount;

  const EquipmentRevenueShare({
    required this.equipmentType,
    required this.totalRevenue,
    required this.sessionCount,
  });
}

class BusinessInsightsData {
  final String? mostFrequentedRoom;
  final String? highestRevenueRoom;
  final int peakHour; // 0 to 23
  final double weekdayRevenue;
  final double weekendRevenue;

  const BusinessInsightsData({
    this.mostFrequentedRoom,
    this.highestRevenueRoom,
    required this.peakHour,
    required this.weekdayRevenue,
    required this.weekendRevenue,
  });
}

class DailyCashClosingReport {
  final DateTime date;
  final double cashFromTodaySessions;
  final double cashFromPastUnpaidSessions;
  final double totalCashInDrawer;
  final double todayUnpaidDebtAccrued;
  final double totalBilledToday;
  final int sessionsCountToday;

  const DailyCashClosingReport({
    required this.date,
    required this.cashFromTodaySessions,
    required this.cashFromPastUnpaidSessions,
    required this.totalCashInDrawer,
    required this.todayUnpaidDebtAccrued,
    required this.totalBilledToday,
    required this.sessionsCountToday,
  });
}

class AnalyticsRepository {
  final AppDatabase _db;

  AnalyticsRepository(this._db);

  /// Computes overall financial overview for a given date range using SQL aggregates.
  Future<AnalyticsOverviewData> getFinancialOverview({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final countExp = _db.sessions.id.count();
    final durSumExp = _db.sessions.totalDurationSeconds.sum();
    final amtSumExp = _db.sessions.totalAmount.sum();

    final query = _db.selectOnly(_db.sessions)
      ..addColumns([_db.sessions.paymentStatus, countExp, durSumExp, amtSumExp])
      ..where(_db.sessions.status.equals(AppConstants.sessionCompleted))
      ..groupBy([_db.sessions.paymentStatus]);

    if (startDate != null) {
      query.where(_db.sessions.startedAt.isBiggerOrEqualValue(startDate));
    }
    if (endDate != null) {
      query.where(_db.sessions.startedAt.isSmallerOrEqualValue(endDate));
    }

    final rows = await query.get();

    double totalBilled = 0.0;
    double actualCash = 0.0;
    double unpaidDebt = 0.0;
    int totalDurationSeconds = 0;
    int totalSessions = 0;

    for (final row in rows) {
      final status = row.read(_db.sessions.paymentStatus);
      final count = row.read(countExp) ?? 0;
      final durSum = row.read(durSumExp) ?? 0;
      final amtSum = row.read(amtSumExp) ?? 0.0;

      totalSessions += count;
      totalDurationSeconds += durSum;
      totalBilled += amtSum;

      if (status == AppConstants.paymentPaid) {
        actualCash += amtSum;
      } else {
        unpaidDebt += amtSum;
      }
    }

    final avgDuration = totalSessions > 0
        ? Duration(seconds: totalDurationSeconds ~/ totalSessions)
        : Duration.zero;
    final avgTicket = totalSessions > 0 ? (totalBilled / totalSessions).roundToDouble() : 0.0;

    return AnalyticsOverviewData(
      totalBilledRevenue: totalBilled,
      actualCashCollected: actualCash,
      outstandingUnpaid: unpaidDebt,
      totalSessions: totalSessions,
      averageSessionDuration: avgDuration,
      averageTicketSize: avgTicket,
    );
  }

  /// Calculates room-wise utilization and revenue breakdown
  Future<List<RoomAnalyticsMetric>> getRoomMetrics({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final rooms = await _db.select(_db.rooms).get();
    final result = <RoomAnalyticsMetric>[];

    final now = DateTime.now();
    final effectiveStart = startDate ?? DateTime(now.year, now.month, 1);
    final effectiveEnd = endDate ?? now;
    final totalRangeHours = effectiveEnd.difference(effectiveStart).inHours.clamp(1, 87600);

    for (final room in rooms) {
      final segmentsQuery = _db.select(_db.sessionSegments).join([
        innerJoin(_db.sessions, _db.sessions.id.equalsExp(_db.sessionSegments.sessionId)),
      ])..where(_db.sessionSegments.roomId.equals(room.id) &
                _db.sessions.status.equals(AppConstants.sessionCompleted));

      if (startDate != null) {
        segmentsQuery.where(_db.sessionSegments.startedAt.isBiggerOrEqualValue(startDate));
      }
      if (endDate != null) {
        segmentsQuery.where(_db.sessionSegments.startedAt.isSmallerOrEqualValue(endDate));
      }

      final rows = await segmentsQuery.get();
      int sessionCount = rows.length;
      double totalBilled = 0.0;
      int totalSeconds = 0;

      for (final row in rows) {
        final seg = row.readTable(_db.sessionSegments);
        final end = seg.endedAt ?? now;
        final dur = end.difference(seg.startedAt);
        totalSeconds += dur.inSeconds;
        totalBilled += seg.amount;
      }

      final occupiedHours = totalSeconds / 3600.0;
      final occupancyPct = (occupiedHours / totalRangeHours * 100.0).clamp(0.0, 100.0);
      final avgDuration = sessionCount > 0
          ? Duration(seconds: totalSeconds ~/ sessionCount)
          : Duration.zero;

      result.add(RoomAnalyticsMetric(
        roomId: room.id,
        roomName: room.roomName,
        equipmentType: room.equipmentType,
        sessionCount: sessionCount,
        totalBilledAmount: totalBilled,
        totalOccupiedDuration: Duration(seconds: totalSeconds),
        averageDuration: avgDuration,
        occupancyPercentage: double.parse(occupancyPct.toStringAsFixed(1)),
      ));
    }

    result.sort((a, b) => b.totalBilledAmount.compareTo(a.totalBilledAmount));
    return result;
  }

  /// Calculates revenue data points for the last [days] (default 7 days for trend chart)
  Future<List<DailyRevenueDataPoint>> getDailyRevenueTrend({int days = 7}) async {
    final now = DateTime.now();
    final firstDay = now.subtract(Duration(days: days - 1));
    final rangeStart = DateTime(firstDay.year, firstDay.month, firstDay.day);
    final rangeEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);

    final billedByDay = <DateTime, double>{};
    final collectedByDay = <DateTime, double>{};

    // Fetch only needed columns across the entire date window (2 queries instead of 2*days)
    final sessionRows = await (_db.selectOnly(_db.sessions)
          ..addColumns([_db.sessions.startedAt, _db.sessions.totalAmount])
          ..where(_db.sessions.status.equals(AppConstants.sessionCompleted) &
              _db.sessions.startedAt.isBiggerOrEqualValue(rangeStart) &
              _db.sessions.startedAt.isSmallerOrEqualValue(rangeEnd)))
        .get();

    for (final row in sessionRows) {
      final startedAt = row.read(_db.sessions.startedAt);
      final amount = row.read(_db.sessions.totalAmount) ?? 0.0;
      if (startedAt != null) {
        final dayKey = DateTime(startedAt.year, startedAt.month, startedAt.day);
        billedByDay[dayKey] = (billedByDay[dayKey] ?? 0.0) + amount;
      }
    }

    final paymentRows = await (_db.selectOnly(_db.payments)
          ..addColumns([_db.payments.paidAt, _db.payments.amountCollected])
          ..where(_db.payments.paidAt.isBiggerOrEqualValue(rangeStart) &
              _db.payments.paidAt.isSmallerOrEqualValue(rangeEnd)))
        .get();

    for (final row in paymentRows) {
      final paidAt = row.read(_db.payments.paidAt);
      final collected = row.read(_db.payments.amountCollected) ?? 0.0;
      if (paidAt != null) {
        final dayKey = DateTime(paidAt.year, paidAt.month, paidAt.day);
        collectedByDay[dayKey] = (collectedByDay[dayKey] ?? 0.0) + collected;
      }
    }

    final list = <DailyRevenueDataPoint>[];
    for (int i = days - 1; i >= 0; i--) {
      final day = now.subtract(Duration(days: i));
      final dayStart = DateTime(day.year, day.month, day.day);
      list.add(DailyRevenueDataPoint(
        date: dayStart,
        billedAmount: billedByDay[dayStart] ?? 0.0,
        cashCollected: collectedByDay[dayStart] ?? 0.0,
      ));
    }

    return list;
  }

  /// Computes revenue breakdown grouped by equipment type
  Future<List<EquipmentRevenueShare>> getEquipmentRevenueShare({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final rooms = await _db.select(_db.rooms).get();
    final map = <String, double>{};
    final countMap = <String, int>{};

    for (final room in rooms) {
      final segmentsQuery = _db.select(_db.sessionSegments).join([
        innerJoin(_db.sessions, _db.sessions.id.equalsExp(_db.sessionSegments.sessionId)),
      ])..where(_db.sessionSegments.roomId.equals(room.id) &
                _db.sessions.status.equals(AppConstants.sessionCompleted));

      if (startDate != null) {
        segmentsQuery.where(_db.sessionSegments.startedAt.isBiggerOrEqualValue(startDate));
      }
      if (endDate != null) {
        segmentsQuery.where(_db.sessionSegments.startedAt.isSmallerOrEqualValue(endDate));
      }

      final rows = await segmentsQuery.get();
      for (final row in rows) {
        final seg = row.readTable(_db.sessionSegments);
        map[room.equipmentType] = (map[room.equipmentType] ?? 0.0) + seg.amount;
        countMap[room.equipmentType] = (countMap[room.equipmentType] ?? 0) + 1;
      }
    }

    final result = map.entries.map((e) {
      return EquipmentRevenueShare(
        equipmentType: e.key,
        totalRevenue: e.value,
        sessionCount: countMap[e.key] ?? 0,
      );
    }).toList();

    result.sort((a, b) => b.totalRevenue.compareTo(a.totalRevenue));
    return result;
  }

  /// Computes business insights (peak hour, top room, weekday vs weekend revenue)
  Future<BusinessInsightsData> getBusinessInsights() async {
    final sessionRows = await (_db.selectOnly(_db.sessions)
          ..addColumns([_db.sessions.startedAt, _db.sessions.totalAmount])
          ..where(_db.sessions.status.equals(AppConstants.sessionCompleted)))
        .get();

    final hourDistribution = List<int>.filled(24, 0);
    double weekdayRev = 0.0;
    double weekendRev = 0.0;

    for (final row in sessionRows) {
      final startedAt = row.read(_db.sessions.startedAt);
      final totalAmount = row.read(_db.sessions.totalAmount) ?? 0.0;
      if (startedAt == null) continue;

      final hour = startedAt.hour;
      hourDistribution[hour]++;

      // 6 is Saturday, 7 is Sunday
      if (startedAt.weekday == DateTime.saturday ||
          startedAt.weekday == DateTime.sunday) {
        weekendRev += totalAmount;
      } else {
        weekdayRev += totalAmount;
      }
    }

    int peakHour = 0;
    int maxCount = -1;
    for (int h = 0; h < 24; h++) {
      if (hourDistribution[h] > maxCount) {
        maxCount = hourDistribution[h];
        peakHour = h;
      }
    }

    final roomMetrics = await getRoomMetrics();
    String? topRoom;
    String? mostFrequented;

    if (roomMetrics.isNotEmpty) {
      topRoom = roomMetrics.first.roomName;

      final sortedByVisits = List<RoomAnalyticsMetric>.from(roomMetrics)
        ..sort((a, b) => b.sessionCount.compareTo(a.sessionCount));
      mostFrequented = sortedByVisits.first.roomName;
    }

    return BusinessInsightsData(
      mostFrequentedRoom: mostFrequented,
      highestRevenueRoom: topRoom,
      peakHour: peakHour,
      weekdayRevenue: weekdayRev,
      weekendRevenue: weekendRev,
    );
  }

  /// Generates the Daily Cash Drawer Closing Report using SQL aggregates & join.
  Future<DailyCashClosingReport> getDailyCashClosing([DateTime? targetDate]) async {
    final date = targetDate ?? DateTime.now();
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = DateTime(date.year, date.month, date.day, 23, 59, 59);

    // 1. Sessions completed today (aggregated by paymentStatus)
    final countExp = _db.sessions.id.count();
    final sumAmountExp = _db.sessions.totalAmount.sum();
    final sessionGroups = await (_db.selectOnly(_db.sessions)
          ..addColumns([_db.sessions.paymentStatus, countExp, sumAmountExp])
          ..where(_db.sessions.status.equals(AppConstants.sessionCompleted) &
              _db.sessions.startedAt.isBiggerOrEqualValue(dayStart) &
              _db.sessions.startedAt.isSmallerOrEqualValue(dayEnd))
          ..groupBy([_db.sessions.paymentStatus]))
        .get();

    double totalBilledToday = 0.0;
    double todayUnpaidDebt = 0.0;
    int sessionsCountToday = 0;

    for (final row in sessionGroups) {
      final status = row.read(_db.sessions.paymentStatus);
      final count = row.read(countExp) ?? 0;
      final sum = row.read(sumAmountExp) ?? 0.0;
      sessionsCountToday += count;
      totalBilledToday += sum;
      if (status == AppConstants.paymentUnpaid) {
        todayUnpaidDebt += sum;
      }
    }

    // 2. All payments collected today joined with session startedAt (single query)
    final joinedPayments = await (_db.select(_db.payments).join([
      leftOuterJoin(
          _db.sessions, _db.sessions.id.equalsExp(_db.payments.sessionId)),
    ])
          ..where(_db.payments.paidAt.isBiggerOrEqualValue(dayStart) &
              _db.payments.paidAt.isSmallerOrEqualValue(dayEnd)))
        .get();

    double cashTodaySessions = 0.0;
    double cashPastUnpaid = 0.0;

    for (final row in joinedPayments) {
      final payment = row.readTable(_db.payments);
      final session = row.readTableOrNull(_db.sessions);
      if (session != null && session.startedAt.isBefore(dayStart)) {
        cashPastUnpaid += payment.amountCollected;
      } else {
        cashTodaySessions += payment.amountCollected;
      }
    }

    final totalCash = cashTodaySessions + cashPastUnpaid;

    return DailyCashClosingReport(
      date: dayStart,
      cashFromTodaySessions: cashTodaySessions,
      cashFromPastUnpaidSessions: cashPastUnpaid,
      totalCashInDrawer: totalCash,
      todayUnpaidDebtAccrued: todayUnpaidDebt,
      totalBilledToday: totalBilledToday,
      sessionsCountToday: sessionsCountToday,
    );
  }
}
