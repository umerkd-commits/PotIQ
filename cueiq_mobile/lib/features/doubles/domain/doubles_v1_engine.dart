import '../../snooker/domain/snooker_actions.dart';
import 'doubles_state.dart';
import 'doubles_table.dart';
import 'doubles_visit.dart';

/// Doubles Snooker V1. Visits follow A1, B1, A2, B2.
///
/// The player at the table continues until a miss, foul, or other normal end of visit.
class DoublesV1Engine {
  const DoublesV1Engine._();

  static DoublesApplyResult apply(DoublesMatch match, SnookerAction action) {
    return DoublesTable.apply(match, action, const DoublesV1Visit());
  }
}
