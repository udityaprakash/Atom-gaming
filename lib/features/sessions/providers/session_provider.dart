import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/services/alarm_service.dart';
import '../data/session_repository.dart';

final sessionRepositoryProvider = Provider<SessionRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final alarmService = ref.watch(alarmServiceProvider);
  return SessionRepository(db, alarmService);
});

final activeRoomSessionsStreamProvider = StreamProvider<List<ActiveRoomSession>>((ref) {
  final repo = ref.watch(sessionRepositoryProvider);
  return repo.watchActiveRoomSessions();
});

final activeRoomSessionsMapProvider = Provider<Map<String, ActiveRoomSession>>((ref) {
  final sessionsAsync = ref.watch(activeRoomSessionsStreamProvider);
  return sessionsAsync.maybeWhen(
    data: (sessions) => {for (var s in sessions) s.room.id: s},
    orElse: () => {},
  );
});

final dashboardStatsStreamProvider = StreamProvider<DashboardStats>((ref) {
  final repo = ref.watch(sessionRepositoryProvider);
  return repo.watchDashboardStats();
});

final unpaidSessionsStreamProvider = StreamProvider<List<UnpaidSessionItem>>((ref) {
  final repo = ref.watch(sessionRepositoryProvider);
  return repo.watchUnpaidSessions();
});

final unpaidSessionsCountStreamProvider = StreamProvider<int>((ref) {
  final repo = ref.watch(sessionRepositoryProvider);
  return repo.watchUnpaidSessionsCount();
});

class PaginatedListState<T> {
  final List<T> items;
  final bool isInitialLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final Object? error;

  const PaginatedListState({
    this.items = const [],
    this.isInitialLoading = true,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.error,
  });

  PaginatedListState<T> copyWith({
    List<T>? items,
    bool? isInitialLoading,
    bool? isLoadingMore,
    bool? hasMore,
    Object? error,
  }) {
    return PaginatedListState<T>(
      items: items ?? this.items,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: error ?? this.error,
    );
  }
}

class PaginatedUnpaidSessionsNotifier
    extends Notifier<PaginatedListState<UnpaidSessionItem>> {
  static const int _pageSize = 25;
  int _generation = 0;

  @override
  PaginatedListState<UnpaidSessionItem> build() {
    // Re-sync seamlessly whenever unpaid count changes (e.g. cash collected or new unpaid session)
    ref.listen<AsyncValue<int>>(unpaidSessionsCountStreamProvider, (prev, next) {
      if (prev?.value != next.value) {
        Future.microtask(() => refresh());
      }
    });
    Future.microtask(() => _loadInitial());
    return const PaginatedListState(isInitialLoading: true);
  }

  SessionRepository get _repo => ref.read(sessionRepositoryProvider);

  Future<void> _loadInitial() async {
    final gen = ++_generation;
    try {
      final page = await _repo.getUnpaidSessionsPage(
        limit: _pageSize,
        offset: 0,
      );
      if (gen != _generation) return;
      state = PaginatedListState(
        items: page,
        isInitialLoading: false,
        isLoadingMore: false,
        hasMore: page.length == _pageSize,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(isInitialLoading: false, error: e);
    }
  }

  Future<void> loadMore() async {
    if (state.isInitialLoading || state.isLoadingMore || !state.hasMore) return;
    final gen = _generation;
    state = state.copyWith(isLoadingMore: true);
    try {
      final nextPage = await _repo.getUnpaidSessionsPage(
        limit: _pageSize,
        offset: state.items.length,
      );
      if (gen != _generation) return;
      state = state.copyWith(
        items: [...state.items, ...nextPage],
        isLoadingMore: false,
        hasMore: nextPage.length == _pageSize,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(isLoadingMore: false, error: e);
    }
  }

  Future<void> refresh() => _loadInitial();
}

final paginatedUnpaidSessionsProvider = NotifierProvider<
    PaginatedUnpaidSessionsNotifier, PaginatedListState<UnpaidSessionItem>>(
  PaginatedUnpaidSessionsNotifier.new,
);

// Session History Notifiers
class SessionHistoryDatePresetNotifier extends Notifier<String> {
  @override
  String build() => 'ALL';
  void setPreset(String val) => state = val;
}

final sessionHistoryDatePresetProvider =
    NotifierProvider<SessionHistoryDatePresetNotifier, String>(SessionHistoryDatePresetNotifier.new);

class SessionHistoryCustomRangeNotifier extends Notifier<DateTimeRange?> {
  @override
  DateTimeRange? build() => null;
  void setRange(DateTimeRange? val) => state = val;
}

final sessionHistoryCustomRangeProvider =
    NotifierProvider<SessionHistoryCustomRangeNotifier, DateTimeRange?>(SessionHistoryCustomRangeNotifier.new);

class SessionHistoryPaymentStatusNotifier extends Notifier<String> {
  @override
  String build() => 'ALL';
  void setStatus(String val) => state = val;
}

final sessionHistoryPaymentStatusProvider =
    NotifierProvider<SessionHistoryPaymentStatusNotifier, String>(SessionHistoryPaymentStatusNotifier.new);

class SessionHistoryRoomIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void setRoomId(String? val) => state = val;
}

final sessionHistoryRoomIdProvider =
    NotifierProvider<SessionHistoryRoomIdNotifier, String?>(SessionHistoryRoomIdNotifier.new);

class SessionHistorySearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';
  void setQuery(String val) => state = val;
}

