import 'package:auto_route/auto_route.dart';

import 'package:apsara_wallet_mobile/core/enums/transaction_enum.dart';
import 'package:apsara_wallet_mobile/routes/app_routes.dart';

/// The password-reset email supports the custom scheme and marketing domain.
/// Home Screen widgets use `apsarawallet://add-transaction/expense` or `/income`.
sealed class AppDeepLink {
  const AppDeepLink();

  static const String scheme = 'apsarawallet';
  static const String webHost = 'wallet.apsara.social';

  PageRouteInfo get route;

  static AppDeepLink? parse(Uri uri) {
    final destination = _destinationOf(uri);
    switch (destination) {
      case 'reset-password':
        final token = uri.queryParameters['token']?.trim() ?? '';
        return token.isEmpty ? null : ResetPasswordDeepLink(token);
      case 'add-transaction':
        if (uri.scheme != scheme ||
            uri.authority != 'add-transaction' ||
            uri.hasQuery ||
            uri.hasFragment) {
          return null;
        }
        return switch (uri.path) {
          '/expense' => const AddTransactionDeepLink(ETransactionType.expense),
          '/income' => const AddTransactionDeepLink(ETransactionType.income),
          _ => null,
        };
      default:
        return null;
    }
  }

  /// `reset-password` for both `apsarawallet://reset-password` and
  /// `https://wallet.apsara.social/reset-password`; null for anything else.
  static String? _destinationOf(Uri uri) {
    if (uri.scheme == scheme) {
      return uri.host.isNotEmpty
          ? uri.host
          : uri.pathSegments.firstOrNull; // `apsarawallet:/reset-password`
    }
    if ((uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host == webHost) {
      return uri.pathSegments.firstOrNull;
    }
    return null;
  }
}

final class AddTransactionDeepLink extends AppDeepLink {
  const AddTransactionDeepLink(this.type);

  final ETransactionType type;

  @override
  AddTransactionRoute get route => AddTransactionRoute(initialType: type);
}

/// `…/reset-password?token=<token>` — from the password-reset email.
final class ResetPasswordDeepLink extends AppDeepLink {
  const ResetPasswordDeepLink(this.token);

  final String token;

  @override
  PageRouteInfo get route => ResetPasswordRoute(token: token);

  @override
  bool operator ==(Object other) =>
      other is ResetPasswordDeepLink && other.token == token;

  @override
  int get hashCode => token.hashCode;
}
