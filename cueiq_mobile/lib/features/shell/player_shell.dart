import 'package:material_ui/material_ui.dart';

import '../authentication/auth_repository.dart';
import '../home/home_screen.dart';
import '../player_profile/profile_screen.dart';

class PlayerShell extends StatefulWidget {
  const PlayerShell({
    super.key,
    required this.account,
    required this.repository,
  });

  final PlayerAccount account;
  final AuthRepository repository;

  @override
  State<PlayerShell> createState() => _PlayerShellState();
}

class _PlayerShellState extends State<PlayerShell> {
  var _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(account: widget.account),
      ProfileScreen(
        account: widget.account,
        onSignOut: widget.repository.signOut,
      ),
    ];
    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
