import 'package:flutter/material.dart';
import 'map/map_dashboard_screen.dart';
import 'family/family_screen.dart';
import 'journey/journey_screen.dart';
import 'alerts/alerts_screen.dart';
import 'profile/profile_screen.dart';
import 'sos/sos_controller.dart'; import 'journey/journey_controller.dart';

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
  void initState() {
    super.initState();
    // Restores an alert that was still active when the app was closed, and resumes location updates.
    WidgetsBinding.instance.addPostFrameCallback((_) { SosController.instance.restore(); JourneyController.instance.restore(); });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _tabs[_index],
      floatingActionButton: _index == 0
          ? ListenableBuilder(
              listenable: SosController.instance,
              builder: (context, _) {
                final active = SosController.instance.isActive;
                return FloatingActionButton.extended(
                  onPressed: () => Navigator.pushNamed(context, '/sos'),
                  icon: const Icon(Icons.sos),
                  label: Text(active ? 'SOS ACTIVE' : 'SOS'),
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                );
              },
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