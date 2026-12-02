import 'package:material_ui/material_ui.dart';

import '../authentication/auth_repository.dart';
import '../friends/friends_screen.dart';
import '../home/home_screen.dart';
import '../play/play_screen.dart';
import '../player_profile/profile_screen.dart';
import '../rankings/rankings_screen.dart';
import '../snooker/data/match_records.dart';
import '../snooker/data/match_repository.dart';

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
  List<String> _playedModes = const [];

  @override
  void initState() {
    super.initState();
    widget.matches.ensureProfile(widget.account).catchError((Object error) {
      if (mounted) {
        setState(() => _storageNotice = error.toString());
      }
    });
    _loadModes();
  }

  Future<void> _loadModes() async {
    try {
      final matches = await widget.matches.listMatches(widget.account.id);
      if (!mounted) {
        return;
      }
      setState(() => _playedModes = _modesFrom(matches));
    } catch (_) {
      if (mounted) {
        setState(() => _playedModes = const []);
      }
    }
  }

  List<String> _modesFrom(List<SnookerMatch> matches) {
    if (matches.isEmpty) {
      return const [];
    }
    return const ['Standard Snooker'];
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        account: widget.account,
        matches: widget.matches,
        storageNotice: _storageNotice,
      ),
      PlayScreen(
        account: widget.account,
        matches: widget.matches,
        playedModes: _playedModes,
      ),
      const RankingsScreen(),
      const FriendsScreen(),
      ProfileScreen(
        account: widget.account,
        onSignOut: widget.repository.signOut,
      ),
    ];
    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) {
          setState(() => _index = index);
          if (index == 1) {
            _loadModes();
          }
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.play_arrow_outlined), label: 'Play'),
          NavigationDestination(icon: Icon(Icons.leaderboard_outlined), label: 'Rankings'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Friends'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }
}
