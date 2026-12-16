import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_estimate_builder_cards.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_estimate_builder_dialogs.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/estimates/data/models/estimate_authorization_model.dart';
import 'package:pitmate/features/estimates/data/models/estimate_item_model.dart';
import 'package:pitmate/features/estimates/data/models/estimate_model.dart';
import 'package:pitmate/features/estimates/data/repositories/estimate_repository.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Estimate Builder Screen for composing, saving, and publishing service estimates.
///
/// Data flow: `_loadLiveOrderAndEstimate` loads workshop settings (tax/discount
/// caps), eligible service orders, telemetry, inspection findings, linked service
/// templates, and existing estimate drafts, then calculates integer-cent totals
/// via `EstimateModel` and delegates card rendering to `admin_estimate_builder_cards.dart`.
class AdminEstimateBuilderScreen extends ConsumerStatefulWidget {
  const AdminEstimateBuilderScreen({
    super.key,
    this.serviceOrderId,
    this.estimateId,
    this.initialEstimate,
    this.initialItems,
    this.initialFindings,
    this.initialOrderInfo,
    this.initialEligibleOrders,
    this.initialPendingEstimates,
    this.initialCustomerIsGuest,
    this.templateRepository,
  });

  final String? serviceOrderId;
  final String? estimateId;
  final EstimateModel? initialEstimate;
  final List<EstimateItemModel>? initialItems;
  final List<Map<String, dynamic>>? initialFindings;
  final Map<String, dynamic>? initialOrderInfo;
  final List<Map<String, dynamic>>? initialEligibleOrders;
  final List<Map<String, dynamic>>? initialPendingEstimates;
  final bool? initialCustomerIsGuest;
  final IServiceTemplateRepository? templateRepository;

  static const Set<String> eligibleNewEstimateOrderStatuses = {
    'inspection_completed',
    'estimate_pending',
    'estimate_rejected',
  };

  static const Set<String> activePrimaryEstimateStatuses = {
    'sent',
    'approved',
    'partially_approved',
  };

