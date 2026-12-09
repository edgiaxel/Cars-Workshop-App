/// Tracking stage in 8-stage workshop lifecycle.
class TrackingTimelineStage {
  const TrackingTimelineStage({
    required this.stage,
    required this.completed,
    required this.active,
  });

  final String stage;
  final bool completed;
  final bool active;

  factory TrackingTimelineStage.fromJson(Map<String, dynamic> json) {
    return TrackingTimelineStage(
      stage: json['stage'] as String,
      completed: (json['completed'] as bool?) ?? false,
      active: (json['active'] as bool?) ?? false,
    );
  }
}

/// Customer-visible service task (sanitized: zero internal hourly rate or compensation).
class TrackingTaskItem {
  const TrackingTaskItem({
    required this.id,
    required this.taskName,
    required this.status,
    this.description,
  });

  final String id;
  final String taskName;
  final String status;
  final String? description;

  factory TrackingTaskItem.fromJson(Map<String, dynamic> json) {
    return TrackingTaskItem(
      id: json['id'] as String,
      taskName: json['task_name'] as String,
      status: (json['status'] as String?) ?? 'pending',
      description: json['description'] as String?,
    );
  }
}

/// Customer-visible inspection finding.
class TrackingFindingItem {
  const TrackingFindingItem({
    required this.id,
    required this.category,
    required this.itemName,
    required this.severity,
    this.description,
    this.recommendedAction,
  });

  final String id;
  final String category;
  final String itemName;
  final String severity;
  final String? description;
  final String? recommendedAction;

  factory TrackingFindingItem.fromJson(Map<String, dynamic> json) {
    return TrackingFindingItem(
      id: json['id'] as String,
      category: json['category'] as String,
      itemName: json['item_name'] as String,
      severity: (json['severity'] as String?) ?? 'info',
      description: json['description'] as String?,
      recommendedAction: json['recommended_action'] as String?,
    );
  }
}

/// Complete sanitized tracking summary for customer vehicle.
class CustomerTrackingSummary {
  const CustomerTrackingSummary({
    required this.hasActiveOrder,
    this.orderId,
    this.orderNumber,
    this.status,
    this.serviceTemplateId,
    this.serviceTemplateName,
    this.workflowMode = 'scoped',
    this.currentStageIndex = 0,
    this.createdAt,
    this.vehicleMake,
    this.vehicleModel,
    this.vehicleYear,
    this.licensePlate,
    this.mileageKm,
    this.timeline = const [],
    this.tasks = const [],
    this.findings = const [],
    this.hasPendingEstimate = false,
    this.pendingEstimateId,
    this.pendingEstimateIsSupplementary = false,
    this.invoiceId,
    this.invoiceNumber,
    this.invoiceStatus,
    this.totalAmountCents,
    this.amountPaidCents,
    this.outstandingBalanceCents,
  });

  final bool hasActiveOrder;
  final String? orderId;
  final String? orderNumber;
  final String? status;
  final String? serviceTemplateId;
  final String? serviceTemplateName;
  final String workflowMode;
  final int currentStageIndex;
  final DateTime? createdAt;
  final String? vehicleMake;
  final String? vehicleModel;
  final int? vehicleYear;
  final String? licensePlate;
  final int? mileageKm;
  final List<TrackingTimelineStage> timeline;
  final List<TrackingTaskItem> tasks;
  final List<TrackingFindingItem> findings;
  final bool hasPendingEstimate;
  final String? pendingEstimateId;
  final bool pendingEstimateIsSupplementary;
  final String? invoiceId;
  final String? invoiceNumber;
  final String? invoiceStatus;
  final int? totalAmountCents;
  final int? amountPaidCents;
  final int? outstandingBalanceCents;

