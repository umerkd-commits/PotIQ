import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../auth_repository.dart';
import '../auth_validators.dart';
import 'password_recovery_screen.dart';
import 'register_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.repository});

  final AuthRepository repository;

  static const emailKey = Key('sign-in-email');
  static const passwordKey = Key('sign-in-password');
  static const submitKey = Key('sign-in-submit');
  static const createAccountKey = Key('sign-in-create-account');
  static const recoverPasswordKey = Key('sign-in-recover-password');

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  StreamSubscription<String>? _notices;
  var _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _notices = widget.repository.authNotices.listen((message) {
      if (!mounted) {
        return;
      }
      setState(() => _error = message);
    });
  }

  @override
  void dispose() {
    _notices?.cancel();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final result = await widget.repository.signIn(
      email: _email.text,
      password: _password.text,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _submitting = false;
      _error = result.isSuccess ? null : result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 32),
            Text('PotIQ', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              'Sign in to your player account.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 32),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    key: SignInScreen.emailKey,
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Email'),
                    validator: AuthValidators.email,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: SignInScreen.passwordKey,
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(labelText: 'Password'),
                    validator: AuthValidators.password,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    key: SignInScreen.submitKey,
                    onPressed: _submitting ? null : _submit,
                    child: Text(_submitting ? 'Signing in…' : 'Sign in'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              key: SignInScreen.recoverPasswordKey,
              onPressed: _submitting
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PasswordRecoveryScreen(
                          repository: widget.repository,
                        ),
                      ),
                    ),
              child: const Text('Forgot password?'),
            ),
            TextButton(
              key: SignInScreen.createAccountKey,
              onPressed: _submitting
                  ? null
                  : () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              RegisterScreen(repository: widget.repository),
                        ),
                      );
                    },
              child: const Text('Create an account'),
            ),
          ],
        ),
      ),
    );
  }
}
