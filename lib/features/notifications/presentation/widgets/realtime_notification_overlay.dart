import 'package:flutter/material.dart';

/// App-wide top popup overlay host for live Supabase Realtime notifications.
///
/// Full implementation lives in WT-1 (`feature/m10-realtime-notifications-popup`).
class RealtimeNotificationOverlay extends StatelessWidget {
  const RealtimeNotificationOverlay({
    super.key,
    required this.child,
    this.onNavigate,
  });

  final Widget child;
  final void Function(String route)? onNavigate;

  @override
  Widget build(BuildContext context) => child;
}
