import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:apsara_wallet_mobile/core/providers/account_session_provider.dart';
import 'package:apsara_wallet_mobile/core/themes/app_theme.dart';
import 'package:apsara_wallet_mobile/features/auth/data/auth_models.dart';
import 'package:apsara_wallet_mobile/features/home_widget/home_widget_display.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/screens/profile_screen.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/screens/settings_screen.dart';
import 'package:apsara_wallet_mobile/l10n/generated/app_localizations.dart';

import 'package:apsara_wallet_mobile/shared/widgets/brand/khmer_artwork_surface.dart';

import 'support/golden_artwork.dart';
import 'support/ledger_overrides.dart';

Widget _wrap(
  Widget child, {
  List<Override> overrides = const [],
  AuthUser? user,
  Locale locale = const Locale('en'),
  TextScaler textScaler = TextScaler.noScaling,
}) {
  return ProviderScope(
    overrides: [
      ...sampleLedgerOverrides(user: user),
      ...overrides,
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

  testWidgets('Profile renders settled', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    await tester.pumpWidget(_wrap(const ProfileScreen()));
    await tester.pump(const Duration(milliseconds: 1400));
    await precacheGoldenArtwork(tester, KhmerArtwork.lotusRelief);
    await expectLater(
      find.byType(ProfileScreen),
      matchesGoldenFile('goldens/profile_settled.png'),
    );
  });

  testWidgets('Device profile fits narrow screens with large Khmer text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _wrap(
        const ProfileScreen(),
        user: const AuthUser(
          id: 'local',
          email: '',
          fullName: 'ចាន់ សុគន្ធា',
          isLocal: true,
        ),
        locale: const Locale('km'),
        textScaler: const TextScaler.linear(1.5),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1400));
    await precacheGoldenArtwork(tester, KhmerArtwork.lotusRelief);
    expect(tester.takeException(), isNull);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ProfileScreen)),
    );
    expect(find.text(l10n.localAccountLabel).hitTestable(), findsOneWidget);
    expect(find.text(l10n.localBackupTitle).hitTestable(), findsOneWidget);
  });

  testWidgets('Settings renders settled', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1100));
    await tester.pumpWidget(_wrap(const SettingsScreen()));
    await tester.pump(const Duration(milliseconds: 1300));
    await precacheGoldenArtwork(tester, KhmerArtwork.lotusRelief);
    expect(find.text('Unread badge'), findsOneWidget);
    await expectLater(
      find.byType(SettingsScreen),
      matchesGoldenFile('goldens/settings_settled.png'),
    );
  });

  testWidgets('Add widget requests Android pinning and offers fallback steps', (
    tester,
  ) async {
    const channel = MethodChannel('apsara/home_widget');
    final messenger = tester.binding.defaultBinaryMessenger;
    var supported = true;
    final requests = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      requests.add(call.method);
      return supported;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(_wrap(const SettingsScreen()));
    await tester.pumpAndSettle();
    final addWidget = find.text('Add widget');

    await tester.tap(addWidget);
    await tester.pumpAndSettle();
    expect(requests, ['requestPin']);
    expect(find.byType(AlertDialog), findsNothing);

    supported = false;
    await tester.tap(addWidget);
    await tester.pumpAndSettle();
    expect(requests, ['requestPin', 'requestPin']);
    expect(find.textContaining('Tap Widgets'), findsOneWidget);
  });

  testWidgets('Settings lets users select a wallet for the Home Screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _wrap(
        const SettingsScreen(),
        overrides: [accountSessionProvider.overrideWith((_) => 'sample-user')],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Widget amount'));
    await tester.pumpAndSettle();
    expect(find.text('Total Balance'), findsOneWidget);
    expect(find.text('This month’s spending'), findsOneWidget);

    await tester.tap(find.text('One wallet’s balance'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ABA Bank').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsScreen)),
    );
    expect(
      container.read(homeWidgetDisplayProvider('sample-user')).valueOrNull,
      (metric: HomeWidgetMetric.wallet, walletId: 'fixture-ABA Bank'),
    );
  });
}
