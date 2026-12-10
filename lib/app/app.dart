import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants/app_constants.dart';
import '../core/routes/app_router.dart';
import '../core/routes/app_routes.dart';
import '../core/services/shared_receipt_service.dart';
import '../core/theme/app_theme.dart';
import '../features/authentication/application/providers/auth_providers.dart';
import '../shared/providers/app_bootstrap_provider.dart';
import '../shared/providers/locale_provider.dart';
import '../shared/providers/theme_mode_provider.dart';

/// Widget raiz do Finance Control com suporte a Material 3, Riverpod e GoRouter.
class FinanceControlApp extends ConsumerStatefulWidget {
  const FinanceControlApp({super.key});

  @override
  ConsumerState<FinanceControlApp> createState() => _FinanceControlAppState();
}

class _FinanceControlAppState extends ConsumerState<FinanceControlApp> {
  StreamSubscription<SharedReceiptPayload>? _sharedReceiptSubscription;
  bool _pendingRouteScheduled = false;

  @override
  void initState() {
    super.initState();
    final sharedService = ref.read(sharedReceiptServiceProvider);
    if (sharedService.isSupported) {
      sharedService.initialize();
      _sharedReceiptSubscription = sharedService.sharedReceiptsStream.listen(
        (payload) {
          if (!mounted) return;
          ref.read(pendingSharedReceiptProvider.notifier).state = payload;
        },
      );
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final initial = await sharedService.consumeInitialSharedReceipt();
        if (initial != null && mounted) {
          ref.read(pendingSharedReceiptProvider.notifier).state = initial;
        }
      });
    }
  }

  @override
  void dispose() {
    _sharedReceiptSubscription?.cancel();
    super.dispose();
  }

  void _maybeOpenAiForPendingShare() {
    if (_pendingRouteScheduled) return;
    final pending = ref.read(pendingSharedReceiptProvider);
    if (pending == null) return;

    final bootstrap = ref.read(appBootstrapStateProvider);
    final authUser = ref.read(currentAuthUserProvider);
    if (bootstrap.firebase.isReady && authUser == null) {
      return;
    }

    final router = ref.read(appRouterProvider);
    final currentPath = router.routeInformationProvider.value.uri.path;
    if (currentPath == AppRoutes.aiAssistant) {
      return;
    }

    _pendingRouteScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingRouteScheduled = false;
      if (!mounted) return;
      final stillPending = ref.read(pendingSharedReceiptProvider);
      if (stillPending == null) return;
      final nowPath = router.routeInformationProvider.value.uri.path;
      if (nowPath != AppRoutes.aiAssistant) {
        router.push(AppRoutes.aiAssistant);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);

    ref.listen<SharedReceiptPayload?>(
      pendingSharedReceiptProvider,
      (_, next) {
        if (next != null) {
          _maybeOpenAiForPendingShare();
        }
      },
    );
    ref.listen(
      currentAuthUserProvider,
      (_, __) => _maybeOpenAiForPendingShare(),
    );

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      locale: locale,
      supportedLocales: const [
        Locale('pt', 'BR'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
    );
  }
}
