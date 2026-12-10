import 'package:bsharp/app/providers/attendance_providers.dart';
import 'package:bsharp/app/providers/grades_providers.dart';
import 'package:bsharp/app/providers/more_providers.dart';
import 'package:bsharp/app/providers/schedule_providers.dart';
import 'package:bsharp/app/reauth_provider.dart';
import 'package:bsharp/app/sync_provider.dart';
import 'package:bsharp/data/data_sources/remote/app_api_session_registry.dart';
import 'package:bsharp/data/providers/mobireg/mobireg_data_provider.dart';
import 'package:bsharp/domain/school_data_provider.dart';
import 'package:bsharp/presentation/common/theme/theme_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fixtures/mobireg/fake_app_server.dart';

void main() {
  late ProviderContainer container;
  late FakeAppServer server;
  late MobiregDataProvider provider;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    server = FakeAppServer.fromFixtures();
    provider = MobiregDataProvider(
      clientFactory: server.factoryFor,
      sessions: AppApiSessionRegistry(),
    );
  });

  Ref ref() => container.read(Provider((ref) => ref));

  test('a full load logs in once and fills every provider', () async {
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);

    expect(server.logins, 1);
    expect(
      server.views,
      containsAll(<String>[
        'users',
        'terms',
        'subjects',
        'marks',
        'timetable-events',
        'attendance-stats',
        'tests',
        'reprimands',
        'announcements',
      ]),
    );
    expect(container.read(resolvedEventsProvider), isNotEmpty);
    expect(container.read(resolvedGradesProvider), isNotEmpty);
    expect(container.read(attendancesProvider), isNotEmpty);
    expect(container.read(testsProvider), isNotEmpty);
  });

  test('every view but users names the pupil', () async {
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);

    expect(server.lastBodyFor('users').containsKey('pupilId'), isFalse);
    for (final view in server.views.where((view) => view != 'users')) {
      expect(server.lastBodyFor(view)['pupilId'], '6339', reason: view);
    }
    expect(server.lastBodyFor('reprimands')['limit'], '100');
  });

  test('asks marks once per semester, not for the school year', () async {
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);

    expect(server.markTermIds, unorderedEquals(['4', '7']));
  });

  test('asks the whole school year of timetable in one call', () async {
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);

    expect(server.timetableRanges, [('2026-09-01', '2027-08-31')]);
  });

  test('a second sync reuses the session', () async {
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);

    expect(server.logins, 1);
  });

  test('a changed password starts a new session', () async {
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);
    await provider.authenticate(school: 'sp1', login: 'p', password: 'new');
    await provider.loadSchoolData(ref(), studentId: 6339);

    expect(server.logins, 2);
  });

  test('two providers share one login per account', () async {
    final sessions = AppApiSessionRegistry();
    final first = MobiregDataProvider(
      clientFactory: server.factoryFor,
      sessions: sessions,
    );
    final second = MobiregDataProvider(
      clientFactory: server.factoryFor,
      sessions: sessions,
    );

    await first.probeAccount(school: 'sp1', login: 'p', password: 's');
    await second.registerPushToken(
      school: 'sp1',
      login: 'p',
      password: 's',
      token: 'fcm-123',
    );

    expect(server.logins, 1);
  });

  test('providers share the process-wide registry by default', () async {
    const school = 'registry-default';
    await MobiregDataProvider(
      clientFactory: server.factoryFor,
    ).probeAccount(school: school, login: 'p', password: 's');
    await MobiregDataProvider(
      clientFactory: server.factoryFor,
    ).probeAccount(school: school, login: 'p', password: 's');

    expect(server.logins, 1);
  });

  test('a pupil missing from users refetches users once, then fails', () async {
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');

    await expectLater(
      () => provider.loadSchoolData(ref(), studentId: 6541),
      throwsA(
        isA<PupilNotOnAccountException>().having(
          (e) => e.students.map((student) => student.id),
          'students',
          [6339],
        ),
      ),
    );
    expect(server.views.where((view) => view == 'users'), hasLength(2));
    expect(server.views, isNot(contains('terms')));
  });

  test('errno 102 refetches users and reports the pupil gone', () async {
    server.staleUsers.add({
      ...server.users,
      'pupils': [
        {'id': 6541, 'firstname': 'Maria', 'lastname': 'Kowalska'},
      ],
    });
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');

    await expectLater(
      () => provider.loadSchoolData(ref(), studentId: 6541),
      throwsA(isA<PupilNotOnAccountException>()),
    );
    expect(server.views, ['users', 'terms', 'users']);
  });

  test('a listed pupil rejected with errno 102 fails the view', () async {
    server.users['pupils'] = [
      ...server.users['pupils'] as List,
      {'id': 6541, 'firstname': 'Jan', 'lastname': 'Kowalski'},
    ];
    server.rejectedPupilIds.add('6541');
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');

    await expectLater(
      () => provider.loadSchoolData(ref(), studentId: 6541),
      throwsA(
        allOf(
          isNot(isA<PupilNotOnAccountException>()),
          isA<Exception>().having(
            (e) => '$e',
            'description',
            contains('PupilNotOnAccount'),
          ),
        ),
      ),
    );
    expect(server.views, ['users', 'terms', 'users']);
  });

  test('an account saved before the switch asks for the password', () async {
    await provider.authenticate(school: 'sp1', login: 'p', password: '');

    await expectLater(
      () => provider.loadSchoolData(ref(), studentId: 6339),
      throwsA(isA<ReauthRequiredException>()),
    );
    expect(server.logins, 0);
    expect(container.read(reauthRequiredProvider), isTrue);
  });

  test('a rejected password asks for it again', () async {
    server.rejectsPassword = true;
    await provider.authenticate(school: 'sp1', login: 'p', password: 'old');

    await expectLater(
      () => provider.loadSchoolData(ref(), studentId: 6339),
      throwsA(isA<ReauthRequiredException>()),
    );
    expect(container.read(reauthRequiredProvider), isTrue);
  });

  test('a rejected password while loading mail asks for it again', () async {
    server.rejectsPassword = true;
    await provider.authenticate(school: 'sp1', login: 'p', password: 'old');

    await expectLater(
      () => provider.loadMessages(ref()),
      throwsA(isA<ReauthRequiredException>()),
    );
    expect(container.read(reauthRequiredProvider), isTrue);
  });

  test('probeAccount makes one login and one users call', () async {
    final probe = await provider.probeAccount(
      school: 'sp1',
      login: 'p',
      password: 's',
    );

    expect(probe.valueOrNull!.students.single.id, 6339);
    expect(server.logins, 1);
    expect(server.views, ['users']);
  });

  test('hydrateFromCache restores the last load without the network', () async {
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);
    final fresh = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          container.read(sharedPreferencesProvider),
        ),
      ],
    );
    addTearDown(fresh.dispose);

    final restored =
        MobiregDataProvider(
          clientFactory: server.factoryFor,
          sessions: AppApiSessionRegistry(),
        ).hydrateFromCache(
          fresh.read(Provider((ref) => ref)),
          fresh.read(syncCacheProvider),
          studentId: 6339,
        );

    expect(restored, isTrue);
    expect(fresh.read(resolvedEventsProvider), isNotEmpty);
    expect(fresh.read(resolvedGradesProvider), isNotEmpty);
    expect(fresh.read(attendancesProvider), isNotEmpty);
  });

  test('a load and a cache hydration number lessons identically', () async {
    server.timetableOverride = [
      for (var day = 1; day <= 3; day++)
        {
          'id': 900 + day,
          'dateTimeFrom': '2026-09-0$day 08:50:00',
          'dateTimeTo': '2026-09-0$day 09:35:00',
          'subjectName': 'matematyka',
          'isCanceled': 0,
          'substitution': 0,
        },
    ];
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);
    final loadedNumbers = container
        .read(resolvedEventsProvider)
        .map((event) => event.number)
        .toList();
    final fresh = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          container.read(sharedPreferencesProvider),
        ),
      ],
    );
    addTearDown(fresh.dispose);

    MobiregDataProvider(
      clientFactory: server.factoryFor,
      sessions: AppApiSessionRegistry(),
    ).hydrateFromCache(
      fresh.read(Provider((ref) => ref)),
      fresh.read(syncCacheProvider),
      studentId: 6339,
    );

    expect(loadedNumbers, [1, 1, 1]);
    expect(
      fresh.read(resolvedEventsProvider).map((event) => event.number),
      loadedNumbers,
    );
  });

  test('hides the modules the school switched off', () async {
    server.users['appConfig'] = {
      'modules': {
        'attendances': 0,
        'reprimands': 1,
        'timetable': 1,
        'announcements': 0,
      },
    };
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);

    expect(provider.supports(DataProviderCapability.attendance), isFalse);
    expect(provider.supports(DataProviderCapability.bulletins), isFalse);
    expect(provider.supports(DataProviderCapability.schedule), isTrue);
    expect(provider.supports(DataProviderCapability.notes), isTrue);
    expect(server.views, isNot(contains('attendance-stats')));
    expect(server.views, isNot(contains('announcements')));
    expect(container.read(attendancesProvider), isEmpty);
    expect(container.read(bulletinsProvider), isEmpty);
    expect(container.read(resolvedEventsProvider), isNotEmpty);
  });

  test('skips timetable and reprimands when both are off', () async {
    server.users['appConfig'] = {
      'modules': {
        'attendances': 0,
        'reprimands': 0,
        'timetable': 0,
        'announcements': 1,
      },
    };
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);

    expect(provider.supports(DataProviderCapability.schedule), isFalse);
    expect(provider.supports(DataProviderCapability.notes), isFalse);
    expect(server.views, isNot(contains('timetable-events')));
    expect(server.views, isNot(contains('reprimands')));
    expect(container.read(resolvedEventsProvider), isEmpty);
    expect(container.read(reprimandsProvider), isEmpty);
  });

  test('a later load clears the data of a module switched off', () async {
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);
    expect(container.read(attendancesProvider), isNotEmpty);

    server.users['appConfig'] = {
      'modules': {'attendances': 0, 'reprimands': 1, 'timetable': 1},
    };
    await provider.authenticate(school: 'sp1', login: 'p2', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);

    expect(container.read(attendancesProvider), isEmpty);
    expect(container.read(bulletinsProvider), isEmpty);
  });

  test('reports every module before the account has loaded', () {
    expect(provider.supports(DataProviderCapability.attendance), isTrue);
    expect(provider.supports(DataProviderCapability.bulletins), isTrue);
  });

  test('hydrateFromCache restores which modules were off', () async {
    server.users['appConfig'] = {
      'modules': {'attendances': 0, 'reprimands': 1, 'timetable': 1},
    };
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);
    final fresh = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          container.read(sharedPreferencesProvider),
        ),
      ],
    );
    addTearDown(fresh.dispose);
    final restoredProvider = MobiregDataProvider(
      clientFactory: server.factoryFor,
      sessions: AppApiSessionRegistry(),
    );

    final restored = restoredProvider.hydrateFromCache(
      fresh.read(Provider((ref) => ref)),
      fresh.read(syncCacheProvider),
      studentId: 6339,
    );

    expect(restored, isTrue);
    expect(
      restoredProvider.supports(DataProviderCapability.attendance),
      isFalse,
    );
    expect(
      restoredProvider.supports(DataProviderCapability.bulletins),
      isFalse,
    );
    expect(fresh.read(resolvedEventsProvider), isNotEmpty);
    expect(fresh.read(attendancesProvider), isEmpty);
  });

  test('an account without appConfig keeps every module', () async {
    server.users.remove('appConfig');
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);

    for (final capability in [
      DataProviderCapability.attendance,
      DataProviderCapability.notes,
      DataProviderCapability.schedule,
      DataProviderCapability.bulletins,
    ]) {
      expect(provider.supports(capability), isTrue, reason: '$capability');
    }
    expect(
      server.views,
      containsAll(<String>[
        'timetable-events',
        'attendance-stats',
        'reprimands',
        'announcements',
      ]),
    );
  });

  test('attendances without timetable still loads lessons', () async {
    server.users['appConfig'] = {
      'modules': {'attendances': 1, 'reprimands': 1, 'timetable': 0},
    };
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);

    expect(server.views, contains('timetable-events'));
    expect(provider.supports(DataProviderCapability.schedule), isFalse);
    expect(container.read(attendancesProvider), isNotEmpty);
    expect(container.read(resolvedEventsProvider), isEmpty);
  });

  test('a different account forgets the previous modules', () async {
    server.users['appConfig'] = {
      'modules': {'attendances': 0, 'timetable': 1},
    };
    await provider.authenticate(school: 'sp1', login: 'p', password: 's');
    await provider.loadSchoolData(ref(), studentId: 6339);
    expect(provider.supports(DataProviderCapability.attendance), isFalse);

    await provider.authenticate(school: 'sp1', login: 'other', password: 's');

    expect(provider.supports(DataProviderCapability.attendance), isTrue);
  });

  test('never offers homework or changelog', () {
    expect(provider.supports(DataProviderCapability.homework), isFalse);
    expect(provider.supports(DataProviderCapability.changelog), isFalse);
  });

  test('registerPushToken sends register-fcm without a pupil', () async {
    final ok = await provider.registerPushToken(
      school: 'sp1',
      login: 'p',
      password: 's',
      token: 'fcm-123',
    );

    expect(ok, isTrue);
    final body = server.lastBodyFor('register-fcm');
    expect(body.containsKey('pupilId'), isFalse);
    expect(body['token'], 'fcm-123');
    expect(body['JWTToken'], server.issuedToken);
    expect(body.keys.toList(), ['view', 'format', 'token', 'JWTToken']);
  });

  test('unregisterPushToken sends unregister-fcm without a pupil', () async {
    final ok = await provider.unregisterPushToken(
      school: 'sp1',
      login: 'p',
      password: 's',
      token: 'fcm-123',
    );

    expect(ok, isTrue);
    final body = server.lastBodyFor('unregister-fcm');
    expect(body.containsKey('pupilId'), isFalse);
    expect(body['token'], 'fcm-123');
    expect(body['JWTToken'], server.issuedToken);
    expect(body.keys.toList(), ['view', 'format', 'token', 'JWTToken']);
  });

  group('a view that cannot be read', () {
    const unreadable = <String, dynamic>{
      'items': [
        <String, dynamic>{'id': 1},
      ],
    };

    Future<Set<DataProviderCapability>> load() async {
      await provider.authenticate(school: 'sp1', login: 'p', password: 's');
      return provider.loadSchoolData(ref(), studentId: 6339);
    }

    MobiregDataProvider hydrateFresh(ProviderContainer fresh) {
      final restoring = MobiregDataProvider(
        clientFactory: server.factoryFor,
        sessions: AppApiSessionRegistry(),
      );
      expect(
        restoring.hydrateFromCache(
          fresh.read(Provider((ref) => ref)),
          fresh.read(syncCacheProvider),
          studentId: 6339,
        ),
        isTrue,
      );
      return restoring;
    }

    ProviderContainer freshContainer() {
      final fresh = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            container.read(sharedPreferencesProvider),
          ),
        ],
      );
      addTearDown(fresh.dispose);
      return fresh;
    }

    test('fails only its own area and loads the rest', () async {
      server.viewOverrides['reprimands'] = unreadable;

      final failedAreas = await load();

      expect(failedAreas, {DataProviderCapability.notes});
      expect(container.read(resolvedGradesProvider), isNotEmpty);
      expect(container.read(resolvedEventsProvider), isNotEmpty);
      expect(container.read(attendancesProvider), isNotEmpty);
      expect(container.read(testsProvider), isNotEmpty);
    });

    test('a clean load fails no area', () async {
      expect(await load(), isEmpty);
    });

    test('names the area each view feeds', () async {
      server.viewOverrides
        ..['marks'] = <String, dynamic>{}
        ..['tests'] = unreadable
        ..['announcements'] = <String, dynamic>{};

      expect(await load(), {
        DataProviderCapability.grades,
        DataProviderCapability.tests,
        DataProviderCapability.bulletins,
      });
    });

    test('an unreadable timetable fails schedule and attendance', () async {
      server.timetableOverride = <String, dynamic>{};

      expect(await load(), {
        DataProviderCapability.schedule,
        DataProviderCapability.attendance,
      });
    });

    test('keeps the data of the previous sync for its area', () async {
      await load();
      final previous = container.read(reprimandsProvider);
      server.viewOverrides['reprimands'] = unreadable;

      await load();

      expect(previous, isNotEmpty);
      expect(container.read(reprimandsProvider), previous);
    });

    test('keeps its last good copy in the offline cache', () async {
      await load();
      server.viewOverrides['reprimands'] = unreadable;
      await load();
      final fresh = freshContainer();

      hydrateFresh(fresh);

      expect(fresh.read(reprimandsProvider), isNotEmpty);
    });

    test('with no cached copy the rest still restores offline', () async {
      server.viewOverrides['reprimands'] = unreadable;
      await load();
      final fresh = freshContainer();

      hydrateFresh(fresh);

      expect(fresh.read(resolvedGradesProvider), isNotEmpty);
      expect(fresh.read(reprimandsProvider), isEmpty);
    });

    test('an unreadable base view still fails the whole load', () async {
      server.viewOverrides['subjects'] = <String, dynamic>{};

      await expectLater(load(), throwsFormatException);
    });
  });

  test('school data covers the areas its views feed', () {
    expect(provider.areasCovered(SyncOperation.schoolData), {
      DataProviderCapability.grades,
      DataProviderCapability.schedule,
      DataProviderCapability.attendance,
      DataProviderCapability.tests,
      DataProviderCapability.notes,
      DataProviderCapability.bulletins,
    });
  });
}
