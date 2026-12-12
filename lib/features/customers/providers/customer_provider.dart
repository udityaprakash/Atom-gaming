import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../access/providers/access_provider.dart';
import '../data/customer_repository.dart';

final customerRepositoryProvider = Provider<CustomerRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return CustomerRepository(db);
});

class CustomerSearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) => state = query;
}

final customerSearchQueryProvider =
    NotifierProvider<CustomerSearchQueryNotifier, String>(
        CustomerSearchQueryNotifier.new);

class PaginatedCustomersState {
  final List<Customer> items;
  final bool isInitialLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final Object? error;

  const PaginatedCustomersState({
    this.items = const [],
    this.isInitialLoading = true,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.error,
  });

  PaginatedCustomersState copyWith({
    List<Customer>? items,
    bool? isInitialLoading,
    bool? isLoadingMore,
    bool? hasMore,
    Object? error,
    bool clearError = false,
  }) {
    return PaginatedCustomersState(
      items: items ?? this.items,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class PaginatedCustomersNotifier extends Notifier<PaginatedCustomersState> {
  static const int _pageSize = 25;
  int _generation = 0;

  @override
  PaginatedCustomersState build() {
    final query = ref.watch(customerSearchQueryProvider);
    final maxCustomers =
        ref.watch(accessLimitsProvider.select((l) => l.maxCustomers));
    Future.microtask(() => _loadInitial(query, maxCustomers));
    return const PaginatedCustomersState(isInitialLoading: true);
  }

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  Future<void> _loadInitial(String query, int maxCustomers) async {
    final gen = ++_generation;
    try {
      final page = await _repo.getCustomersPage(
        searchQuery: query,
        limit: _pageSize,
        offset: 0,
        maxCustomersCap: maxCustomers,
      );
      if (gen != _generation) return;
      state = PaginatedCustomersState(
        items: page,
        isInitialLoading: false,
        isLoadingMore: false,
        hasMore: page.length == _pageSize && page.length < maxCustomers,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(isInitialLoading: false, error: e);
    }
  }

  Future<void> loadMore() async {
    if (state.isInitialLoading || state.isLoadingMore || !state.hasMore) return;
    final maxCustomers = ref.read(accessLimitsProvider).maxCustomers;
    if (state.items.length >= maxCustomers) {
      state = state.copyWith(hasMore: false);
      return;
    }

    final gen = _generation;
    final query = ref.read(customerSearchQueryProvider);
    state = state.copyWith(isLoadingMore: true);

    try {
      final nextPage = await _repo.getCustomersPage(
        searchQuery: query,
        limit: _pageSize,
        offset: state.items.length,
        maxCustomersCap: maxCustomers,
      );
      if (gen != _generation) return;
      final combined = [...state.items, ...nextPage];
      state = state.copyWith(
        items: combined,
        isLoadingMore: false,
        hasMore: nextPage.length == _pageSize && combined.length < maxCustomers,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(isLoadingMore: false, error: e);
    }
  }

  Future<void> refresh() async {
    final query = ref.read(customerSearchQueryProvider);
    final maxCustomers = ref.read(accessLimitsProvider).maxCustomers;
    await _loadInitial(query, maxCustomers);
  }
}

final paginatedCustomersProvider =
    NotifierProvider<PaginatedCustomersNotifier, PaginatedCustomersState>(
        PaginatedCustomersNotifier.new);

final customersWithStatsStreamProvider =
    StreamProvider<List<CustomerWithStats>>((ref) {
  final repo = ref.watch(customerRepositoryProvider);
  final query = ref.watch(customerSearchQueryProvider);
  return repo.watchCustomersWithStats(searchQuery: query);
});

final customerStatsFamilyProvider =
    FutureProvider.family<CustomerWithStats, String>((ref, customerId) {
  final repo = ref.watch(customerRepositoryProvider);
  return repo.getCustomerStats(customerId);
});

final customerSessionsFamilyProvider =
    FutureProvider.family<List<CustomerSessionSummary>, String>(
        (ref, customerId) {
  final repo = ref.watch(customerRepositoryProvider);
  return repo.getCustomerSessions(customerId);
});

class PaginatedCustomerSessionsState {
  final List<CustomerSessionSummary> items;
  final bool isInitialLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final Object? error;

  const PaginatedCustomerSessionsState({
    this.items = const [],
    this.isInitialLoading = true,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.error,
  });

  PaginatedCustomerSessionsState copyWith({
    List<CustomerSessionSummary>? items,
    bool? isInitialLoading,
    bool? isLoadingMore,
    bool? hasMore,
    Object? error,
  }) {
    return PaginatedCustomerSessionsState(
      items: items ?? this.items,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: error ?? this.error,
    );
  }
}

class PaginatedCustomerSessionsNotifier
    extends Notifier<PaginatedCustomerSessionsState> {
  static const int _pageSize = 25;
  final String customerId;
  int _generation = 0;

  PaginatedCustomerSessionsNotifier(this.customerId);

  @override
  PaginatedCustomerSessionsState build() {
    Future.microtask(() => _loadInitial());
    return const PaginatedCustomerSessionsState(isInitialLoading: true);
  }

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  Future<void> _loadInitial() async {
    final gen = ++_generation;
    try {
      final page = await _repo.getCustomerSessionsPage(
        customerId: customerId,
        limit: _pageSize,
        offset: 0,
      );
      if (gen != _generation) return;
      state = PaginatedCustomerSessionsState(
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
      final nextPage = await _repo.getCustomerSessionsPage(
        customerId: customerId,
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

final paginatedCustomerSessionsProvider = NotifierProvider.family<
    PaginatedCustomerSessionsNotifier,
    PaginatedCustomerSessionsState,
    String>(
  (customerId) => PaginatedCustomerSessionsNotifier(customerId),
);
