
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:stargazer/src/features/alerts/domain/alert_type.dart';
import 'package:stargazer/src/features/alerts/domain/transient_alert.dart';
import 'package:stargazer/src/features/alerts/data/alert_repository.dart';
import 'package:stargazer/src/features/settings/domain/user_settings.dart';

void main() {
  // -----------------------------------------------------------------------
  // AlertType
  // -----------------------------------------------------------------------
  group('AlertType', () {
    test('fromEventType maps GCN types correctly', () {
      expect(AlertType.fromEventType('grb', 'gcn'), AlertType.grb);
      expect(AlertType.fromEventType('gw', 'gcn'), AlertType.gw);
      expect(AlertType.fromEventType('neutrino', 'gcn'), AlertType.neutrino);
      expect(AlertType.fromEventType('xray', 'gcn'), AlertType.xray);
      expect(AlertType.fromEventType('frb', 'gcn'), AlertType.frb);
      expect(AlertType.fromEventType('supernova', 'gcn'), AlertType.supernova);
      expect(AlertType.fromEventType('optical', 'gcn'), AlertType.optical);
      expect(AlertType.fromEventType('other', 'gcn'), AlertType.gcnOther);
    });

    test('fromEventType maps NOAA types correctly', () {
      expect(
        AlertType.fromEventType('solar_flare', 'noaa'),
        AlertType.solarFlare,
      );
      expect(
        AlertType.fromEventType('geomagnetic', 'noaa'),
        AlertType.geomagnetic,
      );
    });

    test('fromEventType maps ALeRCE types correctly', () {
      expect(
        AlertType.fromEventType('supernova', 'alerce'),
        AlertType.alerceSn,
      );
      expect(
        AlertType.fromEventType('nova', 'alerce'),
        AlertType.alerceNova,
      );
    });

    test('fromEventType returns null for unknown source', () {
      expect(AlertType.fromEventType('grb', 'unknown'), isNull);
    });

    test('fromEventType returns null for unknown event type', () {
      expect(AlertType.fromEventType('banana', 'gcn'), isNull);
    });

    test('fromTopic finds correct type', () {
      expect(AlertType.fromTopic('astro_gcn_frb'), AlertType.frb);
      expect(AlertType.fromTopic('astro_noaa_solar_flare'), AlertType.solarFlare);
      expect(AlertType.fromTopic('astro_alerce_supernova'), AlertType.alerceSn);
    });

    test('fromTopic returns null for unknown topic', () {
      expect(AlertType.fromTopic('nonexistent'), isNull);
    });

    test('every AlertType has a unique fcmTopic', () {
      final topics = AlertType.values.map((t) => t.fcmTopic).toSet();
      expect(topics.length, AlertType.values.length);
    });
  });

  // -----------------------------------------------------------------------
  // TransientAlert.fromFcmData
  // -----------------------------------------------------------------------
  group('TransientAlert.fromFcmData', () {
    test('parses GCN notice payload', () {
      final data = <String, dynamic>{
        'source': 'gcn',
        'event_type': 'grb',
        'fcm_topic': 'astro_gcn_grb',
        'notice_id': 'swift_bat_12345',
        'notice_topic': 'gcn.notices.swift.bat',
        'subject': 'GCN: SWIFT / BAT — 2026-03-17 12:00:00',
        'event_time': '2026-03-17T12:00:00Z',
        'url': 'https://gcn.nasa.gov/notices/swift_bat_12345',
        'ra': '180.5',
        'dec': '-23.7',
        'magnitude': '',
      };

      final alert = TransientAlert.fromFcmData(data);

      expect(alert.source, 'gcn');
      expect(alert.alertType, AlertType.grb);
      expect(alert.id, 'gcn_swift_bat_12345');
      expect(alert.title, 'GCN: SWIFT / BAT — 2026-03-17 12:00:00');
      expect(alert.url, 'https://gcn.nasa.gov/notices/swift_bat_12345');
      expect(alert.raDeg, 180.5);
      expect(alert.decDeg, -23.7);
      expect(alert.magnitude, isNull); // empty string → null
      expect(alert.eventTime, DateTime.utc(2026, 3, 17, 12, 0, 0));
      expect(alert.read, false);
    });

    test('parses NOAA solar flare payload', () {
      final data = <String, dynamic>{
        'source': 'noaa',
        'event_type': 'solar_flare',
        'fcm_topic': 'astro_noaa_solar_flare',
        'flare_class': 'X2.1',
        'flare_id': 'flare_abc',
        'url': 'https://www.swpc.noaa.gov/',
      };

      final alert = TransientAlert.fromFcmData(data);

      expect(alert.source, 'noaa');
      expect(alert.alertType, AlertType.solarFlare);
      expect(alert.id, startsWith('noaa_flare_abc_'));
      expect(alert.title, 'Solar Flare: X2.1-class');
    });

    test('parses NOAA geomagnetic storm payload', () {
      final data = <String, dynamic>{
        'source': 'noaa',
        'event_type': 'geomagnetic',
        'fcm_topic': 'astro_noaa_geomagnetic',
        'kp_index': '7',
      };

      final alert = TransientAlert.fromFcmData(data);

      expect(alert.alertType, AlertType.geomagnetic);
      expect(alert.title, 'Geomagnetic Storm: Kp 7');
    });

    test('parses ALeRCE payload', () {
      final data = <String, dynamic>{
        'source': 'alerce',
        'event_type': 'supernova',
        'fcm_topic': 'astro_alerce_supernova',
        'alerce_oid': 'ZTF21abcdefg',
        'name': 'ZTF21abcdefg',
        'object_type': 'SNIa',
        'magnitude': '17.5',
        'ra': '210.12345',
        'dec': '45.67890',
        'url': 'https://alerce.online/object/ZTF21abcdefg',
      };

      final alert = TransientAlert.fromFcmData(data);

      expect(alert.source, 'alerce');
      expect(alert.alertType, AlertType.alerceSn);
      expect(alert.id, 'alerce_ZTF21abcdefg');
      expect(alert.title, 'ZTF21abcdefg');
      expect(alert.magnitude, 17.5);
      expect(alert.raDeg, closeTo(210.12345, 0.001));
      expect(alert.decDeg, closeTo(45.67890, 0.001));
    });

    test('builds body with magnitude and coordinates', () {
      final data = <String, dynamic>{
        'source': 'gcn',
        'event_type': 'supernova',
        'magnitude': '15.3',
        'ra': '120.0',
        'dec': '-30.0',
      };

      final alert = TransientAlert.fromFcmData(data);
      expect(alert.body, contains('Mag 15.3'));
      expect(alert.body, contains('RA 120.0° Dec -30.0°'));
    });

    test('body says "Tap for details" when no mag/coords', () {
      final data = <String, dynamic>{
        'source': 'gcn',
        'event_type': 'gw',
      };

      final alert = TransientAlert.fromFcmData(data);
      expect(alert.body, 'Tap for details');
    });

    test('defaults to gcnOther for unknown event type', () {
      final data = <String, dynamic>{
        'source': 'gcn',
        'event_type': 'banana',
      };

      final alert = TransientAlert.fromFcmData(data);
      expect(alert.alertType, AlertType.gcnOther);
    });

    test('defaults to "Transient Alert" title when no identifiers', () {
      final data = <String, dynamic>{
        'source': 'gcn',
        'event_type': 'other',
      };

      final alert = TransientAlert.fromFcmData(data);
      expect(alert.title, 'Transient Alert');
    });
  });

  // -----------------------------------------------------------------------
  // TransientAlert JSON round-trip
  // -----------------------------------------------------------------------
  group('TransientAlert JSON', () {
    test('toJson / fromJson round-trip preserves all fields', () {
      final original = TransientAlert(
        id: 'gcn_test_123',
        source: 'gcn',
        alertType: AlertType.frb,
        title: 'FRB 20260317A',
        body: 'Mag 16.0 · RA 45.0° Dec 12.0°',
        url: 'https://gcn.nasa.gov/notices/test',
        magnitude: 16.0,
        raDeg: 45.0,
        decDeg: 12.0,
        receivedAt: DateTime.utc(2026, 3, 17, 10, 0, 0),
        eventTime: DateTime.utc(2026, 3, 17, 9, 45, 0),
        read: true,
      );

      final json = original.toJson();
      final restored = TransientAlert.fromJson(json);

      expect(restored.id, original.id);
      expect(restored.source, original.source);
      expect(restored.alertType, original.alertType);
      expect(restored.title, original.title);
      expect(restored.body, original.body);
      expect(restored.url, original.url);
      expect(restored.magnitude, original.magnitude);
      expect(restored.raDeg, original.raDeg);
      expect(restored.decDeg, original.decDeg);
      expect(restored.receivedAt, original.receivedAt);
      expect(restored.eventTime, original.eventTime);
      expect(restored.read, original.read);
    });

    test('fromJson handles missing optional fields', () {
      final json = {
        'id': 'test_1',
        'source': 'gcn',
        'alertType': 'grb',
        'title': 'Test',
        'body': 'Body',
        'receivedAt': '2026-03-17T10:00:00.000Z',
      };

      final alert = TransientAlert.fromJson(json);
      expect(alert.url, '');
      expect(alert.magnitude, isNull);
      expect(alert.raDeg, isNull);
      expect(alert.decDeg, isNull);
      expect(alert.eventTime, isNull);
      expect(alert.read, false);
    });

    test('fromJson falls back to gcnOther for unknown alertType name', () {
      final json = {
        'id': 'test_2',
        'source': 'gcn',
        'alertType': 'nonexistent_type',
        'title': 'Test',
        'body': 'Body',
        'receivedAt': '2026-03-17T10:00:00.000Z',
      };

      final alert = TransientAlert.fromJson(json);
      expect(alert.alertType, AlertType.gcnOther);
    });
  });

  // -----------------------------------------------------------------------
  // AlertRepository
  // -----------------------------------------------------------------------
  group('AlertRepository', () {
    late Box box;
    late AlertRepository repo;

    setUp(() async {
      // Use a temporary in-memory Hive for each test.
      final dir = '${DateTime.now().microsecondsSinceEpoch}';
      Hive.init('/tmp/hive_test_$dir');
      box = await Hive.openBox('test_alerts_$dir');
      repo = AlertRepository(box);
    });

    tearDown(() async {
      await box.deleteFromDisk();
    });

    TransientAlert makeAlert(String id, {bool read = false}) {
      return TransientAlert(
        id: id,
        source: 'gcn',
        alertType: AlertType.grb,
        title: 'Alert $id',
        body: 'Body',
        url: '',
        receivedAt: DateTime.utc(2026, 3, 17),
        read: read,
      );
    }

    test('loadAll returns empty list on fresh box', () {
      expect(repo.loadAll(), isEmpty);
    });

    test('add and loadAll round-trip', () async {
      await repo.add(makeAlert('a'));
      await repo.add(makeAlert('b'));

      final loaded = repo.loadAll();
      expect(loaded.length, 2);
      // Newest first
      expect(loaded[0].id, 'b');
      expect(loaded[1].id, 'a');
    });

    test('add deduplicates by ID', () async {
      await repo.add(makeAlert('a'));
      await repo.add(makeAlert('a'));

      expect(repo.loadAll().length, 1);
    });

    test('markRead marks a single alert', () async {
      await repo.add(makeAlert('a'));
      await repo.add(makeAlert('b'));

      await repo.markRead('a');

      final alerts = repo.loadAll();
      final a = alerts.firstWhere((x) => x.id == 'a');
      final b = alerts.firstWhere((x) => x.id == 'b');
      expect(a.read, true);
      expect(b.read, false);
    });

    test('markAllRead marks everything', () async {
      await repo.add(makeAlert('a'));
      await repo.add(makeAlert('b'));

      await repo.markAllRead();

      final alerts = repo.loadAll();
      expect(alerts.every((a) => a.read), true);
    });

    test('clearAll empties the store', () async {
      await repo.add(makeAlert('a'));
      await repo.clearAll();

      expect(repo.loadAll(), isEmpty);
    });

    test('unreadCount returns correct count', () async {
      await repo.add(makeAlert('a'));
      await repo.add(makeAlert('b'));
      await repo.markRead('a');

      expect(repo.unreadCount(), 1);
    });

    test('caps at 500 alerts', () async {
      for (var i = 0; i < 510; i++) {
        await repo.add(makeAlert('alert_$i'));
      }

      final loaded = repo.loadAll();
      expect(loaded.length, 500);
      // Most recent should be first
      expect(loaded[0].id, 'alert_509');
    });
  });

  // -----------------------------------------------------------------------
  // UserSettings — alert-related fields
  // -----------------------------------------------------------------------
  group('UserSettings alert fields', () {
    test('defaults enable all alert types', () {
      const settings = UserSettings();
      expect(settings.enabledAlertTypes, containsAll(AlertType.values));
      expect(settings.alertMagnitudeThreshold, isNull);
    });

    test('toJson / fromJson round-trip with alert fields', () {
      final settings = UserSettings(
        enabledAlertTypes: {AlertType.grb, AlertType.frb},
        alertMagnitudeThreshold: 15.0,
      );

      final json = settings.toJson();
      final restored = UserSettings.fromJson(json);

      expect(restored.enabledAlertTypes, {AlertType.grb, AlertType.frb});
      expect(restored.alertMagnitudeThreshold, 15.0);
    });

    test('fromJson with null alertMagnitudeThreshold', () {
      final settings = const UserSettings();
      final json = settings.toJson();
      final restored = UserSettings.fromJson(json);

      expect(restored.alertMagnitudeThreshold, isNull);
    });

    test('fromJson without enabledAlertTypes defaults to all', () {
      // Simulates migration from before alert types were added.
      final json = <String, dynamic>{
        'enabledCategories': ['lunarPhases'],
        'minimumAltitude': 10.0,
      };

      final restored = UserSettings.fromJson(json);
      expect(restored.enabledAlertTypes, containsAll(AlertType.values));
    });

    test('copyWith alertMagnitudeThreshold can set to null', () {
      final settings = const UserSettings().copyWith(
        alertMagnitudeThreshold: () => 12.0,
      );
      expect(settings.alertMagnitudeThreshold, 12.0);

      final cleared = settings.copyWith(
        alertMagnitudeThreshold: () => null,
      );
      expect(cleared.alertMagnitudeThreshold, isNull);
    });

    test('copyWith enabledAlertTypes replaces the set', () {
      final modified = const UserSettings().copyWith(
        enabledAlertTypes: {AlertType.frb},
      );
      expect(modified.enabledAlertTypes, {AlertType.frb});
    });
  });

  // -----------------------------------------------------------------------
  // Magnitude filter logic (extracted from AlertsNotifier)
  // -----------------------------------------------------------------------
  group('Magnitude filter', () {
    List<TransientAlert> applyMagnitudeFilter(
      List<TransientAlert> alerts,
      double? threshold,
    ) {
      if (threshold == null) return alerts;
      return alerts.where((a) {
        if (a.magnitude == null) return true;
        return a.magnitude! <= threshold;
      }).toList();
    }

    TransientAlert alertWithMag(double? mag) {
      return TransientAlert(
        id: 'test_${mag ?? "null"}',
        source: 'gcn',
        alertType: AlertType.grb,
        title: 'Test',
        body: 'Body',
        url: '',
        magnitude: mag,
        receivedAt: DateTime.utc(2026, 3, 17),
      );
    }

    test('null threshold returns all alerts', () {
      final alerts = [
        alertWithMag(5.0),
        alertWithMag(20.0),
        alertWithMag(null),
      ];
      expect(applyMagnitudeFilter(alerts, null), hasLength(3));
    });

    test('threshold filters out faint alerts', () {
      final alerts = [
        alertWithMag(5.0), // bright — keep
        alertWithMag(10.0), // threshold — keep
        alertWithMag(15.0), // faint — remove
      ];
      final result = applyMagnitudeFilter(alerts, 10.0);
      expect(result, hasLength(2));
      expect(result.map((a) => a.magnitude), containsAll([5.0, 10.0]));
    });

    test('alerts without magnitude pass through', () {
      final alerts = [alertWithMag(null)];
      final result = applyMagnitudeFilter(alerts, 5.0);
      expect(result, hasLength(1));
    });

    test('edge case — threshold equals magnitude', () {
      final alerts = [alertWithMag(12.0)];
      final result = applyMagnitudeFilter(alerts, 12.0);
      expect(result, hasLength(1));
    });
  });
}
