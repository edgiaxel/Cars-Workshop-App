import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/features/notifications/models/notification_item.dart';
import 'package:pitmate/features/notifications/utils/notification_route_resolver.dart';

NotificationItem _makeItem({
  String role = 'customer',
  String type = 'service_status',
  String? entityType,
  Map<String, dynamic> metadata = const {},
}) {
  return NotificationItem(
    id: 'n-1',
    userId: 'u-1',
    role: role,
    title: 'Test Title',
    message: 'Test Message',
    type: type,
    entityType: entityType,
    metadata: metadata,
    createdAt: DateTime(2026, 12, 9, 10, 0),
  );
}

void main() {
  group('resolveNotificationRoute', () {
    test('prefers valid explicit routePath starting with single slash', () {
      expect(
        resolveNotificationRoute(
          _makeItem(
            role: 'mechanic',
            entityType: 'service_order',
            metadata: const {'route': '/mechanic/inspection?inspectionId=insp-1'},
          ),
        ),
        '/mechanic/inspection?inspectionId=insp-1',
      );

      expect(
        resolveNotificationRoute(
          _makeItem(
            role: 'customer',
            metadata: const {'route': '/customer/estimates?estimateId=e1&orderId=o1'},
          ),
        ),
        '/customer/estimates?estimateId=e1&orderId=o1',
      );
    });

    test('ignores invalid, bare slash, or external metadata routes and falls back', () {
      expect(
        resolveNotificationRoute(
          _makeItem(
            role: 'admin',
            entityType: 'booking',
            metadata: const {'route': 'admin/bookings'},
          ),
        ),
        '/admin/bookings',
      );
      expect(
        resolveNotificationRoute(
          _makeItem(
            role: 'admin',
            entityType: 'booking',
            metadata: const {'route': '//malicious.example.com/phish'},
          ),
        ),
        '/admin/bookings',
      );
      expect(
        resolveNotificationRoute(
          _makeItem(
            role: 'admin',
            entityType: 'booking',
            metadata: const {'route': '/'},
          ),
        ),
        '/admin/bookings',
      );
      expect(
        resolveNotificationRoute(
          _makeItem(
            role: 'customer',
            entityType: 'invoice',
            metadata: const {'route': 'https://example.com'},
          ),
        ),
        '/customer/invoices',
      );
    });

    test('maps admin role entityType and type combinations cleanly', () {
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', entityType: 'booking')),
        '/admin/bookings',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', entityType: 'inspection')),
        '/admin/inspection-review',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', entityType: 'qc_inspection', type: 'qc_result')),
        '/admin/quality-control',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', entityType: 'invoice', type: 'payment_received')),
        '/admin/invoices',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', entityType: 'estimate', type: 'estimate_ready')),
        '/admin/estimates',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', entityType: 'part_request', type: 'service_status')),
        '/admin/part-requests',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', entityType: 'part_request', type: 'system')),
        '/admin/inventory',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', type: 'handover_ready')),
        '/admin/handover',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', entityType: 'reminder', type: 'reminder')),
        '/admin/reminders',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', entityType: 'service_order', type: 'service_status')),
        '/admin/floor',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'admin', entityType: null, type: 'service_status')),
        '/admin',
      );
    });

    test('maps mechanic role entityType and type combinations cleanly', () {
      expect(
        resolveNotificationRoute(_makeItem(role: 'mechanic', entityType: 'inspection')),
        '/mechanic/inspection',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'mechanic', entityType: 'part_request')),
        '/mechanic/operation',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'mechanic', entityType: 'service_order', type: 'assignment')),
        '/mechanic/operation',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'mechanic', type: 'payment_received')),
        '/mechanic/earnings',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'mechanic', entityType: 'service_order', type: 'qc_result')),
        '/mechanic',
      );
    });

    test('maps customer role entityType and type combinations cleanly', () {
      expect(
        resolveNotificationRoute(_makeItem(role: 'customer', entityType: 'booking')),
        '/customer/appointments',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'customer', entityType: 'estimate', type: 'estimate_ready')),
        '/customer/estimates',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'customer', entityType: 'invoice', type: 'invoice_issued')),
        '/customer/invoices',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'customer', entityType: 'reminder', type: 'reminder')),
        '/customer/reminders',
      );
      expect(
        resolveNotificationRoute(_makeItem(role: 'customer', entityType: 'service_order', type: 'handover_ready')),
        '/customer/tracking',
      );
    });

    test('uses fallbackRole when item.role is empty or unsupported', () {
      expect(
        resolveNotificationRoute(
          _makeItem(role: '', entityType: 'booking'),
          fallbackRole: 'admin',
        ),
        '/admin/bookings',
      );
      expect(
        resolveNotificationRoute(
          _makeItem(role: 'unknown', type: 'payment_received'),
          fallbackRole: 'mechanic',
        ),
        '/mechanic/earnings',
      );
    });
  });
}
