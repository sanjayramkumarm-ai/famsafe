class LegalSection {
  const LegalSection(this.heading, {this.paragraphs = const [], this.bullets = const []});
  final String heading;
  final List<String> paragraphs;
  final List<String> bullets;
}

const List<LegalSection> privacySections = [
  LegalSection('1. About this policy', paragraphs: [
    "This policy explains what information FamSafe collects, why we collect it and how it is used. FamSafe is a family safety app: it helps you share your location with people you choose and alert your trusted contacts if you need help.",
  ]),
  LegalSection('2. Information we collect', bullets: [
    "Account details: your name, email address, phone number and password. A profile photo is optional.",
    "Location: your device location, only when you have allowed location sharing, started a journey or started an SOS.",
    "Family details: the families you create or join, your role and whether you allow location sharing in each family.",
    "Trusted contacts: the names and phone numbers you add, and whether each number is verified.",
    "Journey data: start and end points, route, timings and check-ins for journeys you start.",
    "SOS data: when you started an SOS, which contacts were alerted and the location shared during it.",
    "Device data: a notification token so the app can send you alerts.",
    "Messages you send us: problem reports and support requests.",
  ]),
  LegalSection('3. Why we collect it', bullets: [
    "To run your account and keep you signed in.",
    "To show your location to the people you chose to share it with.",
    "To alert your trusted contacts when you start an SOS.",
    "To track a journey you started and warn your contacts if you do not arrive.",
    "To send notifications you have turned on.",
    "To answer your support requests and keep the app secure.",
  ]),
  LegalSection('4. How location is used', paragraphs: [
    "FamSafe asks for location permission before it uses your location. Location is shared only with the family members and trusted contacts you chose. You can stop sharing at any time from the Family tab, from Location Permissions in Settings, or by ending a journey or SOS.",
    "FamSafe does not track you in secret. Tracking stops when you end the journey or the SOS.",
  ]),
  LegalSection('5. Trusted contacts', paragraphs: [
    "You decide who your trusted contacts are. A contact may receive text messages from FamSafe asking them to verify their number, and alerts if you start an SOS. You can edit or delete a contact whenever you like.",
  ]),
  LegalSection('6. SOS alerts', paragraphs: [
    "When you start an SOS, FamSafe sends an alert and your live location to the trusted contacts you selected. FamSafe does not contact the police or any emergency service. In an emergency, call ${'112'} yourself.",
  ]),
  LegalSection('7. How we store and protect information', paragraphs: [
    "Your sign-in tokens are kept in your device's secure storage. Access to family and location data is limited to the people allowed to see it. No system is perfectly secure, so please use a strong password and keep your phone locked.",
  ]),
  LegalSection('8. Sharing with third parties', paragraphs: [
    "We do not sell your personal information. We use service providers only to run the app, for example to deliver text messages and push notifications and to provide maps and route search. They receive only what is needed for that purpose.",
  ]),
  LegalSection('9. How long we keep information', paragraphs: [
    "We keep your information while your account is active. When your account deletion request is completed, your personal data is deleted as described in the Data Deletion Policy, except where we must keep some records for legal or security reasons.",
  ]),
  LegalSection('10. Your rights', bullets: [
    "See and correct your profile information in Settings.",
    "Turn location sharing and notifications off at any time.",
    "Remove trusted contacts and leave families.",
    "Ask for your account and data to be deleted.",
    "Ask us questions about your privacy.",
  ]),
  LegalSection('11. Changes to this policy', paragraphs: [
    "If we change this policy we will update the date at the top. Please check it from time to time.",
  ]),
  LegalSection('12. Contact', paragraphs: [
    "For privacy questions, contact us using the details at the bottom of this page or in Help & Support.",
  ]),
];

