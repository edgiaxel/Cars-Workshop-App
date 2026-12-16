/// Channel segment metrics for walk-in counter, registered counter, and registered app orders.
class ChannelSegmentMetric {
  const ChannelSegmentMetric({
    required this.ordersCount,
    required this.completedOrdersCount,
    required this.settledRevenueCents,
    required this.averageTicketCents,
  });

  const ChannelSegmentMetric.empty()
      : ordersCount = 0,
        completedOrdersCount = 0,
        settledRevenueCents = 0,
        averageTicketCents = 0;

  factory ChannelSegmentMetric.fromJson(Map<String, dynamic> json) {
    return ChannelSegmentMetric(
      ordersCount: (json['orders_count'] as num?)?.toInt() ?? 0,
      completedOrdersCount:
          (json['completed_orders_count'] as num?)?.toInt() ?? 0,
      settledRevenueCents:
          (json['settled_revenue_cents'] as num?)?.toInt() ?? 0,
      averageTicketCents:
          (json['average_ticket_cents'] as num?)?.toInt() ?? 0,
    );
  }

  final int ordersCount;
  final int completedOrdersCount;
  final int settledRevenueCents;
  final int averageTicketCents;

  bool get hasActivity =>
      ordersCount > 0 || completedOrdersCount > 0 || settledRevenueCents > 0;

  Map<String, dynamic> toJson() => {
        'orders_count': ordersCount,
        'completed_orders_count': completedOrdersCount,
        'settled_revenue_cents': settledRevenueCents,
        'average_ticket_cents': averageTicketCents,
      };
}

/// Three-way split separating walk-in counter, registered admin counter, and registered app transactions.
class ChannelBreakdown {
  const ChannelBreakdown({
    required this.walkIn,
    required this.registeredAdmin,
    required this.registeredApp,
  });

  const ChannelBreakdown.empty()
      : walkIn = const ChannelSegmentMetric.empty(),
        registeredAdmin = const ChannelSegmentMetric.empty(),
        registeredApp = const ChannelSegmentMetric.empty();

  factory ChannelBreakdown.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ChannelBreakdown.empty();
    return ChannelBreakdown(
      walkIn: json['walk_in'] is Map
          ? ChannelSegmentMetric.fromJson(
              Map<String, dynamic>.from(json['walk_in'] as Map),
            )
          : const ChannelSegmentMetric.empty(),
      registeredAdmin: json['registered_admin'] is Map
          ? ChannelSegmentMetric.fromJson(
              Map<String, dynamic>.from(json['registered_admin'] as Map),
            )
          : const ChannelSegmentMetric.empty(),
      registeredApp: json['registered_app'] is Map
          ? ChannelSegmentMetric.fromJson(
              Map<String, dynamic>.from(json['registered_app'] as Map),
            )
          : const ChannelSegmentMetric.empty(),
    );
  }

  final ChannelSegmentMetric walkIn;
  final ChannelSegmentMetric registeredAdmin;
  final ChannelSegmentMetric registeredApp;

  int get totalOrders =>
      walkIn.ordersCount +
      registeredAdmin.ordersCount +
      registeredApp.ordersCount;

  int get totalCompletedOrders =>
      walkIn.completedOrdersCount +
      registeredAdmin.completedOrdersCount +
      registeredApp.completedOrdersCount;

  int get totalRevenueCents =>
      walkIn.settledRevenueCents +
      registeredAdmin.settledRevenueCents +
      registeredApp.settledRevenueCents;

  bool get hasData =>
      walkIn.hasActivity ||
      registeredAdmin.hasActivity ||
      registeredApp.hasActivity;

  double orderSharePercent(ChannelSegmentMetric seg) {
    if (totalOrders <= 0) return 0.0;
    return (seg.ordersCount / totalOrders) * 100.0;
  }

  double revenueSharePercent(ChannelSegmentMetric seg) {
    if (totalRevenueCents <= 0) return 0.0;
    return (seg.settledRevenueCents / totalRevenueCents) * 100.0;
  }

  Map<String, dynamic> toJson() => {
        'walk_in': walkIn.toJson(),
        'registered_admin': registeredAdmin.toJson(),
        'registered_app': registeredApp.toJson(),
      };
}

