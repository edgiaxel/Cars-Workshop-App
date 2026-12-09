import 'dart:async';
import 'package:pitmate/features/notifications/models/notification_item.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository for persistent notifications and live realtime subscription.
class NotificationRepository {
  NotificationRepository({this.client});

  final SupabaseClient? client;

  SupabaseClient? get _safeClient {
    if (client != null) return client;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Fetch persistent notifications scoped strictly to [userId].
  Future<List<NotificationItem>> fetchNotifications({
    required String role,
    String? userId,
  }) async {
    final safeClient = _safeClient;
    final effectiveUserId = (userId != null && userId.isNotEmpty)
        ? userId
        : safeClient?.auth.currentUser?.id;
    if (safeClient == null || effectiveUserId == null || effectiveUserId.isEmpty) {
      return [];
    }

    try {
      final response = await safeClient
          .from('notifications')
          .select()
          .eq('user_id', effectiveUserId)
          .order('created_at', ascending: false)
          .limit(50);
      final rows = response as List<dynamic>;
      return rows
          .whereType<Map<dynamic, dynamic>>()
          .map((row) => NotificationItem.fromJson(Map<String, dynamic>.from(row)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Mark single notification as read via RPC with direct fallback update.
  Future<bool> markAsRead(String notificationId) async {
    final safeClient = _safeClient;
    if (safeClient == null || notificationId.isEmpty) return false;

    try {
      final res = await safeClient.rpc(
        'mark_notification_read',
        params: {'p_notification_id': notificationId},
      );
      return res == true;
    } catch (_) {
      try {
        await safeClient
            .from('notifications')
            .update({'is_read': true, 'read_at': DateTime.now().toIso8601String()})
            .eq('id', notificationId);
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  /// Mark all notifications read for [userId] via RPC with direct fallback update.
  Future<int> markAllAsRead(String userId) async {
    final safeClient = _safeClient;
    if (safeClient == null || userId.isEmpty) return 0;

    try {
      final res = await safeClient.rpc(
        'mark_all_notifications_read',
        params: {'p_user_id': userId},
      );
      return (res as num?)?.toInt() ?? 0;
    } catch (_) {
      try {
        await safeClient
            .from('notifications')
            .update({'is_read': true, 'read_at': DateTime.now().toIso8601String()})
            .eq('user_id', userId)
            .eq('is_read', false);
        return 1;
      } catch (_) {
        return 0;
      }
    }
  }

  /// Stream realtime notification rows scoped strictly to [userId].
  Stream<List<NotificationItem>> streamNotifications({
    required String userId,
    required String role,
  }) {
    final safeClient = _safeClient;
    if (safeClient == null || userId.isEmpty) {
      return const Stream.empty();
    }

    try {
      return safeClient
          .from('notifications')
          .stream(primaryKey: ['id'])
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50)
          .map((rows) {
            return rows
                .where((r) => r['user_id'] == userId)
                .map(NotificationItem.fromJson)
                .toList();
          });
    } catch (_) {
      return const Stream.empty();
    }
  }

  /// Subscribe to live Postgres INSERT events on `public.notifications` for [userId].
  ///
  /// Returns `null` safely if Supabase is not initialized.
  RealtimeChannel? subscribeToInserts({
    required String userId,
    required void Function(NotificationItem item) onInsert,
  }) {
    final safeClient = _safeClient;
    if (safeClient == null || userId.isEmpty) return null;

    try {
      final channel = safeClient
          .channel('pitmate_notifs_$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (payload) {
              final record = payload.newRecord;
              if (record.isEmpty || record['user_id'] != userId) return;
              try {
                onInsert(NotificationItem.fromJson(record));
              } catch (_) {}
            },
          );
      channel.subscribe();
      return channel;
    } catch (_) {
      return null;
    }
  }

  /// Unsubscribe and remove an active notification [channel].
  Future<void> unsubscribeChannel(RealtimeChannel? channel) async {
    if (channel == null) return;
    try {
      final safeClient = _safeClient;
      if (safeClient != null) {
        await safeClient.removeChannel(channel);
      } else {
        await channel.unsubscribe();
      }
    } catch (_) {}
  }
}
