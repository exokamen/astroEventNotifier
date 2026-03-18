import 'package:flutter_test/flutter_test.dart';

import 'package:stargazer/src/features/settings/domain/user_settings.dart';
import 'package:stargazer/src/features/location/domain/geo_location.dart';

void main() {
  group('GeoLocation', () {
    test('fromJson / toJson round-trip', () {
      const loc = GeoLocation(
        latitude: 42.6977,
        longitude: 23.3219,
        altitude: 550,
        name: 'Sofia',
      );

      final json = loc.toJson();
      final restored = GeoLocation.fromJson(json);

      expect(restored.latitude, loc.latitude);
      expect(restored.longitude, loc.longitude);
      expect(restored.altitude, loc.altitude);
      expect(restored.name, loc.name);
    });

    test('equality', () {
      const a = GeoLocation(latitude: 42.0, longitude: 23.0);
      const b = GeoLocation(latitude: 42.0, longitude: 23.0);
      const c = GeoLocation(latitude: 43.0, longitude: 23.0);

      expect(a, equals(b));
      expect(a, isNot(equals(c)));
    });
  });

  group('UserSettings', () {
    test('default settings have casual categories enabled', () {
      const settings = UserSettings();

      expect(settings.enabledCategories, contains(EventCategory.lunarPhases));
      expect(settings.enabledCategories, contains(EventCategory.meteorShowers));
      expect(settings.enabledCategories, contains(EventCategory.issPasses));
      expect(
        settings.enabledCategories,
        isNot(contains(EventCategory.transients)),
      );
    });

    test('fromJson / toJson round-trip', () {
      const settings = UserSettings(
        enabledCategories: {EventCategory.lunarPhases, EventCategory.comets},
        minimumAltitude: 15.0,
        limitingMagnitude: 8.0,
        notificationLeadMinutes: [30],
      );

      final json = settings.toJson();
      final restored = UserSettings.fromJson(json);

      expect(restored.enabledCategories, settings.enabledCategories);
      expect(restored.minimumAltitude, settings.minimumAltitude);
      expect(restored.limitingMagnitude, settings.limitingMagnitude);
      expect(
        restored.notificationLeadMinutes,
        settings.notificationLeadMinutes,
      );
    });

    test('copyWith preserves unchanged fields', () {
      const original = UserSettings();
      final modified = original.copyWith(minimumAltitude: 20.0);

      expect(modified.minimumAltitude, 20.0);
      expect(modified.limitingMagnitude, original.limitingMagnitude);
      expect(modified.enabledCategories, original.enabledCategories);
    });
  });
}
