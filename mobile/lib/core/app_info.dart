/// Edit the values below before releasing the app.
/// Empty values are treated as "not configured" and the related buttons explain that.
class AppInfo {
  static const appName = 'FamSafe';
  static const tagline = 'Family Safety, Always';
  static const version = '1.0.0'; // keep in sync with pubspec.yaml
  static const build = '1';
  static const developer = 'FamSafe Team';
  static const copyright = '(c) 2026 FamSafe. All rights reserved.';

  // TODO: fill these in. Example: 'support@yourdomain.com'
  static const supportEmail = '';
  static const securityEmail = ''; // falls back to supportEmail when empty
  static const privacyEmail = ''; // falls back to supportEmail when empty
  static const website = ''; // example: 'https://yourdomain.com'
  static const shareLink = ''; // Play Store or download link

  static const policyUpdated = '2 November 2026';
  static const emergencyNumber = '112';
  static const showDraftNotice = true; // set false once policies are legally reviewed

  static String get security => securityEmail.isNotEmpty ? securityEmail : supportEmail;
  static String get privacy => privacyEmail.isNotEmpty ? privacyEmail : supportEmail;

  static const shareMessage =
      'I use FamSafe to stay connected with my family. Share your location with people you choose and alert trusted contacts if you need help.';

  static String get shareText =>
      shareLink.isNotEmpty ? '$shareMessage\n\nDownload FamSafe: $shareLink' : shareMessage;
}