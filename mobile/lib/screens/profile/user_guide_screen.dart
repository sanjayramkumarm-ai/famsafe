import 'package:flutter/material.dart';
import '../trusted/trusted_widgets.dart';

class _Guide {
  const _Guide(this.icon, this.title, this.steps);
  final IconData icon;
  final String title;
  final List<String> steps;
}

const _guides = [
  _Guide(Icons.person_add_alt_1_outlined, 'Create a FamSafe account', [
    'Open the app and choose Register.',
    'Enter your name, email, phone number and a strong password.',
    'Submit the form, then sign in with your email and password.',
    'Open Settings to add a profile photo and review your details.',
  ]),
  _Guide(Icons.family_restroom_outlined, 'Set up a family', [
    'Open the Family tab.',
    'To start a new family, choose Create Family and give it a name.',
    'To join one, choose Join with Invite Code and enter the code the owner gave you.',
    'Owners can press Invite to create a code. Pick how long it lasts and how many people can use it.',
    'Copy or share the code right away. For security it cannot be shown again later.',
  ]),
  _Guide(Icons.people_outline, 'Add trusted contacts', [
    'Open Settings and choose Trusted Contacts.',
    'Add a contact with their name and phone number.',
    'Ask them for the verification code sent to their phone and enter it.',
    'Choose which contacts should receive your SOS alerts.',
    'Edit or delete a contact at any time.',
  ]),
  _Guide(Icons.location_on_outlined, 'Share your live location', [
    'Allow location permission when the app asks, and keep GPS on.',
    'Open the Family tab and turn on Share my location with this family.',
    'Open the Map tab to see family members who are sharing.',
    'Turn the switch off whenever you want to stop sharing.',
  ]),
  _Guide(Icons.route_outlined, 'Start journey tracking', [
    'Open the Journey tab.',
    'Search for your destination and choose the contacts who can follow you.',
    'Start the journey and allow the location permission if asked.',
    'Check in when asked, and end the journey when you arrive. Tracking stops when you end it.',
  ]),
  _Guide(Icons.sos_outlined, 'Activate Emergency SOS', [
    'Make sure you have trusted contacts selected for SOS.',
    'Open the SOS screen and follow the on-screen steps to start an alert.',
    'Your selected contacts receive your alert and live location.',
    'FamSafe does not call the police. Call 112 yourself in an emergency.',
    'Stop the SOS when you are safe.',
  ]),
  _Guide(Icons.notifications_none, 'Manage notifications', [
    'Open Settings and choose Notification Preferences.',
    'Turn each type of alert on or off.',
    'If you do not get alerts, check that notifications are allowed for FamSafe in your phone settings.',
  ]),
  _Guide(Icons.shield_outlined, 'Change privacy settings', [
    'Open Settings and choose Location Permissions to control location access.',
    'Open the Family tab to choose which family you share with.',
    'Use Change Password to update your password.',
    'To remove your data, use the Data Deletion Policy page.',
  ]),
  _Guide(Icons.build_outlined, 'Fix location permission problems', [
    'Open your phone Settings, then Apps, then FamSafe, then Permissions.',
    'Set Location to Allow while using the app, or Allow all the time if you want sharing to continue in the background.',
    'Turn on GPS or Location in your quick settings.',
    'Turn off battery saving or Optimise battery use for FamSafe.',
    'Reopen the app and check Settings > Location Permissions.',
  ]),
];

class UserGuideScreen extends StatelessWidget {
  const UserGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('User Guide')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text('Tap a topic to see the steps.', style: tt.bodyMedium),
            const SizedBox(height: 12),
            for (final g in _guides)
              Card(
                color: trustedCard(context),
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: Icon(g.icon, color: cs.primary),
                  title: Text(g.title),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < g.steps.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          CircleAvatar(
                            radius: 11,
                            backgroundColor: cs.primary.withAlpha(50),
                            child: Text('${i + 1}', style: const TextStyle(fontSize: 12)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(g.steps[i], style: tt.bodyMedium?.copyWith(height: 1.4))),
                        ]),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }
}