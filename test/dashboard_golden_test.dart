import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/ledger_overrides.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:apsara_wallet_mobile/core/constants/asset_path_constant.dart';
import 'package:apsara_wallet_mobile/core/providers/now_provider.dart';
import 'package:apsara_wallet_mobile/core/themes/app_theme.dart';
import 'package:apsara_wallet_mobile/features/budget/data/budget_data.dart';
import 'package:apsara_wallet_mobile/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:apsara_wallet_mobile/l10n/generated/app_localizations.dart';

/// A fixed "now" so the recent list's day labels (Today/Yesterday) are stable;
/// anchored to the seeded sample's most recent day.
final _fixedNow = DateTime(2024, 5, 20, 9, 0);

Widget _wrap(
  Widget child, {
  BudgetData? budget,
  Locale locale = const Locale('en'),
  TextScaler textScaler = TextScaler.noScaling,
}) {
  return ProviderScope(
    overrides: [
      nowProvider.overrideWithValue(_fixedNow),
      ...sampleLedgerOverrides(budget: budget),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      locale: locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

Future<void> _precache(WidgetTester tester, List<String> assets) async {
  await tester.runAsync(() async {
    final context = tester.element(find.byType(MaterialApp));
    for (final asset in assets) {
      await precacheImage(AssetImage(asset), context);
    }
  });
  await tester.pump();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() async {
    final oldOnError = FlutterError.onError!;
    FlutterError.onError = (details) {
      if (details.exception.toString().contains('google_fonts') ||
          details.exception.toString().contains(
            'was not found in the application assets',
          )) {
        return;
      }
      oldOnError(details);
    };
    addTearDown(() => FlutterError.onError = oldOnError);
  });

  testWidgets('Dashboard scroll viewport stays below the status bar', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 720);
    tester.view.padding = const FakeViewPadding(top: 42, bottom: 24);
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const DashboardScreen()));
    await tester.pump();
    await _precache(tester, const [
      AssetPathConstant.dashboardBackground,
      AssetPathConstant.angkorSunset,
    ]);
    await tester.pump(const Duration(milliseconds: 1600));

    final viewport = find.byType(SingleChildScrollView).first;
    expect(tester.getTopLeft(viewport).dy, 42);
    final scrollable = find
        .descendant(of: viewport, matching: find.byType(Scrollable))
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    await tester.drag(viewport, const Offset(0, -140));
    await tester.pump(const Duration(milliseconds: 500));

    expect(position.pixels, greaterThan(0));
    expect(tester.getTopLeft(viewport).dy, 42);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard renders settled', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(_wrap(const DashboardScreen()));
    // Let the seeded ledger load (no-isolate ffi resolves on the pump queue)
    // so the balance, month totals and recent list are ledger-derived.
    await tester.pump();
    await tester.pump();
    await _precache(tester, const [
      AssetPathConstant.dashboardBackground,
      AssetPathConstant.angkorSunset,
    ]);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.textContaining('Net cash flow'), findsOneWidget);
    await expectLater(
      find.byType(DashboardScreen),
      matchesGoldenFile('goldens/dashboard_settled.png'),
    );
  });

  testWidgets('Dashboard fits narrow screens with large Khmer text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _wrap(
        const DashboardScreen(),
        locale: const Locale('km'),
        textScaler: const TextScaler.linear(1.5),
      ),
    );
    await tester.pump();
    await tester.pump();
    await _precache(tester, const [
      AssetPathConstant.dashboardBackground,
      AssetPathConstant.angkorSunset,
    ]);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(tester.takeException(), isNull);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DashboardScreen)),
    );
    expect(find.text(l10n.dashboardScan), findsOneWidget);
    expect(find.text(l10n.dashboardRecentTransactions), findsOneWidget);
  });

  for (final (spent, headline) in [
    (265700, 'KHR 734,300 left in your budget'),
    (1265700, 'KHR 265,700 over your budget'),
  ]) {
    testWidgets('Dashboard shows $headline for the budgeted categories', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _wrap(
          const DashboardScreen(),
          budget: BudgetData(
            monthLabel: 'May 2024',
            totalBudgetKhr: 1000000,
            spentKhr: spent,
            categories: const [],
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await _precache(tester, const [
        AssetPathConstant.dashboardBackground,
        AssetPathConstant.angkorSunset,
      ]);
      await tester.pump(const Duration(milliseconds: 1600));
      expect(find.text(headline), findsOneWidget);
      expect(find.textContaining('Net cash flow'), findsNothing);
    });
  }
}
