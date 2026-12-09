import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/features/auth/domain/user_profile.dart';
import 'package:pitmate/features/auth/domain/user_role.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/models/notification_item.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_center_modal.dart';

class FakeAuthNotifier extends AuthNotifier {
  FakeAuthNotifier(this._state);
  final AuthState _state;

  @override
  AuthState build() => _state;
}

class FakeNotificationsNotifier extends NotificationsNotifier {
  FakeNotificationsNotifier(this._initialState);

  final NotificationsState _initialState;

  @override
  NotificationsState build() => _initialState;

  @override
  Future<void> loadNotifications(String role, String userId) async {}

  @override
  Future<void> markAsRead(String id) async {
    final updated = state.notifications.map((item) {
      if (item.id == id) return item.copyWith(isRead: true);
      return item;
    }).toList();
    state = state.copyWith(
      notifications: updated,
      pendingPopups: state.pendingPopups.where((item) => item.id != id).toList(),
    );
  }

  @override
  Future<void> markAllAsRead(String userId) async {
    final updated =
        state.notifications.map((item) => item.copyWith(isRead: true)).toList();
    state = state.copyWith(notifications: updated, pendingPopups: const []);
  }
}

void main() {
  const testProfile = UserProfile(
    id: 'user-1',
    role: UserRole.customer,
    fullName: 'Test Customer',
  );

  final sampleNotifications = [
    NotificationItem(
      id: 'notif-1',
      userId: 'user-1',
      role: 'customer',
      title: 'Service Order Intake Complete',
      message: 'Your Toyota GR Yaris has arrived at Bay 01.',
      type: 'service_status',
      entityType: 'service_order',
      isRead: false,
      metadata: const {'route': '/customer/tracking'},
      createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
    ),
    NotificationItem(
      id: 'notif-2',
      userId: 'user-1',
      role: 'customer',
      title: 'Estimate Prepared',
      message: 'Diagnostic estimate ready for approval.',
      type: 'estimate_ready',
      entityType: 'estimate',
      isRead: true,
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
  ];

  testWidgets('NotificationBellButton displays unread badge and triggers modal',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(testProfile)),
          ),
          notificationsNotifierProvider.overrideWith(
            () => FakeNotificationsNotifier(
              NotificationsState(notifications: sampleNotifications),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            appBar: PreferredSize(
              preferredSize: Size.fromHeight(56),
              child: SafeArea(
                child: Row(
                  children: [NotificationBellButton()],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('notification_bell_button')), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('NotificationCenterModal renders notification list and filters unread',
      (tester) async {
    final notifier = FakeNotificationsNotifier(
      NotificationsState(notifications: sampleNotifications),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(testProfile)),
          ),
          notificationsNotifierProvider.overrideWith(() => notifier),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: NotificationCenterModal(),
          ),
        ),
      ),
    );

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('1 NEW'), findsOneWidget);
    expect(find.text('Service Order Intake Complete'), findsOneWidget);
    expect(find.text('Estimate Prepared'), findsOneWidget);

    await tester.tap(find.byKey(const Key('filter_unread_chip')));
    await tester.pumpAndSettle();

    expect(find.text('Service Order Intake Complete'), findsOneWidget);
    expect(find.text('Estimate Prepared'), findsNothing);

    await tester.tap(find.byKey(const Key('mark_all_read_button')));
    await tester.pumpAndSettle();

    expect(notifier.state.unreadCount, 0);
    expect(find.text('No unread notifications'), findsOneWidget);
  });

  testWidgets('tapping notification marks read, closes modal sheet, and invokes onNavigate',
      (tester) async {
    final notifier = FakeNotificationsNotifier(
      NotificationsState(notifications: sampleNotifications),
    );
    final navigated = <String>[];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(testProfile)),
          ),
          notificationsNotifierProvider.overrideWith(() => notifier),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => NotificationCenterModal.show(
                  context,
                  onNavigate: navigated.add,
                ),
                child: const Text('Open Modal'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Modal'));
    await tester.pumpAndSettle();

    expect(find.text('Service Order Intake Complete'), findsOneWidget);

    await tester.tap(find.text('Service Order Intake Complete'));
    await tester.pumpAndSettle();

    expect(notifier.state.unreadCount, 0);
    expect(navigated, ['/customer/tracking']);
    expect(find.text('Service Order Intake Complete'), findsNothing);
  });

  testWidgets('renders cleanly at 320px width in light and dark modes with zero overflow',
      (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;

      final notifier = FakeNotificationsNotifier(
        NotificationsState(notifications: sampleNotifications),
      );

      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(mode),
          overrides: [
            authNotifierProvider.overrideWith(
              () => FakeAuthNotifier(const AuthAuthenticated(testProfile)),
            ),
            notificationsNotifierProvider.overrideWith(() => notifier),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: mode,
            home: const Scaffold(
              body: NotificationCenterModal(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Notifications'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
