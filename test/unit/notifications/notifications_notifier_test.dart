import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/features/auth/domain/user_profile.dart';
import 'package:pitmate/features/auth/domain/user_role.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/data/notification_repository.dart';
import 'package:pitmate/features/notifications/models/notification_item.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel;

class _FakeRealtimeChannel extends Fake implements RealtimeChannel {}

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(this._initial);

  final AuthState _initial;

  @override
  AuthState build() => _initial;

  void setState(AuthState next) {
    state = next;
  }
}

class _FakeNotificationRepository extends NotificationRepository {
  List<NotificationItem> fetchedItems = [];
  final StreamController<List<NotificationItem>> streamController =
      StreamController<List<NotificationItem>>.broadcast();
  void Function(NotificationItem item)? capturedOnInsert;

  final List<String> markReadCalls = [];
  final List<String> markAllReadCalls = [];
  int subscribeCalls = 0;
  int unsubscribeCalls = 0;

  @override
  Future<List<NotificationItem>> fetchNotifications({
    required String role,
    String? userId,
  }) async {
    return fetchedItems;
  }

  @override
  Stream<List<NotificationItem>> streamNotifications({
    required String userId,
    required String role,
  }) {
    return streamController.stream;
  }

  @override
  RealtimeChannel? subscribeToInserts({
    required String userId,
    required void Function(NotificationItem item) onInsert,
  }) {
    subscribeCalls++;
    capturedOnInsert = onInsert;
    return _FakeRealtimeChannel();
  }

  @override
  Future<void> unsubscribeChannel(RealtimeChannel? channel) async {
    if (channel != null) {
      unsubscribeCalls++;
    }
  }

  @override
  Future<bool> markAsRead(String notificationId) async {
    markReadCalls.add(notificationId);
    return true;
  }

  @override
  Future<int> markAllAsRead(String userId) async {
    markAllReadCalls.add(userId);
    return 1;
  }

  void emitInsert(NotificationItem item) {
    capturedOnInsert?.call(item);
  }

  Future<void> close() => streamController.close();
}

NotificationItem _notif({
  required String id,
  String userId = 'admin-1',
  String role = 'admin',
  String title = 'Title',
  String message = 'Message',
  String type = 'service_status',
  bool isRead = false,
  DateTime? createdAt,
}) {
  return NotificationItem(
    id: id,
    userId: userId,
    role: role,
    title: title,
    message: message,
    type: type,
    isRead: isRead,
    createdAt: createdAt ?? DateTime(2026, 12, 9, 10, 0),
  );
}

