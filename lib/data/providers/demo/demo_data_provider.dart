import 'dart:math';

import 'package:bsharp/app/child_provider.dart';
import 'package:bsharp/app/providers/attendance_providers.dart';
import 'package:bsharp/app/providers/grades_providers.dart';
import 'package:bsharp/app/providers/messages_providers.dart';
import 'package:bsharp/app/providers/more_providers.dart';
import 'package:bsharp/app/providers/schedule_providers.dart';
import 'package:bsharp/core/error/result.dart';
import 'package:bsharp/data/providers/demo/demo_grade_data.dart';
import 'package:bsharp/data/providers/demo/demo_message_data.dart';
import 'package:bsharp/data/providers/demo/demo_portal_data.dart';
import 'package:bsharp/data/providers/demo/demo_schedule_data.dart';
import 'package:bsharp/data/services/notification_service.dart';
import 'package:bsharp/data/services/sync_cache.dart';
import 'package:bsharp/domain/entities/attendance.dart';
import 'package:bsharp/domain/entities/outgoing_attachment.dart';
import 'package:bsharp/domain/entities/poczta.dart';
import 'package:bsharp/domain/entities/resolved_event.dart';
import 'package:bsharp/domain/entities/student.dart';
import 'package:bsharp/domain/entities/subject.dart';
import 'package:bsharp/domain/entities/sync_action.dart';
import 'package:bsharp/domain/entities/teacher.dart';
import 'package:bsharp/domain/entities/term.dart';
import 'package:bsharp/domain/school_data_provider.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _demoSentMessageId = 1;

class DemoDataProvider implements SchoolDataProvider {
  @override
  String get id => 'demo';

  @override
  String get displayName => 'Demo';

  @override
  String get contentLanguage => 'en';

  @override
  bool hydrateFromCache(Ref ref, SyncCache cache, {required int studentId}) =>
      false;

  @override
  Set<DataProviderCapability> get capabilities =>
      DataProviderCapability.values.toSet()
        ..remove(DataProviderCapability.sendMessages)
        ..remove(DataProviderCapability.pushNotifications);

  @override
  bool get requiresCredentials => false;

  @override
  bool supports(DataProviderCapability cap) => capabilities.contains(cap);

  @override
  Future<void> authenticate({
    required String school,
    required String login,
    required String password,
  }) async {}

  @override
  Future<Set<DataProviderCapability>> loadSchoolData(
    Ref ref, {
    required int studentId,
    DateTime? now,
  }) async {
    now ??= DateTime.now();
    final schoolYearStart = now.month >= 9
        ? DateTime(now.year, 9)
        : DateTime(now.year - 1, 9);
    final schoolYearEnd = DateTime(schoolYearStart.year + 1, 6, 30);
    final semesterEnd = DateTime(schoolYearStart.year + 1, 1, 31);

    ref.read(studentsProvider.notifier).value = [
      const Student(
        id: 1,
        name: 'Jan',
        surname: 'Kowalski',
      ),
    ];

    final teachers = _buildTeachers();
    ref.read(teachersProvider.notifier).value = teachers;

    final subjects = _buildSubjects();
    ref.read(subjectsProvider.notifier).value = subjects;

    final terms = _buildTerms(schoolYearStart, schoolYearEnd, semesterEnd);
    ref.read(termsProvider.notifier).value = terms;

    final resolvedEvents = buildDemoResolvedEvents(now, subjects, teachers);
    ref.read(resolvedEventsProvider.notifier).value = resolvedEvents;

    ref.read(resolvedGradesProvider.notifier).value = buildDemoResolvedGrades(
      subjects,
      teachers,
      now,
    );

    final attendanceTypes = _buildAttendanceTypes();
    ref.read(attendanceTypesProvider.notifier).value = attendanceTypes;
    ref.read(attendancesProvider.notifier).value = _buildAttendances(
      resolvedEvents,
      attendanceTypes,
    );

    ref.read(homeworksProvider.notifier).value = buildDemoHomeworks(now);
    ref.read(testsProvider.notifier).value = buildDemoTests(now);
    ref.read(reprimandsProvider.notifier).value = buildDemoReprimands(
      now,
      teachers,
    );
    ref.read(bulletinsProvider.notifier).value = buildDemoBulletins(now);
    ref.read(gradeChangelogProvider.notifier).value = buildDemoChangelog(now);
    ref.read(attendanceChangelogProvider.notifier).value = [];
    return const {};
  }

