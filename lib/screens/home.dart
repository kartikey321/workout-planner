import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../firebase_config.dart';
import '../main.dart';
import '../stats.dart';
import 'body.dart';
import 'common.dart';
import 'history.dart';
import 'stats_tab.dart';
import 'workout_tab.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  static const _titles = ['Workout', 'History', 'Stats', 'Body'];

  Future<void> _export() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final json = await StoreScope.read(context).exportJson();
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/workout-export-${dateKey(istDate(DateTime.now()))}.json',
      );
      await file.writeAsString(json);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'Workout export',
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _signOut() async {
    final ok = await confirm(
      context,
      'Sign out?',
      'Changes made offline and not yet synced stay on this phone until you '
          'sign in again with the same account.',
      action: 'Sign out',
    );
    if (!ok) return;
    await FirebaseAuth.instance.signOut();
    if (!useEmulator) {
      // Lets the account picker show again. Harmless if it was never set up.
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => switch (v) {
              'plan' => addPlan(context),
              'export' => _export(),
              _ => _signOut(),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'plan', child: Text('Add my plan')),
              PopupMenuItem(value: 'export', child: Text('Export JSON')),
              PopupMenuItem(value: 'signOut', child: Text('Sign out')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (store.error != null)
            MaterialBanner(
              content: Text(store.error!),
              actions: [
                TextButton(
                  onPressed: () {
                    store.error = null;
                    setState(() {});
                  },
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: const [
                WorkoutTab(),
                HistoryTab(),
                StatsTab(),
                BodyTab(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(),
          NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.fitness_center),
                label: 'Workout',
              ),
              NavigationDestination(
                icon: Icon(Icons.history),
                label: 'History',
              ),
              NavigationDestination(
                icon: Icon(Icons.bar_chart),
                label: 'Stats',
              ),
              NavigationDestination(
                icon: Icon(Icons.monitor_weight_outlined),
                label: 'Body',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
