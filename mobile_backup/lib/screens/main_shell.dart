import 'package:flutter/material.dart';
import 'map/map_dashboard_screen.dart';
import 'family/family_screen.dart';
import 'journey/journey_screen.dart';
import 'alerts/alerts_screen.dart';
import 'profile/profile_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

final _tabs = const [
    MapDashboardScreen(),
    FamilyScreen(),
    JourneyScreen(),
    AlertsScreen(),
    ProfileScreen(),
  ];

@override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _tabs[_index],
      floatingActionButton: _index == 0
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.pushNamed(context, '/sos'),
              icon: const Icon(Icons.sos),
              label: const Text('SOS'),
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.map), label: 'Map'),
          NavigationDestination(icon: Icon(Icons.people), label: 'Family'),
          NavigationDestination(icon: Icon(Icons.route), label: 'Journey'),
          NavigationDestination(icon: Icon(Icons.notifications), label: 'Alerts'),
          NavigationDestination(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}
