import 'dart:async';

import 'package:apsara_wallet_mobile/core/configs/config_service.dart';
import 'package:apsara_wallet_mobile/core/deep_links/app_deep_link.dart';
import 'package:apsara_wallet_mobile/core/deep_links/deep_link_provider.dart';
import 'package:apsara_wallet_mobile/core/providers/locale_provider.dart';
import 'package:apsara_wallet_mobile/core/themes/app_theme.dart';
import 'package:apsara_wallet_mobile/features/auth/application/auth_controller.dart';
import 'package:apsara_wallet_mobile/features/home_widget/home_widget_display.dart';
import 'package:apsara_wallet_mobile/features/security/application/app_lock_controller.dart';
import 'package:apsara_wallet_mobile/features/security/presentation/app_lock_gate.dart';
import 'package:apsara_wallet_mobile/l10n/generated/app_localizations.dart';
import 'package:apsara_wallet_mobile/routes/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  // Created once and kept stable: rebuilding MyApp on a language change must
  // NOT recreate the router, or the navigation stack would reset to the
  // initial route on every switch. Built in initState because the router now
  // needs `ref` to drive its auth guard.
  late final AppRouter _appRouter = AppRouter(ref);

  StreamSubscription<Uri>? _links;
  late final AppLifecycleListener _lifecycle;
  AddTransactionDeepLink? _pendingWidgetLink;
  bool _widgetLinkScheduled = false;

  @override
  void initState() {
    super.initState();
    _appRouter.addListener(_scheduleWidgetLink);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _scheduleWidgetLink();
        if (supportsHomeWidget) ref.invalidate(homeWidgetMonthProvider);
      },
    );
    if (supportsHomeWidget) {
      ref.listenManual(homeWidgetSnapshotProvider, (previous, snapshot) {
        if (snapshot != null && snapshot == previous) return;
        scheduleMicrotask(() {
          if (mounted && ref.read(homeWidgetSnapshotProvider) == snapshot) {
            unawaited(publishHomeWidgetSnapshot(snapshot));
          }
        });
      }, fireImmediately: true);
    }
    // Incoming links (the one that cold-started the app is replayed too).
    // Unknown or malformed links parse to null and are dropped.
    _links = ref.read(deepLinkSourceProvider).listen((uri) {
      final link = AppDeepLink.parse(uri);
      if (link is AddTransactionDeepLink) {
        _pendingWidgetLink = link;
        _scheduleWidgetLink();
      } else if (link != null) {
        ref.read(deepLinkProvider.notifier).set(link);
      }
    });
  }

  @override
  void dispose() {
    _links?.cancel();
    _lifecycle.dispose();
    _appRouter.removeListener(_scheduleWidgetLink);
    super.dispose();
  }

  void _scheduleWidgetLink() {
    if (_pendingWidgetLink == null || _widgetLinkScheduled) return;
    _widgetLinkScheduled = true;
    final binding = WidgetsBinding.instance;
    // Let startup, account navigation and the foreground lock finish first.
    binding.addPostFrameCallback((_) {
      _widgetLinkScheduled = false;
      if (!mounted || binding.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final link = _pendingWidgetLink;
      final lock = ref.read(appLockControllerProvider);
      if (link == null ||
          !ref.read(authControllerProvider).isAuthenticated ||
          !lock.isLoaded ||
          lock.isLocked ||
          !_appRouter.stack.any((page) => page.name == DashboardRoute.name)) {
        return;
      }
      _pendingWidgetLink = null;
      final top = _appRouter.topRoute;
      if ((top.name, top.args) case (
        AddTransactionRoute.name,
        AddTransactionRouteArgs(:final initialType, initialRecord: null),
      ) when initialType == link.type) {
        return;
      }
      _appRouter.push(link.route);
    });
    binding.ensureVisualUpdate();
  }

  /// Opens a pending link now if the app is already running; while the splash
  /// is still up, leave it — the splash consumes it when it hands off, so its
  /// own navigation can't wipe ours.
  void _openPendingLink(AppDeepLink? link) {
    if (link == null) return;
    final top = _appRouter.stack.isEmpty ? null : _appRouter.topRoute.name;
    if (top == null || top == SplashRoute.name) return;
    ref.read(deepLinkProvider.notifier).take();
    _appRouter.push(link.route);
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(localeProvider);

    ref.listen(deepLinkProvider, (_, link) => _openPendingLink(link));
    ref.listen(appLockControllerProvider, (_, _) => _scheduleWidgetLink());

    // When the session ends (logout or an expired/failed refresh), re-run the
    // route guards so any open protected screen is bounced back to login.
    ref.listen(authControllerProvider.select((s) => s.isAuthenticated), (
      previous,
      isAuthenticated,
    ) {
      if (previous == true && isAuthenticated == false) {
        _pendingWidgetLink = null;
        _appRouter.reevaluateGuards();
      }
    });

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: AppConfigService.appName,
      theme: AppTheme.lightTheme,
      // Light-only by design: the app's premium emerald/ivory look is a
      // single appearance; no dark mode (and no following the OS setting).
      // Widgets read AppColors directly, so a dark theme would need a
      // palette and a migration of every screen, not just a switch here.
      themeMode: ThemeMode.light,

      // Localization — changing `locale` rebuilds the whole tree (incl. every
      // pushed route) in the new language.
      locale: language.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,

      routerConfig: _appRouter.config(),

      // App-lock overlay sits above the whole navigator so it can cover any
      // screen and re-lock on resume.
      builder: (context, child) =>
          AppLockGate(child: child ?? const SizedBox.shrink()),
    );
  }
}
