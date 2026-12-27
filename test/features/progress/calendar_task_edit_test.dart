import 'package:ai_mentor/core/theme/app_theme.dart';
import 'package:ai_mentor/features/progress/models/progress_models.dart';
import 'package:ai_mentor/features/progress/presentation/analytics_screen.dart';
import 'package:ai_mentor/features/progress/providers/progress_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Edit task sheet shows the date button', (tester) async {
    const task = CalendarTaskModel(
      id: '1',
      date: '2020-01-15', // an old date, to check the picker does not crash
      text: 'Revise module 2',
      status: 'Upcoming',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsProvider.overrideWith(
            (_) async => AnalyticsSummary.fromJson(const {}),
          ),
          calendarTasksProvider.overrideWith((_) async => const [task]),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AnalyticsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byTooltip('Edit'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();

    final dateButton = find.text('Date: 2020-01-15');
    expect(dateButton, findsOneWidget);

    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}