  @override
  Set<DataProviderCapability> areasCovered(SyncOperation operation) =>
      switch (operation) {
        SyncOperation.mail => const {
          DataProviderCapability.messages,
          DataProviderCapability.sendMessages,
        },
        SyncOperation.schoolData => const {},
      };

  @override
  Set<DataProviderCapability> staleAreasAfter(
    Object failure, {
    required SyncOperation during,
  }) => const {};

  @override
  Future<bool> loadMessages(Ref ref, {DateTime? now}) async {
    now ??= DateTime.now();
    ref.read(inboxProvider.notifier).value = buildDemoInbox(now);
    ref.read(sentProvider.notifier).value = buildDemoSent(now);
    ref.read(trashProvider.notifier).value = buildDemoTrash(now);
    return true;
  }

  @override
  Future<void> refreshMessages(Ref ref) async {}

  @override
  Future<PocztaMessageDetail?> readMessage(int messageId) async => null;

  @override
  Future<List<PocztaReceiver>> searchReceivers(String query) async => [];

  @override
  Future<void> toggleStar(int messageId) async {}

  @override
  Future<void> deleteMessage(int messageId) async {}

  @override
  Future<void> restoreMessage(int messageId) async {}

  @override
  Future<void> ensureMailSession() async {}

  @override
  Future<int> sendMessage({
    required List<String> recipientIds,
    required String title,
    required String content,
    int? previousMessageId,
  }) async => _demoSentMessageId;

  @override
  Future<List<AttachmentUploadResult>> uploadAttachments(
    int messageId,
    List<OutgoingAttachment> attachments, {
    void Function(int index)? onUploading,
  }) async {
    return [
      for (final (index, attachment) in attachments.indexed)
        _acceptAttachment(index, attachment, onUploading),
    ];
  }

  AttachmentUploadResult _acceptAttachment(
    int index,
    OutgoingAttachment attachment,
    void Function(int index)? onUploading,
  ) {
    onUploading?.call(index);
    return AttachmentUploadResult.uploaded(attachment);
  }

  @override
  Future<List<PocztaMessage>> loadMoreInbox(int skip) async => [];

  @override
  Future<String?> downloadAttachment(String url, String filename) async => null;

  @override
  Future<Result<AccountProbe>> probeAccount({
    required String school,
    required String login,
    required String password,
  }) async => const Result.success(
    AccountProbe(
      schoolName: null,
      students: [
        Student(
          id: 1,
          name: 'Jan',
          surname: 'Kowalski',
        ),
      ],
    ),
  );

  @override
  LocalFcmNotification? parseFcmMessage(RemoteMessage message) => null;

  @override
  Future<bool> registerPushToken({
    required String school,
    required String login,
    required String password,
    required String token,
  }) async => false;

  @override
  Future<bool> unregisterPushToken({
    required String school,
    required String login,
    required String password,
    required String token,
  }) async => false;

  List<Teacher> _buildTeachers() => const [
    Teacher(
      id: 1,
      name: 'Anna',
      surname: 'Nowak',
    ),
    Teacher(
      id: 2,
      name: 'Marek',
      surname: 'Kowalczyk',
    ),
    Teacher(
      id: 3,
      name: 'Ewa',
      surname: 'Wiśniewska',
    ),
    Teacher(
      id: 4,
      name: 'Tomasz',
      surname: 'Kamiński',
    ),
    Teacher(
      id: 5,
      name: 'Joanna',
      surname: 'Zielińska',
    ),
    Teacher(
      id: 6,
      name: 'Piotr',
      surname: 'Lewandowski',
    ),
    Teacher(
      id: 7,
      name: 'Magdalena',
      surname: 'Wojciechowska',
    ),
    Teacher(
      id: 8,
      name: 'Krzysztof',
      surname: 'Dąbrowski',
    ),
  ];

