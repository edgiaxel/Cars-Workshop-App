import 'package:pitmate/features/bookings/presentation/screens/book_service_screen.dart';
import 'package:pitmate/features/customers/models/customer_vehicle.dart';
import 'package:pitmate/features/estimates/data/models/estimate_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Basic customer identity resolved from the authenticated user's `customers` row.
class CustomerIdentity {
  const CustomerIdentity({
    required this.id,
    this.fullName,
    this.customerType = 'individual',
    this.companyName,
  });

  final String id;
  final String? fullName;
  final String customerType;
  final String? companyName;

  String get membershipLabel => customerType == 'company'
      ? (companyName != null ? 'Corporate Fleet • $companyName' : 'Corporate Fleet Member')
      : 'Individual Customer Member';
}

/// Aggregated data shown on the Customer Garage home screen.
class CustomerGarageData {
  const CustomerGarageData({
    required this.identity,
    required this.vehicles,
    required this.activeOrdersCount,
    required this.upcomingRemindersCount,
    required this.settledInvoicesCount,
  });

  final CustomerIdentity identity;
  final List<CustomerVehicle> vehicles;
  final int activeOrdersCount;
  final int upcomingRemindersCount;
  final int settledInvoicesCount;
}

/// Vehicle list and active order blockers loaded for the Book Service screen.
class CustomerBookingContext {
  const CustomerBookingContext({
    required this.customerId,
    required this.vehicles,
    required this.activeOrdersByVehicle,
  });

  final String customerId;
  final List<VehicleOption> vehicles;
  final Map<String, ActiveVehicleOrderInfo> activeOrdersByVehicle;
}

/// Shared Supabase data queries used across Customer portal screens.
///
/// Centralizing customer lookup and table queries here keeps screen widgets
/// focused on UI state and layout rather than repeating Supabase query code.
class CustomerPortalRepository {
  const CustomerPortalRepository();

  /// Safely returns the active Supabase client, or null in uninitialized widget tests.
  static SupabaseClient? tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Resolves the logged-in user's `customers` row, creating one via RPC if missing.
  Future<CustomerIdentity?> resolveCurrentCustomer(
    SupabaseClient client, {
    bool ensureRecord = true,
  }) async {
    final user = client.auth.currentUser;
    if (user == null) return null;

    var row = await client
        .from('customers')
        .select('id, full_name, customer_type, company_name')
        .eq('profile_id', user.id)
        .maybeSingle();

    if (row == null && ensureRecord) {
      try {
        await client.rpc('ensure_customer_record');
        row = await client
            .from('customers')
            .select('id, full_name, customer_type, company_name')
            .eq('profile_id', user.id)
            .maybeSingle();
      } catch (_) {}
    }

    if (row == null) return null;

    return CustomerIdentity(
      id: row['id'] as String,
      fullName: (row['full_name'] as String?) ?? (user.userMetadata?['full_name'] as String?),
      customerType: (row['customer_type'] as String?) ?? 'individual',
      companyName: row['company_name'] as String?,
    );
  }

  /// Loads the customer's vehicles, active orders, reminder count, and paid invoice count.
  Future<CustomerGarageData?> fetchGarageOverview(SupabaseClient client) async {
    final identity = await resolveCurrentCustomer(client);
    if (identity == null) return null;

    final vehicleRows = await client
        .from('vehicles')
        .select()
        .eq('customer_id', identity.id)
        .order('created_at', ascending: false);

    final activeOrdersRows = await client
        .from('service_orders')
        .select('id, order_number, status, assigned_bay, vehicle_id')
        .eq('customer_id', identity.id)
        .not('status', 'in', '("closed","cancelled")');

    final activeOrderByVehicle = <String, Map<String, dynamic>>{};
    for (final row in (activeOrdersRows as List)) {
      final map = row as Map<String, dynamic>;
      final vid = map['vehicle_id'] as String?;
      if (vid != null) {
        activeOrderByVehicle[vid] = map;
      }
    }

    final remindersRows = await client
        .from('maintenance_reminders')
        .select('id')
        .eq('customer_id', identity.id)
        .inFilter('status', ['pending', 'notified']);

    final settledInvoiceRows = await client
        .from('invoices')
        .select('id')
        .eq('customer_id', identity.id)
        .eq('status', 'paid');

    final vehicles = (vehicleRows as List).map((row) {
      final vid = row['id'] as String;
      final activeOrder = activeOrderByVehicle[vid];
      final orderStatus = activeOrder?['status'] as String?;

      return CustomerVehicle(
        id: vid,
        make: (row['make'] as String?) ?? 'Vehicle',
        model: (row['model'] as String?) ?? '',
        year: (row['year'] as int?) ?? DateTime.now().year,
        licensePlate: (row['license_plate'] as String?) ?? '',
        mileageKm: (row['mileage'] as int?) ?? 0,
        trim: (row['engine_type'] as String?) ?? (row['transmission'] as String?) ?? 'Standard',
        colorName: (row['color'] as String?) ?? 'Standard',
        status: orderStatus != null
            ? _mapOrderStatusToVehicleStatus(orderStatus)
            : VehicleStatus.ready,
        activeServiceOrderId: activeOrder?['order_number'] as String?,
        bayAssignment: activeOrder?['assigned_bay'] as String?,
      );
    }).toList();

    return CustomerGarageData(
      identity: identity,
      vehicles: vehicles,
      activeOrdersCount: activeOrdersRows.length,
      upcomingRemindersCount: (remindersRows as List).length,
      settledInvoicesCount: (settledInvoiceRows as List).length,
    );
  }

