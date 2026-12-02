import 'package:cueiq_mobile/features/authentication/auth_validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('display name, username, email, and password rules', () {
    expect(AuthValidators.displayName('A'), isNotNull);
    expect(AuthValidators.displayName('Alex'), isNull);
    expect(AuthValidators.username('ab'), isNotNull);
    expect(AuthValidators.username('alex_1'), isNull);
    expect(AuthValidators.email('alex@potiq.app'), isNull);
    expect(AuthValidators.email('alex'), isNotNull);
    expect(AuthValidators.password('short'), isNotNull);
    expect(AuthValidators.password('longenough'), isNull);
  });
}
