import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/providers/auth_provider.dart';
import '../../sessions/providers/session_provider.dart';
import '../data/access_repository.dart';
import '../models/access_entitlements.dart';

final accessRepositoryProvider = Provider<AccessRepository>((ref) {
  final authRepo = ref.watch(authRepositoryProvider);
  return AccessRepository(authRepo);
});

class AccessState {
  final AccessEntitlements entitlements;
  final bool isSyncing;
  final DateTime? lastSyncedAt;
  final DateTime? nextSyncAllowedAt;
  final String? lastError;

  const AccessState({
    this.entitlements = const AccessEntitlements(),
    this.isSyncing = false,
    this.lastSyncedAt,
    this.nextSyncAllowedAt,
    this.lastError,
  });

  int get cooldownSecondsRemaining {
    if (nextSyncAllowedAt == null) return 0;
    final diff = nextSyncAllowedAt!.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  AccessState copyWith({
    AccessEntitlements? entitlements,
    bool? isSyncing,
    DateTime? lastSyncedAt,
    DateTime? nextSyncAllowedAt,
    String? lastError,
    bool clearError = false,
  }) {
    return AccessState(
      entitlements: entitlements ?? this.entitlements,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      nextSyncAllowedAt: nextSyncAllowedAt ?? this.nextSyncAllowedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

class AccessNotifier extends Notifier<AccessState> {
  static const Duration _resumeCooldown = Duration(minutes: 15);
  String? _activeUserId;

  @override
  AccessState build() {
    ref.listen<AuthState>(authNotifierProvider, (previous, next) {
      if (next.isAuthenticated && next.user != null) {
        if (_activeUserId != next.user!.id) {
          _activeUserId = next.user!.id;
          Future.microtask(() => initializeAndSync());
        }
      } else if (!next.isAuthenticated && _activeUserId != null) {
        _activeUserId = null;
        Future.microtask(() => resetOnLogout());
      }
    });

    final currentAuth = ref.read(authNotifierProvider);
    if (currentAuth.isAuthenticated && currentAuth.user != null) {
      _activeUserId = currentAuth.user!.id;
      Future.microtask(() => initializeAndSync());
    }

    return const AccessState();
  }

  AccessRepository get _repo => ref.read(accessRepositoryProvider);

  /// Loads verified cached entitlements immediately (0ms), then syncs online.
  Future<void> initializeAndSync() async {
    final user = ref.read(authNotifierProvider).user;
    if (user == null) return;

    final cached = await _repo.loadCachedEntitlements(currentUser: user);
    state = state.copyWith(
      entitlements: cached.entitlements,
      lastSyncedAt: cached.lastSyncedAt,
      clearError: true,
    );
    await _enforceRoomLimits(cached.entitlements);

    await syncNow(silent: true);
  }

  Future<void> _enforceRoomLimits(AccessEntitlements entitlements) async {
    if (!entitlements.activity) return;
    try {
      await ref
          .read(sessionRepositoryProvider)
          .stopSessionsOnBlockedRooms(entitlements.limits.maxRooms);
    } catch (e) {
      debugPrint('Room limit enforcement notice: $e');
    }
  }

  /// Syncs access JWT from GET /api/v1/auth/access-info?time=<epoch>.
  Future<({bool success, String message})> syncNow({bool silent = false}) async {
    final authState = ref.read(authNotifierProvider);
    if (!authState.isAuthenticated || authState.user == null) {
      return (success: false, message: 'Please log in to sync access.');
    }

    if (state.isSyncing) {
      return (success: false, message: 'Sync already in progress.');
    }

    if (!silent) {
      final remaining = state.cooldownSecondsRemaining;
      if (remaining > 0) {
        return (
          success: false,
          message: 'Please wait ${remaining}s before retrying.',
        );
      }
    }

    state = state.copyWith(
      isSyncing: true,
      nextSyncAllowedAt: silent
          ? null
          : DateTime.now().add(const Duration(seconds: 30)),
      clearError: true,
    );
    try {
      final result = await _repo.fetchAndVerifyFromBackend(
        currentUser: authState.user,
      );
      state = state.copyWith(
        entitlements: result.entitlements,
        lastSyncedAt: result.syncedAt,
        isSyncing: false,
        clearError: true,
      );
      await _enforceRoomLimits(result.entitlements);
      return (success: true, message: result.message);
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      if (!silent) {
        debugPrint('Access sync error: $msg');
      }
      // Keep valid cached entitlements if offline, or re-validate cache
      final cached =
          await _repo.loadCachedEntitlements(currentUser: authState.user);
      state = state.copyWith(
        entitlements: cached.entitlements,
        isSyncing: false,
        lastError: msg,
      );
      return (success: false, message: msg);
    }
  }

  /// Refreshes on app resume only when cooldown has elapsed.
  Future<void> syncOnResume() async {
    final authState = ref.read(authNotifierProvider);
    if (!authState.isAuthenticated) return;

    final last = state.lastSyncedAt;
    if (last == null || DateTime.now().difference(last) >= _resumeCooldown) {
      await syncNow(silent: true);
    }
  }

  /// Manually applies an RS256-signed fallback token pasted in Settings.
  Future<({bool success, String message})> applyManualToken(
    String rawToken,
  ) async {
    final user = ref.read(authNotifierProvider).user;
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final result = await _repo.applyManualAccessToken(
        rawToken,
        currentUser: user,
      );
      state = state.copyWith(
        entitlements: result.entitlements,
        lastSyncedAt: result.syncedAt,
        isSyncing: false,
        clearError: true,
      );
      await _enforceRoomLimits(result.entitlements);
      return (success: true, message: result.message);
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(isSyncing: false, lastError: msg);
      return (success: false, message: msg);
    }
  }

  Future<void> resetOnLogout() async {
    await _repo.clearAccessCache();
    state = const AccessState();
  }
}

final accessNotifierProvider =
    NotifierProvider<AccessNotifier, AccessState>(AccessNotifier.new);

/// Synchronous 0ms check for any feature flag.
final featureEnabledProvider = Provider.family<bool, FeatureKey>((ref, key) {
  return ref.watch(
    accessNotifierProvider.select((s) => s.entitlements.isEnabled(key)),
  );
});

/// Synchronous 0ms access to numeric limits (maxRooms, maxCustomers, maxGames).
final accessLimitsProvider = Provider<AccessLimits>((ref) {
  return ref.watch(
    accessNotifierProvider.select((s) => s.entitlements.limits),
  );
});
