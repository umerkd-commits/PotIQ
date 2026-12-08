import 'package:cueiq_mobile/app/potiq_app.dart';
import 'package:cueiq_mobile/features/authentication/presentation/register_screen.dart';
import 'package:cueiq_mobile/features/authentication/presentation/sign_in_screen.dart';
import 'package:cueiq_mobile/features/authentication/presentation/password_recovery_screen.dart';
import 'package:cueiq_mobile/features/player_profile/profile_screen.dart';
import 'package:cueiq_mobile/features/play/play_screen.dart';
import 'package:cueiq_mobile/features/subscriptions/domain/premium_entitlement.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_auth_repository.dart';

void main() {
  testWidgets('missing Supabase config explains setup', (tester) async {
    await tester.pumpWidget(
      const PotiqApp(
        authRepository: null,
        startupMessage: 'Add SUPABASE_URL and SUPABASE_ANON_KEY.',
      ),
    );

    expect(find.text('PotIQ'), findsOneWidget);
    expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
    expect(find.text('Sign in'), findsNothing);
  });

  testWidgets('a failed confirmation link stays on sign in', (tester) async {
    final auth = FakeAuthRepository();
    await tester.pumpWidget(PotiqApp(authRepository: auth));
    await tester.pump();

    auth.addAuthNotice(
      'This confirmation link has expired. Sign in if you already confirmed it, or register again.',
    );
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('expired'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('empty sign-in shows validation and does not enter home', (
    tester,
  ) async {
    await tester.pumpWidget(PotiqApp(authRepository: FakeAuthRepository()));

    await tester.tap(find.byKey(SignInScreen.submitKey));
    await tester.pump();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('No snooker matches yet.'), findsNothing);
  });

  testWidgets('password recovery requests a reset link', (tester) async {
    final auth = FakeAuthRepository();
    await tester.pumpWidget(PotiqApp(authRepository: auth));
    await tester.tap(find.byKey(SignInScreen.recoverPasswordKey));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(PasswordRecoveryScreen.emailKey),
      'alex@potiq.app',
    );
    await tester.tap(find.byKey(PasswordRecoveryScreen.submitKey));
    await tester.pumpAndSettle();

    expect(auth.requestedRecoveryEmail, 'alex@potiq.app');
    expect(
      find.text(
        'If an account exists for that email, a reset link has been sent.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('verified recovery callback allows a new password', (
    tester,
  ) async {
    final auth = FakeAuthRepository();
    await tester.pumpWidget(PotiqApp(authRepository: auth));
    await _signIn(tester);
    auth.beginPasswordRecovery();
    await tester.pumpAndSettle();

    expect(find.text('Choose a new password'), findsOneWidget);
    await tester.enterText(
      find.byKey(SetNewPasswordScreen.passwordKey),
      'newpassword123',
    );
    await tester.enterText(
      find.byKey(SetNewPasswordScreen.confirmationKey),
      'newpassword123',
    );
    await tester.tap(find.byKey(SetNewPasswordScreen.submitKey));
    await tester.pumpAndSettle();

    expect(auth.updatedPassword, 'newpassword123');
    expect(find.text('Hello, Alex Player'), findsOneWidget);
  });

  testWidgets('sign in opens the home dashboard', (tester) async {
    await tester.pumpWidget(PotiqApp(authRepository: FakeAuthRepository()));
    await _signIn(tester);

    expect(find.text('Hello, Alex Player'), findsOneWidget);
    expect(find.text('Start a Match'), findsOneWidget);
    expect(find.text('Your snooker record'), findsNothing);
    expect(find.text('Rankings'), findsWidgets);
    expect(find.text('Friends'), findsWidgets);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Profile'), findsWidgets);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Play'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Standard Snooker'), findsWidgets);
    for (final mode in const [
      'Standard Snooker',
      'Doubles Snooker',
      'Century',
      'Team Century',
      'Shootout',
      'Points Mode',
    ]) {
      await tester.scrollUntilVisible(find.text(mode), 180);
      expect(find.text(mode), findsOneWidget);
    }
    await tester.scrollUntilVisible(find.byKey(PlayScreen.startPointsKey), 180);
    await tester.tap(find.byKey(PlayScreen.startPointsKey));
    await tester.pumpAndSettle();
    expect(find.text('Unlock Points Mode with PotIQ Premium.'), findsOneWidget);
  });

  testWidgets('registration opens the profile identity', (tester) async {
    await tester.pumpWidget(PotiqApp(authRepository: FakeAuthRepository()));
    await tester.tap(find.byKey(SignInScreen.createAccountKey));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(RegisterScreen.nameKey), 'Sam Cue');
    await tester.enterText(find.byKey(RegisterScreen.usernameKey), 'sam_cue');
    await tester.enterText(
      find.byKey(RegisterScreen.emailKey),
      'sam@potiq.app',
    );
    await tester.enterText(
      find.byKey(RegisterScreen.passwordKey),
      'longenough',
    );
    await tester.tap(find.byKey(RegisterScreen.submitKey));
    await tester.pumpAndSettle();

    await tester.tap(
      find
          .descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Profile'),
          )
          .last,
    );
    await tester.pumpAndSettle();

    expect(find.text('Sam Cue'), findsWidgets);
    expect(find.text('sam_cue'), findsOneWidget);
    expect(find.text('sam@potiq.app'), findsOneWidget);
  });

  testWidgets('registration does not automatically start a Premium trial', (
    tester,
  ) async {
    final auth = FakeAuthRepository();
    final billing = _NoAutomaticTrialRepository();
    await tester.pumpWidget(
      PotiqApp(authRepository: auth, premiumRepository: billing),
    );
    await tester.tap(find.byKey(SignInScreen.createAccountKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(RegisterScreen.nameKey), 'Sam Cue');
    await tester.enterText(find.byKey(RegisterScreen.usernameKey), 'sam_cue');
    await tester.enterText(
      find.byKey(RegisterScreen.emailKey),
      'sam@potiq.app',
    );
    await tester.enterText(
      find.byKey(RegisterScreen.passwordKey),
      'longenough',
    );
    await tester.tap(find.byKey(RegisterScreen.submitKey));
    await tester.pumpAndSettle();

    expect(billing.purchaseCount, 0);
    expect(billing.lastEntitlement?.access, PremiumAccess.none);
  });

  testWidgets('log out returns to sign in', (tester) async {
    await tester.pumpWidget(PotiqApp(authRepository: FakeAuthRepository()));
    await _signIn(tester);

    await tester.tap(
      find
          .descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Profile'),
          )
          .last,
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(ProfileScreen.signOutKey), 200);
    await tester.tap(find.byKey(ProfileScreen.signOutKey));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Log out'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to your player account.'), findsOneWidget);
  });
}

class _NoAutomaticTrialRepository implements PremiumSubscriptionRepository {
  var purchaseCount = 0;
  PremiumEntitlement? lastEntitlement;

  @override
  Future<List<PremiumProduct>> loadProducts() async => const [];

  @override
  Future<PremiumEntitlement> refreshEntitlement() async {
    lastEntitlement = PremiumEntitlement.fromTrustedService({
      'state': 'none',
      'active': false,
    });
    return lastEntitlement!;
  }

  @override
  Future<void> purchase(String productId) async {
    purchaseCount++;
  }

  @override
  Future<void> restorePurchases() async {}

  @override
  Future<void> manageSubscription() async {}
}

Future<void> _signIn(WidgetTester tester) async {
  await tester.enterText(find.byKey(SignInScreen.emailKey), 'alex@potiq.app');
  await tester.enterText(find.byKey(SignInScreen.passwordKey), 'longenough');
  await tester.tap(find.byKey(SignInScreen.submitKey));
  await tester.pumpAndSettle();
}
