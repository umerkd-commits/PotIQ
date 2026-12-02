import 'package:material_ui/material_ui.dart';

import '../auth_repository.dart';
import '../auth_validators.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.repository});

  final AuthRepository repository;

  static const nameKey = Key('register-name');
  static const usernameKey = Key('register-username');
  static const emailKey = Key('register-email');
  static const passwordKey = Key('register-password');
  static const submitKey = Key('register-submit');

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _submitting = false;
  String? _error;
  var _confirmationSent = false;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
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
      _confirmationSent = false;
    });
    final result = await widget.repository.register(
      displayName: _name.text,
      username: _username.text,
      email: _email.text,
      password: _password.text,
    );
    if (!mounted) {
      return;
    }
    if (result.isSuccess) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _submitting = false;
      _confirmationSent = result.confirmationRequired;
      _error = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'One PotIQ account is your player identity.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    key: RegisterScreen.nameKey,
                    controller: _name,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Display name'),
                    validator: AuthValidators.displayName,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: RegisterScreen.usernameKey,
                    controller: _username,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Username'),
                    validator: AuthValidators.username,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: RegisterScreen.emailKey,
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Email'),
                    validator: AuthValidators.email,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: RegisterScreen.passwordKey,
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: const InputDecoration(labelText: 'Password'),
                    validator: AuthValidators.password,
                  ),
                  if (_confirmationSent) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Check your email to confirm the account, then sign in.',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    key: RegisterScreen.submitKey,
                    onPressed: _submitting ? null : _submit,
                    child: Text(_submitting ? 'Creating account…' : 'Create account'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