/// Payment method breakdown split by admin cashier vs customer app settlement.
class PaymentMethodChannelMetric {
  const PaymentMethodChannelMetric({
    required this.method,
    required this.count,
    required this.totalCents,
    required this.adminCounterCents,
    required this.customerAppCents,
  });

  factory PaymentMethodChannelMetric.fromJson(Map<String, dynamic> json) {
    return PaymentMethodChannelMetric(
      method: json['method'] as String? ?? 'cash',
      count: (json['count'] as num?)?.toInt() ?? 0,
      totalCents: (json['total_cents'] as num?)?.toInt() ?? 0,
      adminCounterCents: (json['admin_counter_cents'] as num?)?.toInt() ?? 0,
      customerAppCents: (json['customer_app_cents'] as num?)?.toInt() ?? 0,
    );
  }

  final String method;
  final int count;
  final int totalCents;
  final int adminCounterCents;
  final int customerAppCents;

  String get displayMethod => method.replaceAll('_', ' ').toUpperCase();

  Map<String, dynamic> toJson() => {
        'method': method,
        'count': count,
        'total_cents': totalCents,
        'admin_counter_cents': adminCounterCents,
        'customer_app_cents': customerAppCents,
      };
}

/// Count of approved or partially approved estimates by authorization channel.
class ApprovalChannelSummary {
  const ApprovalChannelSummary({
    required this.adminCounterCount,
    required this.customerAppCount,
  });

  const ApprovalChannelSummary.empty()
      : adminCounterCount = 0,
        customerAppCount = 0;

  factory ApprovalChannelSummary.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ApprovalChannelSummary.empty();
    return ApprovalChannelSummary(
      adminCounterCount: (json['admin_counter_count'] as num?)?.toInt() ?? 0,
      customerAppCount: (json['customer_app_count'] as num?)?.toInt() ?? 0,
    );
  }

  final int adminCounterCount;
  final int customerAppCount;

  int get totalCount => adminCounterCount + customerAppCount;

  Map<String, dynamic> toJson() => {
        'admin_counter_count': adminCounterCount,
        'customer_app_count': customerAppCount,
      };
}

class CompletedOrderSummary {
  const CompletedOrderSummary({
    required this.id,
    required this.orderNumber,
    required this.status,
    required this.licensePlate,
    required this.vehicleLabel,
    required this.customerName,
    this.invoiceNumber,
    required this.totalAmountCents,
    required this.amountPaidCents,
    this.transactionChannel = '',
    this.paymentChannel = '',
    this.updatedAt,
  });

  factory CompletedOrderSummary.fromJson(Map<String, dynamic> json) {
    final updatedRaw = json['updated_at'];
    return CompletedOrderSummary(
      id: json['id'] as String? ?? '',
      orderNumber: json['order_number'] as String? ?? '-',
      status: json['status'] as String? ?? 'completed',
      licensePlate: json['license_plate'] as String? ?? '-',
      vehicleLabel: json['vehicle_label'] as String? ?? '-',
      customerName: json['customer_name'] as String? ?? '-',
      invoiceNumber: json['invoice_number'] as String?,
      totalAmountCents: (json['total_amount_cents'] as num?)?.toInt() ?? 0,
      amountPaidCents: (json['amount_paid_cents'] as num?)?.toInt() ?? 0,
      transactionChannel: json['transaction_channel'] as String? ?? '',
      paymentChannel: json['payment_channel'] as String? ?? '',
      updatedAt: updatedRaw != null
          ? DateTime.tryParse(updatedRaw.toString())
          : null,
    );
  }

  final String id;
  final String orderNumber;
  final String status;
  final String licensePlate;
  final String vehicleLabel;
  final String customerName;
  final String? invoiceNumber;
  final int totalAmountCents;
  final int amountPaidCents;
  final String transactionChannel;
  final String paymentChannel;
  final DateTime? updatedAt;

