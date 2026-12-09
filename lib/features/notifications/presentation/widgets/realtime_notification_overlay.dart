import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pitmate/app/router/app_router.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/models/notification_item.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/utils/notification_presentation.dart';
import 'package:pitmate/features/notifications/utils/notification_route_resolver.dart';

/// App-wide top popup overlay host for live Supabase Realtime notifications.
///
/// Mounted above [GoRouter]'s [Navigator] inside `MaterialApp.router.builder`,
/// so navigation defaults to [appRouter.go] (or [onNavigate] when provided).
class RealtimeNotificationOverlay extends ConsumerWidget {
  const RealtimeNotificationOverlay({
    super.key,
    required this.child,
    this.onNavigate,
  });

  final Widget child;
  final void Function(String route)? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingPopups = ref.watch(
      notificationsNotifierProvider.select((s) => s.pendingPopups),
    );
    final visiblePopups = pendingPopups.take(2).toList();

    final authState = ref.watch(authNotifierProvider);
    final fallbackRole = authState is AuthAuthenticated
        ? authState.userProfile.role.name
        : null;

    return Stack(
      children: [
        child,
        if (visiblePopups.isNotEmpty)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < visiblePopups.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            _RealtimePopupBanner(
                              key: ValueKey('realtime_popup_${visiblePopups[i].id}'),
                              item: visiblePopups[i],
                              onTap: () {
                                final item = visiblePopups[i];
                                final notifier = ref.read(
                                  notificationsNotifierProvider.notifier,
                                );
                                notifier.markAsRead(item.id);
                                notifier.dismissPopup(item.id);
                                final route = resolveNotificationRoute(
                                  item,
                                  fallbackRole: fallbackRole,
                                );
                                (onNavigate ?? appRouter.go)(route);
                              },
                              onDismiss: () {
                                ref
                                    .read(notificationsNotifierProvider.notifier)
                                    .dismissPopup(visiblePopups[i].id);
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _RealtimePopupBanner extends StatefulWidget {
  const _RealtimePopupBanner({
    super.key,
    required this.item,
    required this.onTap,
    required this.onDismiss,
  });

  final NotificationItem item;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  State<_RealtimePopupBanner> createState() => _RealtimePopupBannerState();
}

class _RealtimePopupBannerState extends State<_RealtimePopupBanner>
    with SingleTickerProviderStateMixin {
  static const int _autoDismissTotalMs = 6000;
  static const int _tickIntervalMs = 100;

  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  Timer? _countdownTimer;
  int _remainingMs = _autoDismissTotalMs;
  bool _isHovered = false;
  bool _hasStartedAnimation = false;
  bool _dismissTriggered = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(curved);
    _fadeAnimation = curved;

    _startCountdown();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      _controller.duration = Duration.zero;
      _controller.value = 1.0;
      _hasStartedAnimation = true;
    } else if (!_hasStartedAnimation) {
      _hasStartedAnimation = true;
      _controller.forward();
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(
      const Duration(milliseconds: _tickIntervalMs),
      (_) {
        if (!mounted || _dismissTriggered || _isHovered) return;
        _remainingMs -= _tickIntervalMs;
        if (_remainingMs <= 0) {
          _triggerDismiss();
        }
      },
    );
  }

  void _triggerDismiss() {
    if (_dismissTriggered) return;
    _dismissTriggered = true;
    _countdownTimer?.cancel();
    widget.onDismiss();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final titleColor =
        isDark ? AppColors.textPrimaryDark : NotificationUiTokens.lightTitle;
    final bodyColor = isDark
        ? AppColors.textSecondaryDark
        : NotificationUiTokens.lightMutedText;
    final accentColor = accentColorForNotificationType(
      widget.item.type,
      isDark: isDark,
    );
    final timeLabel = formatNotificationRelativeTime(widget.item.createdAt);

    return Semantics(
      liveRegion: true,
      container: true,
      label: '${widget.item.title}. ${widget.item.message}',
      child: MouseRegion(
        onEnter: (_) => _isHovered = true,
        onExit: (_) => _isHovered = false,
        child: SlideTransition(
          position: _slideAnimation,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Dismissible(
              key: ValueKey('dismiss_realtime_popup_${widget.item.id}'),
              direction: DismissDirection.up,
              onDismissed: (_) => _triggerDismiss(),
              child: Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: AppSpacing.roundedCard,
                  border: Border.all(color: borderColor, width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.12),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: AppSpacing.roundedCard,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      key: Key('realtime_popup_tap_${widget.item.id}'),
                      onTap: widget.onTap,
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(width: 4, color: accentColor),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: accentColor.withValues(alpha: 0.12),
                                        borderRadius: AppSpacing.roundedSmall,
                                        border: Border.all(
                                          color: accentColor.withValues(alpha: 0.28),
                                        ),
                                      ),
                                      child: Icon(
                                        iconForNotificationType(widget.item.type),
                                        color: accentColor,
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  widget.item.title.toUpperCase(),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: AppTypography.labelMedium(
                                                    color: titleColor,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                timeLabel,
                                                style:
                                                    AppTypography.telemetrySmall(
                                                  color: bodyColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            widget.item.message,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTypography.bodySmall(
                                              color: bodyColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Semantics(
                                      button: true,
                                      label: 'Dismiss notification',
                                      child: IconButton(
                                        key: Key(
                                          'realtime_popup_close_${widget.item.id}',
                                        ),
                                        onPressed: _triggerDismiss,
                                        icon: Icon(
                                          Icons.close,
                                          size: 18,
                                          color: bodyColor,
                                        ),
                                        constraints: const BoxConstraints(
                                          minWidth: 44,
                                          minHeight: 44,
                                        ),
                                        padding: EdgeInsets.zero,
                                        splashRadius: 20,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