void main() {
  const adminProfile = UserProfile(
    id: 'admin-1',
    role: UserRole.admin,
    fullName: 'Workshop Lead',
  );

  group('NotificationRepository uninitialized safety', () {
    test('returns safe defaults when Supabase is not initialized', () async {
      final repo = NotificationRepository();
      expect(await repo.fetchNotifications(role: 'admin', userId: 'u-1'), isEmpty);
      expect(await repo.markAsRead('n-1'), isFalse);
      expect(await repo.markAllAsRead('u-1'), 0);
      expect(await repo.streamNotifications(userId: 'u-1', role: 'admin').isEmpty, isTrue);
      expect(repo.subscribeToInserts(userId: 'u-1', onInsert: (_) {}), isNull);
      await repo.unsubscribeChannel(null);
    });
  });

  group('NotificationsNotifier', () {
    late _FakeNotificationRepository fakeRepo;
    late _FakeAuthNotifier fakeAuth;
    late ProviderContainer container;

    setUp(() {
      fakeRepo = _FakeNotificationRepository();
      fakeAuth = _FakeAuthNotifier(const AuthAuthenticated(adminProfile));
      container = ProviderContainer(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(fakeRepo),
          authNotifierProvider.overrideWith(() => fakeAuth),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await fakeRepo.close();
    });

    test('suppresses popups for historical rows on initial load and initial stream echo', () async {
      final hist1 = _notif(id: 'hist-1', isRead: false);
      final hist2 = _notif(id: 'hist-2', isRead: true);
      fakeRepo.fetchedItems = [hist1, hist2];

      container.read(notificationsNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      final state = container.read(notificationsNotifierProvider);
      expect(state.notifications.map((n) => n.id), ['hist-1', 'hist-2']);
      expect(state.pendingPopups, isEmpty);
      expect(state.realtimeEventVersion, 0);
      expect(fakeRepo.subscribeCalls, 1);

      // Initial stream snapshot echoing fetched rows does not trigger popups
      fakeRepo.streamController.add([hist1, hist2]);
      await Future<void>.delayed(Duration.zero);

      final afterEcho = container.read(notificationsNotifierProvider);
      expect(afterEcho.pendingPopups, isEmpty);
      expect(afterEcho.realtimeEventVersion, 0);
    });

    test('live insert prepends, enqueues FIFO unread popup, deduplicates stream echo, and increments version', () async {
      final hist1 = _notif(id: 'hist-1');
      fakeRepo.fetchedItems = [hist1];

      container.read(notificationsNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      final live1 = _notif(
        id: 'live-1',
        type: 'assignment',
        title: 'New Booking',
        message: 'Customer booked Oil Change.',
      );
      fakeRepo.emitInsert(live1);

      var state = container.read(notificationsNotifierProvider);
      expect(state.notifications.map((n) => n.id), ['live-1', 'hist-1']);
      expect(state.pendingPopups.map((n) => n.id), ['live-1']);
      expect(state.realtimeEventVersion, 1);
      expect(state.lastEventType, 'assignment');

      // Duplicate insert by same id is ignored
      fakeRepo.emitInsert(live1);
      state = container.read(notificationsNotifierProvider);
      expect(state.notifications.length, 2);
      expect(state.pendingPopups.length, 1);
      expect(state.realtimeEventVersion, 1);

      // Matching stream snapshot does not re-pop or double increment
      fakeRepo.streamController.add([live1, hist1]);
      await Future<void>.delayed(Duration.zero);
      state = container.read(notificationsNotifierProvider);
      expect(state.pendingPopups.length, 1);
      expect(state.realtimeEventVersion, 1);
    });

    test('ignores cross-user realtime rows and skips popups for already-read items', () async {
      fakeRepo.fetchedItems = [];
      container.read(notificationsNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      // Cross-user row must be dropped
      fakeRepo.emitInsert(_notif(id: 'other-user', userId: 'admin-2'));
      expect(container.read(notificationsNotifierProvider).notifications, isEmpty);

      // Read item updates notifications & version without adding a popup banner
      fakeRepo.emitInsert(_notif(id: 'live-read', isRead: true, type: 'qc_result'));
      final state = container.read(notificationsNotifierProvider);
      expect(state.notifications.map((n) => n.id), ['live-read']);
      expect(state.pendingPopups, isEmpty);
      expect(state.realtimeEventVersion, 1);
      expect(state.lastEventType, 'qc_result');
    });

    test('queues multiple unread popups FIFO and supports dismissPopup and clearPopups', () async {
      fakeRepo.fetchedItems = [];
      container.read(notificationsNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      final notifier = container.read(notificationsNotifierProvider.notifier);
      notifier.debugEnqueuePopup(_notif(id: 'p1', type: 'service_status'));
      notifier.debugEnqueuePopup(_notif(id: 'p2', type: 'estimate_ready'));
      notifier.debugEnqueuePopup(_notif(id: 'p3', type: 'invoice_issued'));

      var state = container.read(notificationsNotifierProvider);
      expect(state.pendingPopups.map((e) => e.id), ['p1', 'p2', 'p3']);
      expect(state.realtimeEventVersion, 3);
      expect(state.lastEventType, 'invoice_issued');

      notifier.dismissPopup('p1');
      state = container.read(notificationsNotifierProvider);
      expect(state.pendingPopups.map((e) => e.id), ['p2', 'p3']);

      notifier.clearPopups();
      expect(container.read(notificationsNotifierProvider).pendingPopups, isEmpty);
    });

    test('markAsRead and markAllAsRead update state, clear popups, and call repository', () async {
      final n1 = _notif(id: 'n-1');
      final n2 = _notif(id: 'n-2');
      fakeRepo.fetchedItems = [];

      container.read(notificationsNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      final notifier = container.read(notificationsNotifierProvider.notifier);
      notifier.debugEnqueuePopup(n1);
      notifier.debugEnqueuePopup(n2);

      await notifier.markAsRead('n-1');
      var state = container.read(notificationsNotifierProvider);
      expect(state.unreadCount, 1);
      expect(state.pendingPopups.map((e) => e.id), ['n-2']);
      expect(fakeRepo.markReadCalls, ['n-1']);

      await notifier.markAllAsRead('admin-1');
      state = container.read(notificationsNotifierProvider);
      expect(state.unreadCount, 0);
      expect(state.pendingPopups, isEmpty);
      expect(fakeRepo.markAllReadCalls, ['admin-1']);
    });

    test('remote stream update marking item read removes popup and bumps realtimeEventVersion', () async {
      final n1 = _notif(id: 'n-1', isRead: false, type: 'payment_received');
      fakeRepo.fetchedItems = [n1];

      container.read(notificationsNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      final notifier = container.read(notificationsNotifierProvider.notifier);
      notifier.debugEnqueuePopup(_notif(id: 'n-2', isRead: false, type: 'qc_result'));
      final versionBefore =
          container.read(notificationsNotifierProvider).realtimeEventVersion;

      fakeRepo.streamController.add([
        _notif(id: 'n-2', isRead: true, type: 'qc_result'),
        n1,
      ]);
      await Future<void>.delayed(Duration.zero);

      final state = container.read(notificationsNotifierProvider);
      expect(state.pendingPopups, isEmpty);
      expect(state.realtimeEventVersion, versionBefore + 1);
      expect(state.lastEventType, 'qc_result');
    });

    test('logout unsubscribes channel and resets state cleanly', () async {
      fakeRepo.fetchedItems = [_notif(id: 'n-1')];
      container.read(notificationsNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      container.read(notificationsNotifierProvider.notifier).debugEnqueuePopup(
            _notif(id: 'n-2'),
          );
      expect(container.read(notificationsNotifierProvider).notifications.length, 2);

      fakeAuth.setState(const AuthUnauthenticated());
      await Future<void>.delayed(Duration.zero);

      final resetState = container.read(notificationsNotifierProvider);
      expect(resetState.notifications, isEmpty);
      expect(resetState.pendingPopups, isEmpty);
      expect(resetState.realtimeEventVersion, 0);
      expect(fakeRepo.unsubscribeCalls, greaterThanOrEqualTo(1));
    });
  });
}
