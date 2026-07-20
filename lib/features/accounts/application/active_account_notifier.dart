import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shoofha/core/api/api_client.dart';
import 'package:shoofha/core/api/account_api.dart';
import 'package:shoofha/core/services/realtime_service.dart';
import 'package:shoofha/features/accounts/domain/account_models.dart';
import 'package:shoofha/features/messages/application/messages_controller.dart';
import 'package:shoofha/features/cart/application/cart_controller.dart';
import 'package:shoofha/features/feed/application/feed_controller.dart';
import 'package:shoofha/features/feed/application/feed_interaction_logger.dart';

const _kActiveAccountIdKey = 'shoofha_active_account_id';

@immutable
class ActiveAccountState {
  final List<AccountSummary> accounts;
  final AccountSummary? activeAccount;
  final ActiveAccountContext? activeContext;
  final bool isLoading;
  final bool isSwitching;
  final String? switchingAccountId;
  final String? lastError;

  const ActiveAccountState({
    this.accounts = const [],
    this.activeAccount,
    this.activeContext,
    this.isLoading = false,
    this.isSwitching = false,
    this.switchingAccountId,
    this.lastError,
  });

  ActiveAccountState copyWith({
    List<AccountSummary>? accounts,
    AccountSummary? activeAccount,
    ActiveAccountContext? activeContext,
    bool? isLoading,
    bool? isSwitching,
    String? switchingAccountId,
    String? lastError,
    bool clearError = false,
  }) {
    return ActiveAccountState(
      accounts: accounts ?? this.accounts,
      activeAccount: activeAccount ?? this.activeAccount,
      activeContext: activeContext ?? this.activeContext,
      isLoading: isLoading ?? this.isLoading,
      isSwitching: isSwitching ?? this.isSwitching,
      switchingAccountId: switchingAccountId ?? this.switchingAccountId,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

class ActiveAccountNotifier extends StateNotifier<ActiveAccountState> {
  final Ref ref;
  static const _storage = FlutterSecureStorage();

  ActiveAccountNotifier(this.ref) : super(const ActiveAccountState()) {
    // Telemetry tap: notification_received flows through the central logger
    // (EVENT_TAXONOMY_V1) for every realtime notification, whatever screen
    // is open. Registered once — survives account switches.
    RealtimeService.onEvent = (eventName, payload) {
      if (eventName == 'notification.created') {
        final id = payload['id']?.toString();
        if (id != null && id.isNotEmpty) {
          ref.read(feedInteractionLoggerProvider).logNotificationReceived(id);
        }
      }
    };
  }

  /// Restores active account from storage and synchronizes with server truth
  Future<void> restoreAndFetch() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final savedId = await _storage.read(key: _kActiveAccountIdKey);
      if (savedId != null && savedId.isNotEmpty) {
        ApiClient.activeAccountId = savedId;
      }

      // 1. Fetch server active context
      final activeContext = await AccountApi.getActiveAccount();
      ApiClient.activeAccountId = activeContext.accountId;
      await _storage.write(key: _kActiveAccountIdKey, value: activeContext.accountId);

      // 2. Fetch all accounts list
      final accounts = await AccountApi.getAccounts();

      // 3. Resolve matching summary
      AccountSummary? matchedAccount;
      final matchIndex = accounts.indexWhere((a) => a.id == activeContext.accountId);
      if (matchIndex != -1) {
        matchedAccount = accounts[matchIndex].copyWith(isActive: true);
      } else {
        matchedAccount = activeContext.toAccountSummary(isActive: true);
      }

      state = state.copyWith(
        accounts: accounts,
        activeAccount: matchedAccount,
        activeContext: activeContext,
        isLoading: false,
      );

      // 4. Connect SignalR realtime service to the active account context
      RealtimeService.connect(activeContext.accountId);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        lastError: e is ApiException ? e.message : 'فشل تحميل بيانات الحسابات',
      );
    }
  }