  factory CustomerTrackingSummary.fromJson(Map<String, dynamic> json) {
    final hasActive = (json['has_active_order'] as bool?) ?? false;
    if (!hasActive) {
      return const CustomerTrackingSummary(hasActiveOrder: false);
    }

    final vehicle = json['vehicle'] as Map<String, dynamic>?;
    final inv = json['invoice'] as Map<String, dynamic>?;
    final timelineList = (json['timeline'] as List<dynamic>?)
            ?.map((e) => TrackingTimelineStage.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    final tasksList = (json['tasks'] as List<dynamic>?)
            ?.map((e) => TrackingTaskItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    final findingsList = (json['findings'] as List<dynamic>?)
            ?.map((e) => TrackingFindingItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];

    return CustomerTrackingSummary(
      hasActiveOrder: true,
      orderId: json['order_id'] as String?,
      orderNumber: json['order_number'] as String?,
      status: json['status'] as String?,
      serviceTemplateId: json['service_template_id'] as String?,
      serviceTemplateName: json['service_template_name'] as String?,
      workflowMode: json['workflow_mode'] as String? ?? 'scoped',
      currentStageIndex: (json['current_stage_index'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'] as String) : null,
      vehicleMake: vehicle?['make'] as String?,
      vehicleModel: vehicle?['model'] as String?,
      vehicleYear: (vehicle?['year'] as num?)?.toInt(),
      licensePlate: vehicle?['license_plate'] as String?,
      mileageKm: (vehicle?['mileage'] as num?)?.toInt(),
      timeline: timelineList,
      tasks: tasksList,
      findings: findingsList,
      hasPendingEstimate: (json['has_pending_estimate'] as bool?) ?? false,
      pendingEstimateId: json['pending_estimate_id'] as String?,
      pendingEstimateIsSupplementary: (json['pending_estimate_is_supplementary'] as bool?) ?? false,
      invoiceId: inv?['id'] as String?,
      invoiceNumber: inv?['invoice_number'] as String?,
      invoiceStatus: inv?['status'] as String?,
      totalAmountCents: (inv?['total_amount_cents'] as num?)?.toInt(),
      amountPaidCents: (inv?['amount_paid_cents'] as num?)?.toInt(),
      outstandingBalanceCents: (inv?['outstanding_balance_cents'] as num?)?.toInt(),
    );
  }
}

/// Summary of a customer's service order (active, completed, or closed) for multi-order tracking and history.
class CustomerServiceOrderHistoryItem {
  const CustomerServiceOrderHistoryItem({
    required this.id,
    required this.orderNumber,
    required this.status,
    required this.odometer,
    this.customerComplaint,
    this.assignedBay,
    this.serviceTemplateId,
    this.serviceTemplateName,
    this.workflowMode = 'scoped',
    required this.createdAt,
    required this.updatedAt,
    this.vehicleMake,
    this.vehicleModel,
    this.vehicleYear,
    this.licensePlate,
    this.invoiceId,
    this.invoiceNumber,
    this.invoiceStatus,
    this.totalAmountCents = 0,
    this.amountPaidCents = 0,
    this.outstandingBalanceCents = 0,
  });

  final String id;
  final String orderNumber;
  final String status;
  final int odometer;
  final String? customerComplaint;
  final String? assignedBay;
  final String? serviceTemplateId;
  final String? serviceTemplateName;
  final String workflowMode;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? vehicleMake;
  final String? vehicleModel;
  final int? vehicleYear;
  final String? licensePlate;
  final String? invoiceId;
  final String? invoiceNumber;
  final String? invoiceStatus;
  final int totalAmountCents;
  final int amountPaidCents;
  final int outstandingBalanceCents;

  bool get isCompletedOrClosed => status == 'completed' || status == 'closed';
  bool get isClosed => status == 'closed';
  bool get isActive => status != 'closed' && status != 'cancelled';
  bool get hasInvoice => invoiceId != null && invoiceId!.isNotEmpty;
  bool get isPaid => hasInvoice && outstandingBalanceCents <= 0;

  String get vehicleLabel {
    final make = vehicleMake ?? 'Vehicle';
    final model = vehicleModel ?? '';
    return '$make $model'.trim();
  }

  String get statusLabel => status.replaceAll('_', ' ').toUpperCase();

  factory CustomerServiceOrderHistoryItem.fromJson(Map<String, dynamic> json) {
    final vehicle = json['vehicles'] as Map<String, dynamic>?;
    final templateData = json['service_templates'] as Map<String, dynamic>?;

    Map<String, dynamic>? activeInvoice;
    final rawInvoices = json['invoices'];
    if (rawInvoices is List && rawInvoices.isNotEmpty) {
      final nonCancelled = rawInvoices
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((inv) =>
              (inv['status'] as String?)?.toLowerCase().trim() != 'cancelled')
          .toList();
      nonCancelled.sort((a, b) {
        final aDt = DateTime.tryParse(a['created_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final bDt = DateTime.tryParse(b['created_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return bDt.compareTo(aDt);
      });
      if (nonCancelled.isNotEmpty) {
        activeInvoice = nonCancelled.first;
      }
    } else if (rawInvoices is Map) {
      final invMap = Map<String, dynamic>.from(rawInvoices);
      if ((invMap['status'] as String?)?.toLowerCase().trim() != 'cancelled') {
        activeInvoice = invMap;
      }
    }

    final totalCents =
        (activeInvoice?['total_amount_cents'] as num?)?.toInt() ?? 0;
    final paidCents =
        (activeInvoice?['amount_paid_cents'] as num?)?.toInt() ?? 0;
    final outstandingCents =
        (activeInvoice?['outstanding_balance_cents'] as num?)?.toInt() ??
            (totalCents > paidCents ? totalCents - paidCents : 0);

    return CustomerServiceOrderHistoryItem(
      id: json['id'] as String? ?? '',
      orderNumber: json['order_number'] as String? ?? '-',
      status: json['status'] as String? ?? 'inspection_pending',
      odometer: (json['odometer'] as num?)?.toInt() ?? 0,
      customerComplaint: json['customer_complaint'] as String?,
      assignedBay: json['assigned_bay'] as String?,
      serviceTemplateId: json['service_template_id'] as String?,
      serviceTemplateName:
          (templateData?['name'] as String?) ?? (json['service_template_name'] as String?),
      workflowMode: json['workflow_mode'] as String? ?? 'scoped',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      vehicleMake: vehicle?['make'] as String?,
      vehicleModel: vehicle?['model'] as String?,
      vehicleYear: (vehicle?['year'] as num?)?.toInt(),
      licensePlate: vehicle?['license_plate'] as String?,
      invoiceId: activeInvoice?['id'] as String?,
      invoiceNumber: activeInvoice?['invoice_number'] as String?,
      invoiceStatus: activeInvoice?['status'] as String?,
      totalAmountCents: totalCents,
      amountPaidCents: paidCents,
      outstandingBalanceCents: outstandingCents,
    );
  }
}
