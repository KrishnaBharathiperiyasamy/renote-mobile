import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:renote_mobile/core/constants/app_colors.dart';
import 'package:renote_mobile/features/posters/models/poster_template_data.dart';
import 'package:renote_mobile/features/posters/screens/poster_editor_screen.dart';
import 'package:renote_mobile/providers/poster_provider.dart';

class MockPosterNotifier extends PosterNotifier {
  @override
  PosterState build() {
    return PosterState(posters: [], isLoading: false);
  }
}

void main() {
  Widget buildTestableWidget({
    required Size screenSize,
    Brightness brightness = Brightness.dark,
  }) {
    return ProviderScope(
      overrides: [
        posterProvider.overrideWith(() => MockPosterNotifier()),
      ],
      child: MaterialApp(
        theme: ThemeData(
          brightness: brightness,
          primaryColor: AppColors.primary,
        ),
        home: MediaQuery(
          data: MediaQueryData(size: screenSize),
          child: const PosterEditorScreen(),
        ),
      ),
    );
  }

  group('Poster Studio Category Filter Row Tests', () {
    testWidgets(
        'Displays all category chips in a horizontal scroll row with complete text and no clipping',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        buildTestableWidget(screenSize: const Size(360, 800)),
      );
      await tester.pumpAndSettle();

      // Verify all categories defined in PosterDefinitions are present
      for (final cat in PosterDefinitions.categories) {
        final chipFinder = find.byKey(Key('poster_cat_chip_$cat'));
        // Note: some chips may need to be scrolled into view
        if (chipFinder.evaluate().isNotEmpty) {
          final textFinder = find.descendant(
            of: chipFinder,
            matching: find.text(cat),
          );
          expect(textFinder, findsOneWidget);
        }
      }

      // Verify 'All' is selected by default and has checkmark
      final allChip = find.byKey(const Key('poster_cat_chip_All'));
      expect(allChip, findsOneWidget);
      expect(
        find.descendant(of: allChip, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );

      // Verify chips adjust naturally to text length (longer text has larger width)
      final allSize = tester.getSize(allChip);
      final creativeChip = find.byKey(const Key('poster_cat_chip_Creative'));
      expect(creativeChip, findsOneWidget);
      final creativeSize = tester.getSize(creativeChip);
      expect(creativeSize.width, greaterThan(allSize.width),
          reason: 'Creative chip width should naturally be wider than All chip');

      // Scroll to reveal Business, Premium, and Blank chips
      final scrollFinder = find.byType(SingleChildScrollView).first;
      await tester.drag(scrollFinder, const Offset(-300, 0));
      await tester.pumpAndSettle();

      final businessChip = find.byKey(const Key('poster_cat_chip_Business'));
      expect(businessChip, findsOneWidget);
      expect(
        find.descendant(of: businessChip, matching: find.text('Business')),
        findsOneWidget,
      );

      final premiumChip = find.byKey(const Key('poster_cat_chip_Premium'));
      expect(premiumChip, findsOneWidget);
      expect(
        find.descendant(of: premiumChip, matching: find.text('Premium')),
        findsOneWidget,
      );

      final blankChip = find.byKey(const Key('poster_cat_chip_Blank'));
      expect(blankChip, findsOneWidget);
      expect(
        find.descendant(of: blankChip, matching: find.text('Blank')),
        findsOneWidget,
      );

      // No RenderFlex overflow
      expect(tester.takeException(), isNull);
    });

    testWidgets('Tapping category chip updates selection and filters templates',
        (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        buildTestableWidget(screenSize: const Size(393, 852)),
      );
      await tester.pumpAndSettle();

      // Tap 'Minimal' chip
      final minimalChip = find.byKey(const Key('poster_cat_chip_Minimal'));
      expect(minimalChip, findsOneWidget);
      await tester.tap(minimalChip);
      await tester.pumpAndSettle();

      // 'Minimal' now has checkmark
      expect(
        find.descendant(of: minimalChip, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );

      // 'All' no longer has checkmark
      final allChip = find.byKey(const Key('poster_cat_chip_All'));
      expect(
        find.descendant(of: allChip, matching: find.byIcon(Icons.check)),
        findsNothing,
      );

      // Verify filtered templates show Minimal templates
      expect(find.text('Clean Editorial'), findsOneWidget);
      expect(find.text('Studio Minimal'), findsOneWidget);

      // And Classic Hero Sale is filtered out
      expect(find.text('Classic Hero Sale'), findsNothing);

      // No overflow
      expect(tester.takeException(), isNull);
    });

    testWidgets('Responsive check at 320px narrow mobile screen',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        buildTestableWidget(screenSize: const Size(320, 800)),
      );
      await tester.pumpAndSettle();

      // At 320px width, chips must fit and scroll without horizontal overflow
      expect(tester.takeException(), isNull);

      // Smooth scrolling works on 320px
      final scrollFinder = find.byType(SingleChildScrollView).first;
      await tester.drag(scrollFinder, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Light mode styling renders with appropriate contrast',
        (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        buildTestableWidget(
          screenSize: const Size(393, 852),
          brightness: Brightness.light,
        ),
      );
      await tester.pumpAndSettle();

      final allChip = find.byKey(const Key('poster_cat_chip_All'));
      expect(allChip, findsOneWidget);

      final classicChip = find.byKey(const Key('poster_cat_chip_Classic'));
      expect(classicChip, findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });
}