  /// Atomically switch active account
  Future<bool> switchAccount(String targetAccountId) async {
    if (state.isSwitching) return false;
    if (state.activeAccount?.id == targetAccountId) return true;

    state = state.copyWith(
      isSwitching: true,
      switchingAccountId: targetAccountId,
      clearError: true,
    );

    final previousAccountId = ApiClient.activeAccountId;

    try {
      // 0. Flush queued feed telemetry under the OLD account header, then
      //    clear it — events must never be attributed across accounts.
      await ref.read(feedInteractionLoggerProvider).onAccountSwitching();

      // 1. Send switch request to backend
      final newContext = await AccountApi.switchActiveAccount(targetAccountId);

      // 2. Atomically update ApiClient header and persistent storage
      ApiClient.activeAccountId = newContext.accountId;
      await _storage.write(key: _kActiveAccountIdKey, value: newContext.accountId);

      // 3. Disconnect old account SignalR connection and connect under new account_id
      await RealtimeService.disconnect();
      RealtimeService.connect(newContext.accountId);

      // 4. Invalidate and refresh account-scoped state.
      //    (discoveryFeedProvider watches the active account id and rebuilds
      //    itself; the legacy feed controller must be reset explicitly.)
      ref.invalidate(messagesControllerProvider);
      ref.invalidate(cartControllerProvider);
      ref.invalidate(feedControllerProvider);

      // 5. Refresh accounts list
      final accounts = await AccountApi.getAccounts();

      // 6. Match summary
      AccountSummary? newSummary;
      final idx = accounts.indexWhere((a) => a.id == newContext.accountId);
      if (idx != -1) {
        newSummary = accounts[idx].copyWith(isActive: true);
      } else {
        newSummary = newContext.toAccountSummary(isActive: true);
      }

      state = state.copyWith(
        accounts: accounts,
        activeAccount: newSummary,
        activeContext: newContext,
        isSwitching: false,
        switchingAccountId: null,
      );

      return true;
    } catch (e) {
      // Rollback header source if server switch failed
      ApiClient.activeAccountId = previousAccountId;

      final errorMsg = e is ApiException ? e.message : 'تعذر تبديل الحساب';
      state = state.copyWith(
        isSwitching: false,
        switchingAccountId: null,
        lastError: errorMsg,
      );
      return false;
    }
  }

  /// Create a new account
  Future<AccountSummary?> createAccount({
    required String accountType,
    required String displayName,
    required String username,
    String? avatarUrl,
    String? bio,
    bool switchTo = false,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final createdContext = await AccountApi.createAccount(
        accountType: accountType,
        displayName: displayName,
        username: username,
        avatarUrl: avatarUrl,
        bio: bio,
        setActive: switchTo,
      );

      if (switchTo) {
        ApiClient.activeAccountId = createdContext.accountId;
        await _storage.write(key: _kActiveAccountIdKey, value: createdContext.accountId);
      }

      final accounts = await AccountApi.getAccounts();
      final createdSummary = accounts.firstWhere(
        (a) => a.id == createdContext.accountId,
        orElse: () => createdContext.toAccountSummary(isActive: switchTo),
      );

      state = state.copyWith(
        accounts: accounts,
        activeAccount: switchTo ? createdSummary : state.activeAccount,
        activeContext: switchTo ? createdContext : state.activeContext,
        isLoading: false,
      );

      return createdSummary;
    } catch (e) {
      final errorMsg = e is ApiException ? e.message : 'فشل إنشاء الحساب';
      state = state.copyWith(isLoading: false, lastError: errorMsg);
      return null;
    }
  }

  /// Refresh account list & unread counts
  Future<void> refreshAccounts() async {
    try {
      final accounts = await AccountApi.getAccounts();
      state = state.copyWith(accounts: accounts);
    } catch (_) {}
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

final activeAccountProvider = StateNotifierProvider<ActiveAccountNotifier, ActiveAccountState>((ref) {
  final notifier = ActiveAccountNotifier(ref);
  notifier.restoreAndFetch();
  return notifier;
});
