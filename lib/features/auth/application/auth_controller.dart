import 'package:apsara_wallet_mobile/features/security/application/app_lock_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:apsara_wallet_mobile/core/providers/account_session_provider.dart';

import '../data/auth_models.dart';
import '../data/auth_repository.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// The single source of truth for whether someone is signed in. `unknown` is
/// the boot state (before [AuthController.restore] runs) so the splash can
/// wait rather than flashing the wrong screen.
class AuthState {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.isSubmitting = false,
    this.errorMessage,
  });

  final AuthStatus status;
  final AuthUser? user;
  final bool isSubmitting;
  final String? errorMessage;

  bool get isAuthenticated => status == AuthStatus.authenticated;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
    bool clearUser = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._repo, {void Function(String?)? onAccountChanged})
    : _onAccountChanged = onAccountChanged,
      super(const AuthState());

  final AuthRepository _repo;
  final void Function(String?)? _onAccountChanged;

  /// Boot-time session restore. Called from the splash screen.
  Future<void> restore() async {
    try {
      final user = await _repo.restoreSession();
      _onAccountChanged?.call(user?.id);
      state = state.copyWith(
        status: user != null
            ? AuthStatus.authenticated
            : AuthStatus.unauthenticated,
        user: user,
        clearUser: user == null,
      );
      if (user != null) await _refreshProfile();
    } catch (_) {
      _onAccountChanged?.call(null);
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        clearUser: true,
      );
    }
  }

  /// Pulls the authoritative profile (real name, phone) from the backend and
  /// updates state if it succeeds. Best-effort — a failure leaves the
  /// token-derived user in place.
  Future<void> _refreshProfile() async {
    final profile = await _repo.fetchProfile();
    if (profile != null &&
        state.status == AuthStatus.authenticated &&
        profile.id == state.user?.id) {
      state = state.copyWith(user: profile);
    }
  }

  Future<bool> useOnThisDevice({required String name}) async {
    if (state.isSubmitting) return false;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final user = await _repo.useOnThisDevice(name: name);
      _onAccountChanged?.call(user.id);
      state = AuthState(status: AuthStatus.authenticated, user: user);
      return true;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Unable to open device data',
      );
      return false;
    }
  }

  Future<bool> login({required String email, required String password}) =>
      _signIn(() => _repo.login(email: email, password: password));

  Future<bool> loginWithProvider(SocialProvider provider) =>
      _signIn(() => _repo.loginWithProvider(provider));

  Future<bool> _signIn(Future<AuthUser?> Function() authenticate) async {
    if (state.isSubmitting) return false;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final user = await authenticate();
      if (user == null) {
        state = state.copyWith(isSubmitting: false);
        return false;
      }
      _onAccountChanged?.call(user.id);
      state = AuthState(status: AuthStatus.authenticated, user: user);
      await _refreshProfile();
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> register({
    required String email,
    required String fullName,
    required String password,
    String? phone,
  }) async {
    return _signIn(
      () => _repo.register(
        email: email,
        fullName: fullName,
        password: password,
        phone: phone,
      ),
    );
  }

  /// Updates the signed-in user's name/phone and reflects it in state.
  Future<bool> updateProfile({String? fullName, String? phone}) async {
    try {
      final user = await _repo.updateProfile(fullName: fullName, phone: phone);
      state = state.copyWith(user: user);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> logout() async {
    _onAccountChanged?.call(null);
    state = const AuthState(status: AuthStatus.unauthenticated);
    await _repo.logout();
  }

  /// Permanently deletes the account after re-verifying [password]. On success
  /// the session is cleared (guards bounce to Welcome); on failure the error is
  /// surfaced and the user stays signed in to retry. Returns whether it worked.
  Future<bool> deleteAccount(String password) => _delete(() async {
    await _repo.deleteAccount(password);
    return true;
  });

  Future<bool> deleteSocialAccount(SocialProvider provider) =>
      _delete(() => _repo.deleteSocialAccount(provider));

  Future<bool> _delete(Future<bool> Function() confirm) async {
    if (state.isSubmitting) return false;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      if (!await confirm()) {
        state = state.copyWith(isSubmitting: false);
        return false;
      }
      _onAccountChanged?.call(null);
      state = const AuthState(status: AuthStatus.unauthenticated);
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.toString());
      return false;
    }
  }

  /// Invoked by the network layer when a refresh attempt fails (the session is
  /// no longer valid). Flips state so the router guard bounces to login.
  void onSessionExpired([String? message]) {
    if (state.status == AuthStatus.unauthenticated ||
        state.user?.isLocal == true) {
      return;
    }
    _onAccountChanged?.call(null);
    state = AuthState(
      status: AuthStatus.unauthenticated,
      errorMessage: message,
    );
  }

  void clearError() => state = state.copyWith(clearError: true);
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>(
  (ref) {
    return AuthController(
      ref.watch(authRepositoryProvider),
      onAccountChanged: (userId) {
        final previous = ref.read(accountSessionProvider);
        ref.read(accountSessionProvider.notifier).state = userId;
        if (userId == null || (previous != null && previous != userId)) {
          ref.read(appLockControllerProvider.notifier).resetSession();
        }
      },
    );
  },
);
