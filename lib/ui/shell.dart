import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'day_screen.dart';
import 'register_screen.dart';
import 'settings_screen.dart';
import 'today_screen.dart';

/// The four places in the app: today's round, the day close, the register
/// and settings. A damaged record replaces all of them until it is dealt with.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (store.damaged != null) return const DamagedScreen();
    final pages = [
      TodayScreen(openSettings: () => setState(() => _tab = 3)),
      const DayScreen(),
      const RegisterScreen(),
      const SettingsScreen(),
    ];
    return Scaffold(
      body: SafeArea(child: pages[_tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.route_outlined), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.fact_check_outlined), label: 'Day close'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Register'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings'),
        ],
      ),
    );
  }
}
