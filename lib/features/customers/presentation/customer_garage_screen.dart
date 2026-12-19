import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/customers/data/customer_portal_repository.dart';
import 'package:pitmate/features/customers/models/customer_vehicle.dart';
import 'package:pitmate/features/customers/presentation/widgets/add_vehicle_sheet.dart';
import 'package:pitmate/features/customers/presentation/widgets/customer_garage_cards.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

/// Customer Garage home screen (Route: [RoutePaths.customerGarage]).
///
/// Data flow:
/// - Loads customer identity, vehicles, active order counts, and reminders via [CustomerPortalRepository].
/// - Renders [CustomerGarageStatsRow] at the top and [CustomerVehicleCard] for each vehicle.
/// - Opens [AddVehicleSheet] when tapping ADD VEHICLE.
class CustomerGarageScreen extends ConsumerStatefulWidget {
  const CustomerGarageScreen({
    super.key,
    this.initialVehicles,
    this.onAddVehicleOverride,
  });

  final List<CustomerVehicle>? initialVehicles;
  final Future<void> Function(CustomerVehicle vehicle)? onAddVehicleOverride;

  @override
  ConsumerState<CustomerGarageScreen> createState() =>
      _CustomerGarageScreenState();
}

class _CustomerGarageScreenState extends ConsumerState<CustomerGarageScreen> {
  final _portalRepo = const CustomerPortalRepository();

  bool _isLoading = false;
  String? _errorMessage;
  String? _customerRecordId;
  String? _customerName;
  String _customerSubtitle = 'Verified Member';

  int _activeOrdersCount = 0;
  int _upcomingRemindersCount = 0;
  int _settledInvoicesCount = 0;
  List<CustomerVehicle> _vehicles = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialVehicles != null) {
      _vehicles = List.from(widget.initialVehicles!);
    } else {
      _loadVehiclesFromDb();
    }
  }

  Future<void> _loadVehiclesFromDb() async {
    final client = CustomerPortalRepository.tryGetClient();
    if (client == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _portalRepo.fetchGarageOverview(client);
      if (!mounted) return;

      if (data == null) {
        final hasUser = client.auth.currentUser != null;
        setState(() {
          _vehicles = [];
          _errorMessage = hasUser
              ? 'Customer profile could not be initialized. Tap RETRY to try again.'
              : null;
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _customerRecordId = data.identity.id;
        _customerName = data.identity.fullName;
        _customerSubtitle = data.identity.membershipLabel;
        _vehicles = data.vehicles;
        _activeOrdersCount = data.activeOrdersCount;
        _upcomingRemindersCount = data.upcomingRemindersCount;
        _settledInvoicesCount = data.settledInvoicesCount;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _saveNewVehicle(CustomerVehicle newVehicle) async {
    if (widget.onAddVehicleOverride != null) {
      await widget.onAddVehicleOverride!(newVehicle);
      if (mounted) {
        setState(() => _vehicles.insert(0, newVehicle));
      }
      return;
    }

    final client = CustomerPortalRepository.tryGetClient();
    if (client == null) throw Exception('Database connection is unavailable.');

    if (_customerRecordId == null) {
      final identity = await _portalRepo.resolveCurrentCustomer(client);
      _customerRecordId = identity?.id;
    }
    if (_customerRecordId == null) {
      throw Exception('Customer account record was not found.');
    }

    await _portalRepo.registerVehicle(client, _customerRecordId!, newVehicle);
    await _loadVehiclesFromDb();
  }

  void _openAddVehicleSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddVehicleSheet(
        existingPlates: _vehicles.map((v) => v.licensePlate).toList(),
        onVehicleAdded: (newVehicle) async {
          await _saveNewVehicle(newVehicle);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '${newVehicle.displayName} [${newVehicle.licensePlate}] added to garage.',
                ),
                backgroundColor: AppColors.success,
              ),
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryTextColor = isDark
        ? AppColors.textPrimaryDark
        : AppColors.graphitePrimary;
    final auth = ref.watch(authNotifierProvider);
    final displayName = auth is AuthAuthenticated
        ? auth.userProfile.fullName
        : (_customerName ?? 'User');

    return ResponsiveRoleScaffold(
      roleTitle: 'Customer Garage',
      userName: displayName,
      userSubtitle: _customerSubtitle,
      currentIndex: 0,
      onNavIndexChanged: (i) => RoleNavigation.navigate(
        context,
        RoleNavigation.customerNavItems,
        i,
        currentIndex: 0,
      ),
      navItems: RoleNavigation.customerNavItems,
      telemetryNotice: 'CONNECTED TO PITMATE CLOUD',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh, size: 20),
          onPressed: _loadVehiclesFromDb,
          tooltip: 'Refresh Garage',
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Top summary KPI cards (see customer_garage_cards.dart to add/edit cards).
                CustomerGarageStatsRow(
                  activeOrdersCount: _activeOrdersCount,
                  upcomingRemindersCount: _upcomingRemindersCount,
                  settledInvoicesCount: _settledInvoicesCount,
                  vehicleCount: _vehicles.length,
                ),
                const SizedBox(height: 24),

                if (_errorMessage != null) ...[
                  PitCard(
                    accentBorderLeft: AppColors.danger,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: AppTypography.bodySmall(
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _loadVehiclesFromDb,
                          child: const Text('RETRY'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // 2. Vehicles section header + ADD VEHICLE button.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'MY VEHICLES',
                          style: AppTypography.headlineSmall(
                            color: primaryTextColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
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
                            '${_vehicles.length}',
                            style: AppTypography.telemetrySmall(
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      key: const Key('add-vehicle-button'),
                      onPressed: _openAddVehicleSheet,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('ADD VEHICLE'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 3. Loading, empty, or registered vehicle cards list.
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.all(40.0),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.accentRed,
                      ),
                    ),
                  )
                else if (_vehicles.isEmpty)
                  _buildEmptyGarageCard(isDark)
                else
                  ..._vehicles.map(
                    (vehicle) => CustomerVehicleCard(vehicle: vehicle),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyGarageCard(bool isDark) {
    return PitCard(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.directions_car_outlined,
              size: 44,
              color: isDark
                  ? AppColors.textMutedDark
                  : AppColors.textMutedLight,
            ),
            const SizedBox(height: 12),
            Text(
              'No vehicles registered in your garage yet.',
              style: AppTypography.bodyMedium(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _openAddVehicleSheet,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('REGISTER FIRST VEHICLE'),
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
            ),
          ],
        ),
      ),
    );
  }
}
