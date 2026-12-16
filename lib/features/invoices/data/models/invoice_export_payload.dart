/// Formats tax percentage cleanly without trailing `.00` noise.
/// Examples: `11.0 -> '11'`, `12.5 -> '12.5'`, `10.25 -> '10.25'`.
String formatTaxPercent(double tax) {
  if (tax.isNaN || tax.isInfinite) return '0';
  final fixed = tax.toStringAsFixed(2);
  if (fixed.endsWith('.00')) {
    return fixed.substring(0, fixed.length - 3);
  }
  if (fixed.endsWith('0')) {
    return fixed.substring(0, fixed.length - 1);
  }
  return fixed;
}

int _parseInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

double _parseDouble(dynamic value, [double fallback = 0.0]) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

DateTime _parseDateTime(dynamic value, [DateTime? fallback]) {
  if (value is DateTime) return value;
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value) ?? fallback ?? DateTime.now();
  }
  return fallback ?? DateTime.now();
}

DateTime? _parseNullableDateTime(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const <String, dynamic>{};
}

/// Immutable workshop tax & printable invoice configuration matching `public.workshop_settings`.
class WorkshopSettingsModel {
  const WorkshopSettingsModel({
    this.taxPercent = 11.0,
    this.maxDiscountPercent = 10.0,
    this.workshopName = 'PITMATE AUTOCARE',
    this.workshopAddress = 'Jl. Otomotif Raya No. 88, Jakarta Selatan',
    this.workshopPhone = '021-8899-7766',
    this.warrantyNotes =
        '- Garansi 14 Hari / 500 KM *\n- Wajib membawa nota ini saat klaim\n*) Mana yg tercapai terlebih dahulu',
    this.footerNote =
        '---Terima kasih atas kesetiaan dan kepercayaan Anda kepada kami---',
  });

  final double taxPercent;
  final double maxDiscountPercent;
  final String workshopName;
  final String workshopAddress;
  final String workshopPhone;
  final String warrantyNotes;
  final String footerNote;

  String get name => workshopName;
  String get address => workshopAddress;
  String get phone => workshopPhone;

  factory WorkshopSettingsModel.fromJson(Map<String, dynamic> json) {
    final nameRaw = (json['workshop_name'] ?? json['name']) as String?;
    final addressRaw = (json['workshop_address'] ?? json['address']) as String?;
    final phoneRaw = (json['workshop_phone'] ?? json['phone']) as String?;
    final warrantyRaw = json['warranty_notes'] as String?;
    final footerRaw = json['footer_note'] as String?;

    return WorkshopSettingsModel(
      taxPercent: _parseDouble(json['tax_percent'], 11.0),
      maxDiscountPercent: _parseDouble(json['max_discount_percent'], 10.0),
      workshopName: (nameRaw != null && nameRaw.trim().isNotEmpty)
          ? nameRaw
          : 'PITMATE AUTOCARE',
      workshopAddress: (addressRaw != null && addressRaw.trim().isNotEmpty)
          ? addressRaw
          : 'Jl. Otomotif Raya No. 88, Jakarta Selatan',
      workshopPhone: (phoneRaw != null && phoneRaw.trim().isNotEmpty)
          ? phoneRaw
          : '021-8899-7766',
      warrantyNotes: (warrantyRaw != null && warrantyRaw.trim().isNotEmpty)
          ? warrantyRaw
          : '- Garansi 14 Hari / 500 KM *\n- Wajib membawa nota ini saat klaim\n*) Mana yg tercapai terlebih dahulu',
      footerNote: (footerRaw != null && footerRaw.trim().isNotEmpty)
          ? footerRaw
          : '---Terima kasih atas kesetiaan dan kepercayaan Anda kepada kami---',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'tax_percent': taxPercent,
      'max_discount_percent': maxDiscountPercent,
      'workshop_name': workshopName,
      'workshop_address': workshopAddress,
      'workshop_phone': workshopPhone,
      'warranty_notes': warrantyNotes,
      'footer_note': footerNote,
    };
  }

