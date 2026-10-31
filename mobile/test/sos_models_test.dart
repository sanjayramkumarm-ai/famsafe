import 'package:flutter_test/flutter_test.dart';
import 'package:famsafe/screens/sos/sos_api.dart';

void main() {
  test('only a provider-confirmed status is labelled delivered', () {
    expect(deliveryLabel('delivered'), contains('confirmed'));
    expect(deliveryLabel('sent'), isNot(contains('Delivered')));
    expect(deliveryLabel('sent'), contains('not confirmed'));
    expect(deliveryLabel('failed'), contains('Failed'));
    expect(deliveryLabel('sandbox'), contains('not sent'));
  });

  test('an unknown status is never shown as success', () {
    final l = deliveryLabel('something-new');
    expect(l, 'Status unknown');
    expect(l.toLowerCase(), isNot(contains('delivered')));
  });

  test('alert info parses server JSON, including missing sharing data', () {
    final a = SosAlertInfo.fromJson({
      'id': 'a1', 'alertCode': 'SOS-1', 'status': 'active', 'mode': 'sandbox',
      'locationAvailable': true, 'createdAt': '2026-01-01T10:00:00.000Z',
      'sharing': {'active': true, 'expiresAt': '2026-01-01T11:00:00.000Z'},
    }, recipients: SosAlertInfo.parseRecipients([
      {'contactName': 'Asha', 'channel': 'sms', 'kind': 'alert', 'status': 'sent'},
    ]));
    expect(a.isActive, true);
    expect(a.sharingActive, true);
    expect(a.recipients.single.name, 'Asha');

    final b = SosAlertInfo.fromJson({'id': 'b', 'status': 'cancelled'});
    expect(b.isActive, false);
    expect(b.sharingActive, false);
    expect(b.locationAvailable, false);
  });

  test('recipients with no status are reported as unknown, not delivered', () {
    final r = SosAlertInfo.parseRecipients([{'name': 'X'}]);
    expect(r.single.status, 'unknown');
    expect(deliveryLabel(r.single.status), 'Status unknown');
  });
}