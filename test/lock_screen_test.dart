import 'package:apsara_wallet_mobile/core/security/app_lock_storage.dart';
import 'package:apsara_wallet_mobile/core/security/biometric_service.dart';
import 'package:apsara_wallet_mobile/features/security/application/app_lock_controller.dart';
import 'package:apsara_wallet_mobile/features/security/presentation/lock_screen.dart';
import 'package:apsara_wallet_mobile/l10n/generated/app_localizations.dart';
import 'package:apsara_wallet_mobile/shared/widgets/inputs/pin_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _BiometricLock extends AppLockController {
  _BiometricLock()
    : super(AppLockStorage(const FlutterSecureStorage()), BiometricService()) {
    state = const AppLockState(
      isPinSet: true,
      isLocked: true,
      isBiometricEnabled: true,
      isBiometricAvailable: true,
    );
  }

  @override
  Future<bool> unlockWithBiometric(String reason) async => false;
}

void main() {
  testWidgets(
    'Khmer PIN screen fits device insets and scrolls to its actions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 640);
      tester.view.padding = const FakeViewPadding(top: 42, bottom: 24);
      tester.view.viewPadding = tester.view.padding;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appLockControllerProvider.overrideWith((ref) => _BiometricLock()),
          ],
          child: MaterialApp(
            locale: const Locale('km'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.25)),
              child: child!,
            ),
            home: const LockScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final context = tester.element(find.byType(LockScreen));
      final l10n = AppLocalizations.of(context);
      final statusBar = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find
            .descendant(
              of: find.byType(LockScreen),
              matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
            )
            .first,
      );
      expect(statusBar.value.statusBarIconBrightness, Brightness.dark);

      await tester.ensureVisible(find.text('1'));
      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();
      expect(tester.widget<PinDots>(find.byType(PinDots)).filled, 1);

      final password = find.text(l10n.lockUsePassword);
      await tester.ensureVisible(password);
      await tester.pumpAndSettle();
      expect(password.hitTestable(), findsOneWidget);
      expect(find.text(l10n.lockUseBiometric).hitTestable(), findsOneWidget);
      expect(tester.getBottomRight(password).dy, lessThanOrEqualTo(616));
      expect(tester.takeException(), isNull);
    },
  );
}