  WorkshopSettingsModel copyWith({
    double? taxPercent,
    double? maxDiscountPercent,
    String? workshopName,
    String? workshopAddress,
    String? workshopPhone,
    String? warrantyNotes,
    String? footerNote,
  }) {
    return WorkshopSettingsModel(
      taxPercent: taxPercent ?? this.taxPercent,
      maxDiscountPercent: maxDiscountPercent ?? this.maxDiscountPercent,
      workshopName: workshopName ?? this.workshopName,
      workshopAddress: workshopAddress ?? this.workshopAddress,
      workshopPhone: workshopPhone ?? this.workshopPhone,
      warrantyNotes: warrantyNotes ?? this.warrantyNotes,
      footerNote: footerNote ?? this.footerNote,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is WorkshopSettingsModel &&
            runtimeType == other.runtimeType &&
            taxPercent == other.taxPercent &&
            maxDiscountPercent == other.maxDiscountPercent &&
            workshopName == other.workshopName &&
            workshopAddress == other.workshopAddress &&
            workshopPhone == other.workshopPhone &&
            warrantyNotes == other.warrantyNotes &&
            footerNote == other.footerNote;
  }

  @override
  int get hashCode => Object.hash(
        taxPercent,
        maxDiscountPercent,
        workshopName,
        workshopAddress,
        workshopPhone,
        warrantyNotes,
        footerNote,
      );
}

/// Immutable labor/service line item in `get_invoice_export_payload.labor_items`.
class ExportLaborLine {
  const ExportLaborLine({
    required this.seq,
    required this.code,
    required this.description,
    required this.mechanicName,
    this.quantity = 1,
    this.unitPriceCents = 0,
    this.discountCents = 0,
    this.lineTotalCents = 0,
  });

  final int seq;
  final String code;
  final String description;
  final String mechanicName;
  final int quantity;
  final int unitPriceCents;
  final int discountCents;
  final int lineTotalCents;

  factory ExportLaborLine.fromJson(Map<String, dynamic> json) {
    return ExportLaborLine(
      seq: _parseInt(json['seq'], 1),
      code: (json['code'] as String?) ?? '-',
      description: (json['description'] as String?) ?? '-',
      mechanicName: (json['mechanic_name'] as String?) ?? '-',
      quantity: _parseInt(json['quantity'], 1),
      unitPriceCents: _parseInt(json['unit_price_cents']),
      discountCents: _parseInt(json['discount_cents']),
      lineTotalCents: _parseInt(json['line_total_cents']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'seq': seq,
      'code': code,
      'description': description,
      'mechanic_name': mechanicName,
      'quantity': quantity,
      'unit_price_cents': unitPriceCents,
      'discount_cents': discountCents,
      'line_total_cents': lineTotalCents,
    };
  }
}

/// Immutable sparepart line item in `get_invoice_export_payload.part_items`.
class ExportPartLine {
  const ExportPartLine({
    required this.seq,
    required this.code,
    required this.description,
    this.quantity = 1,
    this.unitPriceCents = 0,
    this.discountCents = 0,
    this.lineTotalCents = 0,
  });

  final int seq;
  final String code;
  final String description;
  final int quantity;
  final int unitPriceCents;
  final int discountCents;
  final int lineTotalCents;

  factory ExportPartLine.fromJson(Map<String, dynamic> json) {
    return ExportPartLine(
      seq: _parseInt(json['seq'], 1),
      code: (json['code'] as String?) ?? '-',
      description: (json['description'] as String?) ?? '-',
      quantity: _parseInt(json['quantity'], 1),
      unitPriceCents: _parseInt(json['unit_price_cents']),
      discountCents: _parseInt(json['discount_cents']),
      lineTotalCents: _parseInt(json['line_total_cents']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'seq': seq,
      'code': code,
      'description': description,
      'quantity': quantity,
      'unit_price_cents': unitPriceCents,
      'discount_cents': discountCents,
      'line_total_cents': lineTotalCents,
    };
  }
}

/// Immutable payment settlement entry in `get_invoice_export_payload.payments`.
class ExportPaymentLine {
  const ExportPaymentLine({
    required this.paymentNumber,
    required this.paymentMethod,
    this.amountCents = 0,
    this.tenderedCents = 0,
    this.changeCents = 0,
    required this.paidAt,
  });

  final String paymentNumber;
  final String paymentMethod;
  final int amountCents;
  final int tenderedCents;
  final int changeCents;
  final DateTime paidAt;

