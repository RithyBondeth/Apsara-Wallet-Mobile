import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:apsara_wallet_mobile/core/themes/app_theme.dart';
import 'package:apsara_wallet_mobile/features/auth/data/auth_models.dart';
import 'package:apsara_wallet_mobile/features/auth/presentation/screens/welcome_screen.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/screens/profile_screen.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/screens/security_screen.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/screens/edit_profile_screen.dart';
import 'package:apsara_wallet_mobile/l10n/generated/app_localizations.dart';
import 'support/ledger_overrides.dart';

const localUser = AuthUser(
  id: 'local:test',
  email: '',
  fullName: 'Sokha',
  isLocal: true,
);
Widget wrap(Widget child, {Locale locale = const Locale('en')}) =>
    ProviderScope(
      overrides: sampleLedgerOverrides(user: localUser),
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    final old = FlutterError.onError!;
    FlutterError.onError = (d) {
      if (d.exception.toString().contains('google_fonts') ||
          d.exception.toString().contains(
            'was not found in the application assets',
          )) {
        return;
      }
      old(d);
    };
    addTearDown(() => FlutterError.onError = old);
  });
  for (final lang in ['en', 'km']) {
    testWidgets(
      'small $lang welcome exposes local and cloud choices without overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        await tester.pumpWidget(
          wrap(const WelcomeScreen(), locale: Locale(lang)),
        );
        await tester.pump(const Duration(seconds: 2));
        final l = AppLocalizations.of(
          tester.element(find.byType(WelcomeScreen)),
        );
        expect(find.text(l.localUseDevice), findsOneWidget);
        expect(find.text(l.localCloudSignIn), findsOneWidget);
        await tester.ensureVisible(find.text(l.localRestore));
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'signed-out recovery exposes restore but cannot export a PIN-protected ledger',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(wrap(const WelcomeScreen()));
      await tester.pump(const Duration(seconds: 2));
      await tester.ensureVisible(find.text('Restore backup'));
      await tester.tap(find.text('Restore backup'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Export backup'), findsNothing);
      expect(find.text('Backup passphrase (12+ characters)'), findsOneWidget);
    },
  );
  testWidgets('local profile exposes backups and validates export passphrase', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    await tester.pumpWidget(wrap(const ProfileScreen()));
    await tester.pump(const Duration(milliseconds: 1400));
    expect(find.text('Device-only account'), findsOneWidget);
    await tester.ensureVisible(find.text('Device backup & restore'));
    await tester.tap(find.text('Device backup & restore'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(TextField), findsNWidgets(2));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.text('Export backup').last);
    await tester.tap(find.text('Export backup').last);
    await tester.pump();
    expect(
      find.text(
        'Use at least 12 characters and enter the same passphrase twice.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'local security omits cloud password and uses local deletion confirmation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      await tester.pumpWidget(wrap(const SecurityScreen()));
      await tester.pump(const Duration(milliseconds: 1400));
      expect(find.text('Change Password'), findsNothing);
      await tester.ensureVisible(find.text('Delete device data'));
      await tester.tap(find.text('Delete device data'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('permanently deletes'),
        ),
        findsOneWidget,
      );
    },
  );
  testWidgets('local profile editor requires no email account', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    await tester.pumpWidget(wrap(const EditProfileScreen()));
    await tester.pump(const Duration(milliseconds: 1400));
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Sokha'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