  bool get isClosed => status == 'closed';
  bool get hasInvoice => invoiceNumber != null && invoiceNumber!.isNotEmpty;

  String get channelBadgeLabel {
    switch (transactionChannel) {
      case 'walk_in':
        return 'WALK-IN (COUNTER)';
      case 'registered_admin':
        return 'REGISTERED (COUNTER)';
      case 'registered_app':
        return 'REGISTERED (APP)';
      default:
        return '';
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'order_number': orderNumber,
        'status': status,
        'license_plate': licensePlate,
        'vehicle_label': vehicleLabel,
        'customer_name': customerName,
        'invoice_number': invoiceNumber,
        'total_amount_cents': totalAmountCents,
        'amount_paid_cents': amountPaidCents,
        if (transactionChannel.isNotEmpty)
          'transaction_channel': transactionChannel,
        if (paymentChannel.isNotEmpty) 'payment_channel': paymentChannel,
        if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
      };
}

class WorkshopDailyMetrics {
  const WorkshopDailyMetrics({
    required this.reportDate,
    required this.activeOrdersCount,
    required this.completedTodayCount,
    required this.totalBays,
    required this.baysOccupied,
    required this.bayOccupancyRate,
    required this.settledRevenueCents,
    required this.outstandingReceivablesCents,
    this.completedOrders = const [],
    this.channelBreakdown = const ChannelBreakdown.empty(),
    this.paymentMethodBreakdown = const [],
    this.approvalChannelSummary = const ApprovalChannelSummary.empty(),
  });

