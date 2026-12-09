import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/data/notification_repository.dart';
import 'package:pitmate/features/notifications/models/notification_item.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel;

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  return NotificationRepository();
});

class NotificationsState {
  static const Object _unset = Object();

  const NotificationsState({
    this.notifications = const [],
    this.isLoading = false,
    this.errorMessage,
    this.pendingPopups = const [],
    this.realtimeEventVersion = 0,
    this.lastEventType,
  });

  final List<NotificationItem> notifications;
  final bool isLoading;
  final String? errorMessage;
  final List<NotificationItem> pendingPopups;
  final int realtimeEventVersion;
  final String? lastEventType;

  int get unreadCount => notifications.where((n) => !n.isRead).length;

  NotificationsState copyWith({
    List<NotificationItem>? notifications,
    bool? isLoading,
    Object? errorMessage = _unset,
    List<NotificationItem>? pendingPopups,
    int? realtimeEventVersion,
    Object? lastEventType = _unset,
  }) {
    return NotificationsState(
      notifications: notifications ?? this.notifications,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      pendingPopups: pendingPopups ?? this.pendingPopups,
      realtimeEventVersion: realtimeEventVersion ?? this.realtimeEventVersion,
      lastEventType: identical(lastEventType, _unset)
          ? this.lastEventType
          : lastEventType as String?,
    );
  }
}

class NotificationsNotifier extends Notifier<NotificationsState> {
  StreamSubscription<List<NotificationItem>>? _streamSubscription;
  RealtimeChannel? _insertChannel;
  late NotificationRepository _repository;

  String? _activeUserId;
  bool _initialLoadCompleted = false;
  final Set<String> _knownIds = <String>{};
  final List<NotificationItem> _unseenLiveInserts = <NotificationItem>[];
  final Set<String> _locallyMarkedReadIds = <String>{};

  @override
  NotificationsState build() {
    _repository = ref.watch(notificationRepositoryProvider);

    ref.listen<AuthState>(authNotifierProvider, (previous, next) {
      if (next is AuthAuthenticated) {
        final profile = next.userProfile;
        if (_activeUserId != profile.id) {
          loadNotifications(profile.role.name, profile.id);
        }
      } else {
        _resetSession();
      }
    });

    final initialAuth = ref.read(authNotifierProvider);
    if (initialAuth is AuthAuthenticated) {
      Future.microtask(() {
        if (!ref.mounted) return;
        final currentAuth = ref.read(authNotifierProvider);
        if (currentAuth is AuthAuthenticated &&
            _activeUserId != currentAuth.userProfile.id) {
          loadNotifications(
            currentAuth.userProfile.role.name,
            currentAuth.userProfile.id,
          );
        }
      });
    }

    ref.onDispose(_disposeSubscriptions);

    return const NotificationsState();
  }

  Future<void> loadNotifications(String role, String userId) async {
    if (userId.isEmpty) {
      _resetSession();
      return;
    }

    final isNewUser = _activeUserId != userId;
    _activeUserId = userId;
    _disposeSubscriptions();

    if (isNewUser) {
      _initialLoadCompleted = false;
      _knownIds.clear();
      _unseenLiveInserts.clear();
      _locallyMarkedReadIds.clear();
    }

    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final items = await _repository.fetchNotifications(
        role: role,
        userId: userId,
      );
      if (!ref.mounted || _activeUserId != userId) return;

      _knownIds.addAll(items.map((e) => e.id));
      _initialLoadCompleted = true;

      state = state.copyWith(
        notifications: items,
        isLoading: false,
        errorMessage: null,
      );
    } catch (e) {
      if (!ref.mounted || _activeUserId != userId) return;
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }

    if (!ref.mounted || _activeUserId != userId) return;

    _insertChannel = _repository.subscribeToInserts(
      userId: userId,
      onInsert: (item) {
        if (!ref.mounted || _activeUserId != userId) return;
        if (item.userId != userId) return;
        _enqueueIncomingNotification(item, trackAsUnseenLive: true);
      },
    );

