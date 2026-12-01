import 'dart:async';

import 'package:bsharp/app/account_providers.dart';
import 'package:bsharp/app/data_provider_registry.dart';
import 'package:bsharp/app/reauth_provider.dart';
import 'package:bsharp/app/sync_health_provider.dart';
import 'package:bsharp/app/sync_provider.dart';
import 'package:bsharp/domain/school_data_provider.dart';
import 'package:bsharp/l10n/strings.g.dart';
import 'package:bsharp/presentation/common/relative_time.dart';
import 'package:bsharp/presentation/common/responsive.dart';
import 'package:bsharp/presentation/common/widgets/child_switcher.dart';
import 'package:bsharp/presentation/dashboard/widgets/current_lesson_card.dart';
import 'package:bsharp/presentation/dashboard/widgets/new_annotations_card.dart';
import 'package:bsharp/presentation/dashboard/widgets/recent_grades_card.dart';
import 'package:bsharp/presentation/dashboard/widgets/unexcused_absences_card.dart';
import 'package:bsharp/presentation/dashboard/widgets/unread_messages_card.dart';
import 'package:bsharp/presentation/dashboard/widgets/upcoming_homework_card.dart';
import 'package:bsharp/presentation/dashboard/widgets/upcoming_tests_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncStatus = ref.watch(syncStatusProvider);
    final lastSync = ref.watch(lastSyncTimeProvider);
    final size = screenSizeOf(context);
    final provider = ref.watch(activeDataProviderProvider);

    return RefreshIndicator(
      onRefresh: () => ref.read(syncStatusProvider.notifier).sync(),
      child: CustomScrollView(
        slivers: [
          if (ref.watch(missingPupilProvider))
            const SliverToBoxAdapter(child: _MissingPupilBanner())
          else if (syncStatus == SyncStatus.failed && lastSync == null)
            SliverToBoxAdapter(
              child: _SyncProblemBanner(
                message: t.dashboard.syncFailed,
                ref: ref,
              ),
            )
          else
            for (final areaName in _failedAreaNames(
              ref.watch(syncHealthProvider),
            ))
              SliverToBoxAdapter(
                child: _SyncProblemBanner(
                  message: t.dashboard.areaSyncFailed(area: areaName),
                  ref: ref,
                ),
              ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            sliver: SliverToBoxAdapter(
              child: _buildLastSyncInfo(context, lastSync),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: size == ScreenSize.phone
                ? _buildPhoneLayout(provider)
                : _buildWideLayout(provider),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }

  Widget _buildLastSyncInfo(BuildContext context, DateTime? lastSync) {
    final text = lastSync != null
        ? t.dashboard.lastSync(time: formatRelativeTime(lastSync))
        : t.dashboard.neverSynced;
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }

  Widget _buildPhoneLayout(SchoolDataProvider provider) {
    final cards = _buildCards(provider);
    return SliverList.list(children: cards);
  }

  Widget _buildWideLayout(SchoolDataProvider provider) {
    final cards = _buildCards(provider);
    return SliverList.list(children: cards);
  }

  List<Widget> _buildCards(SchoolDataProvider provider) {
    final hasSchedule = provider.supports(DataProviderCapability.schedule);
    final hasMessages = provider.supports(DataProviderCapability.messages);
    final hasAttendance = provider.supports(DataProviderCapability.attendance);
    final hasGrades = provider.supports(DataProviderCapability.grades);
    final hasHomework = provider.supports(DataProviderCapability.homework);
    final hasTests = provider.supports(DataProviderCapability.tests);
    final hasNotes = provider.supports(DataProviderCapability.notes);

    return [
      if (hasSchedule) const CurrentLessonCard(),
      if (hasSchedule) const SizedBox(height: 8),
      if (hasMessages) const UnreadMessagesCard(),
      if (hasAttendance) const UnexcusedAbsencesCard(),
      if (hasNotes) const NewAnnotationsCard(),
      if (hasGrades) const RecentGradesCard(),
      if (hasHomework || hasTests) const SizedBox(height: 8),
      if (hasHomework && hasTests)
        const _PairedRow(
          left: UpcomingHomeworkCard(),
          right: UpcomingTestsCard(),
        )
      else if (hasHomework)
        const UpcomingHomeworkCard()
      else if (hasTests)
        const UpcomingTestsCard(),
    ];
  }
}

Iterable<String> _failedAreaNames(SyncHealth health) {
  return DataProviderCapability.values
      .where(health.isStale)
      .map(_areaName)
      .nonNulls;
}

String? _areaName(DataProviderCapability area) {
  return switch (area) {
    DataProviderCapability.grades => t.nav.grades,
    DataProviderCapability.schedule => t.nav.schedule,
    DataProviderCapability.attendance => t.nav.attendance,
    DataProviderCapability.messages => t.nav.messages,
    DataProviderCapability.homework => t.nav.homework,
    DataProviderCapability.tests => t.nav.tests,
    DataProviderCapability.notes => t.nav.notes,
    DataProviderCapability.bulletins => t.nav.bulletins,
    DataProviderCapability.changelog => t.nav.changelog,
    DataProviderCapability.sendMessages ||
    DataProviderCapability.pushNotifications => null,
  };
}

class _SyncProblemBanner extends StatelessWidget {
  const _SyncProblemBanner({required this.message, required this.ref});

  final String message;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).colorScheme.errorContainer,
      child: Row(
        children: [
          Icon(
            Icons.sync_problem,
            size: 16,
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
            ),
          ),
          TextButton(
            onPressed: () => ref.read(syncStatusProvider.notifier).sync(),
            child: Text(t.common.retry),
          ),
        ],
      ),
    );
  }
}

class _MissingPupilBanner extends ConsumerWidget {
  const _MissingPupilBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: colors.errorContainer,
      child: Row(
        children: [
          Icon(Icons.person_off, size: 16, color: colors.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t.dashboard.pupilNotOnAccount,
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
          TextButton(
            onPressed: () => _chooseStudent(context, ref),
            child: Text(t.accounts.switchStudent),
          ),
        ],
      ),
    );
  }

  void _chooseStudent(BuildContext context, WidgetRef ref) {
    final account = ref.read(activeAccountProvider);
    final entries = ref
        .read(allStudentsProvider)
        .where((entry) => entry.account.id == account?.id)
        .toList();
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in entries)
                ListTile(
                  title: Text('${entry.student.name} ${entry.student.surname}'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    ref.read(missingPupilProvider.notifier).value = false;
                    unawaited(switchToStudent(ref, entry));
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PairedRow extends StatelessWidget {
  const _PairedRow({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: 4),
        Expanded(child: right),
      ],
    );
  }
}
