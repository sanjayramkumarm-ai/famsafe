import 'package:flutter_test/flutter_test.dart';
import 'package:famsafe/screens/journey/journey_api.dart';

JourneyInfo make({String status = 'active', bool open = true, DateTime? expected, DateTime? checkIn, int grace = 15}) {
  return JourneyInfo.fromJson({
    'id': 'j1',
    'journeyCode': 'JRN-1',
    'status': status,
    'open': open,
    'destinationName': 'Anna Nagar',
    'startedAt': DateTime.now().subtract(const Duration(minutes: 30)).toUtc().toIso8601String(),
    'expectedArrival': (expected ?? DateTime.now().add(const Duration(hours: 1))).toUtc().toIso8601String(),
    'lastCheckInAt': checkIn?.toUtc().toIso8601String(),
    'graceMinutes': grace,
    'destination': {'latitude': 13.085, 'longitude': 80.21},
  });
}

void main() {
  test('distance and duration formatting never invents values', () {
    expect(formatDistance(null), 'unavailable');
    expect(formatDistance(850), '850 m');
    expect(formatDistance(12345), '12 km');
    expect(formatDistance(2500), '2.5 km');
    expect(formatDuration(const Duration(seconds: 20)), 'less than 1 min');
    expect(formatDuration(const Duration(minutes: 45)), '45 min');
    expect(formatDuration(const Duration(minutes: 120)), '2 h');
    expect(formatDuration(const Duration(minutes: 135)), '2 h 15 min');
  });

  test('journey parses server JSON, including missing optional fields', () {
    final j = make();
    expect(j.open, true);
    expect(j.destPoint!.latitude, 13.085);
    expect(j.startPoint, isNull);
    expect(j.lastPoint, isNull);
    expect(j.routeDistanceM, isNull);
    expect(j.displayTitle, 'To Anna Nagar');
  });

  test('safety timer: on time, reminder, grace, contacts notified, confirmed late, ended', () {
    final now = DateTime.now();
    expect(make(expected: now.add(const Duration(hours: 1))).timerAt(now), JourneyTimer.onTime);
    expect(make(expected: now.add(const Duration(minutes: 5))).timerAt(now), JourneyTimer.reminder);
    expect(make(expected: now.subtract(const Duration(minutes: 5))).timerAt(now), JourneyTimer.grace);
    expect(make(status: 'missed_checkin', expected: now.subtract(const Duration(minutes: 30))).timerAt(now), JourneyTimer.contactsNotified);
    expect(make(expected: now.subtract(const Duration(minutes: 30)), checkIn: now.subtract(const Duration(minutes: 1))).timerAt(now), JourneyTimer.confirmedLate);
    expect(make(expected: now.subtract(const Duration(minutes: 30)), checkIn: now.subtract(const Duration(minutes: 60))).timerAt(now), JourneyTimer.grace);
    expect(make(status: 'completed', open: false).timerAt(now), JourneyTimer.ended);
  });

  test('places and routes parse; bad route points are dropped', () {
    final p = Place.fromJson({'id': '1', 'name': 'Marina Beach', 'address': 'Chennai', 'latitude': 13.05, 'longitude': 80.28});
    expect(p.point.longitude, 80.28);
    final r = RouteOption.fromJson({
      'distanceM': 1000, 'durationS': 120,
      'points': [[13.0, 80.2], [13.1, 80.3], 'bad', [1]],
    });
    expect(r.points.length, 2);
    expect(r.distanceM, 1000);
  });

  test('status and notification labels never claim more than is known', () {
    expect(statusLabel('missed_checkin'), 'Overdue');
    expect(statusLabel('completed'), 'Completed');
    expect(notificationLabel('overdue'), 'Not confirmed arrival');
    expect(notificationLabel('mystery'), 'mystery');
  });
}