    _streamSubscription = _repository
        .streamNotifications(userId: userId, role: role)
        .listen(
          (updatedList) => _handleStreamSnapshot(updatedList, userId),
          onError: (_) {},
        );
  }

  void _handleStreamSnapshot(List<NotificationItem> rawList, String userId) {
    if (!ref.mounted || _activeUserId != userId) return;

    final scoped = rawList.where((n) => n.userId == userId).toList();
    final merged = scoped.map((item) {
      if (item.isRead) {
        _locallyMarkedReadIds.remove(item.id);
        return item;
      }
      if (_locallyMarkedReadIds.contains(item.id)) {
        return item.copyWith(isRead: true, readAt: item.readAt ?? DateTime.now());
      }
      return item;
    }).toList();

    if (!_initialLoadCompleted) {
      _initialLoadCompleted = true;
      _knownIds.addAll(merged.map((e) => e.id));
      state = state.copyWith(
        notifications: merged,
        isLoading: false,
        errorMessage: null,
      );
      return;
    }

    final mergedIds = merged.map((e) => e.id).toSet();
    _unseenLiveInserts.removeWhere((item) => mergedIds.contains(item.id));

    final combined = <NotificationItem>[
      ..._unseenLiveInserts,
      ...merged,
    ];

    final newItems =
        combined.where((item) => !_knownIds.contains(item.id)).toList();
    final changedType = _detectUpdatedEventType(state.notifications, combined);
    final listChanged =
        newItems.isNotEmpty ||
        changedType != null ||
        _listsDiffer(state.notifications, combined);

    if (!listChanged) return;

    if (newItems.isNotEmpty) {
      _knownIds.addAll(newItems.map((e) => e.id));
      final existingPopupIds = state.pendingPopups.map((e) => e.id).toSet();
      final newUnread = newItems.reversed
          .where((item) => !item.isRead && !existingPopupIds.contains(item.id))
          .toList();

      state = state.copyWith(
        notifications: combined,
        pendingPopups: [...state.pendingPopups, ...newUnread],
        realtimeEventVersion: state.realtimeEventVersion + 1,
        lastEventType: newItems.first.type,
      );
      return;
    }

    final readIds =
        combined.where((item) => item.isRead).map((item) => item.id).toSet();
    final filteredPopups = state.pendingPopups
        .where((popup) => !readIds.contains(popup.id))
        .toList();

    state = state.copyWith(
      notifications: combined,
      pendingPopups: filteredPopups,
      realtimeEventVersion: state.realtimeEventVersion + 1,
      lastEventType: changedType ?? state.lastEventType,
    );
  }

  void _enqueueIncomingNotification(
    NotificationItem item, {
    bool trackAsUnseenLive = false,
  }) {
    if (_knownIds.contains(item.id)) return;
    _knownIds.add(item.id);

    if (trackAsUnseenLive) {
      _unseenLiveInserts.insert(0, item);
    }

    final updatedNotifications = [
      item,
      ...state.notifications.where((existing) => existing.id != item.id),
    ];

    final shouldPop =
        !item.isRead && !state.pendingPopups.any((p) => p.id == item.id);
    final updatedPopups = shouldPop
        ? [...state.pendingPopups, item]
        : state.pendingPopups;

    state = state.copyWith(
      notifications: updatedNotifications,
      pendingPopups: updatedPopups,
      realtimeEventVersion: state.realtimeEventVersion + 1,
      lastEventType: item.type,
    );
  }

  String? _detectUpdatedEventType(
    List<NotificationItem> previous,
    List<NotificationItem> next,
  ) {
    final prevById = {for (final item in previous) item.id: item};
    for (final item in next) {
      final prior = prevById[item.id];
      if (prior != null &&
          (prior.isRead != item.isRead ||
              prior.title != item.title ||
              prior.message != item.message)) {
        return item.type;
      }
    }
    return null;
  }

  bool _listsDiffer(
    List<NotificationItem> previous,
    List<NotificationItem> next,
  ) {
    if (previous.length != next.length) return true;
    for (var i = 0; i < previous.length; i++) {
      final a = previous[i];
      final b = next[i];
      if (a.id != b.id ||
          a.isRead != b.isRead ||
          a.title != b.title ||
          a.message != b.message) {
        return true;
      }
    }
    return false;
  }

  Future<void> markAsRead(String id) async {
    _locallyMarkedReadIds.add(id);
    _unseenLiveInserts.removeWhere((item) => item.id == id);

    final updated = state.notifications.map((item) {
      if (item.id == id) {
        return item.copyWith(isRead: true, readAt: DateTime.now());
      }
      return item;
    }).toList();

    final remainingPopups =
        state.pendingPopups.where((item) => item.id != id).toList();

    state = state.copyWith(
      notifications: updated,
      pendingPopups: remainingPopups,
    );

    await _repository.markAsRead(id);
  }

  Future<void> markAllAsRead(String userId) async {
    final now = DateTime.now();
    for (final item in state.notifications) {
      if (!item.isRead) {
        _locallyMarkedReadIds.add(item.id);
      }
    }
    _unseenLiveInserts.clear();

    final updated = state.notifications.map((item) {
      return item.copyWith(isRead: true, readAt: item.readAt ?? now);
    }).toList();

    state = state.copyWith(
      notifications: updated,
      pendingPopups: const [],
    );

    await _repository.markAllAsRead(userId);
  }

  void dismissPopup(String id) {
    state = state.copyWith(
      pendingPopups: state.pendingPopups.where((n) => n.id != id).toList(),
    );
  }

  void clearPopups() {
    state = state.copyWith(pendingPopups: const []);
  }

  @visibleForTesting
  void debugEnqueuePopup(NotificationItem item) {
    _enqueueIncomingNotification(item);
  }

  void _resetSession() {
    _activeUserId = null;
    _initialLoadCompleted = false;
    _knownIds.clear();
    _unseenLiveInserts.clear();
    _locallyMarkedReadIds.clear();
    _disposeSubscriptions();
    state = const NotificationsState();
  }

  void _disposeSubscriptions() {
    _streamSubscription?.cancel();
    _streamSubscription = null;
    final channel = _insertChannel;
    _insertChannel = null;
    if (channel != null) {
      unawaited(_repository.unsubscribeChannel(channel));
    }
  }
}

final notificationsNotifierProvider =
    NotifierProvider<NotificationsNotifier, NotificationsState>(() {
  return NotificationsNotifier();
});
