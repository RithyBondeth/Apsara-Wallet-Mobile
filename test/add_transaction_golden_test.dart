import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/ledger_overrides.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:apsara_wallet_mobile/core/enums/transaction_enum.dart';
import 'package:apsara_wallet_mobile/core/themes/app_theme.dart';
import 'package:apsara_wallet_mobile/features/transactions/presentation/screens/add_transaction_screen.dart';
import 'package:apsara_wallet_mobile/l10n/generated/app_localizations.dart';

/// Golden coverage for the Add Transaction screen (expense and transfer
/// modes). The date is pinned via [AddTransactionScreen.initialDateTime] so
/// the readout doesn't drift with the test run date.
Widget _wrap(Widget child) {
  return ProviderScope(
    overrides: sampleLedgerOverrides(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

final DateTime _pinnedDate = DateTime(2026, 5, 20, 19, 30);

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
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

  testWidgets('Add Transaction renders settled (expense)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      _wrap(AddTransactionScreen(initialDateTime: _pinnedDate)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1400));

    expect(find.text('Add Transaction'), findsOneWidget);
    expect(find.text('Food & Dining'), findsOneWidget);
    expect(find.text('ABA Bank (1234)'), findsOneWidget);

    await expectLater(
      find.byType(AddTransactionScreen),
      matchesGoldenFile('goldens/add_transaction_expense.png'),
    );
  });

  testWidgets('Add Transaction renders settled (income)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      _wrap(
        AddTransactionScreen(
          initialType: ETransactionType.income,
          initialDateTime: _pinnedDate,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1400));

    // Income mode: category defaults to the first income category (Salary).
    expect(find.text('Salary'), findsOneWidget);

    await expectLater(
      find.byType(AddTransactionScreen),
      matchesGoldenFile('goldens/add_transaction_income.png'),
    );
  });

  testWidgets('Accepts Khmer numerals in the transaction amount', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      _wrap(AddTransactionScreen(initialDateTime: _pinnedDate)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1400));

    await tester.enterText(find.byType(TextField).first, '១២០,០០០');
    await tester.pump();

    // The grouped formatter re-renders the raw digits with separators.
    expect(find.text('120,000'), findsOneWidget);
  });
}
