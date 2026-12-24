import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuta_grade/features/common/screens/onboarding_screen.dart';

void main() {
  testWidgets('OnboardingScreen renders slide 1 with Skip button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
    await tester.pumpAndSettle();

    // Verify Skip button IS visible on slide 1 (not the last slide)
    expect(find.text('Skip'), findsOneWidget);

    // Verify Slide 1 text
    expect(find.text('Excel in Your Exams'), findsOneWidget);
    expect(
      find.text(
        'Personalized learning paths for Grade 6, 8 & 12. Master complex topics with interactive practice and expert guidance.',
      ),
      findsOneWidget,
    );

    // Verify Next CTA button exists
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('Skip button is hidden on the last onboarding slide', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: OnboardingScreen(initialPage: 2)),
    );
    await tester.pumpAndSettle();

    // On the last slide (index 2) Skip should not be shown
    expect(find.text('Skip'), findsNothing);
    expect(find.text('Get Started'), findsOneWidget);
  });

  testWidgets('OnboardingScreen transitions through all 3 slides', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
    await tester.pumpAndSettle();

    // Slide 1
    expect(find.text('Excel in Your Exams'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);

    // Tap Next to go to Slide 2
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Verify Slide 2 text
    expect(find.text('Study Notes & Access'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(
      find.text(
        'Review topic-aligned short notes and easily unlock exam bundles or notes in the Payments tab via Chapa or school activation codes.',
      ),
      findsOneWidget,
    );

    // Tap Next to go to Slide 3
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Verify Slide 3 text
    expect(find.text('Track Your Progress'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(
      find.text(
        'Review your exam scores, accuracy, and custom filtered exam history anytime to focus on topics that matter most.',
      ),
      findsOneWidget,
    );
  });
}
