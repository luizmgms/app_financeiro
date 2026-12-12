import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/app_quick_action_service.dart';
import '../../core/services/firebase_bootstrap_service.dart';
import '../../core/services/local_storage_service.dart';
import '../../core/services/shared_receipt_service.dart';
import '../../features/transactions/domain/entities/transaction_entity.dart';

/// Resultado imutável da inicialização do aplicativo.
class AppBootstrapState {
  const AppBootstrapState({
    required this.firebase,
    required this.localStorageInitialized,
  });

  final FirebaseBootstrapState firebase;
  final bool localStorageInitialized;
}

final localStorageServiceProvider = Provider<LocalStorageService>((ref) {
  return LocalStorageService();
});

final firebaseBootstrapServiceProvider =
    Provider<FirebaseBootstrapService>((ref) {
  return FirebaseBootstrapService();
});

final sharedReceiptServiceProvider = Provider<SharedReceiptService>((ref) {
  final service = SharedReceiptService();
  ref.onDispose(service.dispose);
  return service;
});

final pendingSharedReceiptProvider =
    StateProvider<SharedReceiptPayload?>((ref) => null);

final appQuickActionServiceProvider = Provider<AppQuickActionService>((ref) {
  final service = AppQuickActionService();
  ref.onDispose(service.dispose);
  return service;
});

final pendingQuickActionProvider =
    StateProvider<AppQuickAction?>((ref) => null);

final pendingTransactionFormKindProvider =
    StateProvider<TransactionKind?>((ref) => null);

final pendingAiReceiptPickerProvider = StateProvider<bool>((ref) => false);

final appBootstrapStateProvider = Provider<AppBootstrapState>((ref) {
  return const AppBootstrapState(
    firebase: FirebaseBootstrapState.awaitingConfiguration(),
    localStorageInitialized: false,
  );
});