  /// Excludes orders whose status is past estimate creation or that already
  /// have an active non-supplementary estimate (`sent`/`approved`/`partially_approved`).
  static List<Map<String, dynamic>> filterEligibleOrders(
    List<Map<String, dynamic>> orders, {
    List<Map<String, dynamic>> estimates = const [],
  }) {
    final blockedOrderIds = <String>{};
    for (final est in estimates) {
      if (est['is_supplementary'] == true) continue;
      final estStatus = (est['status'] as String? ?? '').toLowerCase().trim();
      if (activePrimaryEstimateStatuses.contains(estStatus)) {
        final orderId = est['service_order_id'] as String?;
        if (orderId != null && orderId.isNotEmpty) {
          blockedOrderIds.add(orderId);
        }
      }
    }

    return orders.where((order) {
      final id = order['id'] as String? ?? '';
      final status = (order['status'] as String? ?? '').toLowerCase().trim();
      if (!eligibleNewEstimateOrderStatuses.contains(status)) {
        return false;
      }
      if (order['has_active_primary_estimate'] == true) {
        return false;
      }
      if (blockedOrderIds.contains(id)) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  ConsumerState<AdminEstimateBuilderScreen> createState() =>
      _AdminEstimateBuilderScreenState();
}

class _AdminEstimateBuilderScreenState
    extends ConsumerState<AdminEstimateBuilderScreen> {
  bool _isLoading = false;
  bool _hasActiveOrder = false;
  String? _errorMessage;
  String? _successMessage;

  double _taxPercent = 11.0;
  double _maxDiscountPercent = 10.0;

  List<Map<String, dynamic>> _eligibleOrders = [];
  List<Map<String, dynamic>> _pendingApprovalEstimates = [];
  String? _selectedOrderId;
  String? _inspectionId;
  String? _serviceTemplateId;
  ServiceTemplateModel? _linkedTemplate;
  EstimateAuthorizationModel? _latestAuthorization;
  bool? _isWalkInGuest;
  bool? _customerHasAppAccount;

  String _orderNumber = 'Pending';
  String _customerName = 'Customer';
  String _customerPhone = '-';
  String _vehicleDisplay = 'Vehicle';
  String _licensePlate = '-';
  String _complaint = '-';
  String _assignedBay = 'Unassigned';
  int _odometerKm = 0;

  List<Map<String, dynamic>> _findings = [];

  late EstimateModel _estimate;
  late List<EstimateItemModel> _items;
  late TextEditingController _notesController;
  late TextEditingController _discountController;

  EstimateModel? get _currentEstimate =>
      (_estimate.id.isNotEmpty || widget.initialEstimate != null)
          ? _estimate
          : null;

  bool get _isEditable =>
      _currentEstimate == null ||
      _currentEstimate!.status == EstimateStatus.draft;

  @override
  void initState() {
    super.initState();
    _initEstimate();
    if (widget.initialPendingEstimates != null) {
      _pendingApprovalEstimates = List<Map<String, dynamic>>.from(
        widget.initialPendingEstimates!,
      );
    }
    if (widget.initialCustomerIsGuest != null) {
      _isWalkInGuest = widget.initialCustomerIsGuest;
      _customerHasAppAccount = !widget.initialCustomerIsGuest!;
    }
    if (widget.initialEligibleOrders != null) {
      _eligibleOrders = AdminEstimateBuilderScreen.filterEligibleOrders(
        widget.initialEligibleOrders!,
      );
      if ((_selectedOrderId == null || _selectedOrderId!.isEmpty) &&
          _eligibleOrders.isNotEmpty) {
        _selectedOrderId = _eligibleOrders.first['id'] as String?;
        _hasActiveOrder =
            _selectedOrderId != null && _selectedOrderId!.isNotEmpty;
      }
    }
    _notesController = TextEditingController(text: _estimate.notes ?? '');
    final discountIdr = EstimateModel.centsToIdr(_estimate.discountCents);
    _discountController = TextEditingController(
      text: discountIdr > 0 ? discountIdr.toString() : '0',
    );
    if (_serviceTemplateId != null && _serviceTemplateId!.isNotEmpty) {
      _loadLinkedTemplate(_serviceTemplateId!);
    }
    _loadLiveOrderAndEstimate();
  }

  Future<void> _loadLinkedTemplate(String templateId) async {
    if (widget.templateRepository == null && _tryGetClient() == null) {
      return;
    }
    final IServiceTemplateRepository repo = widget.templateRepository ??
        ref.read(serviceTemplateRepositoryProvider);
    final res = await repo.fetchTemplateById(templateId);
    if (!mounted) return;
    res.when(
      success: (tpl) {
        if (tpl != null) {
          setState(() => _linkedTemplate = tpl);
        }
      },
      failure: (_) {},
    );
  }

  void _initEstimate() {
    if (widget.initialEstimate != null) {
      _estimate = widget.initialEstimate!;
      _items = widget.initialItems != null
          ? List.from(widget.initialItems!)
          : [];
      _selectedOrderId = _estimate.serviceOrderId;
      _hasActiveOrder = true;
      if (widget.initialFindings != null) {
        _findings = List.from(widget.initialFindings!);
      }
      final info = widget.initialOrderInfo;
      if (info != null) {
        _orderNumber = (info['order_number'] as String?) ?? _orderNumber;
        _customerName = (info['customer_name'] as String?) ?? _customerName;
        _customerPhone = (info['customer_phone'] as String?) ?? _customerPhone;
        _vehicleDisplay = (info['vehicle_display'] as String?) ?? _vehicleDisplay;
        _licensePlate = (info['license_plate'] as String?) ?? _licensePlate;
        _assignedBay = (info['assigned_bay'] as String?) ?? _assignedBay;
        _odometerKm = (info['odometer'] as int?) ?? _odometerKm;
        _complaint = (info['complaint'] as String?) ?? _complaint;
        _serviceTemplateId = info['service_template_id'] as String?;
        if (info['is_guest'] is bool) {
          _isWalkInGuest = info['is_guest'] as bool;
        }
        if (info['has_app_account'] is bool) {
          _customerHasAppAccount = info['has_app_account'] as bool;
        }
      }
    } else {
      _selectedOrderId = widget.serviceOrderId;
      _hasActiveOrder = widget.serviceOrderId != null &&
          widget.serviceOrderId!.isNotEmpty;
      _estimate = EstimateModel(
        id: '',
        serviceOrderId: widget.serviceOrderId ?? '',
        revisionNumber: 1,
        status: EstimateStatus.draft,
        subtotalCents: 0,
        taxCents: 0,
        discountCents: 0,
        totalCents: 0,
        notes: '',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      _items = widget.initialItems != null
          ? List.from(widget.initialItems!)
          : [];
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    _discountController.dispose();
    super.dispose();
  }

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadWorkshopSettings(SupabaseClient client) async {
    try {
      final settings = await client
          .from('workshop_settings')
          .select('tax_percent, max_discount_percent')
          .limit(1)
          .maybeSingle();
      if (settings != null && mounted) {
        final rawTax = settings['tax_percent'];
        final rawMaxDisc = settings['max_discount_percent'];
        if (rawTax is num) _taxPercent = rawTax.toDouble();
        if (rawMaxDisc is num) _maxDiscountPercent = rawMaxDisc.toDouble();
      }
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _loadEligibleOrders(
    SupabaseClient client,
  ) async {
    final ordersResp = await client
        .from('service_orders')
        .select(
          'id, order_number, status, service_template_id, created_at, customers(full_name, is_guest, profile_id), vehicles(license_plate, make, model)',
        )
        .inFilter(
          'status',
          AdminEstimateBuilderScreen.eligibleNewEstimateOrderStatuses.toList(),
        )
        .order('created_at', ascending: false);
    final rawOrders = List<Map<String, dynamic>>.from(ordersResp as List);
    final orderIds = rawOrders
        .map((o) => o['id'] as String?)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList();

    List<Map<String, dynamic>> estRows = [];
    if (orderIds.isNotEmpty) {
      try {
        final estResp = await client
            .from('estimates')
            .select('service_order_id, status, is_supplementary')
            .inFilter('service_order_id', orderIds);
        estRows = List<Map<String, dynamic>>.from(estResp as List);
      } catch (_) {}
    }

    return AdminEstimateBuilderScreen.filterEligibleOrders(
      rawOrders,
      estimates: estRows,
    );
  }

  Future<List<Map<String, dynamic>>> _loadPendingApprovalEstimates(
    SupabaseClient client,
  ) async {
    try {
      final resp = await client
          .from('estimates')
          .select('''
            id, service_order_id, revision_number, total_cents, is_supplementary, updated_at,
            service_orders(
              id, order_number, status,
              customers(full_name, phone_number, is_guest, profile_id),
              vehicles(license_plate, make, model)
            )
          ''')
          .eq('status', 'sent')
          .order('updated_at', ascending: false);
      return List<Map<String, dynamic>>.from(resp as List);
    } catch (_) {
      return [];
    }
  }

  Future<void> _loadLatestAuthorization(
    IEstimateRepository repo,
    String estimateId,
  ) async {
    if (estimateId.isEmpty) {
      _latestAuthorization = null;
      return;
    }
    final res = await repo.fetchAuthorizations(estimateId);
    res.when(
      success: (list) {
        if (mounted) {
          _latestAuthorization = list.isNotEmpty ? list.first : null;
        }
      },
      failure: (_) {},
    );
  }

  Future<void> _loadLiveOrderAndEstimate({
    String? overrideOrderId,
    String? overrideEstimateId,
  }) async {
    final client = _tryGetClient();
    if (client == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await _loadWorkshopSettings(client);
      final repo = ref.read(estimateRepositoryProvider);

      if (widget.initialPendingEstimates == null) {
        _pendingApprovalEstimates = await _loadPendingApprovalEstimates(client);
      }

      EstimateModel? preloadedEstimateById;
      final targetEstId = overrideEstimateId ??
          (overrideOrderId == null ? widget.estimateId : null);
      if (targetEstId != null && targetEstId.isNotEmpty) {
        final byIdRes = await repo.fetchEstimateById(targetEstId);
        byIdRes.when(
          success: (est) => preloadedEstimateById = est,
          failure: (err) => _errorMessage = err.message,
        );
      }

      if (widget.serviceOrderId == null &&
          widget.estimateId == null &&
          widget.initialEligibleOrders == null) {
        _eligibleOrders = await _loadEligibleOrders(client);
      }

      final rawOrderId = overrideOrderId ??
          preloadedEstimateById?.serviceOrderId ??
          widget.serviceOrderId ??
          (_eligibleOrders.isNotEmpty
              ? _eligibleOrders.first['id'] as String?
              : null);

      // When arriving via sidebar/dashboard with no draftable orders, open the first sent estimate so Counter Approval is visible immediately.
      if (rawOrderId == null &&
          preloadedEstimateById == null &&
          overrideEstimateId == null &&
          widget.serviceOrderId == null &&
          widget.estimateId == null &&
          _pendingApprovalEstimates.isNotEmpty) {
        final firstPendingEstId =
            _pendingApprovalEstimates.first['id'] as String?;
        if (firstPendingEstId != null && firstPendingEstId.isNotEmpty) {
          final byIdRes = await repo.fetchEstimateById(firstPendingEstId);
          byIdRes.when(
            success: (est) => preloadedEstimateById = est,
            failure: (_) {},
          );
        }
      }

      final orderId = rawOrderId ?? preloadedEstimateById?.serviceOrderId;

      if (orderId == null || orderId.isEmpty) {
        if (mounted) {
          setState(() {
            _hasActiveOrder = false;
            _selectedOrderId = null;
            _serviceTemplateId = null;
            _linkedTemplate = null;
            _isLoading = false;
          });
        }
        return;
      }

      _selectedOrderId = orderId;
      _hasActiveOrder = true;
      _serviceTemplateId = null;
      _linkedTemplate = null;

      final orderResult = await repo.fetchServiceOrderSummary(orderId);
      orderResult.when(
        success: (orderData) {
          if (orderData != null && mounted) {
            final cust = orderData['customers'] as Map<String, dynamic>?;
            final veh = orderData['vehicles'] as Map<String, dynamic>?;
            final inspections = orderData['inspections'] as List? ?? [];

            Map<String, dynamic>? latestInspection;
            if (inspections.isNotEmpty) {
              final typed =
                  inspections.whereType<Map<String, dynamic>>().toList();
              latestInspection = typed.firstWhere(
                (i) => i['status'] == 'completed',
                orElse: () => typed.first,
              );
            }

            final parsedFindings = <Map<String, dynamic>>[];
            if (latestInspection != null) {
              _inspectionId = latestInspection['id'] as String?;
              final rawFindings =
                  latestInspection['inspection_findings'] as List? ?? [];
              for (final f in rawFindings.whereType<Map<String, dynamic>>()) {
                final itemName = (f['item_name'] as String?) ?? 'Item';
                final cat = ((f['category'] as String?) ?? '').toLowerCase();
                final action = (f['recommended_action'] as String?) ?? '';
                final suggestedType = (action.toLowerCase().contains('service') ||
                        action.toLowerCase().contains('bleed') ||
                        cat.contains('powertrain'))
                    ? EstimateItemType.labor
                    : EstimateItemType.part;

                parsedFindings.add({
                  'item_name': itemName,
                  'condition': (f['condition'] as String?) ?? 'fair',
                  'severity': (f['severity'] as String?) ?? 'low',
                  'notes': (f['notes'] as String?) ??
                      'Recorded during vehicle inspection.',
                  'recommended_action': action.isNotEmpty
                      ? action
                      : 'Inspect / service $itemName',
                  'suggested_type': suggestedType,
                  'suggested_price_cents': 0,
                });
              }
            }

            _orderNumber = (orderData['order_number'] as String?) ?? orderId;
            _customerName = (cust?['full_name'] as String?) ?? 'Customer';
            _customerPhone = (cust?['phone_number'] as String?) ?? '-';
            _isWalkInGuest = (cust?['is_guest'] as bool?) ?? false;
            _customerHasAppAccount =
                !(_isWalkInGuest ?? false) && cust?['profile_id'] != null;
            if (veh != null) {
              _vehicleDisplay =
                  '${veh['make'] ?? ''} ${veh['model'] ?? ''}'.trim();
              _licensePlate = (veh['license_plate'] as String?) ?? '-';
            }
            _complaint = (orderData['customer_complaint'] as String?) ?? '-';
            _assignedBay =
                (orderData['assigned_bay'] as String?) ?? 'Unassigned';
            _odometerKm = (orderData['odometer'] as int?) ?? 0;
            _findings = parsedFindings;
            final directTemplateId = orderData['service_template_id'] as String?;
            if (directTemplateId != null && directTemplateId.isNotEmpty) {
              _serviceTemplateId = directTemplateId;
            }
          }
        },
        failure: (err) {
          _errorMessage = err.message;
        },
      );

      if ((_serviceTemplateId == null || _serviceTemplateId!.isEmpty) &&
          orderId.isNotEmpty) {
        try {
          final tplRow = await client
              .from('service_orders')
              .select('service_template_id')
              .eq('id', orderId)
              .maybeSingle();
          final fetchedTplId = tplRow?['service_template_id'] as String?;
          if (fetchedTplId != null && fetchedTplId.isNotEmpty) {
            _serviceTemplateId = fetchedTplId;
          }
        } catch (_) {}
      }

      if (_serviceTemplateId != null && _serviceTemplateId!.isNotEmpty) {
        await _loadLinkedTemplate(_serviceTemplateId!);
      } else if (mounted) {
        _linkedTemplate = null;
      }

      if (preloadedEstimateById != null) {
        final itemsResult =
            await repo.fetchEstimateItems(preloadedEstimateById!.id);
        itemsResult.when(
          success: (loadedItems) {
            if (mounted) {
              _estimate = preloadedEstimateById!;
              _items = loadedItems;
              _notesController.text = preloadedEstimateById!.notes ?? '';
              final dIdr = EstimateModel.centsToIdr(
                preloadedEstimateById!.discountCents,
              );
              _discountController.text = dIdr > 0 ? dIdr.toString() : '0';
            }
          },
          failure: (err) {
            _errorMessage = err.message;
          },
        );
        await _loadLatestAuthorization(repo, preloadedEstimateById!.id);
      } else if (widget.initialEstimate == null || overrideOrderId != null) {
        final estResult = await repo.fetchEstimateByOrderId(orderId);
        await estResult.when(
          success: (existingEst) async {
            if (existingEst != null && mounted) {
              final itemsResult =
                  await repo.fetchEstimateItems(existingEst.id);
              itemsResult.when(
                success: (loadedItems) {
                  if (mounted) {
                    _estimate = existingEst;
                    _items = loadedItems;
                    _notesController.text = existingEst.notes ?? '';
                    final dIdr =
                        EstimateModel.centsToIdr(existingEst.discountCents);
                    _discountController.text =
                        dIdr > 0 ? dIdr.toString() : '0';
                  }
                },
                failure: (err) {
                  _errorMessage = err.message;
                },
              );
              await _loadLatestAuthorization(repo, existingEst.id);
            } else if (mounted) {
              _latestAuthorization = null;
              _estimate = EstimateModel(
                id: '',
                serviceOrderId: orderId,
                inspectionId: _inspectionId,
                revisionNumber: 1,
                status: EstimateStatus.draft,
                subtotalCents: 0,
                taxCents: 0,
                discountCents: 0,
                totalCents: 0,
                notes: '',
                createdAt: DateTime.now(),
                updatedAt: DateTime.now(),
              );
              _items = [];
              _notesController.text = '';
              _discountController.text = '0';
            }
          },
          failure: (err) {
            _errorMessage = err.message;
          },
        );
      }
    } catch (e) {
      _errorMessage = 'Failed to load estimate data: $e';
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _recalculateTotals() {
    if (!_isEditable) return;
    final subtotal = EstimateModel.calculateSubtotalFromItems(_items);
    final discountIdr = int.tryParse(_discountController.text.trim()) ?? 0;
    final discountCents = EstimateModel.idrToCents(discountIdr);
    final tax = EstimateModel.calculateTax(
      subtotal,
      discountCents: discountCents,
      taxPercent: _taxPercent,
    );
    final total =
        EstimateModel.calculateGrandTotal(subtotal, tax, discountCents);

    setState(() {
      _estimate = _estimate.copyWith(
        subtotalCents: subtotal,
        taxCents: tax,
        discountCents: discountCents,
        totalCents: total,
        notes: _notesController.text.trim(),
      );
    });
  }

  void _addItem(EstimateItemType type, [String? desc, int? priceCents]) {
    if (!_isEditable) return;
    final newItem = EstimateItemModel.create(
      id: 'temp-${DateTime.now().microsecondsSinceEpoch}',
      estimateId: _estimate.id,
      itemType: type,
      description: desc ?? 'New ${type.displayName}',
      quantity: 1,
      unitPriceCents: priceCents ?? 0,
      isOptional: false,
    );

    setState(() => _items.add(newItem));
    _recalculateTotals();
  }

  void _applyTemplateLines() {
    final tpl = _linkedTemplate;
    if (!_isEditable || tpl == null || tpl.defaultEstimateItems.isEmpty) {
      return;
    }

    final existingSignatures = _items
        .map(
          (i) =>
              '${i.itemType.toDbString()}::${i.description.trim().toLowerCase()}',
        )
        .toSet();

    var addedCount = 0;
    final nowMicros = DateTime.now().microsecondsSinceEpoch;
    final appended = <EstimateItemModel>[];

    for (var i = 0; i < tpl.defaultEstimateItems.length; i++) {
      final line = tpl.defaultEstimateItems[i];
      final itemType = EstimateItemType.fromString(line.itemType);
      final sig =
          '${itemType.toDbString()}::${line.description.trim().toLowerCase()}';
      if (existingSignatures.add(sig)) {
        appended.add(
          EstimateItemModel.create(
            id: 'temp-tpl-${nowMicros}_$i',
            estimateId: _estimate.id,
            itemType: itemType,
            description: line.description,
            quantity: line.quantity,
            unitPriceCents: line.unitPriceCents,
            isOptional: false,
          ),
        );
        addedCount++;
      }
    }

    if (appended.isNotEmpty) {
      setState(() => _items.addAll(appended));
      _recalculateTotals();
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            addedCount > 0
                ? 'Added $addedCount template line(s) from ${tpl.name}.'
                : 'All template lines from ${tpl.name} are already included.',
          ),
          backgroundColor: addedCount > 0 ? AppColors.success : AppColors.info,
        ),
      );
    }
  }

  void _removeItem(int index) {
    if (!_isEditable || index < 0 || index >= _items.length) return;
    setState(() => _items.removeAt(index));
    _recalculateTotals();
  }

  void _updateItemQuantity(int index, int delta) {
    if (!_isEditable || index < 0 || index >= _items.length) return;
    final item = _items[index];
    final nextQty = item.quantity + delta;
    if (nextQty <= 0) return;

    setState(() {
      _items[index] = item.copyWith(
        quantity: nextQty,
        totalPriceCents: nextQty * item.unitPriceCents,
      );
    });
    _recalculateTotals();
  }

  void _updateItemDescription(int index, String desc) {
    if (!_isEditable || index < 0 || index >= _items.length) return;
    setState(() {
      _items[index] = _items[index].copyWith(description: desc);
    });
  }

  void _updateItemUnitPrice(int index, int unitPriceIdr) {
    if (!_isEditable || index < 0 || index >= _items.length) return;
    final cents = EstimateModel.idrToCents(unitPriceIdr);
    setState(() {
      _items[index] = _items[index].copyWith(
        unitPriceCents: cents,
        totalPriceCents: _items[index].quantity * cents,
      );
    });
    _recalculateTotals();
  }

  void _toggleItemOptional(int index, bool val) {
    if (!_isEditable || index < 0 || index >= _items.length) return;
    setState(() {
      _items[index] = _items[index].copyWith(isOptional: val);
    });
    _recalculateTotals();
  }

  String? _validateBeforePersist() {
    if (_items.isEmpty) {
      return 'Add at least one estimate line item before saving or publishing.';
    }
    if (_estimate.subtotalCents > 0 && _maxDiscountPercent > 0) {
      final maxDiscountCents =
          (_estimate.subtotalCents * _maxDiscountPercent / 100).round();
      if (_estimate.discountCents > maxDiscountCents) {
        return 'Discount exceeds workshop maximum ($_maxDiscountPercent%).';
      }
    }
    return null;
  }

  Future<void> _saveDraft() async {
    if (!_isEditable) return;
    _recalculateTotals();
    final validationErr = _validateBeforePersist();
    if (validationErr != null) {
      setState(() => _errorMessage = validationErr);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final repo = ref.read(estimateRepositoryProvider);
      final result = await repo.createEstimateDraft(_estimate, _items);

      result.when(
        success: (saved) {
          if (mounted) {
            setState(() {
              _estimate = saved;
              _successMessage = 'Estimate draft saved successfully.';
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Draft saved (${saved.revisionLabel})'),
                backgroundColor: AppColors.success,
              ),
            );
          }
        },
        failure: (err) {
          if (mounted) {
            setState(() => _errorMessage = err.message);
          }
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Failed to save draft: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _publishEstimate() async {
    if (!_isEditable) return;
    _recalculateTotals();
    final validationErr = _validateBeforePersist();
    if (validationErr != null) {
      setState(() => _errorMessage = validationErr);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final repo = ref.read(estimateRepositoryProvider);
      final draftResult = await repo.createEstimateDraft(_estimate, _items);

      await draftResult.when(
        success: (saved) async {
          final publishResult = await repo.publishEstimate(saved.id);
          publishResult.when(
            success: (published) {
              if (mounted) {
                setState(() {
                  _estimate = published;
                  _successMessage = 'Estimate published to customer.';
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Estimate published to customer.'),
                    backgroundColor: AppColors.success,
                  ),
                );
              }
            },
            failure: (err) {
              if (mounted) setState(() => _errorMessage = err.message);
            },
          );
        },
        failure: (err) {
          if (mounted) setState(() => _errorMessage = err.message);
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Failed to publish: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Resolves real database UUIDs for [_items] so `authorize_estimate_items` never receives client `temp-` IDs.
  Future<List<EstimateItemModel>> _resolvePersistedItems(
    IEstimateRepository repo,
    String estimateId,
  ) async {
    final res = await repo.fetchEstimateItems(estimateId);
    final persisted = res.dataOrNull ?? const <EstimateItemModel>[];
    if (persisted.isNotEmpty) {
      return persisted;
    }
    return _items;
  }

  Future<void> _approveAtCounter() async {
    if (_isLoading) return;
    if (_isEditable) {
      _recalculateTotals();
      final validationErr = _validateBeforePersist();
      if (validationErr != null) {
        setState(() => _errorMessage = validationErr);
        return;
      }
    }
    if (_items.isEmpty) {
      setState(() {
        _errorMessage = 'Cannot authorize an estimate without line items.';
      });
      return;
    }

    final result = await showDialog<CounterAuthorizationResult>(
      context: context,
      builder: (_) => AdminCounterAuthorizationDialog(
        customerName: _customerName,
        isWalkInGuest: _isWalkInGuest ?? false,
        items: _items,
        taxPercent: _taxPercent,
        discountCents: _estimate.discountCents,
      ),
    );
    if (result == null || !mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final repo = ref.read(estimateRepositoryProvider);
      var targetEstimate = _estimate;

      if (targetEstimate.id.isEmpty ||
          targetEstimate.status == EstimateStatus.draft) {
        final draftRes = await repo.createEstimateDraft(targetEstimate, _items);
        if (draftRes.isFailure) {
          throw StateError(draftRes.exceptionOrNull!.message);
        }
        final saved = draftRes.dataOrNull!;
        final pubRes = await repo.publishEstimate(saved.id);
        if (pubRes.isFailure) {
          throw StateError(pubRes.exceptionOrNull!.message);
        }
        targetEstimate = pubRes.dataOrNull!;
      } else if (targetEstimate.status != EstimateStatus.sent) {
        throw StateError(
          'Estimate is ${targetEstimate.status.displayName} and cannot be counter-approved.',
        );
      }

      final persistedItems =
          await _resolvePersistedItems(repo, targetEstimate.id);
      final approvedIds = <String>[];
      final rejectedIds = <String>[];

      for (var i = 0; i < persistedItems.length; i++) {
        if (result.approvedIndices.contains(i)) {
          approvedIds.add(persistedItems[i].id);
        } else {
          rejectedIds.add(persistedItems[i].id);
        }
      }

      final authRes = await repo.authorizeEstimateItems(
        targetEstimate.id,
        approvedItemIds: approvedIds,
        rejectedItemIds: rejectedIds,
        notes: result.notes,
        preferredPaymentMethod: result.preferredPaymentMethod,
      );
      if (authRes.isFailure) {
        throw StateError(authRes.exceptionOrNull!.message);
      }

      final authorizedEstimate = authRes.dataOrNull!;
      final refreshedItems =
          await _resolvePersistedItems(repo, authorizedEstimate.id);
      await _loadLatestAuthorization(repo, authorizedEstimate.id);

      final client = _tryGetClient();
      if (client != null && widget.initialPendingEstimates == null) {
        _pendingApprovalEstimates = await _loadPendingApprovalEstimates(client);
      }
      _latestAuthorization ??= EstimateAuthorizationModel(
        id: 'local-counter-auth',
        estimateId: authorizedEstimate.id,
        authorizedBy: client?.auth.currentUser?.id ?? 'admin',
        status: authorizedEstimate.status,
        notes: result.notes,
        authorizationChannel: 'admin_counter',
        preferredPaymentMethod: result.preferredPaymentMethod,
        authorizedAt: DateTime.now(),
      );

      if (!mounted) return;
      setState(() {
        _estimate = authorizedEstimate;
        _items = refreshedItems;
        _successMessage =
            'Estimate authorized at Admin Counter. Ready for Workshop Dispatch.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Estimate authorized at Admin Counter. Ready for Workshop Dispatch.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Failed to approve at counter: ${e.toString().replaceAll('Bad state: ', '')}',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _declineAtCounter() async {
    if (_isLoading || _estimate.status != EstimateStatus.sent) return;

    final reason = await showDialog<String>(
      context: context,
      builder: (_) => AdminCounterDeclineDialog(customerName: _customerName),
    );
    if (reason == null || !mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final repo = ref.read(estimateRepositoryProvider);
      final persistedItems = await _resolvePersistedItems(repo, _estimate.id);
      final allItemIds = persistedItems.map((i) => i.id).toList();

      final res = await repo.authorizeEstimateItems(
        _estimate.id,
        approvedItemIds: const [],
        rejectedItemIds: allItemIds,
        notes: reason,
      );
      if (res.isFailure) {
        throw StateError(res.exceptionOrNull!.message);
      }

      final declined = res.dataOrNull!;
      final refreshedItems = await _resolvePersistedItems(repo, declined.id);
      await _loadLatestAuthorization(repo, declined.id);

      final client = _tryGetClient();
      if (client != null && widget.initialPendingEstimates == null) {
        _pendingApprovalEstimates = await _loadPendingApprovalEstimates(client);
      }
      _latestAuthorization ??= EstimateAuthorizationModel(
        id: 'local-counter-decline',
        estimateId: declined.id,
        authorizedBy: client?.auth.currentUser?.id ?? 'admin',
        status: declined.status,
        notes: reason,
        authorizationChannel: 'admin_counter',
        authorizedAt: DateTime.now(),
      );

      if (!mounted) return;
      setState(() {
        _estimate = declined;
        _items = refreshedItems;
        _successMessage = 'Customer decline recorded at Admin Counter.';
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Failed to record counter decline: ${e.toString().replaceAll('Bad state: ', '')}',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
    final orderId = _selectedOrderId ?? widget.serviceOrderId ?? '';

    return ResponsiveRoleScaffold(
      roleTitle: 'Estimate Builder',
      userName: userName,
      userSubtitle: 'Workshop Director',
      showBackButton: true,
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(RoutePaths.admin);
        }
      },
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      navItems: RoleNavigation.adminNavItems,
      currentIndex: 5,
      onNavIndexChanged: (index) => RoleNavigation.navigate(
        context,
        RoleNavigation.adminNavItems,
        index,
        currentIndex: 5,
      ),
      telemetryNotice: _hasActiveOrder
          ? 'BAY: $_assignedBay • ${_items.length} ITEMS'
          : 'NO ORDER SELECTED',
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh Order & Estimate',
          onPressed: () =>
              _loadLiveOrderAndEstimate(overrideOrderId: _selectedOrderId),
        ),
      ],
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                key: Key('estimate_builder_loading'),
                color: AppColors.racingRed,
              ),
            )
          : !_hasActiveOrder
              ? Center(
                  child: SingleChildScrollView(
                    padding: AppSpacing.p24,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_pendingApprovalEstimates.isNotEmpty) ...[
                            EstimatePendingApprovalsCard(
                              pendingEstimates: _pendingApprovalEstimates,
                              selectedEstimateId: _currentEstimate?.id,
                              onSelectEstimate: (estId) =>
                                  _loadLiveOrderAndEstimate(
                                overrideEstimateId: estId,
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          PitCard(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.request_quote_outlined,
                                  size: 48,
                                  color: AppColors.textMutedDark,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No service orders awaiting an estimate',
                                  style: AppTypography.headlineSmall(
                                    color: textColor,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Complete a vehicle inspection first, then create an estimate from Inspection Review or select the order here.',
                                  textAlign: TextAlign.center,
                                  style:
                                      AppTypography.bodyMedium(color: mutedColor),
                                ),
                                const SizedBox(height: 18),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _loadLiveOrderAndEstimate(),
                                      icon: const Icon(Icons.refresh, size: 18),
                                      label: const Text('REFRESH'),
                                    ),
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.racingRed,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: () => context.go(
                                          RoutePaths.adminInspectionReview),
                                      icon: const Icon(
                                        Icons.fact_check_outlined,
                                        size: 18,
                                      ),
                                      label: const Text(
                                          'GO TO INSPECTION REVIEW'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: AppSpacing.p24,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_pendingApprovalEstimates.isNotEmpty) ...[
                        EstimatePendingApprovalsCard(
                          pendingEstimates: _pendingApprovalEstimates,
                          selectedEstimateId: _currentEstimate?.id,
                          onSelectEstimate: (estId) =>
                              _loadLiveOrderAndEstimate(
                            overrideEstimateId: estId,
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (_eligibleOrders.length > 1) ...[
                        EstimateOrderSelectorCard(
                          eligibleOrders: _eligibleOrders,
                          selectedOrderId: _selectedOrderId,
                          onSelectOrder: (val) =>
                              _loadLiveOrderAndEstimate(overrideOrderId: val),
                        ),
                        const SizedBox(height: 16),
                      ],
                      EstimateHeaderBanner(
                        estimate: _estimate,
                        isEditable: _isEditable,
                        isLoading: _isLoading,
                        onSaveDraft: _saveDraft,
                        onPublishEstimate: _publishEstimate,
                        onApproveAtCounter: _approveAtCounter,
                        onDeclineAtCounter: _declineAtCounter,
                        isWalkInGuest: _isWalkInGuest ?? false,
                      ),
                      const SizedBox(height: 16),
                      if (_errorMessage != null) ...[
                        _FeedbackBanner(
                          key: const Key('estimate_builder_error_banner'),
                          message: _errorMessage!,
                          color: AppColors.danger,
                          icon: Icons.error_outline,
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (_successMessage != null) ...[
                        _FeedbackBanner(
                          key: const Key('estimate_builder_success_banner'),
                          message: _successMessage!,
                          color: AppColors.success,
                          icon: Icons.check_circle_outline,
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (!_isEditable) ...[
                        EstimateReadOnlyBanner(
                          status: _estimate.status,
                          authorizationChannel:
                              _latestAuthorization?.authorizationChannel,
                          preferredPaymentMethod:
                              _latestAuthorization?.preferredPaymentMethod,
                          isWalkInGuest: _isWalkInGuest ?? false,
                          isLoading: _isLoading,
                          onApproveAtCounter:
                              _estimate.status == EstimateStatus.sent
                                  ? _approveAtCounter
                                  : null,
                          onDeclineAtCounter:
                              _estimate.status == EstimateStatus.sent
                                  ? _declineAtCounter
                                  : null,
                          onOpenWorkshopFloor: () {
                            GoRouter.maybeOf(context)
                                ?.go(RoutePaths.adminWorkshopFloor);
                          },
                          onOpenInspectionReview: () {
                            final route = orderId.isNotEmpty
                                ? '${RoutePaths.adminInspectionReview}?orderId=$orderId'
                                : RoutePaths.adminInspectionReview;
                            GoRouter.maybeOf(context)?.go(route);
                          },
                        ),
                        const SizedBox(height: 16),
                      ],
                      EstimateOrderTelemetryCard(
                        orderNumber: _orderNumber,
                        customerName: _customerName,
                        customerPhone: _customerPhone,
                        vehicleDisplay: _vehicleDisplay,
                        licensePlate: _licensePlate,
                        odometerKm: _odometerKm,
                        assignedBay: _assignedBay,
                        complaint: _complaint,
                        linkedTemplate: _linkedTemplate,
                        isWalkInGuest: _isWalkInGuest,
                        hasAppAccount: _customerHasAppAccount,
                      ),
                      const SizedBox(height: 16),
                      EstimateFindingsImportCard(
                        findings: _findings,
                        isEditable: _isEditable,
                        onAddFromFinding: (finding) {
                          _addItem(
                            finding['suggested_type'] as EstimateItemType,
                            finding['item_name'] as String,
                            finding['suggested_price_cents'] as int?,
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      EstimateItemizedLinesCard(
                        items: _items,
                        isEditable: _isEditable,
                        linkedTemplate: _linkedTemplate,
                        onAddItem: (type) => _addItem(type),
                        onApplyTemplateLines: _applyTemplateLines,
                        onChangeType: (index, newType) {
                          setState(() {
                            _items[index] =
                                _items[index].copyWith(itemType: newType);
                          });
                        },
                        onChangeDescription: _updateItemDescription,
                        onRemoveItem: _removeItem,
                        onChangeQuantity: _updateItemQuantity,
                        onChangeUnitPrice: _updateItemUnitPrice,
                        onToggleOptional: _toggleItemOptional,
                      ),
                      const SizedBox(height: 16),
                      EstimateFinancialSummarySection(
                        estimate: _estimate,
                        taxPercent: _taxPercent,
                        isEditable: _isEditable,
                        notesController: _notesController,
                        discountController: _discountController,
                        onNotesChanged: (val) {
                          if (!_isEditable) return;
                          setState(() {
                            _estimate = _estimate.copyWith(notes: val.trim());
                          });
                        },
                        onDiscountChanged: _recalculateTotals,
                      ),
                      const SizedBox(height: 32),
                      if (_isEditable) _buildBottomActionButtons(),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
    );
  }

  Widget _buildBottomActionButtons() {
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 16,
      runSpacing: 12,
      children: [
        OutlinedButton.icon(
          key: const Key('btn_bottom_save_draft'),
          onPressed: _isLoading ? null : _saveDraft,
          icon: const Icon(Icons.save_outlined, size: 20),
          label: const Text('Save Draft'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(140, 52)),
        ),
        ElevatedButton.icon(
          key: const Key('btn_bottom_publish'),
          onPressed: _isLoading ? null : _publishEstimate,
          icon: const Icon(Icons.send_rounded, size: 20),
          label: const Text('Publish Estimate to Customer'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(240, 52),
            backgroundColor: AppColors.racingRed,
            foregroundColor: Colors.white,
          ),
        ),
        ElevatedButton.icon(
          key: const Key('btn_bottom_approve_at_counter'),
          onPressed: _isLoading ? null : _approveAtCounter,
          icon: const Icon(Icons.verified_outlined, size: 20),
          label: const Text('Approve at Counter'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(200, 52),
            backgroundColor: AppColors.success,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
    super.key,
    required this.message,
    required this.color,
    required this.icon,
  });

  final String message;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: AppSpacing.p12,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodyMedium(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
