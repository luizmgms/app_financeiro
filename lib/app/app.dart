import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants/app_constants.dart';
import '../core/routes/app_router.dart';
import '../core/routes/app_routes.dart';
import '../core/services/app_quick_action_service.dart';
import '../core/services/shared_receipt_service.dart';
import '../core/theme/app_theme.dart';
import '../features/authentication/application/providers/auth_providers.dart';
import '../features/notifications/application/providers/notification_providers.dart';
import '../features/transactions/domain/entities/transaction_entity.dart';
import '../shared/providers/app_bootstrap_provider.dart';
import '../shared/providers/locale_provider.dart';
import '../shared/providers/theme_mode_provider.dart';

/// Widget raiz do Finance Control com suporte a Material 3, Riverpod e GoRouter.
class FinanceControlApp extends ConsumerStatefulWidget {
  const FinanceControlApp({super.key});

  @override
  ConsumerState<FinanceControlApp> createState() => _FinanceControlAppState();
}

class _FinanceControlAppState extends ConsumerState<FinanceControlApp>
    with WidgetsBindingObserver {
  StreamSubscription<SharedReceiptPayload>? _sharedReceiptSubscription;
  StreamSubscription<AppQuickAction>? _quickActionSubscription;
  StreamSubscription<void>? _bankUpdatesSubscription;
  bool _pendingRouteScheduled = false;
  bool _quickActionRouteScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final sharedService = ref.read(sharedReceiptServiceProvider);
    if (sharedService.isSupported) {
      sharedService.initialize();
      _sharedReceiptSubscription = sharedService.sharedReceiptsStream.listen(
        (payload) {
          if (!mounted) return;
          ref.read(pendingSharedReceiptProvider.notifier).state = payload;
        },
      );
    }

    final quickActionService = ref.read(appQuickActionServiceProvider);
    if (quickActionService.isSupported) {
      quickActionService.initialize();
      _quickActionSubscription =
          quickActionService.quickActionsStream.listen((action) {
        if (!mounted) return;
        ref.read(pendingQuickActionProvider.notifier).state = action;
      });
    }

    final bankListener = ref.read(bankNotificationListenerServiceProvider);
    if (bankListener.isSupported) {
      bankListener.initialize();
      _bankUpdatesSubscription = bankListener.updatesStream.listen((_) {
        if (!mounted) return;
        ref
            .read(bankNotificationDraftsControllerProvider.notifier)
            .refreshAndSync();
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _executePendingShare();
      _executePendingQuickAction();
      if (bankListener.isSupported) {
        ref
            .read(bankNotificationDraftsControllerProvider.notifier)
            .refreshAndSync();
      }

      if (sharedService.isSupported) {
        sharedService.consumeInitialSharedReceipt().then((initial) {
          if (initial != null && mounted) {
            ref.read(pendingSharedReceiptProvider.notifier).state = initial;
            _maybeOpenAiForPendingShare();
          }
        });
      }
      if (quickActionService.isSupported) {
        quickActionService.consumeInitialQuickAction().then((initialAction) {
          if (initialAction != null && mounted) {
            ref.read(pendingQuickActionProvider.notifier).state = initialAction;
            _maybeHandlePendingQuickAction();
          }
        });
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final bankListener = ref.read(bankNotificationListenerServiceProvider);
      if (bankListener.isSupported) {
        ref
            .read(bankNotificationDraftsControllerProvider.notifier)
            .refreshAndSync();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sharedReceiptSubscription?.cancel();
    _quickActionSubscription?.cancel();
    _bankUpdatesSubscription?.cancel();
    super.dispose();
  }

  bool get _canNavigateToWorkspace {
    final bootstrap = ref.read(appBootstrapStateProvider);
    final authUser = ref.read(currentAuthUserProvider);
    return !(bootstrap.firebase.isReady && authUser == null);
  }

  void _runAfterCurrentPhase(VoidCallback fn) {
    final binding = WidgetsBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.idle ||
        binding.schedulerPhase == SchedulerPhase.postFrameCallbacks) {
      Future.microtask(() {
        if (mounted) fn();
      });
    } else {
      binding.addPostFrameCallback((_) {
        if (mounted) fn();
      });
    }
  }

  void _maybeOpenAiForPendingShare() {
    if (_pendingRouteScheduled) return;
    final pending = ref.read(pendingSharedReceiptProvider);
    if (pending == null || !_canNavigateToWorkspace) return;

    final router = ref.read(appRouterProvider);
    final currentPath = router.routeInformationProvider.value.uri.path;
    if (currentPath == AppRoutes.aiAssistant) {
      return;
    }

    _pendingRouteScheduled = true;
    _runAfterCurrentPhase(() {
      _pendingRouteScheduled = false;
      _executePendingShare();
    });
  }

  void _executePendingShare() {
    if (!mounted) return;
    final stillPending = ref.read(pendingSharedReceiptProvider);
    if (stillPending == null || !_canNavigateToWorkspace) return;
    final router = ref.read(appRouterProvider);
    final nowPath = router.routeInformationProvider.value.uri.path;
    if (nowPath != AppRoutes.aiAssistant) {
      router.push(AppRoutes.aiAssistant);
    }
  }

  void _maybeHandlePendingQuickAction() {
    if (_quickActionRouteScheduled) return;
    final pendingAction = ref.read(pendingQuickActionProvider);
    if (pendingAction == null || !_canNavigateToWorkspace) return;

    _quickActionRouteScheduled = true;
    _runAfterCurrentPhase(() {
      _quickActionRouteScheduled = false;
      _executePendingQuickAction();
    });
  }

  void _executePendingQuickAction() {
    if (!mounted) return;
    final action = ref.read(pendingQuickActionProvider);
    if (action == null || !_canNavigateToWorkspace) return;

    ref.read(pendingQuickActionProvider.notifier).state = null;
    final router = ref.read(appRouterProvider);
    final nowPath = router.routeInformationProvider.value.uri.path;

    switch (action) {
      case AppQuickAction.newExpense:
        ref.read(pendingTransactionFormKindProvider.notifier).state =
            TransactionKind.expense;
        if (nowPath != AppRoutes.transactions) {
          router.go(AppRoutes.transactions);
        }
        break;
      case AppQuickAction.aiChat:
        ref.read(pendingAiReceiptPickerProvider.notifier).state = false;
        if (nowPath != AppRoutes.aiAssistant) {
          router.push(AppRoutes.aiAssistant);
        }
        break;
      case AppQuickAction.sendReceipt:
        ref.read(pendingAiReceiptPickerProvider.notifier).state = true;
        if (nowPath != AppRoutes.aiAssistant) {
          router.push(AppRoutes.aiAssistant);
        }
        break;
      case AppQuickAction.reviewBankDrafts:
        if (nowPath != AppRoutes.notifications) {
          router.push(AppRoutes.notifications);
        }
        break;
    }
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
    ref.listen<AppQuickAction?>(
      pendingQuickActionProvider,
      (_, next) {
        if (next != null) {
          _maybeHandlePendingQuickAction();
        }
      },
    );
    ref.listen(
      currentAuthUserProvider,
      (_, __) {
        _maybeOpenAiForPendingShare();
        _maybeHandlePendingQuickAction();
      },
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
