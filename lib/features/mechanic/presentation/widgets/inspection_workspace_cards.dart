import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/inspections/data/models/inspection_finding_model.dart';
import 'package:pitmate/features/inspections/data/models/service_order_telemetry.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Standard 17-point inspection checklist grouped by engineering category.
const Map<String, List<String>> kStandardInspectionCategories = {
  'Powertrain': ['Engine Oil', 'Transmission', 'Coolant', 'Spark Plugs'],
  'Brakes & Suspension': ['Front Brake Pads', 'Rear Brake Pads', 'Rotors', 'Brake Fluid'],
  'Electrical & Battery': ['Battery Health', 'Alternator', 'Headlights'],
  'Fluids & Filters': ['Air Filter', 'Cabin Filter', 'Steering Fluid'],
  'Tires & Chassis': ['Tire Tread Depth', 'Wheel Alignment', 'Exhaust'],
};

/// Mutable in-memory evaluation state for one inspection checklist item.
class InspectionItemDiagnosticState {
  InspectionItemDiagnosticState({
    required this.category,
    required this.itemName,
    this.condition = FindingCondition.good,
    this.severity = SeverityLevel.low,
  });

  final String category;
  final String itemName;
  FindingCondition condition;
  SeverityLevel severity;
  String notes = '';
  String recommendedAction = '';
  bool isEvaluated = false;
  String? existingFindingId;
}

/// Dropdown selector card shown when the mechanic has multiple inspections available.
class InspectionSelectorCard extends StatelessWidget {
  const InspectionSelectorCard({
    super.key,
    required this.availableInspections,
    required this.selectedInspectionId,
    required this.onSelectInspection,
  });

  final List<Map<String, dynamic>> availableInspections;
  final String? selectedInspectionId;
  final void Function(String nextId, String? nextOrderId) onSelectInspection;

