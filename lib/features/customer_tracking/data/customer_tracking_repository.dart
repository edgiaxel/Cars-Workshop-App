import 'package:pitmate/features/customer_tracking/models/customer_tracking_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository for customer vehicle live progress tracking.
class CustomerTrackingRepository {
  CustomerTrackingRepository({this.client});

  final SupabaseClient? client;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  /// Fetch customer profile ID for current auth session (self-heals missing row).
  Future<String?> getCurrentCustomerId() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return null;

      var res = await _supabase
          .from('customers')
          .select('id')
          .eq('profile_id', user.id)
          .maybeSingle();

      if (res == null) {
        try {
          await _supabase.rpc('ensure_customer_record');
          res = await _supabase
              .from('customers')
              .select('id')
              .eq('profile_id', user.id)
              .maybeSingle();
        } catch (_) {}
      }

      return res?['id'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Fetch all non-cancelled service orders for the customer (active + completed/closed)
  /// with vehicle info and latest non-cancelled invoice.
  Future<List<CustomerServiceOrderHistoryItem>> fetchCustomerServiceHistory(
    String customerId,
  ) async {
    try {
      final res = await _supabase
          .from('service_orders')
          .select(
            'id, order_number, status, odometer, customer_complaint, assigned_bay, '
            'service_template_id, workflow_mode, created_at, updated_at, '
            'service_templates(name), '
            'vehicles(make, model, year, license_plate), '
            'invoices(id, invoice_number, status, total_amount_cents, amount_paid_cents, outstanding_balance_cents, created_at)',
          )
          .eq('customer_id', customerId)
          .neq('status', 'cancelled')
          .order('created_at', ascending: false);

      final rows = res as List<dynamic>;
      return rows
          .whereType<Map>()
          .map(
            (row) => CustomerServiceOrderHistoryItem.fromJson(
              Map<String, dynamic>.from(row),
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Call RPC get_customer_service_tracking to fetch sanitized telemetry and timeline.
  Future<CustomerTrackingSummary> fetchTrackingSummary({
    required String customerId,
    String? orderId,
  }) async {
    final params = <String, dynamic>{
      'p_customer_id': customerId,
    };
    if (orderId != null) {
      params['p_order_id'] = orderId;
    }

    final res = await _supabase.rpc(
      'get_customer_service_tracking',
      params: params,
    );

    if (res is Map<String, dynamic>) {
      return CustomerTrackingSummary.fromJson(res);
    }
    return const CustomerTrackingSummary(hasActiveOrder: false);
  }
}
