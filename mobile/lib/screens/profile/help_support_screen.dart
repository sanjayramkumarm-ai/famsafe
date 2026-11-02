import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_info.dart';
import '../../providers/auth_provider.dart';
import '../trusted/trusted_widgets.dart';
import 'contact_actions.dart';
import 'settings_widgets.dart';

class _Faq {
  const _Faq(this.q, this.a);
  final String q;
  final String a;
}

const _faqs = [
  _Faq("My location is not updating.",
      "Check that location permission is allowed and GPS is on (Settings > Location Permissions). Turn off battery saving for FamSafe, make sure you have internet, and check that you have allowed sharing in your family."),
  _Faq("How do I stop sharing my location?",
      "Open the Family tab and turn off Share my location with this family. You can also leave the family, or end an active journey or SOS."),
  _Faq("What happens when I start an SOS?",
      "FamSafe alerts the trusted contacts you selected and shares your live location with them until you stop it. FamSafe does not contact the police or emergency services."),
  _Faq("Does FamSafe call the police?",
      "No. In an emergency, call 112 yourself. You can use the call button on this page."),
  _Faq("Why does my trusted contact show as not verified?",
      "A contact is verified after they enter the code sent to their phone. Open the contact and ask for a new code if it expired."),
  _Faq("How do I join a family?",
      "Ask the family owner for an invitation code, then open the Family tab and choose Join with Invite Code. Codes expire and can be used a limited number of times."),
  _Faq("How do I start a journey?",
      "Open the Journey tab, choose your destination and the contacts who can follow you, then start. Tracking stops when you end the journey."),
  _Faq("I forgot my password.",
      "If you are still signed in, use Change Password in your account settings. Password reset by email is not available yet, so contact support if you are locked out."),
  _Faq("How do I delete my account?",
      "Open Settings > Data Deletion Policy and press Request Account Deletion. Signing out does not delete your account."),
];

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  String _details(BuildContext context) {
    final user = context.read<AuthProvider>().user;
    return '\n\n---\nAccount: ${user?.email ?? ''}\nApp version: ${AppInfo.version} (${AppInfo.build})\n';
  }

  void _report(BuildContext context, {required String title, required String subject, required String to}) {
    final details = _details(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ReportSheet(title: title, subject: subject, to: to, details: details),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              color: trustedCard(context),
              child: ListTile(
                leading: Icon(Icons.call_outlined, color: Theme.of(context).colorScheme.error),
                title: Text('In an emergency, call ${AppInfo.emergencyNumber}'),
                subtitle: const Text('FamSafe does not contact emergency services for you.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openEmergencyDialer(context),
              ),
            ),
            SettingsGroup(title: 'Contact us', children: [
              SettingsTile(
                icon: Icons.mail_outline,
                title: 'Contact support',
                subtitle: AppInfo.supportEmail.isEmpty ? 'Support email not set up yet' : AppInfo.supportEmail,
                onTap: () => _report(context,
                    title: 'Contact support', subject: '${AppInfo.appName} - Support request', to: AppInfo.supportEmail),
              ),
              SettingsTile(
                icon: Icons.bug_report_outlined,
                title: 'Report a problem',
                subtitle: 'Something is not working',
                onTap: () => _report(context,
                    title: 'Report a problem', subject: '${AppInfo.appName} - Problem report', to: AppInfo.supportEmail),
              ),
              SettingsTile(
                icon: Icons.security_outlined,
                title: 'Report a security issue',
                subtitle: 'Tell us about a vulnerability or unauthorised access',
                onTap: () => _report(context,
                    title: 'Report a security issue', subject: '${AppInfo.appName} - Security issue', to: AppInfo.security),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
              child: Text('Frequently asked questions', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            ),
            Card(
              color: trustedCard(context),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (var i = 0; i < _faqs.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ExpansionTile(
                    shape: const Border(),
                    collapsedShape: const Border(),
                    title: Text(_faqs[i].q),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(_faqs[i].a, style: tt.bodyMedium?.copyWith(height: 1.45))],
                  ),
                ],
              ]),
            ),
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.title, required this.subject, required this.to, required this.details});
  final String title, subject, to, details;
  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.length < 10) {
      setState(() => _error = 'Please describe it in at least 10 characters.');
      return;
    }
    final ok = await composeEmail(context, to: widget.to, subject: widget.subject, body: text + widget.details);
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            maxLines: 5,
            maxLength: 1000,
            decoration: InputDecoration(
              hintText: 'Describe what happened',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 4),
          const Text('This opens your email app. Your message is sent only when you press send there. '
              'Do not include passwords.'),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(onPressed: _send, icon: const Icon(Icons.send_outlined), label: const Text('Continue')),
          ),
        ],
      ),
    );
  }
}