  String _formatRowLabel(Map<String, dynamic> row) {
    final so = row['service_orders'] as Map<String, dynamic>?;
    final vehicle = so?['vehicles'] as Map<String, dynamic>?;
    final orderNumber = so?['order_number'] as String? ?? 'Service Order';
    final plate = vehicle?['license_plate'] as String? ?? 'Pending Claim';
    final status = (row['status'] as String? ?? 'assigned').replaceAll('_', ' ').toUpperCase();
    final rawNotes = (row['summary'] as String? ?? '').trim();
    final rawComplaint = (so?['customer_complaint'] as String? ?? '').trim();
    final notes = rawNotes.isNotEmpty
        ? rawNotes
        : (rawComplaint.isNotEmpty ? rawComplaint : 'Standard inspection');
    return '$orderNumber | $plate | $status | $notes';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final hasMatching = selectedInspectionId != null &&
        availableInspections.any((row) => row['id'] == selectedInspectionId);

    return PitCard(
      key: const Key('card_inspection_selector'),
      accentBorderLeft: AppColors.info,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.swap_horiz, size: 18, color: AppColors.info),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ASSIGNED & ACTIVE INSPECTIONS (${availableInspections.length})',
                  style: AppTypography.labelSmall(
                    color: AppColors.info,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          InputDecorator(
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              filled: true,
              fillColor: isDark ? AppColors.surfaceContainerDark : AppColors.surfaceContainerLight,
              border: OutlineInputBorder(
                borderRadius: AppSpacing.roundedSmall,
                borderSide: BorderSide(
                  color: isDark ? AppColors.borderDark : AppColors.borderLight,
                ),
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                key: const Key('dropdown_inspection_selector'),
                value: hasMatching
                    ? selectedInspectionId
                    : (availableInspections.first['id'] as String?),
                isExpanded: true,
                itemHeight: null,
                dropdownColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
                selectedItemBuilder: (_) => availableInspections.map((row) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _formatRowLabel(row),
                      style: AppTypography.bodySmall(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  );
                }).toList(),
                items: availableInspections.map((row) {
                  final id = row['id'] as String? ?? '';
                  final so = row['service_orders'] as Map<String, dynamic>?;
                  final vehicle = so?['vehicles'] as Map<String, dynamic>?;
                  final orderNumber = so?['order_number'] as String? ?? 'Service Order';
                  final plate = vehicle?['license_plate'] as String? ?? 'Pending Claim';
                  final status =
                      (row['status'] as String? ?? 'assigned').replaceAll('_', ' ').toUpperCase();
                  final rawNotes = (row['summary'] as String? ?? '').trim();
                  final rawComplaint = (so?['customer_complaint'] as String? ?? '').trim();
                  final notes = rawNotes.isNotEmpty
                      ? rawNotes
                      : (rawComplaint.isNotEmpty ? rawComplaint : 'Standard inspection');
                  return DropdownMenuItem<String>(
                    value: id,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$orderNumber ($plate) - $status',
                            style: AppTypography.labelMedium(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            notes,
                            style: AppTypography.bodySmall(color: secondaryTextColor),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (nextId) {
                  if (nextId != null && nextId != selectedInspectionId) {
                    final nextRow = availableInspections.firstWhere(
                      (r) => r['id'] == nextId,
                      orElse: () => <String, dynamic>{},
                    );
                    onSelectInspection(nextId, nextRow['service_order_id'] as String?);
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Top telemetry card showing license plate, bay, vehicle name, odometer, owner, and intake note.
class InspectionVehicleHeaderCard extends StatelessWidget {
  const InspectionVehicleHeaderCard({super.key, required this.telemetry});

  final ServiceOrderTelemetry telemetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      accentBorderLeft: AppColors.accentRed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.plateBackground,
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(color: AppColors.borderStrongLight, width: 1.5),
                ),
                child: Text(
                  telemetry.licensePlate,
                  style: AppTypography.telemetryMedium(
                    color: AppColors.plateText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              StatusBadge(label: telemetry.assignedBay ?? 'BAY 02', type: StatusBadgeType.info),
            ],
          ),
          const SizedBox(height: 10),
          Text(telemetry.vehicleDisplayName, style: AppTypography.headlineMedium(color: textColor)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.speed, size: 16, color: secondaryTextColor),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      telemetry.formattedOdometer,
                      style: AppTypography.telemetrySmall(
                        color: secondaryTextColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.person_outline, size: 16, color: secondaryTextColor),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      telemetry.customerName,
                      style: AppTypography.bodySmall(
                        color: secondaryTextColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.report_problem_outlined, size: 18, color: AppColors.accentRed),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CUSTOMER COMPLAINT / INTAKE NOTE',
                      style: AppTypography.labelSmall(
                        color: AppColors.accentRed,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      telemetry.customerComplaint,
                      style: AppTypography.bodyMedium(
                        color: textColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Scope pill and evaluated item counter shown below the vehicle telemetry header.
class InspectionScopeHeaderBar extends StatelessWidget {
  const InspectionScopeHeaderBar({
    super.key,
    required this.scopeLabel,
    required this.isScoped,
    required this.evaluatedCount,
    required this.totalCount,
    required this.isComplete,
  });

  final String scopeLabel;
  final bool isScoped;
  final int evaluatedCount;
  final int totalCount;
  final bool isComplete;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scopeColor = isDark ? AppColors.infoDark : AppColors.info;
    final mutedText = isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);

    return PitCard(
      key: const Key('card_inspection_scope'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      accentBorderLeft: scopeColor,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 8,
        children: [
          Container(
            key: const Key('chip_inspection_scope'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: scopeColor.withValues(alpha: 0.12),
              borderRadius: AppSpacing.roundedSmall,
              border: Border.all(color: scopeColor.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isScoped ? Icons.checklist_rtl : Icons.verified_outlined,
                  size: 16,
                  color: scopeColor,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    scopeLabel,
                    style: AppTypography.labelMedium(
                      color: scopeColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (MediaQuery.sizeOf(context).width < 400)
                StatusBadge(
                  label: '$evaluatedCount/$totalCount CHECKED',
                  type: isComplete ? StatusBadgeType.success : StatusBadgeType.warning,
                ),
              Text(
                '$evaluatedCount / $totalCount checked',
                key: const Key('text_inspection_progress'),
                style: AppTypography.telemetrySmall(color: mutedText, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Assignment note, claim prompt, other-mechanic lock, and submitted banners.
class InspectionAssignmentNoteBanner extends StatelessWidget {
  const InspectionAssignmentNoteBanner({super.key, required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return PitCard(
      key: const Key('banner_inspection_note'),
      accentBorderLeft: AppColors.info,
      color: AppColors.info.withValues(alpha: 0.1),
      borderColor: AppColors.info.withValues(alpha: 0.35),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.assignment_late_outlined, color: AppColors.info, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'INSPECTION ASSIGNMENT NOTE',
                  style: AppTypography.labelSmall(
                    color: AppColors.info,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  note,
                  style: AppTypography.bodySmall(color: textColor, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class InspectionClaimBanner extends StatelessWidget {
  const InspectionClaimBanner({
    super.key,
    required this.isClaiming,
    required this.onClaim,
  });

  final bool isClaiming;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final warningColor = isDark ? AppColors.warningDark : AppColors.warning;

    return PitCard(
      key: const Key('banner_claim_inspection'),
      accentBorderLeft: warningColor,
      color: warningColor.withValues(alpha: 0.12),
      borderColor: warningColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.assignment_ind_outlined, color: warningColor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'UNASSIGNED INSPECTION - CLAIM REQUIRED',
                      style: AppTypography.labelSmall(
                        color: warningColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Claim this vehicle inspection to unlock diagnostic checklists and submit findings.',
                      style: AppTypography.bodySmall(
                        color: textColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: const Key('btn_claim_inspection'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: isClaiming ? null : onClaim,
            icon: isClaiming
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.play_arrow, size: 18),
            label: Text(isClaiming ? 'CLAIMING...' : 'CLAIM & START INSPECTION'),
          ),
        ],
      ),
    );
  }
}

class InspectionOtherMechanicLockBanner extends StatelessWidget {
  const InspectionOtherMechanicLockBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final dangerColor = isDark ? AppColors.dangerDark : AppColors.danger;

    return PitCard(
      key: const Key('banner_inspection_locked_other'),
      accentBorderLeft: dangerColor,
      color: dangerColor.withValues(alpha: 0.12),
      borderColor: dangerColor.withValues(alpha: 0.4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, color: dangerColor, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'READ-ONLY: ASSIGNED TO ANOTHER MECHANIC',
                  style: AppTypography.labelSmall(
                    color: dangerColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'This inspection belongs to another technician. Checklist edits and submission are locked.',
                  style: AppTypography.bodySmall(color: textColor, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class InspectionSubmittedBanner extends StatelessWidget {
  const InspectionSubmittedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final successColor = isDark ? AppColors.successDark : AppColors.success;

    return PitCard(
      key: const Key('banner_inspection_submitted'),
      accentBorderLeft: successColor,
      color: successColor.withValues(alpha: 0.12),
      borderColor: successColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_clock, color: successColor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'INSPECTION COMPLETED & READ-ONLY',
                      style: AppTypography.labelSmall(
                        color: successColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Findings are locked after submission and await Admin estimate preparation.',
                      style: AppTypography.bodySmall(color: textColor, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: const Key('btn_inspection_back_to_queue'),
            style: ElevatedButton.styleFrom(
              backgroundColor: successColor,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: () => context.go(RoutePaths.mechanic),
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('BACK TO MY QUEUE'),
          ),
        ],
      ),
    );
  }
}

/// Summary card displayed when the inspection is already completed/reviewed.
class InspectionCompletedCard extends StatelessWidget {
  const InspectionCompletedCard({
    super.key,
    required this.submittedSummary,
    required this.statusLabel,
    required this.evaluatedCount,
  });

  final String submittedSummary;
  final String statusLabel;
  final int evaluatedCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final successColor = isDark ? AppColors.successDark : AppColors.success;

    return PitCard(
      key: const Key('card_inspection_completed'),
      accentBorderLeft: successColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle, color: successColor, size: 24),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'INSPECTION SUBMITTED',
                      style: AppTypography.headlineSmall(color: textColor),
                    ),
                  ),
                ],
              ),
              StatusBadge(label: statusLabel, type: StatusBadgeType.success),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Inspection submitted for Admin review. Service order diagnostics are ready for estimate preparation.',
            style: AppTypography.bodyMedium(color: textColor, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceContainerDark : AppColors.surfaceContainerLight,
              borderRadius: AppSpacing.roundedSmall,
              border: Border.all(color: isDark ? AppColors.borderDark : AppColors.borderLight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SUBMITTED DIAGNOSTIC SUMMARY ($evaluatedCount ITEMS EVALUATED)',
                  style: AppTypography.labelSmall(
                    color: secondaryTextColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(submittedSummary, style: AppTypography.bodyMedium(color: textColor)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: () =>
                context.canPop() ? context.pop() : context.go(RoutePaths.mechanic),
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('RETURN TO MECHANIC HOME'),
          ),
        ],
      ),
    );
  }
}

/// Horizontal category tab selector showing touched checkmark per category.
class InspectionCategoryTabs extends StatelessWidget {
  const InspectionCategoryTabs({
    super.key,
    required this.categories,
    required this.selectedCategory,
    required this.touchedCategories,
    required this.onSelectCategory,
  });

  final Iterable<String> categories;
  final String selectedCategory;
  final Set<String> touchedCategories;
  final ValueChanged<String> onSelectCategory;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: categories.map((category) {
          final isSelected = selectedCategory == category;
          final isTouched = touchedCategories.contains(category);

          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: InkWell(
              key: Key('category-tab-$category'),
              onTap: () => onSelectCategory(category),
              borderRadius: AppSpacing.roundedSmall,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark ? AppColors.surfaceElevatedDark : AppColors.graphitePrimary)
                      : (isDark ? AppColors.surfaceDark : AppColors.surfaceLight),
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(
                    color: isSelected
                        ? AppColors.accentRed
                        : (isDark ? AppColors.borderDark : AppColors.borderLight),
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isTouched ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 16,
                      color: isTouched
                          ? AppColors.success
                          : (isSelected ? Colors.white70 : AppColors.textSecondaryLight),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      category.toUpperCase(),
                      style: AppTypography.labelMedium(
                        color: isSelected
                            ? Colors.white
                            : (isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary),
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Interactive diagnostic card for one inspection check item (Good/Fair/Critical, severity, notes).
class InspectionChecklistItemCard extends StatelessWidget {
  const InspectionChecklistItemCard({
    super.key,
    required this.itemState,
    required this.isLocked,
    required this.onConditionChanged,
    required this.onSeverityChanged,
    required this.onNotesChanged,
    required this.onRecommendedActionChanged,
  });

  final InspectionItemDiagnosticState itemState;
  final bool isLocked;
  final ValueChanged<FindingCondition> onConditionChanged;
  final ValueChanged<SeverityLevel> onSeverityChanged;
  final ValueChanged<String> onNotesChanged;
  final ValueChanged<String> onRecommendedActionChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final conditionColor = switch (itemState.condition) {
      FindingCondition.good => AppColors.success,
      FindingCondition.fair => AppColors.warning,
      FindingCondition.critical => AppColors.danger,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: PitCard(
        accentBorderLeft: itemState.isEvaluated ? conditionColor : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    itemState.itemName,
                    style: AppTypography.bodyLarge(color: textColor, fontWeight: FontWeight.w600),
                  ),
                ),
                if (itemState.isEvaluated)
                  StatusBadge(
                    label: itemState.condition.displayName.toUpperCase(),
                    color: conditionColor,
                  )
                else
                  Text(
                    'NOT EVALUATED',
                    style: AppTypography.telemetrySmall(color: secondaryTextColor),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'COMPONENT CONDITION',
              style: AppTypography.labelSmall(
                color: secondaryTextColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _buildConditionBtn(
                  FindingCondition.good,
                  'Good',
                  AppColors.success,
                  isDark,
                ),
                const SizedBox(width: 8),
                _buildConditionBtn(
                  FindingCondition.fair,
                  'Fair',
                  AppColors.warning,
                  isDark,
                ),
                const SizedBox(width: 8),
                _buildConditionBtn(
                  FindingCondition.critical,
                  'Critical',
                  AppColors.danger,
                  isDark,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (itemState.condition != FindingCondition.good) ...[
              Text(
                'DIAGNOSTIC SEVERITY LEVEL',
                style: AppTypography.labelSmall(
                  color: secondaryTextColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _buildSeverityBtn(SeverityLevel.low, 'Low Priority', isDark),
                  const SizedBox(width: 8),
                  _buildSeverityBtn(SeverityLevel.medium, 'Medium', isDark),
                  const SizedBox(width: 8),
                  _buildSeverityBtn(SeverityLevel.urgent, 'Urgent', isDark),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Text(
              'OBSERVATION / DIAGNOSTIC NOTES',
              style: AppTypography.labelSmall(
                color: secondaryTextColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              key: Key('notes-input-${itemState.itemName}'),
              initialValue: itemState.notes,
              enabled: !isLocked,
              readOnly: isLocked,
              onChanged: isLocked ? null : onNotesChanged,
              decoration: InputDecoration(
                hintText: 'e.g. Pad thickness measured at 2.8mm, uneven wear on inner edge',
                filled: true,
                fillColor: isDark
                    ? AppColors.surfaceContainerDark
                    : AppColors.surfaceContainerLight,
                border: OutlineInputBorder(
                  borderRadius: AppSpacing.roundedSmall,
                  borderSide: BorderSide(
                    color: isDark ? AppColors.borderDark : AppColors.borderLight,
                  ),
                ),
              ),
              style: AppTypography.bodySmall(color: textColor),
            ),
            const SizedBox(height: 10),
            Text(
              'RECOMMENDED REPAIR / PART ACTION',
              style: AppTypography.labelSmall(
                color: secondaryTextColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              key: Key('action-input-${itemState.itemName}'),
              initialValue: itemState.recommendedAction,
              enabled: !isLocked,
              readOnly: isLocked,
              onChanged: isLocked ? null : onRecommendedActionChanged,
              decoration: InputDecoration(
                hintText: 'e.g. Replace front brake pad set & skim/machine rotors',
                filled: true,
                fillColor: isDark
                    ? AppColors.surfaceContainerDark
                    : AppColors.surfaceContainerLight,
                border: OutlineInputBorder(
                  borderRadius: AppSpacing.roundedSmall,
                  borderSide: BorderSide(
                    color: isDark ? AppColors.borderDark : AppColors.borderLight,
                  ),
                ),
              ),
              style: AppTypography.bodySmall(color: textColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConditionBtn(
    FindingCondition targetCondition,
    String label,
    Color color,
    bool isDark,
  ) {
    final isSelected = itemState.isEvaluated && itemState.condition == targetCondition;

    return Expanded(
      child: InkWell(
        key: Key('condition-${itemState.itemName}-$label'),
        onTap: isLocked ? null : () => onConditionChanged(targetCondition),
        borderRadius: AppSpacing.roundedSmall,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: 0.18)
                : (isDark ? AppColors.surfaceDark : AppColors.surfaceLight),
            borderRadius: AppSpacing.roundedSmall,
            border: Border.all(
              color: isSelected
                  ? color
                  : (isDark ? AppColors.borderDark : AppColors.borderLight),
              width: isSelected ? 2.0 : 1.0,
            ),
          ),
          child: Text(
            label.toUpperCase(),
            style: AppTypography.labelSmall(
              color: isSelected
                  ? color
                  : (isDark ? AppColors.textPrimaryDark : AppColors.textSecondaryLight),
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSeverityBtn(SeverityLevel targetSeverity, String label, bool isDark) {
    final isSelected = itemState.severity == targetSeverity;
    final color = targetSeverity == SeverityLevel.urgent
        ? AppColors.danger
        : (targetSeverity == SeverityLevel.medium ? AppColors.warning : AppColors.info);

    return Expanded(
      child: InkWell(
        key: Key('severity-${itemState.itemName}-$label'),
        onTap: isLocked ? null : () => onSeverityChanged(targetSeverity),
        borderRadius: AppSpacing.roundedSmall,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: 0.16)
                : (isDark ? AppColors.surfaceDark : AppColors.surfaceLight),
            borderRadius: AppSpacing.roundedSmall,
            border: Border.all(
              color: isSelected
                  ? color
                  : (isDark ? AppColors.borderDark : AppColors.borderLight),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Text(
            label.toUpperCase(),
            textAlign: TextAlign.center,
            style: AppTypography.labelSmall(
              color: isSelected
                  ? color
                  : (isDark ? AppColors.textPrimaryDark : AppColors.textSecondaryLight),
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// Master summary text input card shown below the category checklist.
class InspectionSummaryCard extends StatelessWidget {
  const InspectionSummaryCard({
    super.key,
    required this.controller,
    required this.isLocked,
  });

  final TextEditingController controller;
  final bool isLocked;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.rate_review_outlined, size: 20, color: AppColors.accentRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'MASTER INSPECTION SUMMARY & RECOMMENDATIONS',
                  style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Provide overall diagnostic findings that will appear on the customer estimate package.',
            style: AppTypography.bodySmall(color: secondaryTextColor),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('inspection-summary-input'),
            controller: controller,
            enabled: !isLocked,
            readOnly: isLocked,
            maxLines: 4,
            decoration: InputDecoration(
              hintText:
                  'e.g. Powertrain and battery are in healthy condition. Front brake rotors have heat glazing and need resurfacing. Air filter replacement recommended.',
              filled: true,
              fillColor:
                  isDark ? AppColors.surfaceContainerDark : AppColors.surfaceContainerLight,
              border: OutlineInputBorder(
                borderRadius: AppSpacing.roundedSmall,
                borderSide: BorderSide(
                  color: isDark ? AppColors.borderDark : AppColors.borderLight,
                ),
              ),
            ),
            style: AppTypography.bodyMedium(color: textColor),
          ),
        ],
      ),
    );
  }
}

/// Completeness check notice and FINISH & SUBMIT INSPECTION button.
class InspectionSubmitBar extends StatelessWidget {
  const InspectionSubmitBar({
    super.key,
    required this.isComplete,
    required this.isLocked,
    required this.isSubmitting,
    required this.isUsingStandardFullChecklist,
    required this.touchedCategoriesCount,
    required this.totalCategoriesCount,
    required this.onSubmit,
  });

  final bool isComplete;
  final bool isLocked;
  final bool isSubmitting;
  final bool isUsingStandardFullChecklist;
  final int touchedCategoriesCount;
  final int totalCategoriesCount;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warningIconColor = isDark ? AppColors.warningDark : const Color(0xFF9A6210);
    final requirementText = isUsingStandardFullChecklist
        ? 'Completeness requirement: Evaluate at least 1 item in each of the 5 categories ($touchedCategoriesCount/5 touched) before submission.'
        : 'Completeness requirement: Evaluate at least 1 item in each of the $totalCategoriesCount ${totalCategoriesCount == 1 ? "category" : "categories"} ($touchedCategoriesCount/$totalCategoriesCount touched) before submission.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isComplete && !isLocked)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.12),
              borderRadius: AppSpacing.roundedSmall,
              border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: warningIconColor, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    requirementText,
                    style: AppTypography.bodySmall(
                      color: isDark ? AppColors.warningDark : AppColors.graphitePrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          height: 52,
          child: ElevatedButton(
            key: const Key('btn_submit_inspection'),
            onPressed: (isSubmitting || isLocked) ? null : onSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: isComplete ? AppColors.racingRed : AppColors.graphiteSecondary,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedSmall),
              elevation: 0,
            ),
            child: isSubmitting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.assignment_turned_in_outlined, size: 20),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'FINISH & SUBMIT INSPECTION',
                          style: AppTypography.labelLarge(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
