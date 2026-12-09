import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/features/auth/domain/user_profile.dart';
import 'package:pitmate/features/auth/domain/user_role.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/models/notification_item.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/realtime_notification_overlay.dart';

class _TestAuthNotifier extends AuthNotifier {
  _TestAuthNotifier(this._state);
  final AuthState _state;

  @override
  AuthState build() => _state;
}

class _TestNotificationsNotifier extends NotificationsNotifier {
  final List<String> markedReadIds = [];

  @override
  NotificationsState build() => const NotificationsState();

  @override
  Future<void> loadNotifications(String role, String userId) async {}

  @override
  Future<void> markAsRead(String id) async {
    markedReadIds.add(id);
    final updated = state.notifications
        .map((n) => n.id == id ? n.copyWith(isRead: true) : n)
        .toList();
    state = state.copyWith(
      notifications: updated,
      pendingPopups: state.pendingPopups.where((n) => n.id != id).toList(),
    );
  }
}

NotificationItem _makeNotif({
  required String id,
  String role = 'admin',
  String title = 'New Booking Request',
  String message = 'Customer requested Oil Change for GR Yaris.',
  String type = 'service_status',
  String? entityType = 'booking',
  Map<String, dynamic> metadata = const {'route': '/admin/bookings'},
}) {
  return NotificationItem(
    id: id,
    userId: 'user-1',
    role: role,
    title: title,
    message: message,
    type: type,
    entityType: entityType,
    metadata: metadata,
    createdAt: DateTime.now(),
  );
}

