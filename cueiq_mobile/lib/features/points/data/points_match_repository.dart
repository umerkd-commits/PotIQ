import '../domain/points_game.dart';

abstract interface class PointsMatchRepository {
  Future<void> save(PointsGameState match);
  Future<PointsGameState?> load(String id);
  Future<List<PointsGameState>> loadAll();
}