  List<Subject> _buildSubjects() => const [
    Subject(id: 1, name: 'Matematyka', abbr: 'MAT'),
    Subject(id: 2, name: 'Język polski', abbr: 'POL'),
    Subject(id: 3, name: 'Język angielski', abbr: 'ANG'),
    Subject(id: 4, name: 'Fizyka', abbr: 'FIZ'),
    Subject(id: 5, name: 'Chemia', abbr: 'CHE'),
    Subject(id: 6, name: 'Biologia', abbr: 'BIO'),
    Subject(id: 7, name: 'Historia', abbr: 'HIS'),
    Subject(id: 8, name: 'Geografia', abbr: 'GEO'),
    Subject(id: 9, name: 'Informatyka', abbr: 'INF'),
    Subject(id: 10, name: 'Wychowanie fizyczne', abbr: 'WF'),
  ];

  List<Term> _buildTerms(
    DateTime schoolYearStart,
    DateTime schoolYearEnd,
    DateTime semesterEnd,
  ) => [
    Term(
      id: 1,
      name: 'School year ${schoolYearStart.year}/${schoolYearEnd.year}',
      type: TermType.year,
      startDate: schoolYearStart,
      endDate: schoolYearEnd,
    ),
    Term(
      id: 2,
      parentId: 1,
      name: 'Semester I',
      type: TermType.semester,
      startDate: schoolYearStart,
      endDate: semesterEnd,
    ),
    Term(
      id: 3,
      parentId: 1,
      name: 'Semester II',
      type: TermType.semester,
      startDate: DateTime(semesterEnd.year, 2),
      endDate: schoolYearEnd,
    ),
  ];

  List<AttendanceType> _buildAttendanceTypes() => [
    const AttendanceType(
      id: 1,
      name: 'Present',
      abbr: 'P',
      countAs: AttendanceCountAs.present,
      excuseStatus: AttendanceExcuseStatus.unset,
    ),
    const AttendanceType(
      id: 2,
      name: 'Unexcused absence',
      abbr: 'A',
      countAs: AttendanceCountAs.absent,
      excuseStatus: AttendanceExcuseStatus.unexcused,
    ),
    const AttendanceType(
      id: 3,
      name: 'Excused absence',
      abbr: 'E',
      countAs: AttendanceCountAs.absent,
      excuseStatus: AttendanceExcuseStatus.excused,
    ),
    const AttendanceType(
      id: 4,
      name: 'Late',
      abbr: 'L',
      countAs: AttendanceCountAs.late,
      excuseStatus: AttendanceExcuseStatus.unset,
    ),
    const AttendanceType(
      id: 5,
      name: 'Released',
      abbr: 'R',
      countAs: AttendanceCountAs.other,
      excuseStatus: AttendanceExcuseStatus.excused,
    ),
  ];

  List<Attendance> _buildAttendances(
    List<ResolvedEvent> events,
    List<AttendanceType> types,
  ) {
    final rng = Random(42);
    final attendances = <Attendance>[];
    var id = 1;
    for (final event in events) {
      final roll = rng.nextInt(100);
      int typeId;
      if (roll < 85) {
        typeId = 1;
      } else if (roll < 90) {
        typeId = 2;
      } else if (roll < 94) {
        typeId = 3;
      } else if (roll < 97) {
        typeId = 4;
      } else {
        typeId = 5;
      }
      attendances.add(
        Attendance(id: id, eventsId: event.id, typesId: typeId),
      );
      id++;
    }
    return attendances;
  }
}