  factory WorkshopDailyMetrics.fromJson(Map<String, dynamic> json) {
    final completedRaw = json['completed_orders'] as List<dynamic>? ?? [];
    final paymentMethodsRaw =
        json['payment_method_breakdown'] as List<dynamic>? ?? [];
    return WorkshopDailyMetrics(
      reportDate: json['report_date'] != null
          ? DateTime.parse(json['report_date'].toString())
          : DateTime.now(),
      activeOrdersCount: (json['active_orders_count'] as num?)?.toInt() ?? 0,
      completedTodayCount: (json['completed_today_count'] as num?)?.toInt() ?? 0,
      totalBays: (json['total_bays'] as num?)?.toInt() ?? 5,
      baysOccupied: (json['bays_occupied'] as num?)?.toInt() ?? 0,
      bayOccupancyRate: (json['bay_occupancy_rate'] as num?)?.toDouble() ?? 0.0,
      settledRevenueCents: (json['settled_revenue_cents'] as num?)?.toInt() ?? 0,
      outstandingReceivablesCents:
          (json['outstanding_receivables_cents'] as num?)?.toInt() ?? 0,
      completedOrders: completedRaw
          .whereType<Map>()
          .map((e) => CompletedOrderSummary.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      channelBreakdown: json['channel_breakdown'] is Map
          ? ChannelBreakdown.fromJson(
              Map<String, dynamic>.from(json['channel_breakdown'] as Map),
            )
          : const ChannelBreakdown.empty(),
      paymentMethodBreakdown: paymentMethodsRaw
          .whereType<Map>()
          .map(
            (e) => PaymentMethodChannelMetric.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList(),
      approvalChannelSummary: json['approval_channel_summary'] is Map
          ? ApprovalChannelSummary.fromJson(
              Map<String, dynamic>.from(
                json['approval_channel_summary'] as Map,
              ),
            )
          : const ApprovalChannelSummary.empty(),
    );
  }

  final DateTime reportDate;
  final int activeOrdersCount;
  final int completedTodayCount;
  final int totalBays;
  final int baysOccupied;
  final double bayOccupancyRate;
  final int settledRevenueCents;
  final int outstandingReceivablesCents;
  final List<CompletedOrderSummary> completedOrders;
  final ChannelBreakdown channelBreakdown;
  final List<PaymentMethodChannelMetric> paymentMethodBreakdown;
  final ApprovalChannelSummary approvalChannelSummary;

  double get settledRevenue => settledRevenueCents / 100.0;
  double get outstandingReceivables => outstandingReceivablesCents / 100.0;

  Map<String, dynamic> toJson() => {
        'report_date': reportDate.toIso8601String().split('T').first,
        'active_orders_count': activeOrdersCount,
        'completed_today_count': completedTodayCount,
        'total_bays': totalBays,
        'bays_occupied': baysOccupied,
        'bay_occupancy_rate': bayOccupancyRate,
        'settled_revenue_cents': settledRevenueCents,
        'outstanding_receivables_cents': outstandingReceivablesCents,
        'completed_orders': completedOrders.map((e) => e.toJson()).toList(),
        'channel_breakdown': channelBreakdown.toJson(),
        'payment_method_breakdown':
            paymentMethodBreakdown.map((e) => e.toJson()).toList(),
        'approval_channel_summary': approvalChannelSummary.toJson(),
      };
}

class TopPartMetric {
  const TopPartMetric({
    required this.sku,
    required this.name,
    required this.unitsConsumed,
    required this.totalCogsCents,
  });

  factory TopPartMetric.fromJson(Map<String, dynamic> json) {
    return TopPartMetric(
      sku: json['sku'] as String? ?? 'N/A',
      name: json['name'] as String? ?? 'Unknown Part',
      unitsConsumed: (json['units_consumed'] as num?)?.toInt() ?? 0,
      totalCogsCents: (json['total_cogs_cents'] as num?)?.toInt() ?? 0,
    );
  }

  final String sku;
  final String name;
  final int unitsConsumed;
  final int totalCogsCents;

  double get totalCogs => totalCogsCents / 100.0;

  Map<String, dynamic> toJson() => {
        'sku': sku,
        'name': name,
        'units_consumed': unitsConsumed,
        'total_cogs_cents': totalCogsCents,
      };
}

class MechanicWorkloadMetric {
  const MechanicWorkloadMetric({
    required this.mechanicId,
    required this.fullName,
    required this.completedTasksCount,
    required this.totalIncentiveCents,
  });

  factory MechanicWorkloadMetric.fromJson(Map<String, dynamic> json) {
    return MechanicWorkloadMetric(
      mechanicId: json['mechanic_id'] as String? ?? '',
      fullName: json['full_name'] as String? ?? 'Mechanic',
      completedTasksCount: (json['completed_tasks_count'] as num?)?.toInt() ?? 0,
      totalIncentiveCents: (json['total_incentive_cents'] as num?)?.toInt() ?? 0,
    );
  }

  final String mechanicId;
  final String fullName;
  final int completedTasksCount;
  final int totalIncentiveCents;

  double get totalIncentive => totalIncentiveCents / 100.0;

  Map<String, dynamic> toJson() => {
        'mechanic_id': mechanicId,
        'full_name': fullName,
        'completed_tasks_count': completedTasksCount,
        'total_incentive_cents': totalIncentiveCents,
      };
}

class WorkshopMonthlyMetrics {
  const WorkshopMonthlyMetrics({
    required this.monthStart,
    required this.monthEnd,
    required this.totalOrdersCompleted,
    required this.grossRevenueCents,
    required this.partsCogsCents,
    required this.laborRevenueCents,
    required this.grossMarginCents,
    this.topConsumedParts = const [],
    this.mechanicWorkload = const [],
    this.completedOrders = const [],
    this.channelBreakdown = const ChannelBreakdown.empty(),
    this.paymentMethodBreakdown = const [],
    this.approvalChannelSummary = const ApprovalChannelSummary.empty(),
  });

  factory WorkshopMonthlyMetrics.fromJson(Map<String, dynamic> json) {
    final topPartsRaw = json['top_consumed_parts'] as List<dynamic>? ?? [];
    final workloadRaw = json['mechanic_workload'] as List<dynamic>? ?? [];
    final completedRaw = json['completed_orders'] as List<dynamic>? ?? [];
    final paymentMethodsRaw =
        json['payment_method_breakdown'] as List<dynamic>? ?? [];

    return WorkshopMonthlyMetrics(
      monthStart: json['month_start'] != null
          ? DateTime.parse(json['month_start'].toString())
          : DateTime.now(),
      monthEnd: json['month_end'] != null
          ? DateTime.parse(json['month_end'].toString())
          : DateTime.now(),
      totalOrdersCompleted: (json['total_orders_completed'] as num?)?.toInt() ?? 0,
      grossRevenueCents: (json['gross_revenue_cents'] as num?)?.toInt() ?? 0,
      partsCogsCents: (json['parts_cogs_cents'] as num?)?.toInt() ?? 0,
      laborRevenueCents: (json['labor_revenue_cents'] as num?)?.toInt() ?? 0,
      grossMarginCents: (json['gross_margin_cents'] as num?)?.toInt() ?? 0,
      topConsumedParts: topPartsRaw
          .whereType<Map>()
          .map((e) => TopPartMetric.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      mechanicWorkload: workloadRaw
          .whereType<Map>()
          .map((e) => MechanicWorkloadMetric.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      completedOrders: completedRaw
          .whereType<Map>()
          .map((e) => CompletedOrderSummary.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      channelBreakdown: json['channel_breakdown'] is Map
          ? ChannelBreakdown.fromJson(
              Map<String, dynamic>.from(json['channel_breakdown'] as Map),
            )
          : const ChannelBreakdown.empty(),
      paymentMethodBreakdown: paymentMethodsRaw
          .whereType<Map>()
          .map(
            (e) => PaymentMethodChannelMetric.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList(),
      approvalChannelSummary: json['approval_channel_summary'] is Map
          ? ApprovalChannelSummary.fromJson(
              Map<String, dynamic>.from(
                json['approval_channel_summary'] as Map,
              ),
            )
          : const ApprovalChannelSummary.empty(),
    );
  }

  final DateTime monthStart;
  final DateTime monthEnd;
  final int totalOrdersCompleted;
  final int grossRevenueCents;
  final int partsCogsCents;
  final int laborRevenueCents;
  final int grossMarginCents;
  final List<TopPartMetric> topConsumedParts;
  final List<MechanicWorkloadMetric> mechanicWorkload;
  final List<CompletedOrderSummary> completedOrders;
  final ChannelBreakdown channelBreakdown;
  final List<PaymentMethodChannelMetric> paymentMethodBreakdown;
  final ApprovalChannelSummary approvalChannelSummary;

  double get grossRevenue => grossRevenueCents / 100.0;
  double get partsCogs => partsCogsCents / 100.0;
  double get laborRevenue => laborRevenueCents / 100.0;
  double get grossMargin => grossMarginCents / 100.0;

  double get grossMarginPercentage {
    if (grossRevenueCents <= 0) return 0.0;
    return (grossMarginCents / grossRevenueCents) * 100.0;
  }

  Map<String, dynamic> toJson() => {
        'month_start': monthStart.toIso8601String().split('T').first,
        'month_end': monthEnd.toIso8601String().split('T').first,
        'total_orders_completed': totalOrdersCompleted,
        'gross_revenue_cents': grossRevenueCents,
        'parts_cogs_cents': partsCogsCents,
        'labor_revenue_cents': laborRevenueCents,
        'gross_margin_cents': grossMarginCents,
        'top_consumed_parts': topConsumedParts.map((e) => e.toJson()).toList(),
        'mechanic_workload': mechanicWorkload.map((e) => e.toJson()).toList(),
        'completed_orders': completedOrders.map((e) => e.toJson()).toList(),
        'channel_breakdown': channelBreakdown.toJson(),
        'payment_method_breakdown':
            paymentMethodBreakdown.map((e) => e.toJson()).toList(),
        'approval_channel_summary': approvalChannelSummary.toJson(),
      };
}
