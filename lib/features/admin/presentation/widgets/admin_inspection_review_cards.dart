import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/inspections/data/models/inspection_finding_model.dart';
import 'package:pitmate/features/inspections/data/models/inspection_model.dart';
import 'package:pitmate/features/inspections/data/models/service_order_telemetry.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Dropdown card allowing admins to switch among recorded inspections.
class AdminInspectionSelectorCard extends StatelessWidget {
  const AdminInspectionSelectorCard({
    super.key,
    required this.availableInspections,
    required this.selectedInspectionId,
    required this.onSelectInspection,
  });

  final List<Map<String, dynamic>> availableInspections;
  final String? selectedInspectionId;
  final void Function(String inspectionId, String orderId) onSelectInspection;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final currentValue = availableInspections.any(
      (row) => row['id'] == selectedInspectionId,
    )
        ? selectedInspectionId
        : null;

    return PitCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(Icons.directions_car, size: 18, color: secondaryTextColor),
          const SizedBox(width: 10),
          Text(
            'INSPECTION RECORD',
            style: AppTypography.labelSmall(
              color: secondaryTextColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                key: const Key('dropdown_inspection_selector'),
                value: currentValue,
                isExpanded: true,
                items: availableInspections.map((row) {
                  final id = row['id'] as String? ?? '';
                  final so = row['service_orders'] as Map<String, dynamic>?;
                  final veh = so?['vehicles'] as Map<String, dynamic>?;
                  final orderNum =
                      so?['order_number'] as String? ?? 'Service Order';
                  final plate = veh?['license_plate'] as String? ?? '';
                  final model = veh?['model'] as String? ?? '';
                  final tplMap = so?['service_templates'] as Map<String, dynamic>?;
                  final tplName = (row['template_name'] as String?) ??
                      (tplMap?['name'] as String?) ??
                      '';
                  final schemaRaw = row['checklist_schema'] as List?;
                  final schemaLabel = tplName.isNotEmpty
                      ? (schemaRaw != null && schemaRaw.isNotEmpty
                          ? '$tplName (${schemaRaw.length})'
                          : tplName)
                      : (schemaRaw != null && schemaRaw.isNotEmpty
                          ? '${schemaRaw.length} checks'
                          : '');
                  final status =
                      (row['status'] as String? ?? '').toUpperCase();
                  final label = [
                    orderNum,
                    if (plate.isNotEmpty) plate,
                    if (model.isNotEmpty) model,
                    if (schemaLabel.isNotEmpty) schemaLabel,
                    if (status.isNotEmpty) '[$status]',
                  ].join(' - ');

                  return DropdownMenuItem<String>(
                    value: id,
                    child: Text(
                      label,
                      style: AppTypography.bodyMedium(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (nextId) {
                  if (nextId == null) return;
                  final row = availableInspections.firstWhere(
                    (r) => r['id'] == nextId,
                    orElse: () => <String, dynamic>{},
                  );
                  final orderId = row['service_order_id'] as String?;
                  if (orderId != null) {
                    onSelectInspection(nextId, orderId);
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

/// Header card showing vehicle telemetry, checklist scope badge, and inspector assignment.
class AdminInspectionHeaderCard extends StatelessWidget {
  const AdminInspectionHeaderCard({
    super.key,
    required this.telemetry,
    required this.inspection,
    required this.workflowBadgeLabel,
    required this.inspectorName,
    required this.canEditChecklistScope,
    required this.canAssignInspectionMechanic,
    required this.isAssigningMechanic,
    required this.onEditChecklistScope,
    required this.onAssignMechanic,
  });

  final ServiceOrderTelemetry telemetry;
  final InspectionModel? inspection;
  final String workflowBadgeLabel;
  final String? inspectorName;
  final bool canEditChecklistScope;
  final bool canAssignInspectionMechanic;
  final bool isAssigningMechanic;
  final VoidCallback onEditChecklistScope;
  final VoidCallback onAssignMechanic;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      accentBorderLeft: AppColors.accentRed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.plateBackground,
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(
                    color: AppColors.borderStrongLight,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  telemetry.licensePlate,
                  style: AppTypography.telemetryMedium(
                    color: AppColors.plateText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              StatusBadge(
                label: telemetry.orderNumber,
                type: StatusBadgeType.neutral,
              ),
              KeyedSubtree(
                key: const Key('badge_inspection_template_scope'),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: StatusBadge.info(
                    workflowBadgeLabel,
                    icon: Icons.layers_outlined,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            telemetry.vehicleDisplayName,
            style: AppTypography.headlineMedium(color: textColor),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.speed, size: 16, color: secondaryTextColor),
                  const SizedBox(width: 4),
                  Text(
                    telemetry.formattedOdometer,
                    style: AppTypography.telemetrySmall(
                      color: secondaryTextColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.person_outline,
                      size: 16, color: secondaryTextColor),
                  const SizedBox(width: 4),
                  Text(
                    telemetry.customerName,
                    style: AppTypography.bodySmall(
                      color: secondaryTextColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 20),
          Text(
            'INTAKE COMPLAINT: ${telemetry.customerComplaint}',
            style: AppTypography.bodySmall(
              color: secondaryTextColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (inspection != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.engineering_outlined,
                      size: 16,
                      color: inspectorName == null
                          ? AppColors.warning
                          : secondaryTextColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Inspector: ${inspectorName ?? 'Unassigned'}',
                      key: const Key('text_inspection_mechanic'),
                      style: AppTypography.bodySmall(
                        color: inspectorName == null
                            ? AppColors.warning
                            : textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (canEditChecklistScope)
                      OutlinedButton.icon(
                        key: const Key('btn_edit_inspection_checklist_scope'),
                        onPressed: onEditChecklistScope,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          foregroundColor: AppColors.info,
                          side: const BorderSide(color: AppColors.info),
                        ),
                        icon: const Icon(Icons.checklist_rtl, size: 16),
                        label: const Text('EDIT CHECKLIST SCOPE'),
                      ),
                    if (canAssignInspectionMechanic)
                      OutlinedButton.icon(
                        key: const Key('btn_assign_inspection_mechanic'),
                        onPressed:
                            isAssigningMechanic ? null : onAssignMechanic,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          foregroundColor: AppColors.accentRed,
                          side: const BorderSide(color: AppColors.accentRed),
                        ),
                        icon: isAssigningMechanic
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.person_add_alt_1_outlined,
                                size: 16,
                              ),
                        label: const Text('ASSIGN MECHANIC'),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Summary severity counter strip for inspection checklist results.
class AdminInspectionSummaryCounters extends StatelessWidget {
  const AdminInspectionSummaryCounters({
    super.key,
    required this.totalCount,
    required this.criticalCount,
    required this.fairCount,
    required this.goodCount,
  });

  final int totalCount;
  final int criticalCount;
  final int fairCount;
  final int goodCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    Widget buildCounter(String label, int count, Color color) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 8.0),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
            borderRadius: AppSpacing.roundedSmall,
            border: Border.all(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
            ),
          ),
          child: Column(
            children: [
              Text(
                '$count',
                style: AppTypography.telemetryLarge(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: AppTypography.labelSmall(
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Column(
            children: [
              Row(
                children: [
                  buildCounter('TOTAL CHECKED', totalCount, totalColor),
                  const SizedBox(width: 8),
                  buildCounter(
                    'CRITICAL ITEMS',
                    criticalCount,
                    AppColors.danger,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  buildCounter('FAIR ITEMS', fairCount, AppColors.warning),
                  const SizedBox(width: 8),
                  buildCounter('GOOD ITEMS', goodCount, AppColors.success),
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            buildCounter('TOTAL CHECKED', totalCount, totalColor),
            const SizedBox(width: 8),
            buildCounter('CRITICAL ITEMS', criticalCount, AppColors.danger),
            const SizedBox(width: 8),
            buildCounter('FAIR ITEMS', fairCount, AppColors.warning),
            const SizedBox(width: 8),
            buildCounter('GOOD ITEMS', goodCount, AppColors.success),
          ],
        );
      },
    );
  }
}

/// Filterable list of inspection findings with condition and priority badges.
class AdminInspectionFindingsList extends StatelessWidget {
  const AdminInspectionFindingsList({
    super.key,
    required this.allFindings,
    required this.filteredFindings,
    required this.activeFilter,
    required this.onSelectFilter,
  });

  final List<InspectionFinding> allFindings;
  final List<InspectionFinding> filteredFindings;
  final String activeFilter;
  final ValueChanged<String> onSelectFilter;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    const filters = ['ALL', 'CRITICAL', 'FAIR', 'GOOD'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: filters.map((filter) {
              final isSelected = activeFilter == filter;
              return Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: InkWell(
                  key: Key('filter-tab-$filter'),
                  onTap: () => onSelectFilter(filter),
                  borderRadius: AppSpacing.roundedSmall,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 8.0,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? (isDark
                              ? AppColors.surfaceElevatedDark
                              : AppColors.graphitePrimary)
                          : (isDark
                              ? AppColors.surfaceDark
                              : AppColors.surfaceLight),
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(
                        color: isSelected
                            ? AppColors.accentRed
                            : (isDark
                                ? AppColors.borderDark
                                : AppColors.borderLight),
                      ),
                    ),
                    child: Center(
                      child: Text(
                        filter,
                        style: AppTypography.labelSmall(
                          color: isSelected ? Colors.white : textColor,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),
        if (allFindings.isEmpty)
          Container(
            padding: const EdgeInsets.all(24.0),
            alignment: Alignment.center,
            child: Text(
              'No diagnostic findings recorded for this inspection yet.',
              style: AppTypography.bodyMedium(color: secondaryTextColor),
            ),
          )
        else if (filteredFindings.isEmpty)
          Container(
            padding: const EdgeInsets.all(24.0),
            alignment: Alignment.center,
            child: Text(
              'No findings found matching filter "$activeFilter".',
              style: AppTypography.bodyMedium(color: secondaryTextColor),
            ),
          )
        else
          Column(
            children: filteredFindings.map((finding) {
              final Color conditionColor;
              switch (finding.condition) {
                case FindingCondition.good:
                  conditionColor = AppColors.success;
                case FindingCondition.fair:
                  conditionColor = AppColors.warning;
                case FindingCondition.critical:
                  conditionColor = AppColors.danger;
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: PitCard(
                  accentBorderLeft: conditionColor,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                finding.category.toUpperCase(),
                                style: AppTypography.labelSmall(
                                  color: secondaryTextColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                finding.itemName,
                                style: AppTypography.bodyLarge(
                                  color: textColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              StatusBadge(
                                label:
                                    finding.condition.displayName.toUpperCase(),
                                color: conditionColor,
                              ),
                              if (finding.condition != FindingCondition.good)
                                StatusBadge(
                                  label:
                                      '${finding.severity.displayName.toUpperCase()} PRIORITY',
                                  type: finding.severity == SeverityLevel.urgent
                                      ? StatusBadgeType.danger
                                      : StatusBadgeType.warning,
                                ),
                            ],
                          ),
                        ],
                      ),
                      if (finding.notes != null && finding.notes!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Notes: ${finding.notes}',
                          style: AppTypography.bodySmall(color: textColor),
                        ),
                      ],
                      if (finding.recommendedAction != null &&
                          finding.recommendedAction!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.surfaceContainerDark
                                : AppColors.surfaceContainerLight,
                            borderRadius: AppSpacing.roundedSmall,
                            border: Border.all(
                              color: finding.condition ==
                                      FindingCondition.critical
                                  ? AppColors.danger.withValues(alpha: 0.4)
                                  : (isDark
                                      ? AppColors.borderDark
                                      : AppColors.borderLight),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.build_circle_outlined,
                                size: 16,
                                color: AppColors.accentRed,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Action: ${finding.recommendedAction}',
                                  style: AppTypography.bodySmall(
                                    color: textColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }
}

/// Section displaying mid-repair additional findings and admin triage buttons.
class AdminAdditionalFindingsReviewSection extends StatelessWidget {
  const AdminAdditionalFindingsReviewSection({
    super.key,
    required this.additionalFindings,
    required this.updatingFindingIds,
    required this.activeOrderId,
    required this.onAssignFollowUp,
    required this.onMarkReviewed,
    required this.onCreateSupplementaryEstimate,
    required this.onDismissFinding,
  });

  final List<Map<String, dynamic>> additionalFindings;
  final Set<String> updatingFindingIds;
  final String? activeOrderId;
  final VoidCallback onAssignFollowUp;
  final ValueChanged<String> onMarkReviewed;
  final ValueChanged<Map<String, dynamic>> onCreateSupplementaryEstimate;
  final ValueChanged<String> onDismissFinding;

  StatusBadgeType _findingStatusBadgeType(String statusLower) {
    switch (statusLower) {
      case 'reported':
        return StatusBadgeType.warning;
      case 'reviewed':
        return StatusBadgeType.info;
      case 'estimated':
        return StatusBadgeType.inProgress;
      case 'resolved':
      case 'approved':
        return StatusBadgeType.success;
      case 'dismissed':
      default:
        return StatusBadgeType.neutral;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final openCount = additionalFindings.where((f) {
      final s = (f['status'] as String? ?? 'reported').toLowerCase();
      return s == 'reported' || s == 'reviewed';
    }).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 20,
              color: AppColors.warning,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'ADDITIONAL MID-REPAIR FINDINGS',
                style: AppTypography.labelLarge(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (additionalFindings.isNotEmpty) ...[
              const SizedBox(width: 8),
              StatusBadge(
                label: openCount > 0
                    ? '$openCount OPEN'
                    : '${additionalFindings.length} PROCESSED',
                type: openCount > 0
                    ? StatusBadgeType.warning
                    : StatusBadgeType.success,
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (additionalFindings.isEmpty)
          PitCard(
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'No mid-repair additional findings reported for this service order.',
                  style: AppTypography.bodySmall(color: secondaryTextColor),
                ),
                if (activeOrderId != null && activeOrderId!.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: onAssignFollowUp,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    icon: const Icon(Icons.assignment_ind_outlined, size: 16),
                    label: const Text('REQUEST FOLLOW-UP CHECK'),
                  ),
              ],
            ),
          )
        else
          ...additionalFindings.map((finding) {
            final findingId = (finding['id'] as String?) ?? '';
            final severity =
                (finding['severity'] as String? ?? 'medium').toLowerCase();
            final statusLower =
                (finding['status'] as String? ?? 'reported').toLowerCase().trim();
            final status = statusLower.toUpperCase();
            final isResolved =
                statusLower == 'resolved' || statusLower == 'dismissed';
            final isUpdating = updatingFindingIds.contains(findingId);
            final title =
                (finding['title'] as String?) ?? 'Additional Finding';
            final description = (finding['description'] as String?) ?? '';
            final profileMap = finding['profiles'] as Map<String, dynamic>?;
            final reporterMap = finding['reporter'] as Map<String, dynamic>?;
            final reporterName = (profileMap?['full_name'] as String?) ??
                (reporterMap?['full_name'] as String?) ??
                (finding['reporter_name'] as String?) ??
                'Technician';

            final Color severityColor;
            final StatusBadgeType severityBadge;
            if (severity == 'urgent' || severity == 'high') {
              severityColor = AppColors.danger;
              severityBadge = StatusBadgeType.danger;
            } else if (severity == 'medium') {
              severityColor = AppColors.warning;
              severityBadge = StatusBadgeType.warning;
            } else {
              severityColor = AppColors.info;
              severityBadge = StatusBadgeType.info;
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PitCard(
                accentBorderLeft: severityColor,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            title,
                            style: AppTypography.bodyLarge(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              StatusBadge(
                                label: severity.toUpperCase(),
                                type: severityBadge,
                              ),
                              StatusBadge(
                                key: Key('badge_finding_status_$findingId'),
                                label: status,
                                type: _findingStatusBadgeType(statusLower),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        description,
                        style: AppTypography.bodySmall(color: textColor),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      'Reported by: $reporterName',
                      style: AppTypography.labelSmall(
                        color: secondaryTextColor,
                      ),
                    ),
                    if (!isResolved && findingId.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (statusLower == 'reported')
                            OutlinedButton.icon(
                              key: Key('btn_mark_reviewed_finding_$findingId'),
                              onPressed: isUpdating
                                  ? null
                                  : () => onMarkReviewed(findingId),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(44, 44),
                              ),
                              icon: const Icon(
                                Icons.fact_check_outlined,
                                size: 16,
                              ),
                              label: const Text('MARK REVIEWED'),
                            ),
                          if (statusLower == 'reported' ||
                              statusLower == 'reviewed')
                            ElevatedButton.icon(
                              key: Key(
                                'btn_supplementary_estimate_finding_$findingId',
                              ),
                              onPressed: isUpdating
                                  ? null
                                  : () =>
                                      onCreateSupplementaryEstimate(finding),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.warning,
                                foregroundColor: Colors.black,
                                minimumSize: const Size(44, 44),
                                elevation: 0,
                              ),
                              icon: const Icon(Icons.post_add_outlined, size: 16),
                              label: const Text('SUPPLEMENTARY ESTIMATE'),
                            ),
                          TextButton.icon(
                            key: Key('btn_dismiss_finding_$findingId'),
                            onPressed: isUpdating
                                ? null
                                : () => onDismissFinding(findingId),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.danger,
                              minimumSize: const Size(44, 44),
                            ),
                            icon: const Icon(Icons.close, size: 16),
                            label: const Text('DISMISS'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

/// Bottom action bar and lock notice controlling primary and supplementary estimates.
class AdminInspectionActionBar extends StatelessWidget {
  const AdminInspectionActionBar({
    super.key,
    required this.hasOrder,
    required this.hasTelemetry,
    required this.orderId,
    required this.isPrimaryEstimateLocked,
    required this.lockExplanation,
    required this.hasEstimatePendingFindings,
    required this.onCreateEstimate,
    required this.onAssignAdditionalInspection,
    required this.onCreateSupplementaryEstimate,
    required this.onViewLockedEstimate,
    required this.onOpenWorkshopFloor,
    this.isPrimaryEstimatePendingApproval = false,
    this.onApproveAtCounter,
  });

  final bool hasOrder;
  final bool hasTelemetry;
  final String orderId;
  final bool isPrimaryEstimateLocked;
  final String lockExplanation;
  final bool hasEstimatePendingFindings;
  final VoidCallback onCreateEstimate;
  final VoidCallback onAssignAdditionalInspection;
  final VoidCallback onCreateSupplementaryEstimate;
  final VoidCallback onViewLockedEstimate;
  final VoidCallback onOpenWorkshopFloor;
  final bool isPrimaryEstimatePendingApproval;
  final VoidCallback? onApproveAtCounter;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isPrimaryEstimateLocked) ...[
          PitCard(
            key: const Key('banner_estimate_locked'),
            accentBorderLeft: AppColors.info,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.lock_outline,
                      size: 20,
                      color: AppColors.info,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'PRIMARY ESTIMATE LOCKED',
                        style: AppTypography.labelLarge(
                          color: AppColors.info,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(lockExplanation, style: AppTypography.bodySmall()),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (orderId.isNotEmpty)
                      ElevatedButton.icon(
                        key: const Key('btn_view_locked_estimate'),
                        onPressed: onViewLockedEstimate,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.info,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(44, 44),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.visibility_outlined, size: 18),
                        label: const Text('VIEW ESTIMATE'),
                      ),
                    if (orderId.isNotEmpty && isPrimaryEstimatePendingApproval)
                      ElevatedButton.icon(
                        key: const Key('btn_approve_locked_estimate_counter'),
                        onPressed: onApproveAtCounter ?? onViewLockedEstimate,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(44, 44),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.verified_outlined, size: 18),
                        label: const Text('APPROVE AT COUNTER'),
                      ),
                    OutlinedButton.icon(
                      key: const Key('btn_open_workshop_floor_from_review'),
                      onPressed: onOpenWorkshopFloor,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(Icons.warehouse_outlined, size: 18),
                      label: const Text('OPEN WORKSHOP FLOOR'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            if (!isPrimaryEstimateLocked)
              ElevatedButton.icon(
                key: const Key('create-estimate-button'),
                onPressed: hasTelemetry ? onCreateEstimate : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(44, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppSpacing.roundedSmall,
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.calculate_outlined, size: 20),
                label: Text(
                  'CREATE ESTIMATE FROM FINDINGS',
                  style: AppTypography.labelLarge(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            OutlinedButton.icon(
              key: const Key('btn_assign_additional_inspection'),
              onPressed: hasOrder ? onAssignAdditionalInspection : null,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: AppSpacing.roundedSmall,
                ),
              ),
              icon: const Icon(Icons.person_search_outlined, size: 20),
              label: Text(
                'ASSIGN ADDITIONAL INSPECTION',
                style: AppTypography.labelLarge(fontWeight: FontWeight.w700),
              ),
            ),
            if (hasEstimatePendingFindings)
              ElevatedButton.icon(
                key: const Key('btn_create_supplementary_estimate'),
                onPressed: hasOrder ? onCreateSupplementaryEstimate : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  foregroundColor: Colors.black,
                  minimumSize: const Size(44, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppSpacing.roundedSmall,
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.post_add_outlined, size: 20),
                label: Text(
                  'CREATE SUPPLEMENTARY ESTIMATE',
                  style: AppTypography.labelLarge(
                    color: Colors.black,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