final sessionHistorySearchQueryProvider =
    NotifierProvider<SessionHistorySearchQueryNotifier, String>(SessionHistorySearchQueryNotifier.new);

({DateTime? startDate, DateTime? endDate}) _resolveHistoryDateRange(
  String preset,
  DateTimeRange? customRange,
) {
  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day);
  final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);

  switch (preset) {
    case 'TODAY':
      return (startDate: todayStart, endDate: todayEnd);
    case 'YESTERDAY':
      final yesterday = now.subtract(const Duration(days: 1));
      return (
        startDate: DateTime(yesterday.year, yesterday.month, yesterday.day),
        endDate: DateTime(
            yesterday.year, yesterday.month, yesterday.day, 23, 59, 59),
      );
    case 'THIS_WEEK':
      final monday = now.subtract(Duration(days: now.weekday - 1));
      return (
        startDate: DateTime(monday.year, monday.month, monday.day),
        endDate: todayEnd,
      );
    case 'THIS_MONTH':
      return (
        startDate: DateTime(now.year, now.month, 1),
        endDate: todayEnd,
      );
    case 'CUSTOM':
      if (customRange != null) {
        return (
          startDate: DateTime(customRange.start.year, customRange.start.month,
              customRange.start.day),
          endDate: DateTime(customRange.end.year, customRange.end.month,
              customRange.end.day, 23, 59, 59),
        );
      }
      return (startDate: null, endDate: null);
    case 'ALL':
    default:
      return (startDate: null, endDate: null);
  }
}

