import 'doubles_records.dart';
import '../domain/doubles_state.dart';

/// Authenticated server path for a doubles match that is already stored on the phone.
abstract class DoublesRemote {
  Future<void> publishMatch(DoublesMatchRecord match);

  Future<void> publishAccepted(DoublesMatchRecord before, DoublesMatchRecord after);

  Future<List<DoublesMatchRecord>> listMatches(String userId, DoublesMode mode);

  Future<DoublesMatchRecord?> getMatch(String id);
}
