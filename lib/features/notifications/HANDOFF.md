# Feature Handoff: Realtime Top-Popup Notifications & Deep-Link Routing (M10 WT-1)

> **Feature Branch:** `feature/m10-realtime-notifications-popup`
> **Owned Directories:** `lib/features/notifications/**`, `test/unit/notifications/**`, `test/widget/notifications/**`
> **Status:** COMPLETE & VERIFIED

---

## 1. Files Touched & Created
- `lib/features/notifications/utils/notification_route_resolver.dart`: Added `resolveNotificationRoute(NotificationItem item, {String? fallbackRole})` preferring valid explicit `item.routePath` routes starting with `/` and falling back deterministically across `(role, entityType, type)` for Admin, Mechanic, and Customer paths.
- `lib/features/notifications/utils/notification_presentation.dart`: Shared WCAG AA color tokens (`#151920`, `#535961`, `#9A6210`), category icon mapping, semantic accent palette, and relative timestamp formatter used across both popup banners and notification modal.
- `lib/features/notifications/models/notification_item.dart`: Hardened `NotificationItem.fromJson` for realtime `newRecord` payloads (safe `Map<String, dynamic>` coercion and timestamp parsing).
- `lib/features/notifications/data/notification_repository.dart`:
  - Scoped `fetchNotifications` strictly with `.eq('user_id', effectiveUserId)` (eliminating cross-admin duplicates via permissive RLS).
  - Scoped `streamNotifications` strictly with `.eq('user_id', userId)` plus callback `row['user_id'] == userId` guard.
  - Added `subscribeToInserts` listening to `PostgresChangeEvent.insert` on `public.notifications` filtered by `user_id` on channel `pitmate_notifs_$userId`, plus `unsubscribeChannel`, returning `null` safely if Supabase is uninitialized.
- `lib/features/notifications/presentation/providers/notifications_provider.dart`:
  - Preserved `notificationsNotifierProvider`, `notificationRepositoryProvider`, `NotificationsState`, and `NotificationsNotifier` API (`pendingPopups`, `realtimeEventVersion`, `lastEventType`, `dismissPopup`, `clearPopups`, `markAsRead`, `markAllAsRead`).
  - Subscribed to both `subscribeToInserts` and `streamNotifications` on `AuthAuthenticated`, deduplicating by `id`, suppressing popups for initial historical rows (`_initialLoadCompleted`), appending new unread items to the FIFO `pendingPopups` queue, incrementing `realtimeEventVersion`, updating `lastEventType`, and cleaning up channels on logout or `ref.onDispose`.
  - Exposed `@visibleForTesting void debugEnqueuePopup(NotificationItem item)`.
- `lib/features/notifications/presentation/widgets/realtime_notification_overlay.dart`:
  - Implemented `RealtimeNotificationOverlay({super.key, required this.child, this.onNavigate})` mounted inside `MaterialApp.router.builder` above `GoRouter`'s `Navigator`.
  - Navigates safely via `(onNavigate ?? appRouter.go)(route)` (never `context.go`).
  - Renders max 2 visible top-aligned banners inside `SafeArea` (`maxWidth: 440` centered on tablet/desktop, `12px` horizontal margins on mobile, zero overflow at `320px`-`1280px`), 260ms `easeOutCubic` slide+fade entrance (instant when `MediaQuery.disableAnimationsOf(context)` is true), `Semantics(liveRegion: true)`, `Material(type: MaterialType.transparency)`, semantic left stripe + icon, uppercase `TITLE` + relative time, 2-line body, tap-to-read-dismiss-navigate, `>= 44x44px` close button, swipe-up `Dismissible`, and 6-second auto-dismiss timer paused on desktop hover.
- `lib/features/notifications/presentation/widgets/notification_center_modal.dart`:
  - Added optional `onNavigate` callback on `NotificationCenterModal` and `NotificationCenterModal.show`, marking tapped notifications read, closing the sheet via `maybePop()`, and navigating via `onNavigate ?? appRouter.go` using `resolveNotificationRoute`.
  - Updated `All` / `Unread` filter header layout, `>= 44x44px` targets, WCAG AA colors (`AppColors.racingRed` badges, `#535961` muted text), and zero-overflow `320px` wrapping.
- `lib/features/notifications/presentation/widgets/notification_bell_button.dart`:
  - Updated badge background to WCAG AA `AppColors.racingRed` with white text and `44x44px` minimum hit target, forwarding optional `onNavigate`.
- Unit & Widget Tests:
  - `test/unit/notifications/notification_model_test.dart`
  - `test/unit/notifications/notification_route_resolver_test.dart`
  - `test/unit/notifications/notifications_notifier_test.dart`
  - `test/widget/notifications/realtime_notification_overlay_test.dart`
  - `test/widget/notifications/notification_center_modal_test.dart`

---

## 2. Exported Entry Points
- `RealtimeNotificationOverlay`
- `NotificationCenterModal`
- `NotificationBellButton`
- `NotificationItem`
- `NotificationRepository`
- `NotificationsState`, `NotificationsNotifier`, `notificationsNotifierProvider`, `notificationRepositoryProvider`
- `resolveNotificationRoute`

---

## 3. Verification Evidence
- Em-dash check: `grep -rn $'\xe2\x80\x94' lib/features/notifications/ test/unit/notifications/ test/widget/notifications/ || true` -> 0 matches.
- Static analysis: `flutter analyze --no-pub --no-fatal-infos` -> exit 0 (0 errors, 0 warnings).
- Automated tests: `flutter test --no-pub -r compact test/unit/notifications test/widget/notifications` -> 29/29 passing (and `test/widget_test.dart` PitMateApp boot test passing).

---

## 4. Integration Notes & Caveats
- `RealtimeNotificationOverlay` does not use `Tooltip` inside the overlay banner because `MaterialApp.router.builder` sits above `Navigator`'s `Overlay`; close button accessibility uses `Semantics(button: true, label: 'Dismiss notification')`.
- Other feature screens (`WT-2`, `WT-3`) can subscribe to `notificationsNotifierProvider.select((s) => s.realtimeEventVersion)` for silent live data refresh.
- Pre-existing unstaged edit to `docs/MILESTONE.md` in the worktree environment was left untouched per strict ownership boundaries.
