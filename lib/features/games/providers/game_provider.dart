import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../access/providers/access_provider.dart';
import '../data/game_repository.dart';

export '../data/game_repository.dart';

/// Stream provider for all games (including inactive)
final allGamesStreamProvider = StreamProvider<List<Game>>((ref) {
  final repo = ref.watch(gameRepositoryProvider);
  return repo.watchAllGames(activeOnly: false);
});

/// Stream provider for active games only
final activeGamesStreamProvider = StreamProvider<List<Game>>((ref) {
  final repo = ref.watch(gameRepositoryProvider);
  return repo.watchAllGames(activeOnly: true);
});

/// Set of game IDs permitted by the current plan's `maxGames` limit.
final allowedGameIdsProvider = Provider<Set<String>>((ref) {
  final gamesAsync = ref.watch(allGamesStreamProvider);
  final maxGames = ref.watch(accessLimitsProvider.select((l) => l.maxGames));
  return gamesAsync.maybeWhen(
    data: (games) => games.take(maxGames).map((g) => g.id).toSet(),
    orElse: () => <String>{},
  );
});

/// Active games filtered to ONLY the top `maxGames` permitted by the plan.
/// Games beyond the limit disappear from session dropdowns.
final allowedActiveGamesProvider = Provider<AsyncValue<List<Game>>>((ref) {
  final activeAsync = ref.watch(activeGamesStreamProvider);
  final allowedIds = ref.watch(allowedGameIdsProvider);
  return activeAsync.whenData(
    (games) => games.where((g) => allowedIds.contains(g.id)).toList(),
  );
});

/// Platform filter state provider for the Games Catalog screen
class GamePlatformFilterNotifier extends Notifier<String> {
  @override
  String build() => 'All';

  void setPlatform(String platform) => state = platform;
}

final gamePlatformFilterProvider =
    NotifierProvider<GamePlatformFilterNotifier, String>(GamePlatformFilterNotifier.new);