const List<LegalSection> termsSections = [
  LegalSection('1. Introduction', paragraphs: [
    "FamSafe is a family safety app that lets you share your location with people you choose, track journeys and alert trusted contacts. By creating an account or using FamSafe you agree to these terms.",
  ]),
  LegalSection('2. Your responsibilities', bullets: [
    "Give accurate information when you register.",
    "Keep your password and phone secure.",
    "Only add people as contacts or family members with their knowledge.",
    "Use FamSafe lawfully and respectfully.",
  ]),
  LegalSection('3. Your account', paragraphs: [
    "You are responsible for activity on your account. Tell us straight away if you think someone else has accessed it. We may suspend accounts that break these terms or put others at risk.",
  ]),
  LegalSection('4. Location sharing', paragraphs: [
    "Location sharing is based on consent. You must have the agreement of anyone whose location you ask to see, and you must not use FamSafe to follow, monitor or harass anyone without their knowledge. Each person controls their own sharing and can turn it off at any time.",
  ]),
  LegalSection('5. Emergency SOS limitations', bullets: [
    "SOS sends an alert and your location to the trusted contacts you chose.",
    "FamSafe does not contact the police, ambulance or any other emergency service.",
    "In an emergency, call 112 first.",
    "Alerts depend on your phone signal, battery, location accuracy and your contacts' phones. We cannot guarantee that an alert will be delivered or seen.",
    "The SOS test option never sends a real alert.",
  ]),
  LegalSection('6. Journey tracking limitations', paragraphs: [
    "Journey tracking shares your progress with the contacts you chose until you end the journey. Location can be late or inaccurate because of signal, battery settings or your device. Do not rely on journey tracking as your only safety measure.",
  ]),
  LegalSection('7. Acceptable use', bullets: [
    "Do not send false SOS alerts or misuse alerts to contacts.",
    "Do not try to break, overload or gain unauthorised access to FamSafe.",
    "Do not use FamSafe to harm, stalk or threaten anyone.",
  ]),
  LegalSection('8. Service availability', paragraphs: [
    "We work to keep FamSafe available but it may be interrupted for maintenance, network problems or reasons outside our control. Features may change over time.",
  ]),
  LegalSection('9. Limitation of liability', paragraphs: [
    "FamSafe is a support tool and not a replacement for emergency services. To the extent allowed by law, we are not responsible for losses that result from delayed, missed or inaccurate alerts or locations, or from use of the app against these terms.",
  ]),
  LegalSection('10. Changes to these terms', paragraphs: [
    "We may update these terms. The date at the top shows when they last changed. Continuing to use FamSafe after a change means you accept the new terms.",
  ]),
  LegalSection('11. Contact', paragraphs: [
    "If you have questions about these terms, contact us using the details at the bottom of this page or in Help & Support.",
  ]),
];

const List<LegalSection> deletionSections = [
  LegalSection('How to request deletion', paragraphs: [
    "Press the Request Account Deletion button below. You will be asked to confirm, then your email app opens with a ready-made request. Send it from the email address you use for FamSafe so we can verify it is you.",
  ]),
  LegalSection('What will be deleted', bullets: [
    "Your profile: name, email, phone number and photo.",
    "Your trusted contacts and your SOS and journey settings.",
    "Your location history, journeys and check-ins.",
    "Your family memberships. Families you own may need a new owner first.",
    "Your notification token and sign-in sessions.",
  ]),
  LegalSection('What we may need to keep', paragraphs: [
    "We may keep a small amount of information where the law requires it or where it is needed to prevent fraud and abuse, for example security logs and records of a request. This is kept only for as long as necessary.",
  ]),
  LegalSection('What happens after deletion', bullets: [
    "You will be signed out and cannot sign in again with that account.",
    "Your family members will no longer see you in their family.",
    "Your trusted contacts will stop receiving alerts from you.",
    "Deleted data cannot be recovered.",
  ]),
  LegalSection('Timing and status', paragraphs: [
    "Your account is not deleted the moment you press the button. It is deleted after we verify and process your request. Tracking the status inside the app is not available yet, so we will reply by email.",
  ]),
  LegalSection('Signing out is not deleting', paragraphs: [
    "Signing out only ends your session on this phone. Your account, family and contacts stay as they are.",
  ]),
];