void main() {
  const adminProfile = UserProfile(
    id: 'user-1',
    role: UserRole.admin,
    fullName: 'Workshop Lead',
  );

  GoRouter buildTestRouter() {
    return GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: Center(child: Text('Home Content')),
          ),
        ),
      ],
    );
  }

  Widget buildOverlayApp({
    Key? scopeKey,
    required _TestNotificationsNotifier notifier,
    void Function(String route)? onNavigate,
    ThemeMode themeMode = ThemeMode.light,
    bool disableAnimations = false,
  }) {
    final router = buildTestRouter();
    return ProviderScope(
      key: scopeKey,
      overrides: [
        authNotifierProvider.overrideWith(
          () => _TestAuthNotifier(const AuthAuthenticated(adminProfile)),
        ),
        notificationsNotifierProvider.overrideWith(() => notifier),
      ],
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        routerConfig: router,
        builder: (context, child) {
          Widget wrapped = RealtimeNotificationOverlay(
            onNavigate: onNavigate,
            child: child ?? const SizedBox.shrink(),
          );
          if (disableAnimations) {
            wrapped = MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: wrapped,
            );
          }
          return wrapped;
        },
      ),
    );
  }

  testWidgets('renders child cleanly with zero popups when queue is empty',
      (tester) async {
    final notifier = _TestNotificationsNotifier();
    await tester.pumpWidget(buildOverlayApp(notifier: notifier));
    await tester.pumpAndSettle();

    expect(find.text('Home Content'), findsOneWidget);
    expect(find.byKey(const Key('realtime_popup_tap_n1')), findsNothing);
  });

  testWidgets('caps visible banners at 2 FIFO and promotes 3rd on close button tap',
      (tester) async {
    final notifier = _TestNotificationsNotifier();
    await tester.pumpWidget(buildOverlayApp(notifier: notifier));
    await tester.pumpAndSettle();

    notifier.debugEnqueuePopup(_makeNotif(id: 'n1', title: 'First Alert'));
    notifier.debugEnqueuePopup(_makeNotif(id: 'n2', title: 'Second Alert'));
    notifier.debugEnqueuePopup(_makeNotif(id: 'n3', title: 'Third Alert'));
    await tester.pumpAndSettle();

    expect(find.text('FIRST ALERT'), findsOneWidget);
    expect(find.text('SECOND ALERT'), findsOneWidget);
    expect(find.text('THIRD ALERT'), findsNothing);

    final closeBtn = find.byKey(const Key('realtime_popup_close_n1'));
    expect(closeBtn, findsOneWidget);
    final closeSize = tester.getSize(closeBtn);
    expect(closeSize.width, greaterThanOrEqualTo(44));
    expect(closeSize.height, greaterThanOrEqualTo(44));

    await tester.tap(closeBtn);
    await tester.pumpAndSettle();

    expect(find.text('FIRST ALERT'), findsNothing);
    expect(find.text('SECOND ALERT'), findsOneWidget);
    expect(find.text('THIRD ALERT'), findsOneWidget);
    expect(notifier.markedReadIds, isEmpty);

    notifier.clearPopups();
    await tester.pumpAndSettle();
  });

  testWidgets('tapping banner inside MaterialApp.router.builder marks read, dismisses, and navigates',
      (tester) async {
    final notifier = _TestNotificationsNotifier();
    final navigated = <String>[];

    await tester.pumpWidget(
      buildOverlayApp(
        notifier: notifier,
        onNavigate: navigated.add,
      ),
    );
    await tester.pumpAndSettle();

    notifier.debugEnqueuePopup(
      _makeNotif(
        id: 'n-nav',
        title: 'QC Ready',
        type: 'qc_result',
        metadata: const {'route': '/admin/quality-control'},
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('realtime_popup_tap_n-nav')));
    await tester.pumpAndSettle();

    expect(navigated, ['/admin/quality-control']);
    expect(notifier.markedReadIds, ['n-nav']);
    expect(find.text('QC READY'), findsNothing);

    // Fallback route when metadata has no route and liveRegion semantics check
    notifier.debugEnqueuePopup(
      _makeNotif(
        id: 'n-fallback',
        title: 'Part Request',
        role: 'admin',
        type: 'service_status',
        entityType: 'part_request',
        metadata: const {},
      ),
    );
    await tester.pumpAndSettle();

    final semanticsFinder = find.ancestor(
      of: find.byKey(const Key('realtime_popup_tap_n-fallback')),
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.liveRegion == true,
      ),
    );
    expect(semanticsFinder, findsOneWidget);

    await tester.tap(find.byKey(const Key('realtime_popup_tap_n-fallback')));
    await tester.pumpAndSettle();
    expect(navigated, ['/admin/quality-control', '/admin/part-requests']);
  });

  testWidgets('swipe up dismisses banner', (tester) async {
    final notifier = _TestNotificationsNotifier();
    await tester.pumpWidget(buildOverlayApp(notifier: notifier));
    await tester.pumpAndSettle();

    notifier.debugEnqueuePopup(_makeNotif(id: 'n-swipe', title: 'Swipe Me'));
    await tester.pumpAndSettle();

    expect(find.text('SWIPE ME'), findsOneWidget);

    await tester.fling(
      find.byKey(const Key('realtime_popup_tap_n-swipe')),
      const Offset(0, -300),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('SWIPE ME'), findsNothing);
    expect(notifier.state.pendingPopups, isEmpty);
  });

  testWidgets('auto-dismisses after 6 seconds and pauses while hovered on desktop',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final notifier = _TestNotificationsNotifier();
    await tester.pumpWidget(buildOverlayApp(notifier: notifier));
    await tester.pumpAndSettle();

    notifier.debugEnqueuePopup(_makeNotif(id: 'n-timer', title: 'Auto Dismiss'));
    await tester.pumpAndSettle();

    final bannerCenter = tester.getCenter(
      find.byKey(const Key('realtime_popup_tap_n-timer')),
    );

    // Advance 2s, then hover with mouse pointer
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('AUTO DISMISS'), findsOneWidget);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(bannerCenter);
    await tester.pump();

    // While hovered for 8s, banner stays visible
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('AUTO DISMISS'), findsOneWidget);

    // Move mouse away and advance remaining 4s -> dismisses
    await gesture.moveTo(const Offset(10, 700));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();

    expect(find.text('AUTO DISMISS'), findsNothing);
    expect(notifier.state.pendingPopups, isEmpty);
  });

  testWidgets('renders instantly with disableAnimations and zero overflow at 320px and 1280px light/dark',
      (tester) async {
    for (final width in [320.0, 1280.0]) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        tester.view.physicalSize = Size(width, 640);
        tester.view.devicePixelRatio = 1.0;

        final notifier = _TestNotificationsNotifier();
        await tester.pumpWidget(
          buildOverlayApp(
            scopeKey: ValueKey('scope-$width-${mode.name}'),
            notifier: notifier,
            themeMode: mode,
            disableAnimations: true,
          ),
        );
        await tester.pump();

        notifier.debugEnqueuePopup(
          _makeNotif(
            id: 'n-$width-${mode.name}',
            title: 'Very Long Realtime Workshop Telemetry Notification Header',
            message:
                'Detailed multi-line description that must wrap cleanly across mobile and desktop viewports without overflow.',
            type: 'estimate_ready',
          ),
        );
        await tester.pump();

        final popupFinder = find.byKey(
          Key('realtime_popup_n-$width-${mode.name}'),
        );
        expect(popupFinder, findsOneWidget);

        final size = tester.getSize(popupFinder);
        expect(size.width, lessThanOrEqualTo(440.0));
        expect(tester.takeException(), isNull);

        notifier.clearPopups();
        await tester.pump();
      }
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
