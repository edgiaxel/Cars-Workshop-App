import 'package:pitmate/features/reminders/models/maintenance_reminder.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository for maintenance reminder persistence and RPC triggers.
class ReminderRepository {
  ReminderRepository({this.client});

  final SupabaseClient? client;
  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  /// Fetch reminders for specific customer profile.
  Future<List<MaintenanceReminder>> fetchCustomerReminders(String customerId) async {
    try {
      final res = await _supabase
          .from('maintenance_reminders')
          .select('*, vehicles(make, model, license_plate, mileage)')
          .eq('customer_id', customerId)
          .neq('status', 'dismissed')
          .order('due_date', ascending: true);

      final rows = res as List<dynamic>;
      return rows.map((e) => MaintenanceReminder.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Fetch all reminders for workshop administration.
  Future<List<MaintenanceReminder>> fetchAdminReminders({String? status}) async {
    try {
      var query = _supabase
          .from('maintenance_reminders')
          .select('*, vehicles(make, model, license_plate, mileage), customers(full_name)');

      if (status != null && status != 'all') {
        query = query.eq('status', status);
      }

      final res = await query.order('created_at', ascending: false).limit(100);
      final rows = res as List<dynamic>;
      return rows.map((e) => MaintenanceReminder.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Dismiss reminder via RPC.
  Future<bool> dismissReminder(String reminderId) async {
    try {
      final res = await _supabase.rpc(
        'dismiss_maintenance_reminder',
        params: {'p_reminder_id': reminderId},
      );
      return res == true;
    } catch (_) {
      try {
        await _supabase
            .from('maintenance_reminders')
            .update({'status': 'dismissed', 'dismissed_at': DateTime.now().toIso8601String()})
            .eq('id', reminderId);
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  /// Trigger batch notification generation for all due reminders via RPC.
  Future<int> processDueReminders() async {
    try {
      final res = await _supabase.rpc('process_due_reminders');
      return (res as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Create a manual maintenance reminder via RPC `create_maintenance_reminder`.
  Future<MaintenanceReminder> createMaintenanceReminder({
    required String customerId,
    required String vehicleId,
    required String reminderType,
    required String title,
    DateTime? dueDate,
    int? dueMileage,
    String? notes,
    String? serviceOrderId,
  }) async {
    final formattedDate = dueDate == null
        ? null
        : '${dueDate.year.toString().padLeft(4, '0')}-${dueDate.month.toString().padLeft(2, '0')}-${dueDate.day.toString().padLeft(2, '0')}';

    final res = await _supabase.rpc(
      'create_maintenance_reminder',
      params: {
        'p_customer_id': customerId,
        'p_vehicle_id': vehicleId,
        'p_reminder_type': reminderType,
        'p_title': title.trim(),
        'p_due_date': formattedDate,
        'p_due_mileage': dueMileage,
        'p_notes': (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
        'p_service_order_id': serviceOrderId,
      },
    );

    return MaintenanceReminder.fromJson(Map<String, dynamic>.from(res as Map));
  }

  /// Fetch customers with their registered vehicles for Admin reminder creation.
  Future<List<ReminderCustomerOption>> fetchCustomersWithVehicles() async {
    final res = await _supabase
        .from('customers')
        .select(
          'id, full_name, phone_number, vehicles(id, make, model, license_plate, mileage)',
        )
        .order('full_name', ascending: true);

    final rows = res as List<dynamic>;
    return rows
        .whereType<Map>()
        .map((e) => ReminderCustomerOption.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Fetch completed or closed service orders eligible for reminder generation.
  Future<List<ReminderOrderOption>> fetchCompletedOrdersForReminders() async {
    final res = await _supabase
        .from('service_orders')
        .select(
          'id, order_number, status, updated_at, customers(full_name), vehicles(make, model, license_plate)',
        )
        .inFilter('status', ['completed', 'closed'])
        .order('updated_at', ascending: false)
        .limit(50);

    final rows = res as List<dynamic>;
    return rows
        .whereType<Map>()
        .map((e) => ReminderOrderOption.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Generate 6-month and +10,000 KM reminders from a completed service order.
  Future<int> generateServiceOrderReminders(String serviceOrderId) async {
    final res = await _supabase.rpc(
      'generate_service_order_reminders',
      params: {'p_service_order_id': serviceOrderId},
    );
    return (res as num?)?.toInt() ?? 0;
  }

  /// Lookup customer ID for authenticated profile (self-heals missing row).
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
}
