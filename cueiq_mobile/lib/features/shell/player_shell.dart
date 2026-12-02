import 'package:material_ui/material_ui.dart';

import '../authentication/auth_repository.dart';
import '../home/home_screen.dart';
import '../player_profile/profile_screen.dart';
import '../snooker/data/match_repository.dart';
import '../snooker/presentation/match_history_screen.dart';

class PlayerShell extends StatefulWidget {
  const PlayerShell({
    super.key,
    required this.account,
    required this.repository,
    required this.matches,
  });

  final PlayerAccount account;
  final AuthRepository repository;
  final MatchRepository matches;

  @override
  State<PlayerShell> createState() => _PlayerShellState();
}

class _PlayerShellState extends State<PlayerShell> {
  var _index = 0;
  String? _storageNotice;

  @override
  void initState() {
    super.initState();
    widget.matches.ensureProfile(widget.account).catchError((Object error) {
      if (mounted) {
        setState(() => _storageNotice = error.toString());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        account: widget.account,
        matches: widget.matches,
        storageNotice: _storageNotice,
      ),
      MatchHistoryScreen(account: widget.account, repository: widget.matches),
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
          NavigationDestination(icon: Icon(Icons.history), label: 'Matches'),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
