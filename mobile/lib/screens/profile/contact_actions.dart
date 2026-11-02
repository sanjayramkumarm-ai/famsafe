import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_info.dart';

void showSnack(BuildContext c, String m) {
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
}

/// Opens the device email app with a pre-filled message.
/// Nothing is sent until the user presses send in their email app.
Future<bool> composeEmail(BuildContext context,
    {required String to, required String subject, required String body}) async {
  if (to.isEmpty) {
    showSnack(context, 'Support email is not set up yet. Please try again later.');
    return false;
  }
  final uri = Uri.parse('mailto:$to?subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}');
  try {
    if (await launchUrl(uri)) return true;
  } catch (_) {}
  await Clipboard.setData(ClipboardData(text: to));
  if (context.mounted) showSnack(context, 'No email app found. Address copied: $to');
  return false;
}

/// Opens the phone dialer with the emergency number. The user still has to press call.
Future<void> openEmergencyDialer(BuildContext context) async {
  try {
    if (await launchUrl(Uri.parse('tel:${AppInfo.emergencyNumber}'))) return;
  } catch (_) {}
  if (context.mounted) showSnack(context, 'Could not open the dialer. Dial ${AppInfo.emergencyNumber} manually.');
}