  /// Inserts a new vehicle for [customerId] and translates unique plate errors.
  Future<void> registerVehicle(
    SupabaseClient client,
    String customerId,
    CustomerVehicle newVehicle,
  ) async {
    try {
      await client.from('vehicles').insert({
        'customer_id': customerId,
        'license_plate': newVehicle.licensePlate,
        'make': newVehicle.make,
        'model': newVehicle.model,
        'year': newVehicle.year,
        'mileage': newVehicle.mileageKm,
        'color': newVehicle.colorName.isEmpty ? null : newVehicle.colorName,
        'engine_type': newVehicle.trim.isEmpty ? null : newVehicle.trim,
        'notes': 'Registered via Customer Garage',
      });
    } on PostgrestException catch (e) {
      // Postgres 23505 indicates duplicate license_plate constraint violation.
      if (e.code == '23505') {
        throw Exception(
          'License plate "${newVehicle.licensePlate}" is already registered in PitMate.',
        );
      }
      throw Exception('Failed to register vehicle: ${e.message}');
    }
  }

  /// Loads registered vehicles and any open service orders blocking duplicate bookings.
  Future<CustomerBookingContext?> fetchBookingContext(SupabaseClient client) async {
    final identity = await resolveCurrentCustomer(client);
    if (identity == null) return null;

    final vehicleRows = await client
        .from('vehicles')
        .select('id, license_plate, make, model, year')
        .eq('customer_id', identity.id)
        .order('created_at', ascending: false);

    final vehicles = (vehicleRows as List).map((row) {
      return VehicleOption(
        id: row['id'] as String,
        licensePlate: (row['license_plate'] as String?) ?? '',
        make: (row['make'] as String?) ?? 'Vehicle',
        model: (row['model'] as String?) ?? '',
        year: (row['year'] as int?) ?? DateTime.now().year,
      );
    }).toList();

    final activeOrdersMap = <String, ActiveVehicleOrderInfo>{};
    try {
      final openOrders = await client
          .from('service_orders')
          .select('id, vehicle_id, order_number, status')
          .eq('customer_id', identity.id)
          .not('status', 'in', '("completed","closed","cancelled")')
          .order('created_at', ascending: false);

      for (final row in (openOrders as List)) {
        final map = row as Map<String, dynamic>;
        final vid = map['vehicle_id'] as String?;
        if (vid != null && vid.isNotEmpty && !activeOrdersMap.containsKey(vid)) {
          activeOrdersMap[vid] = ActiveVehicleOrderInfo(
            orderId: map['id'] as String? ?? '',
            vehicleId: vid,
            orderNumber: map['order_number'] as String? ?? 'Active Order',
            status: map['status'] as String? ?? 'in_progress',
          );
        }
      }
    } catch (_) {}

    return CustomerBookingContext(
      customerId: identity.id,
      vehicles: vehicles,
      activeOrdersByVehicle: activeOrdersMap,
    );
  }

  /// Loads workshop tax percentage (falls back to 11% PPN if unavailable).
  Future<double> fetchWorkshopTaxPercent(SupabaseClient client) async {
    try {
      final settings = await client
          .from('workshop_settings')
          .select('tax_percent')
          .limit(1)
          .maybeSingle();
      if (settings != null && settings['tax_percent'] is num) {
        return (settings['tax_percent'] as num).toDouble();
      }
    } catch (_) {}
    return 11.0;
  }

  /// Loads customer estimates ordered with pending ('sent') estimates first.
  Future<List<Map<String, dynamic>>> fetchAvailableEstimates(
    SupabaseClient client,
    String customerId,
  ) async {
    final rows = await client
        .from('estimates')
        .select('''
          *,
          service_orders!inner(
            id, order_number, customer_id,
            vehicles(make, model, license_plate)
          )
        ''')
        .eq('service_orders.customer_id', customerId)
        .order('updated_at', ascending: false);

    final allRows = (rows as List).cast<Map<String, dynamic>>();
    final activeRows = allRows
        .where((r) => r['status'] != 'superseded' && r['status'] != 'draft')
        .toList();
    final candidates = activeRows.isNotEmpty
        ? activeRows
        : allRows.where((r) => r['status'] != 'superseded').toList();

    // Prioritize estimates currently awaiting customer decision.
    candidates.sort((a, b) {
      final aSent = a['status'] == 'sent' ? 0 : 1;
      final bSent = b['status'] == 'sent' ? 0 : 1;
      return aSent.compareTo(bSent);
    });

    return candidates;
  }

  /// Looks up service template names for a batch of service order IDs.
  Future<Map<String, String>> fetchTemplateNamesByOrderIds(
    SupabaseClient client,
    List<String> orderIds,
  ) async {
    final result = <String, String>{};
    if (orderIds.isEmpty) return result;
    try {
      final rows = await client
          .from('service_orders')
          .select('id, service_templates(name)')
          .inFilter('id', orderIds);
      for (final row in (rows as List)) {
        final map = row as Map<String, dynamic>;
        final oid = map['id'] as String?;
        final tpl = map['service_templates'];
        final name = tpl is Map ? (tpl['name'] as String?)?.trim() : null;
        if (oid != null && name != null && name.isNotEmpty) {
          result[oid] = name;
        }
      }
    } catch (_) {}
    return result;
  }

  static VehicleStatus _mapOrderStatusToVehicleStatus(String orderStatus) {
    switch (orderStatus) {
      case 'estimate_pending':
        return VehicleStatus.awaitingAuth;
      case 'completed':
        return VehicleStatus.passedQC;
      default:
        return VehicleStatus.inWorkshop;
    }
  }

  /// Converts an estimate row map to [EstimateModel] and extracts its service order ID.
  static (EstimateModel, String?) parseEstimateChoice(Map<String, dynamic> row) {
    final so = row['service_orders'] as Map<String, dynamic>?;
    return (EstimateModel.fromJson(row), so?['id'] as String?);
  }
}