class PaginatedSessionHistoryNotifier
    extends Notifier<PaginatedListState<HistoricalSessionItem>> {
  static const int _pageSize = 25;
  int _generation = 0;

  @override
  PaginatedListState<HistoricalSessionItem> build() {
    final preset = ref.watch(sessionHistoryDatePresetProvider);
    final customRange = ref.watch(sessionHistoryCustomRangeProvider);
    final paymentStatus = ref.watch(sessionHistoryPaymentStatusProvider);
    final roomId = ref.watch(sessionHistoryRoomIdProvider);
    final query = ref.watch(sessionHistorySearchQueryProvider);

    // Refresh silently when active session count or unpaid count changes
    ref.listen<AsyncValue<int>>(unpaidSessionsCountStreamProvider, (_, _) {
      Future.microtask(() => refresh());
    });

    final range = _resolveHistoryDateRange(preset, customRange);
    Future.microtask(() => _loadInitial(
          startDate: range.startDate,
          endDate: range.endDate,
          paymentStatus: paymentStatus,
          roomId: roomId,
          searchQuery: query,
        ));

    return const PaginatedListState(isInitialLoading: true);
  }

  SessionRepository get _repo => ref.read(sessionRepositoryProvider);

  Future<void> _loadInitial({
    DateTime? startDate,
    DateTime? endDate,
    required String paymentStatus,
    String? roomId,
    required String searchQuery,
  }) async {
    final gen = ++_generation;
    try {
      final page = await _repo.getSessionHistoryPage(
        startDate: startDate,
        endDate: endDate,
        paymentStatus: paymentStatus,
        roomId: roomId,
        searchQuery: searchQuery,
        limit: _pageSize,
        offset: 0,
      );
      if (gen != _generation) return;
      state = PaginatedListState(
        items: page,
        isInitialLoading: false,
        isLoadingMore: false,
        hasMore: page.length == _pageSize,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(isInitialLoading: false, error: e);
    }
  }

  Future<void> loadMore() async {
    if (state.isInitialLoading || state.isLoadingMore || !state.hasMore) return;
    final gen = _generation;
    final range = _resolveHistoryDateRange(
      ref.read(sessionHistoryDatePresetProvider),
      ref.read(sessionHistoryCustomRangeProvider),
    );
    state = state.copyWith(isLoadingMore: true);

    try {
      final nextPage = await _repo.getSessionHistoryPage(
        startDate: range.startDate,
        endDate: range.endDate,
        paymentStatus: ref.read(sessionHistoryPaymentStatusProvider),
        roomId: ref.read(sessionHistoryRoomIdProvider),
        searchQuery: ref.read(sessionHistorySearchQueryProvider),
        limit: _pageSize,
        offset: state.items.length,
      );
      if (gen != _generation) return;
      state = state.copyWith(
        items: [...state.items, ...nextPage],
        isLoadingMore: false,
        hasMore: nextPage.length == _pageSize,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(isLoadingMore: false, error: e);
    }
  }

  Future<void> refresh() async {
    final range = _resolveHistoryDateRange(
      ref.read(sessionHistoryDatePresetProvider),
      ref.read(sessionHistoryCustomRangeProvider),
    );
    await _loadInitial(
      startDate: range.startDate,
      endDate: range.endDate,
      paymentStatus: ref.read(sessionHistoryPaymentStatusProvider),
      roomId: ref.read(sessionHistoryRoomIdProvider),
      searchQuery: ref.read(sessionHistorySearchQueryProvider),
    );
  }
}

final paginatedSessionHistoryProvider = NotifierProvider<
    PaginatedSessionHistoryNotifier, PaginatedListState<HistoricalSessionItem>>(
  PaginatedSessionHistoryNotifier.new,
);

final sessionHistoryStreamProvider = StreamProvider<List<HistoricalSessionItem>>((ref) {
  final repo = ref.watch(sessionRepositoryProvider);
  final preset = ref.watch(sessionHistoryDatePresetProvider);
  final customRange = ref.watch(sessionHistoryCustomRangeProvider);
  final paymentStatus = ref.watch(sessionHistoryPaymentStatusProvider);
  final roomId = ref.watch(sessionHistoryRoomIdProvider);
  final query = ref.watch(sessionHistorySearchQueryProvider);

  final range = _resolveHistoryDateRange(preset, customRange);

  return repo.watchSessionHistory(
    startDate: range.startDate,
    endDate: range.endDate,
    paymentStatus: paymentStatus,
    roomId: roomId,
    searchQuery: query,
  );
});

final sessionTimelineFamilyProvider = FutureProvider.family<DetailedSessionTimeline, String>((ref, sessionId) {
  final repo = ref.watch(sessionRepositoryProvider);
  return repo.getSessionTimeline(sessionId);
});

/// A 1-second interval ticker that updates all live UI timers
final liveTimerTickerProvider = StreamProvider<DateTime>((ref) {
  return Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now());
});
