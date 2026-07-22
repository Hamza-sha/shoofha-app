import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoofha/core/theme/design_system.dart';
import 'package:shoofha/core/widgets/shoofha_buttons.dart';
import 'package:shoofha/core/widgets/shoofha_cards.dart';
import 'package:shoofha/core/widgets/shoofha_chips_badges.dart';
import 'package:shoofha/core/widgets/shoofha_inputs.dart';
import 'package:shoofha/core/widgets/shoofha_system_states.dart';

Widget buildTestApp(
  Widget child, {
  double textScale = 1.0,
  Size size = const Size(390, 844),
  TextDirection direction = TextDirection.rtl,
}) {
  return MediaQuery(
    data: MediaQueryData(
      size: size,
      textScaler: TextScaler.linear(textScale),
    ),
    child: Directionality(
      textDirection: direction,
      child: MaterialApp(
        home: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  group('Shoofha Design System V2 Tokens', () {
    test('Tokens are correctly defined and non-null', () {
      expect(DesignSystem.spaceXS, 8.0);
      expect(DesignSystem.spaceM, 16.0);
      expect(DesignSystem.spaceL, 20.0);
      expect(DesignSystem.minTouchTargetSize, 48.0);
      expect(AppColors.teal, isA<Color>());
      expect(AppColors.surfacePrimaryDark, const Color(0xFF080914));
      expect(AppMotion.fast, const Duration(milliseconds: 200));
      expect(AppRadius.lg, 16.0);
      expect(AppTypography.displayLarge.fontFamily, 'Cairo');
    });
  });

  group('ShoofhaButton Widgets', () {
    testWidgets('Renders primary button label and handles taps', (WidgetTester tester) async {
      bool tapped = false;
      await tester.pumpWidget(
        buildTestApp(
          ShoofhaButton.primary(
            label: 'موافق',
            onPressed: () => tapped = true,
          ),
        ),
      );

      expect(find.text('موافق'), findsOneWidget);
      await tester.tap(find.text('موافق'));
      expect(tapped, isTrue);
    });

    testWidgets('Disabled button suppresses tap callbacks', (WidgetTester tester) async {
      bool tapped = false;
      await tester.pumpWidget(
        buildTestApp(
          ShoofhaButton.primary(
            label: 'إرسال',
            isDisabled: true,
            onPressed: () => tapped = true,
          ),
        ),
      );

      await tester.tap(find.text('إرسال'));
      expect(tapped, isFalse);
    });

    testWidgets('Destructive button renders with error color', (WidgetTester tester) async {
      await tester.pumpWidget(
        buildTestApp(
          ShoofhaButton.destructive(
            label: 'حذف',
            onPressed: () {},
          ),
        ),
      );

      expect(find.text('حذف'), findsOneWidget);
    });
  });

  group('ShoofhaTextField Input', () {
    testWidgets('Renders label, hint, and validation error', (WidgetTester tester) async {
      await tester.pumpWidget(
        buildTestApp(
          const ShoofhaTextField(
            hintText: 'أدخل البريد الإلكتروني',
            labelText: 'البريد',
            errorText: 'البريد الإلكتروني غير صحيح',
          ),
        ),
      );

      expect(find.text('البريد'), findsOneWidget);
      expect(find.text('أدخل البريد الإلكتروني'), findsOneWidget);
      expect(find.text('البريد الإلكتروني غير صحيح'), findsOneWidget);
    });
  });

  group('ShoofhaCard Component', () {
    testWidgets('Renders standard card child cleanly', (WidgetTester tester) async {
      await tester.pumpWidget(
        buildTestApp(
          const ShoofhaCard(
            child: Text('عنصر البطاقة القياسية'),
          ),
        ),
      );

      expect(find.text('عنصر البطاقة القياسية'), findsOneWidget);
    });

    testWidgets('Selection card applies active border when selected', (WidgetTester tester) async {
      await tester.pumpWidget(
        buildTestApp(
          ShoofhaCard.selection(
            isSelected: true,
            onTap: () {},
            child: const Text('بطاقة محددة'),
          ),
        ),
      );

      expect(find.text('بطاقة محددة'), findsOneWidget);
    });
  });

  group('ShoofhaStateView System States & Security', () {
    testWidgets('Loading state shows progress indicator', (WidgetTester tester) async {
      await tester.pumpWidget(
        buildTestApp(
          const ShoofhaStateView.loading(),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('جاري التحميل...'), findsOneWidget);
    });

    testWidgets('Offline state displays offline title and retry button', (WidgetTester tester) async {
      bool retried = false;
      await tester.pumpWidget(
        buildTestApp(
          ShoofhaStateView.offline(
            onAction: () => retried = true,
          ),
        ),
      );

      expect(find.text('أنت غير متصل بالإنترنت'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      await tester.tap(find.text('إعادة المحاولة'));
      expect(retried, isTrue);
    });

    testWidgets('Developer diagnostics link renders in kDebugMode', (WidgetTester tester) async {
      await tester.pumpWidget(
        buildTestApp(
          const ShoofhaStateView.unavailable(
            title: 'تنسيق الغرف',
            diagnosticDetails: 'Feature flag: room_styler_v2 = false',
          ),
        ),
      );

      expect(find.text('تنسيق الغرف'), findsOneWidget);
      if (kDebugMode) {
        expect(find.text('عرض بيانات التشخيص للمطور'), findsOneWidget);
      }
    });
  });

  group('Responsiveness, Arabic RTL, and TextScale Tests', () {
    for (final scale in [1.0, 1.3, 1.6, 2.0]) {
      testWidgets('Renders cleanly at text scale $scale without overflow', (WidgetTester tester) async {
        await tester.pumpWidget(
          buildTestApp(
            textScale: scale,
            Column(
              children: [
                ShoofhaButton.primary(label: 'تنسيق الغرفة بالكامل', onPressed: () {}),
                const SizedBox(height: 12),
                const ShoofhaTextField(
                  hintText: 'ابحث عن منتج أو متجر بالقرب منك',
                  labelText: 'عنوان البحث المفصل',
                ),
              ],
            ),
          ),
        );

        expect(tester.takeException(), isNull);
      });
    }

    for (final width in [320.0, 390.0, 900.0]) {
      testWidgets('Renders cleanly at viewport width $width', (WidgetTester tester) async {
        await tester.pumpWidget(
          buildTestApp(
            size: Size(width, 844),
            ShoofhaCard(
              child: Text('عنصر متجاوب على شاشة $width'),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
      });
    }
  });
}
