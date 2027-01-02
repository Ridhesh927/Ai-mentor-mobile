import 'dart:async';

import 'package:ai_mentor/core/network/api_exception.dart';
import 'package:ai_mentor/core/theme/app_theme.dart';
import 'package:ai_mentor/core/widgets/stitch_widgets.dart';
import 'package:ai_mentor/features/progress/models/progress_models.dart';
import 'package:ai_mentor/features/progress/presentation/analytics_screen.dart';
import 'package:ai_mentor/features/progress/providers/progress_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const networkError = ApiException(
    code: 'NETWORK_ERROR',
    message: 'Unable to reach the server. Check your internet connection.',
  );

  const sampleTask = CalendarTaskModel(
    id: 't1',
    date: '2027-01-02',
    text: 'Finish Neural Networks Module 2',
    status: 'Upcoming',
  );

  AnalyticsSummary buildAnalytics({double totalHours = 12.5}) {
    return AnalyticsSummary(
      attendance: 90,
      avgMarks: 85,
      dailyHours: 2.0,
      totalCourses: 3,
      completedCourses: 1,
      totalHours: totalHours,
      daysStudied: 5,
      studySessions: [
        StudySessionPoint(date: DateTime.now(), hours: 2.0),
      ],
      certificatesCount: 1,
    );
  }

  Future<void> pumpAnalyticsScreen(
    WidgetTester tester, {
    required Future<AnalyticsSummary> Function(Ref ref) loadAnalytics,
    required Future<List<CalendarTaskModel>> Function(Ref ref) loadTasks,
  }) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsProvider.overrideWith(loadAnalytics),
          calendarTasksProvider.overrideWith(loadTasks),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AnalyticsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pullToRefresh(WidgetTester tester) async {
    final handle = tester.ensureSemantics();
    await tester.fling(
      find.byType(ListView),
      const Offset(0, 350),
      1000,
    );
    await tester.pump();
    handle.dispose();
  }

  testWidgets(
    'pull-to-refresh settles cleanly and shows ErrorRetryView when calendarTasksProvider fails offline',
    (tester) async {
      var tasksOffline = false;
      var tasksCalls = 0;

      await pumpAnalyticsScreen(
        tester,
        loadAnalytics: (_) async => buildAnalytics(totalHours: 12.5),
        loadTasks: (_) async {
          tasksCalls++;
          if (tasksOffline) throw networkError;
          return const [sampleTask];
        },
      );

      expect(find.text('12.5'), findsOneWidget);
      expect(find.text(sampleTask.text), findsOneWidget);
      expect(find.byType(ErrorRetryView), findsNothing);

      // Go offline for calendar tasks (analytics still resolves from cache)
      tasksOffline = true;

      await pullToRefresh(tester);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      expect(find.text('12.5'), findsOneWidget);
      expect(find.byType(ErrorRetryView), findsOneWidget);
      expect(find.text(networkError.message), findsOneWidget);
      expect(tasksCalls, 2);

      // Come back online and tap Retry inside ErrorRetryView
      tasksOffline = false;
      final retryButton = find.descendant(
        of: find.byType(ErrorRetryView),
        matching: find.byType(FilledButton),
      );
      await tester.ensureVisible(retryButton);
      await tester.pumpAndSettle();
      await tester.tap(retryButton);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(ErrorRetryView), findsNothing);
      expect(find.text(sampleTask.text), findsOneWidget);
      expect(tasksCalls, 3);
    },
  );

  testWidgets(
    'pull-to-refresh settles cleanly when both providers fail offline',
    (tester) async {
      var offline = false;

      await pumpAnalyticsScreen(
        tester,
        loadAnalytics: (_) async {
          if (offline) throw networkError;
          return buildAnalytics();
        },
        loadTasks: (_) async {
          if (offline) throw networkError;
          return const [sampleTask];
        },
      );

      expect(find.byType(ErrorRetryView), findsNothing);

      offline = true;

      await pullToRefresh(tester);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      expect(find.byType(ErrorRetryView), findsNWidgets(2));
    },
  );

  testWidgets(
    'pull-to-refresh waits for analyticsProvider even if calendarTasksProvider fails first',
    (tester) async {
      var failTasks = false;
      Completer<AnalyticsSummary>? analyticsCompleter;

      await pumpAnalyticsScreen(
        tester,
        loadAnalytics: (_) {
          final completer = analyticsCompleter;
          if (completer != null) return completer.future;
          return Future.value(buildAnalytics(totalHours: 10.0));
        },
        loadTasks: (_) async {
          if (failTasks) throw networkError;
          return const [sampleTask];
        },
      );

      expect(find.text('10.0'), findsOneWidget);

      failTasks = true;
      analyticsCompleter = Completer<AnalyticsSummary>();

      await pullToRefresh(tester);
      // Advance past RefreshIndicator's pull snap animation so onRefresh runs
      // and calendarTasksProvider fails while analyticsProvider is still pending.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);

      // Now finish analyticsProvider
      analyticsCompleter.complete(buildAnalytics(totalHours: 14.5));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      expect(find.text('14.5'), findsOneWidget);
      expect(find.byType(ErrorRetryView), findsOneWidget);
      expect(find.text(networkError.message), findsOneWidget);
    },
  );
}
