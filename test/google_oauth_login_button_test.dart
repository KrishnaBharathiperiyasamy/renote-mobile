import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:renote_mobile/features/authentication/screens/login_screen.dart';
import 'package:renote_mobile/core/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  String? lastLaunchedUrl;
  Map<dynamic, dynamic>? lastLaunchArgs;
  bool shouldLaunchSucceed = true;
  bool shouldThrowException = false;

  setUp(() {
    lastLaunchedUrl = null;
    lastLaunchArgs = null;
    shouldLaunchSucceed = true;
    shouldThrowException = false;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      if (methodCall.method == 'launch') {
        lastLaunchedUrl = methodCall.arguments['url'] as String?;
        lastLaunchArgs = methodCall.arguments as Map<dynamic, dynamic>?;
        if (shouldThrowException) {
          throw PlatformException(
            code: 'ACTIVITY_NOT_FOUND',
            message: 'No browser available',
          );
        }
        return shouldLaunchSucceed;
      }
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Widget createLoginTestWidget() {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: const LoginScreen(),
      ),
    );
  }

  group('Google OAuth Button Action Tests in LoginScreen', () {
    testWidgets('Tapping Continue with Google launches the correct OAuth broker URL in external application', (tester) async {
      await tester.pumpWidget(createLoginTestWidget());
      await tester.pumpAndSettle();

      final googleButton = find.widgetWithText(OutlinedButton, 'Continue with Google');
      expect(googleButton, findsOneWidget);

      await tester.ensureVisible(googleButton);
      await tester.tap(googleButton);
      await tester.pump();

      // Verify that url_launcher was called with the exact expected broker URL
      expect(lastLaunchedUrl, isNotNull);
      expect(
        lastLaunchedUrl,
        'https://renote.co.in/auth/oAuth/google?appCode=RENOTE&roleCode=USER',
      );

      // Verify LaunchMode.externalApplication (useWebView = false, useSafariVC = false)
      expect(lastLaunchArgs?['useWebView'], isFalse);
      expect(lastLaunchArgs?['useSafariVC'], isFalse);

      await tester.pumpAndSettle();
    });

    testWidgets('Handles launchUrl returning false gracefully with error SnackBar', (tester) async {
      shouldLaunchSucceed = false;

      await tester.pumpWidget(createLoginTestWidget());
      await tester.pumpAndSettle();

      final googleButton = find.widgetWithText(OutlinedButton, 'Continue with Google');
      await tester.ensureVisible(googleButton);
      await tester.tap(googleButton);
      await tester.pumpAndSettle();

      expect(
        find.text('Failed to open external browser for Google login.'),
        findsOneWidget,
      );
    });

    testWidgets('Handles launchUrl throwing an exception gracefully without crashing', (tester) async {
      shouldThrowException = true;

      await tester.pumpWidget(createLoginTestWidget());
      await tester.pumpAndSettle();

      final googleButton = find.widgetWithText(OutlinedButton, 'Continue with Google');
      await tester.ensureVisible(googleButton);
      await tester.tap(googleButton);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Error launching Google Sign-In'),
        findsAtLeastNWidgets(1),
      );
    });

    testWidgets('Preserves standard email and password input fields and login mode', (tester) async {
      await tester.pumpWidget(createLoginTestWidget());
      await tester.pumpAndSettle();

      // Sign In mode is active
      expect(find.text('Sign In'), findsAtLeastNWidgets(1));
      expect(find.byType(TextField), findsNWidgets(2));

      // Quick Demo button works
      final quickDemo = find.text('Quick Demo');
      expect(quickDemo, findsOneWidget);
    });
  });
}