  factory ExportPaymentLine.fromJson(Map<String, dynamic> json) {
    return ExportPaymentLine(
      paymentNumber: (json['payment_number'] as String?) ?? '',
      paymentMethod: (json['payment_method'] as String?) ?? 'cash',
      amountCents: _parseInt(json['amount_cents']),
      tenderedCents: _parseInt(json['tendered_cents']),
      changeCents: _parseInt(json['change_cents']),
      paidAt: _parseDateTime(json['paid_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'payment_number': paymentNumber,
      'payment_method': paymentMethod,
      'amount_cents': amountCents,
      'tendered_cents': tenderedCents,
      'change_cents': changeCents,
      'paid_at': paidAt.toIso8601String(),
    };
  }
}

/// Complete immutable payload returned by RPC `public.get_invoice_export_payload`.
/// All monetary fields are strictly stored in integer `int` cents (`BIGINT`).
class InvoiceExportPayload {
  const InvoiceExportPayload({
    this.workshop = const WorkshopSettingsModel(),
    required this.invoiceId,
    required this.invoiceNumber,
    this.status = 'issued',
    required this.issuedAt,
    this.subtotalLaborCents = 0,
    this.subtotalPartsCents = 0,
    int? subtotalCents,
    this.taxPercent = 11.0,
    this.taxAmountCents = 0,
    this.discountCents = 0,
    this.depositAppliedCents = 0,
    this.insuranceCoverageCents = 0,
    this.totalAmountCents = 0,
    this.amountPaidCents = 0,
    this.balanceDueCents = 0,
    this.cashTenderedCents = 0,
    this.changeGivenCents = 0,
    this.notes = '-',
    required this.orderId,
    required this.orderNumber,
    required this.orderCreatedAt,
    required this.orderCompletedAt,
    this.complaintSummary = '-',
    this.mileageIn = 0,
    this.assignedBay,
    required this.customerId,
    required this.customerCode,
    required this.customerName,
    this.customerPhone = '-',
    this.customerEmail = '-',
    this.customerType = 'individual',
    this.companyName,
    required this.vehicleId,
    required this.licensePlate,
    required this.brand,
    required this.model,
    this.year,
    this.engineType = '-',
    this.vin = '-',
    this.color = '-',
    this.currentMileage = 0,
    this.adminName = 'Admin Kasir',
    this.mechanics = const [],
    this.laborItems = const [],
    this.partItems = const [],
    this.payments = const [],
    this.paymentMethodLabel = 'TEMPO',
    this.transactionChannel = '',
    this.isGuestCustomer = false,
    this.authorizationChannel,
    this.paymentChannel,
    this.nextServiceDueDate,
    this.nextServiceDueMileage = 0,
  }) : subtotalCents = subtotalCents ?? (subtotalLaborCents + subtotalPartsCents);

  final WorkshopSettingsModel workshop;

  // Invoice fields
  final String invoiceId;
  final String invoiceNumber;
  final String status;
  final DateTime issuedAt;
  final int subtotalLaborCents;
  final int subtotalPartsCents;
  final int subtotalCents;
  final double taxPercent;
  final int taxAmountCents;
  final int discountCents;
  final int depositAppliedCents;
  final int insuranceCoverageCents;
  final int totalAmountCents;
  final int amountPaidCents;
  final int balanceDueCents;
  final int cashTenderedCents;
  final int changeGivenCents;
  final String notes;

  // Order fields
  final String orderId;
  final String orderNumber;
  final DateTime orderCreatedAt;
  final DateTime orderCompletedAt;
  final String complaintSummary;
  final int mileageIn;
  final String? assignedBay;

  // Customer fields
  final String customerId;
  final String customerCode;
  final String customerName;
  final String customerPhone;
  final String customerEmail;
  final String customerType;
  final String? companyName;

  // Vehicle fields
  final String vehicleId;
  final String licensePlate;
  final String brand;
  final String model;
  final int? year;
  final String engineType;
  final String vin;
  final String color;
  final int currentMileage;

  // Staff, line items, payments, and next service schedule
  final String adminName;
  final List<String> mechanics;
  final List<ExportLaborLine> laborItems;
  final List<ExportPartLine> partItems;
  final List<ExportPaymentLine> payments;
  final String paymentMethodLabel;
  final String transactionChannel;
  final bool isGuestCustomer;
  final String? authorizationChannel;
  final String? paymentChannel;
  final DateTime? nextServiceDueDate;
  final int nextServiceDueMileage;

  /// Human-readable channel printed on receipts when populated by the export RPC.
  String get transactionChannelLabel {
    switch (transactionChannel) {
      case 'walk_in':
        return 'Walk-in (Admin Counter)';
      case 'registered_admin':
        return 'Registered (Admin Counter)';
      case 'registered_app':
        return 'Registered (Customer App)';
      default:
        return '';
    }
  }

  String get vehicleUnit {
    final combined = '$brand $model'.trim();
    return combined.isEmpty ? '-' : combined;
  }

  int get totalLaborQty => laborItems.fold(0, (sum, item) => sum + item.quantity);

  int get totalLaborDiscountCents =>
      laborItems.fold(0, (sum, item) => sum + item.discountCents);

  int get totalLaborLineCents =>
      laborItems.fold(0, (sum, item) => sum + item.lineTotalCents);

  int get totalPartsQty => partItems.fold(0, (sum, item) => sum + item.quantity);

  int get totalPartsDiscountCents =>
      partItems.fold(0, (sum, item) => sum + item.discountCents);

  int get totalPartsLineCents =>
      partItems.fold(0, (sum, item) => sum + item.lineTotalCents);

  String get mechanicsJoined {
    final seen = <String>{};
    for (final name in mechanics) {
      final trimmed = name.trim();
      if (trimmed.isNotEmpty && trimmed != '-') {
        seen.add(trimmed);
      }
    }
    if (seen.isEmpty) {
      for (final item in laborItems) {
        final trimmed = item.mechanicName.trim();
        if (trimmed.isNotEmpty && trimmed != '-') {
          seen.add(trimmed);
        }
      }
    }
    return seen.isEmpty ? '-' : seen.join(', ');
  }

  factory InvoiceExportPayload.fromJson(Map<String, dynamic> json) {
    final workshopMap = _asMap(json['workshop']);
    final invoiceMap = _asMap(json['invoice']);
    final orderMap = _asMap(json['order']);
    final customerMap = _asMap(json['customer']);
    final vehicleMap = _asMap(json['vehicle']);
    final nextServiceMap = _asMap(json['next_service']);

    final laborRaw = (json['labor_items'] as List?) ?? const [];
    final partRaw = (json['part_items'] as List?) ?? const [];
    final paymentsRaw = (json['payments'] as List?) ?? const [];
    final mechanicsRaw = (json['mechanics'] as List?) ?? const [];

    final subtotalLabor = _parseInt(invoiceMap['subtotal_labor_cents']);
    final subtotalParts = _parseInt(invoiceMap['subtotal_parts_cents']);
    final subtotal = invoiceMap['subtotal_cents'] != null
        ? _parseInt(invoiceMap['subtotal_cents'])
        : subtotalLabor + subtotalParts;

    final workshop = WorkshopSettingsModel.fromJson(workshopMap);

    return InvoiceExportPayload(
      workshop: workshop,
      invoiceId: (invoiceMap['id'] as String?) ?? '',
      invoiceNumber: (invoiceMap['invoice_number'] as String?) ?? '',
      status: (invoiceMap['status'] as String?) ?? 'issued',
      issuedAt: _parseDateTime(invoiceMap['issued_at']),
      subtotalLaborCents: subtotalLabor,
      subtotalPartsCents: subtotalParts,
      subtotalCents: subtotal,
      taxPercent: _parseDouble(invoiceMap['tax_percent'], workshop.taxPercent),
      taxAmountCents: _parseInt(invoiceMap['tax_amount_cents']),
      discountCents: _parseInt(invoiceMap['discount_cents']),
      depositAppliedCents: _parseInt(invoiceMap['deposit_applied_cents']),
      insuranceCoverageCents: _parseInt(invoiceMap['insurance_coverage_cents']),
      totalAmountCents: _parseInt(invoiceMap['total_amount_cents']),
      amountPaidCents: _parseInt(invoiceMap['amount_paid_cents']),
      balanceDueCents: _parseInt(invoiceMap['balance_due_cents']),
      cashTenderedCents: _parseInt(invoiceMap['cash_tendered_cents']),
      changeGivenCents: _parseInt(invoiceMap['change_given_cents']),
      notes: ((invoiceMap['notes'] as String?) ?? '-').trim().isEmpty
          ? '-'
          : (invoiceMap['notes'] as String),
      orderId: (orderMap['id'] as String?) ?? '',
      orderNumber: (orderMap['order_number'] as String?) ?? '-',
      orderCreatedAt: _parseDateTime(orderMap['created_at']),
      orderCompletedAt: _parseDateTime(orderMap['completed_at']),
      complaintSummary: ((orderMap['complaint_summary'] as String?) ?? '-')
              .trim()
              .isEmpty
          ? '-'
          : (orderMap['complaint_summary'] as String),
      mileageIn: _parseInt(orderMap['mileage_in']),
      assignedBay: orderMap['assigned_bay'] as String?,
      customerId: (customerMap['id'] as String?) ?? '',
      customerCode: (customerMap['code'] as String?) ?? '-',
      customerName: (customerMap['full_name'] as String?) ?? 'Walk-in Customer',
      customerPhone: (customerMap['phone'] as String?) ?? '-',
      customerEmail: (customerMap['email'] as String?) ?? '-',
      customerType: (customerMap['customer_type'] as String?) ?? 'individual',
      companyName: customerMap['company_name'] as String?,
      vehicleId: (vehicleMap['id'] as String?) ?? '',
      licensePlate: (vehicleMap['license_plate'] as String?) ?? '-',
      brand: (vehicleMap['brand'] as String?) ?? '',
      model: (vehicleMap['model'] as String?) ?? '',
      year: vehicleMap['year'] != null ? _parseInt(vehicleMap['year']) : null,
      engineType: (vehicleMap['engine_type'] as String?) ?? '-',
      vin: (vehicleMap['vin'] as String?) ?? '-',
      color: (vehicleMap['color'] as String?) ?? '-',
      currentMileage: _parseInt(
        vehicleMap['current_mileage'],
        _parseInt(orderMap['mileage_in']),
      ),
      adminName: ((json['admin_name'] as String?) ?? 'Admin Kasir').trim().isEmpty
          ? 'Admin Kasir'
          : (json['admin_name'] as String),
      mechanics: mechanicsRaw
          .map((e) => e?.toString() ?? '')
          .where((e) => e.trim().isNotEmpty)
          .toList(growable: false),
      laborItems: laborRaw
          .map((e) => ExportLaborLine.fromJson(_asMap(e)))
          .toList(growable: false),
      partItems: partRaw
          .map((e) => ExportPartLine.fromJson(_asMap(e)))
          .toList(growable: false),
      payments: paymentsRaw
          .map((e) => ExportPaymentLine.fromJson(_asMap(e)))
          .toList(growable: false),
      paymentMethodLabel:
          ((json['payment_method_label'] as String?) ?? 'TEMPO').toUpperCase(),
      transactionChannel: (json['transaction_channel'] as String?) ?? '',
      isGuestCustomer: (customerMap['is_guest'] as bool?) ?? false,
      authorizationChannel: json['authorization_channel'] as String?,
      paymentChannel: json['payment_channel'] as String?,
      nextServiceDueDate: _parseNullableDateTime(nextServiceMap['due_date']),
      nextServiceDueMileage: _parseInt(nextServiceMap['due_mileage']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'workshop': {
        'name': workshop.workshopName,
        'address': workshop.workshopAddress,
        'phone': workshop.workshopPhone,
        'tax_percent': workshop.taxPercent,
        'warranty_notes': workshop.warrantyNotes,
        'footer_note': workshop.footerNote,
      },
      'invoice': {
        'id': invoiceId,
        'invoice_number': invoiceNumber,
        'status': status,
        'issued_at': issuedAt.toIso8601String(),
        'subtotal_labor_cents': subtotalLaborCents,
        'subtotal_parts_cents': subtotalPartsCents,
        'subtotal_cents': subtotalCents,
        'tax_percent': taxPercent,
        'tax_amount_cents': taxAmountCents,
        'discount_cents': discountCents,
        'deposit_applied_cents': depositAppliedCents,
        'insurance_coverage_cents': insuranceCoverageCents,
        'total_amount_cents': totalAmountCents,
        'amount_paid_cents': amountPaidCents,
        'balance_due_cents': balanceDueCents,
        'cash_tendered_cents': cashTenderedCents,
        'change_given_cents': changeGivenCents,
        'notes': notes,
      },
      'order': {
        'id': orderId,
        'order_number': orderNumber,
        'created_at': orderCreatedAt.toIso8601String(),
        'completed_at': orderCompletedAt.toIso8601String(),
        'complaint_summary': complaintSummary,
        'mileage_in': mileageIn,
        'assigned_bay': assignedBay,
      },
      'customer': {
        'id': customerId,
        'code': customerCode,
        'full_name': customerName,
        'phone': customerPhone,
        'email': customerEmail,
        'customer_type': customerType,
        'company_name': companyName,
      },
      'vehicle': {
        'id': vehicleId,
        'license_plate': licensePlate,
        'brand': brand,
        'model': model,
        'year': year,
        'engine_type': engineType,
        'vin': vin,
        'color': color,
        'current_mileage': currentMileage,
      },
      'admin_name': adminName,
      'mechanics': mechanics,
      'labor_items': laborItems.map((e) => e.toJson()).toList(growable: false),
      'part_items': partItems.map((e) => e.toJson()).toList(growable: false),
      'payments': payments.map((e) => e.toJson()).toList(growable: false),
      'payment_method_label': paymentMethodLabel,
      if (transactionChannel.isNotEmpty)
        'transaction_channel': transactionChannel,
      if (authorizationChannel != null)
        'authorization_channel': authorizationChannel,
      if (paymentChannel != null) 'payment_channel': paymentChannel,
      'next_service': {
        'due_date': nextServiceDueDate?.toIso8601String().substring(0, 10),
        'due_mileage': nextServiceDueMileage,
      },
    };
  }
}
