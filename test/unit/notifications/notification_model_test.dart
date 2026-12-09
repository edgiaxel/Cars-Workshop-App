import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/features/notifications/models/notification_item.dart';

void main() {
  group('NotificationItem Serialization & Operations', () {
    test('fromJson deserializes snake_case database row properly', () {
      final json = {
        'id': 'notif-101',
        'user_id': 'user-001',
        'role': 'customer',
        'title': 'Vehicle Intake Complete',
        'message': 'Your Toyota GR Yaris has been admitted to Bay 01.',
        'type': 'service_status',
        'entity_type': 'service_order',
        'entity_id': 'so-999',
        'is_read': false,
        'read_at': null,
        'metadata': {'bay': 'Bay 01'},
        'created_at': '2026-11-24T10:00:00.000Z',
      };

      final item = NotificationItem.fromJson(json);

      expect(item.id, 'notif-101');
      expect(item.userId, 'user-001');
      expect(item.role, 'customer');
      expect(item.title, 'Vehicle Intake Complete');
      expect(item.message, contains('Toyota GR Yaris'));
      expect(item.type, 'service_status');
      expect(item.entityType, 'service_order');
      expect(item.entityId, 'so-999');
      expect(item.isRead, isFalse);
      expect(item.readAt, isNull);
      expect(item.metadata['bay'], 'Bay 01');
      expect(item.createdAt.year, 2026);
    });

    test('toJson serializes to valid snake_case payload', () {
      final item = NotificationItem(
        id: 'notif-102',
        userId: 'user-002',
        role: 'mechanic',
        title: 'New Task Assignment',
        message: 'Brake pad replacement on Bay 02.',
        type: 'assignment',
        isRead: true,
        readAt: DateTime.parse('2026-11-24T10:30:00.000Z'),
        createdAt: DateTime.parse('2026-11-24T10:00:00.000Z'),
      );

      final json = item.toJson();

      expect(json['id'], 'notif-102');
      expect(json['user_id'], 'user-002');
      expect(json['role'], 'mechanic');
      expect(json['is_read'], isTrue);
      expect(json['read_at'], contains('2026-11-24T10:30:00'));
    });

    test('copyWith updates fields while preserving others', () {
      final item = NotificationItem(
        id: 'notif-103',
        userId: 'user-003',
        role: 'admin',
        title: 'QC Pending',
        message: 'Order SO-101 ready for inspection.',
        type: 'qc_result',
        createdAt: DateTime.now(),
      );

      final updated = item.copyWith(isRead: true, title: 'QC Passed');

      expect(updated.id, 'notif-103');
      expect(updated.isRead, isTrue);
      expect(updated.title, 'QC Passed');
      expect(updated.message, 'Order SO-101 ready for inspection.');
    });

    test('routePath trims non-empty metadata route and ignores blanks', () {
      final withRoute = NotificationItem(
        id: 'notif-104',
        userId: 'user-004',
        role: 'admin',
        title: 'Estimate Responded',
        message: 'Customer approved.',
        type: 'service_status',
        metadata: const {'route': '  /admin/floor  '},
        createdAt: DateTime.now(),
      );
      expect(withRoute.routePath, '/admin/floor');

      final blankRoute = withRoute.copyWith(metadata: const {'route': '   '});
      expect(blankRoute.routePath, isNull);
    });

    test('fromJson handles dynamic realtime map metadata safely', () {
      final raw = <String, dynamic>{
        'id': 'notif-105',
        'user_id': 'user-005',
        'role': 'mechanic',
        'title': 'Parts Issued',
        'message': 'Oil filter issued.',
        'type': 'service_status',
        'metadata': <dynamic, dynamic>{'route': '/mechanic/operation?taskId=t1'},
        'created_at': null,
      };

      final item = NotificationItem.fromJson(raw);
      expect(item.routePath, '/mechanic/operation?taskId=t1');
      expect(item.isRead, isFalse);
    });
  });
}
