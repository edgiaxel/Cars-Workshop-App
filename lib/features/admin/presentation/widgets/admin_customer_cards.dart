import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Registration category for a customer record.
enum CustomerType { registered, guest }

/// Summary model displayed per row on the Admin Customer Registry screen.
class AdminCustomerEntry {
  const AdminCustomerEntry({
    required this.id,
    required this.fullName,
    required this.phoneNumber,
    required this.email,
    required this.customerType,
    this.accountTier = 'individual',
    this.companyName,
    required this.vehicles,
    required this.totalVisits,
    required this.lastVisitDate,
  });

  final String id;
  final String fullName;
  final String phoneNumber;
  final String email;
  final CustomerType customerType;
  final String accountTier;
  final String? companyName;
  final List<String> vehicles;
  final int totalVisits;
  final String lastVisitDate;
}

/// Three-card KPI strip summarizing total, registered, and walk-in customers.
class AdminCustomerSummaryStrip extends StatelessWidget {
  const AdminCustomerSummaryStrip({
    super.key,
    required this.totalCount,
    required this.registeredCount,
    required this.guestCount,
  });

  final int totalCount;
  final int registeredCount;
  final int guestCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    Widget buildCard(
      String label,
      int value, {
      Color? accentColor,
      Color? valueColor,
    }) {
      return PitCard(
        padding: const EdgeInsets.all(12),
        accentBorderLeft: accentColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTypography.labelSmall(color: mutedColor)),
            const SizedBox(height: 6),
            Text(
              '$value',
              style: AppTypography.displayMedium(
                color: valueColor ?? textColor,
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 600;
        final totalCard = buildCard('TOTAL IN REGISTRY', totalCount);
        final regCard = buildCard(
          'REGISTERED CLIENTS',
          registeredCount,
          accentColor: AppColors.success,
          valueColor: AppColors.success,
        );
        final guestCard = buildCard(
          'WALK-IN GUESTS',
          guestCount,
          accentColor: AppColors.warning,
          valueColor: AppColors.warning,
        );

        if (isNarrow) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: regCard),
                  const SizedBox(width: 10),
                  Expanded(child: guestCard),
                ],
              ),
              const SizedBox(height: 10),
              totalCard,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: totalCard),
            const SizedBox(width: 12),
            Expanded(child: regCard),
            const SizedBox(width: 12),
            Expanded(child: guestCard),
          ],
        );
      },
    );
  }
}

/// Customer registry card displaying contact details, vehicle plates, and actions.
class AdminCustomerRowCard extends StatelessWidget {
  const AdminCustomerRowCard({
    super.key,
    required this.customer,
    required this.onEditCustomer,
    required this.onAddVehicle,
    required this.onIntakeServiceOrder,
  });

  final AdminCustomerEntry customer;
  final VoidCallback onEditCustomer;
  final VoidCallback onAddVehicle;
  final VoidCallback onIntakeServiceOrder;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final isRegistered = customer.customerType == CustomerType.registered;
    final isCompany = customer.accountTier == 'company';

    return PitCard(
      accentBorderLeft: isCompany
          ? AppColors.info
          : (isRegistered ? AppColors.success : AppColors.warning),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 550;

          final avatar = CircleAvatar(
            radius: 20,
            backgroundColor: isCompany
                ? AppColors.info.withValues(alpha: 0.2)
                : (isRegistered
                    ? AppColors.success.withValues(alpha: 0.2)
                    : AppColors.warning.withValues(alpha: 0.2)),
            child: Icon(
              isCompany
                  ? Icons.business
                  : (isRegistered ? Icons.verified_user : Icons.person_outline),
              size: 20,
              color: isCompany
                  ? AppColors.info
                  : (isRegistered ? AppColors.success : AppColors.warning),
            ),
          );

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    customer.fullName,
                    style: AppTypography.headlineSmall(color: textColor),
                  ),
                  if (isCompany)
                    StatusBadge.info('COMPANY')
                  else if (isRegistered)
                    StatusBadge.success('REGISTERED CUSTOMER')
                  else
                    StatusBadge.warning('GUEST CUSTOMER'),
                ],
              ),
              if (isCompany &&
                  customer.companyName != null &&
                  customer.companyName!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  customer.companyName!,
                  style: AppTypography.labelSmall(
                    color: AppColors.info,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              if (isNarrow) ...[
                _ContactLine(
                  icon: Icons.phone_outlined,
                  text: customer.phoneNumber,
                  color: mutedColor,
                  expanded: true,
                ),
                const SizedBox(height: 2),
                _ContactLine(
                  icon: Icons.email_outlined,
                  text: customer.email,
                  color: mutedColor,
                  expanded: true,
                ),
              ] else
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _ContactLine(
                      icon: Icons.phone_outlined,
                      text: customer.phoneNumber,
                      color: mutedColor,
                      expanded: false,
                    ),
                    _ContactLine(
                      icon: Icons.email_outlined,
                      text: customer.email,
                      color: mutedColor,
                      expanded: false,
                    ),
                  ],
                ),
            ],
          );

          final actionWrap = Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: isNarrow ? WrapAlignment.start : WrapAlignment.end,
            children: [
              OutlinedButton.icon(
                key: Key('btn_edit_customer_${customer.id}'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: onEditCustomer,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('EDIT'),
              ),
              OutlinedButton.icon(
                key: Key('btn_add_vehicle_${customer.id}'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: onAddVehicle,
                icon: const Icon(Icons.directions_car_outlined, size: 16),
                label: const Text('ADD VEHICLE'),
              ),
              OutlinedButton.icon(
                key: Key('intake-so-btn-${customer.id}'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  foregroundColor: AppColors.accentRed,
                  side: const BorderSide(color: AppColors.accentRed),
                ),
                onPressed: onIntakeServiceOrder,
                icon: const Icon(Icons.login, size: 16),
                label: const Text('INTAKE SO'),
              ),
            ],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isNarrow) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    avatar,
                    const SizedBox(width: 12),
                    Expanded(child: details),
                  ],
                ),
                const SizedBox(height: 12),
                actionWrap,
              ] else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    avatar,
                    const SizedBox(width: 14),
                    Expanded(child: details),
                    const SizedBox(width: 12),
                    Flexible(child: actionWrap),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'FLEET VEHICLES:',
                      style: AppTypography.telemetrySmall(
                        color: mutedColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (customer.vehicles.isEmpty)
                    Text(
                      'No vehicles registered',
                      style: AppTypography.bodySmall(
                        color: isDark
                            ? AppColors.textMutedDark
                            : AppColors.textMutedLight,
                      ),
                    )
                  else
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: customer.vehicles.map((plate) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.surfaceElevatedDark
                                  : AppColors.surfaceElevatedLight,
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(
                                color: isDark
                                    ? AppColors.borderDark
                                    : AppColors.borderLight,
                              ),
                            ),
                            child: Text(
                              plate,
                              style: AppTypography.telemetrySmall(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ContactLine extends StatelessWidget {
  const _ContactLine({
    required this.icon,
    required this.text,
    required this.color,
    required this.expanded,
  });

  final IconData icon;
  final String text;
  final Color color;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final textWidget = Text(
      text,
      style: AppTypography.bodySmall(color: color),
    );
    return Row(
      mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondaryLight),
        const SizedBox(width: 4),
        if (expanded) Expanded(child: textWidget) else textWidget,
      ],
    );
  }
}
