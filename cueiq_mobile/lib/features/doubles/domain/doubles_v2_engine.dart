import '../../snooker/domain/snooker_actions.dart';
import 'doubles_state.dart';
import 'doubles_table.dart';
import 'doubles_visit.dart';

/// Doubles Snooker V2. Teammates swap after every successful pot.
///
/// A miss or foul ends the team visit. The next visit follows A1, B1, A2, B2.
class DoublesV2Engine {
  const DoublesV2Engine._();

  static DoublesApplyResult apply(DoublesMatch match, SnookerAction action) {
    return DoublesTable.apply(match, action, const DoublesV2Visit());
  }
}
