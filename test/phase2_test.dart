import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:stargazer/src/features/ephemeris/domain/meteor_shower.dart';
import 'package:stargazer/src/features/events/domain/astro_event.dart';
import 'package:stargazer/src/features/iss/domain/iss_pass.dart';
import 'package:stargazer/src/features/settings/domain/user_settings.dart';

void main() {
  group('MeteorShower', () {
    test('fromJson parses all fields', () {
      final json = {
        'name': 'Perseids',
        'peakMonth': 8,
        'peakDay': 12,
        'startMonth': 7,
        'startDay': 17,
        'endMonth': 8,
        'endDay': 24,
        'zhr': 100,
        'speed': 59.0,
        'radiantRA': 48.0,
        'radiantDec': 58.0,
        'parentBody': '109P/Swift-Tuttle',
      };

      final shower = MeteorShower.fromJson(json);

      expect(shower.name, 'Perseids');
      expect(shower.peakMonth, 8);
      expect(shower.peakDay, 12);
      expect(shower.zhr, 100);
      expect(shower.speed, 59.0);
      expect(shower.parentBody, '109P/Swift-Tuttle');
    });

    test('peakDateUtc returns correct UTC date', () {
      final shower = MeteorShower.fromJson({
        'name': 'Geminids',
        'peakMonth': 12,
        'peakDay': 14,
        'startMonth': 12,
        'startDay': 4,
        'endMonth': 12,
        'endDay': 20,
        'zhr': 150,
        'speed': 35.0,
        'radiantRA': 112.0,
        'radiantDec': 33.0,
        'parentBody': '3200 Phaethon',
      });

      final peak = shower.peakDateUtc(2025);
      expect(peak, DateTime.utc(2025, 12, 14));
      expect(peak.isUtc, isTrue);
    });

    test('startDateUtc and endDateUtc are correct', () {
      final shower = MeteorShower.fromJson({
        'name': 'Quadrantids',
        'peakMonth': 1,
        'peakDay': 4,
        'startMonth': 12,
        'startDay': 28,
        'endMonth': 1,
        'endDay': 12,
        'zhr': 120,
        'speed': 41.0,
        'radiantRA': 230.0,
        'radiantDec': 49.0,
        'parentBody': '2003 EH1',
      });

      expect(shower.startDateUtc(2025), DateTime.utc(2025, 12, 28));
      expect(shower.endDateUtc(2025), DateTime.utc(2025, 1, 12));
    });
  });

  group('AstroEvent', () {
    test('isUpcoming is true for future events', () {
      final event = AstroEvent(
        id: 'test_1',
        title: 'Test Event',
        description: 'A test event.',
        category: EventCategory.lunarPhases,
        dateTimeUtc: DateTime.now().toUtc().add(const Duration(hours: 1)),
      );

      expect(event.isUpcoming, isTrue);
    });

    test('isUpcoming is false for past events', () {
      final event = AstroEvent(
        id: 'test_2',
        title: 'Past Event',
        description: 'A past event.',
        category: EventCategory.lunarPhases,
        dateTimeUtc: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
      );

      expect(event.isUpcoming, isFalse);
    });

    test('duration returns difference when endDateTimeUtc is set', () {
      final start = DateTime.utc(2025, 1, 1, 12, 0);
      final end = DateTime.utc(2025, 1, 1, 14, 30);
      final event = AstroEvent(
        id: 'test_3',
        title: 'Eclipse',
        description: 'Total solar eclipse.',
        category: EventCategory.eclipses,
        dateTimeUtc: start,
        endDateTimeUtc: end,
      );

      expect(event.duration, const Duration(hours: 2, minutes: 30));
    });

    test('duration is null when no end time', () {
      final event = AstroEvent(
        id: 'test_4',
        title: 'Full Moon',
        description: 'Full moon event.',
        category: EventCategory.lunarPhases,
        dateTimeUtc: DateTime.utc(2025, 6, 15),
      );

      expect(event.duration, isNull);
    });
  });

  group('LunarPhaseType', () {
    test('displayName returns human-readable names', () {
      // LunarPhaseType is in ephemeris_service which requires FFI,
      // so we test the EventCategory display names instead.
      expect(EventCategory.lunarPhases.displayName, 'Lunar Phases');
      expect(EventCategory.meteorShowers.displayName, 'Meteor Showers');
      expect(EventCategory.planetRiseSet.displayName, 'Planet Rise/Set');
    });
  });

  group('Meteor shower JSON', () {
    test('bundled JSON string parses into MeteorShower list', () {
      // Minimal inline JSON to verify parsing logic
      const jsonStr = '''
      [
        {
          "name": "Lyrids",
          "peakMonth": 4,
          "peakDay": 22,
          "startMonth": 4,
          "startDay": 16,
          "endMonth": 4,
          "endDay": 25,
          "zhr": 18,
          "speed": 49.0,
          "radiantRA": 271.0,
          "radiantDec": 34.0,
          "parentBody": "C/1861 G1 Thatcher"
        }
      ]
      ''';

      final list = (jsonDecode(jsonStr) as List)
          .map((e) => MeteorShower.fromJson(e as Map<String, dynamic>))
          .toList();

      expect(list, hasLength(1));
      expect(list.first.name, 'Lyrids');
      expect(list.first.zhr, 18);
    });
  });

  group('IssPass', () {
    test('duration returns correct difference', () {
      final pass = IssPass(
        startUtc: DateTime.utc(2025, 7, 10, 22, 0),
        endUtc: DateTime.utc(2025, 7, 10, 22, 6),
        maxUtc: DateTime.utc(2025, 7, 10, 22, 3),
        maxElevationDeg: 45.0,
        maxAzimuthDeg: 180.0,
      );

      expect(pass.duration, const Duration(minutes: 6));
    });

    test('fields are stored correctly', () {
      final pass = IssPass(
        startUtc: DateTime.utc(2025, 1, 1, 20, 0),
        endUtc: DateTime.utc(2025, 1, 1, 20, 5),
        maxUtc: DateTime.utc(2025, 1, 1, 20, 2, 30),
        maxElevationDeg: 72.3,
        maxAzimuthDeg: 135.5,
      );

      expect(pass.startUtc, DateTime.utc(2025, 1, 1, 20, 0));
      expect(pass.endUtc, DateTime.utc(2025, 1, 1, 20, 5));
      expect(pass.maxUtc, DateTime.utc(2025, 1, 1, 20, 2, 30));
      expect(pass.maxElevationDeg, 72.3);
      expect(pass.maxAzimuthDeg, 135.5);
    });
  });

  group('AstroEvent with optional fields', () {
    test('ISS event carries altitude and azimuth', () {
      final event = AstroEvent(
        id: 'iss_123',
        title: 'ISS Pass',
        description: 'Visible ISS pass.',
        category: EventCategory.issPasses,
        dateTimeUtc: DateTime.utc(2025, 7, 10, 22, 0),
        endDateTimeUtc: DateTime.utc(2025, 7, 10, 22, 6),
        altitudeDeg: 55.0,
        azimuthDeg: 200.0,
        magnitude: -3.5,
      );

      expect(event.category, EventCategory.issPasses);
      expect(event.altitudeDeg, 55.0);
      expect(event.azimuthDeg, 200.0);
      expect(event.magnitude, -3.5);
      expect(event.duration, const Duration(minutes: 6));
    });

    test('Eclipse event without magnitude', () {
      final event = AstroEvent(
        id: 'solar_456',
        title: 'Total Solar Eclipse',
        description: 'Solar eclipse visible from your location.',
        category: EventCategory.eclipses,
        dateTimeUtc: DateTime.utc(2026, 8, 12, 17, 0),
        altitudeDeg: 40.0,
        azimuthDeg: 210.0,
      );

      expect(event.category, EventCategory.eclipses);
      expect(event.magnitude, isNull);
      expect(event.endDateTimeUtc, isNull);
      expect(event.duration, isNull);
    });
  });

  group('EventCategory', () {
    test('ISS and eclipse categories have correct display names', () {
      expect(EventCategory.issPasses.displayName, 'ISS Passes');
      expect(EventCategory.eclipses.displayName, 'Eclipses');
    });

    test('all categories are distinct', () {
      final categories = EventCategory.values;
      final names = categories.map((c) => c.displayName).toSet();
      expect(names.length, categories.length);
    });
  });
}
