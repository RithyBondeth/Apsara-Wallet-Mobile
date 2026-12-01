import 'package:flutter_test/flutter_test.dart';

import 'package:apsara_wallet_mobile/core/deep_links/app_deep_link.dart';
import 'package:apsara_wallet_mobile/core/enums/transaction_enum.dart';
import 'package:apsara_wallet_mobile/routes/app_routes.dart';

void main() {
  group('AppDeepLink.parse', () {
    test(
      'reads the reset token from the custom-scheme link the API emails',
      () {
        final link = AppDeepLink.parse(
          Uri.parse('apsarawallet://reset-password?token=abc123'),
        );
        expect(link, const ResetPasswordDeepLink('abc123'));
        expect(link!.route, isA<ResetPasswordRoute>());
        expect((link.route as ResetPasswordRoute).args?.token, 'abc123');
      },
    );

    test('accepts the single-slash form some mail clients produce', () {
      expect(
        AppDeepLink.parse(Uri.parse('apsarawallet:/reset-password?token=t')),
        const ResetPasswordDeepLink('t'),
      );
    });

    test('accepts the https form on the marketing domain', () {
      expect(
        AppDeepLink.parse(
          Uri.parse('https://wallet.apsara.social/reset-password?token=t'),
        ),
        const ResetPasswordDeepLink('t'),
      );
    });

    test('keeps the token verbatim apart from surrounding whitespace', () {
      expect(
        AppDeepLink.parse(
          Uri.parse('apsarawallet://reset-password?token=%20a.b-c_D%20'),
        ),
        const ResetPasswordDeepLink('a.b-c_D'),
      );
    });

    test('ignores a reset link with no token', () {
      expect(
        AppDeepLink.parse(Uri.parse('apsarawallet://reset-password')),
        isNull,
      );
      expect(
        AppDeepLink.parse(Uri.parse('apsarawallet://reset-password?token=')),
        isNull,
      );
    });

    test('maps Quick Add links to blank forms with the selected type', () {
      for (final type in ETransactionType.values) {
        final link = AppDeepLink.parse(
          Uri.parse('apsarawallet://add-transaction/${type.name}'),
        );
        expect(link, isA<AddTransactionDeepLink>());
        final route = (link as AddTransactionDeepLink).route;
        expect(route.args!.initialType, type);
        expect(route.args!.initialRecord, isNull);
      }
    });

    test('ignores unknown destinations and other hosts / schemes', () {
      for (final raw in [
        'apsarawallet://dashboard',
        'apsarawallet://add-transaction',
        'apsarawallet://add-transaction/transfer',
        'apsarawallet://add-transaction/income?amount=100',
        'apsarawallet://other@add-transaction/income',
        'https://wallet.apsara.social/add-transaction/income',
        'apsarawallet://',
        'https://wallet.apsara.social/privacy',
        'https://apsarawallet.app/reset-password?token=t', // wrong TLD
        'https://evil.example/reset-password?token=t',
        'http://localhost:3010/reset-password?token=t',
        'mailto:support@apsarawallet.app',
      ]) {
        expect(AppDeepLink.parse(Uri.parse(raw)), isNull, reason: raw);
      }
    });
  });
}
