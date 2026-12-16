import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_customer_cards.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_edit_customer_sheet.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_new_customer_sheet.dart';
import 'package:pitmate/features/admin/presentation/widgets/customer_intake_modal.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

export 'package:pitmate/features/admin/presentation/widgets/admin_customer_cards.dart'
    show AdminCustomerEntry, CustomerType;

/// Admin Customer Registry screen for managing accounts, fleet vehicles, and walk-ins.
///
/// Data flow: `_loadCustomersFromDb` fetches customers with embedded vehicles and
/// service order counts. Row actions open `AdminNewCustomerSheet`,
/// `AdminEditCustomerSheet`, or `CustomerIntakeModal`.
class AdminCustomersScreen extends ConsumerStatefulWidget {
  const AdminCustomersScreen({
    super.key,
    this.initialCustomers,
    this.onAddCustomerOverride,
    this.onEditCustomerOverride,
    this.onAddVehicleOverride,
  });

  final List<AdminCustomerEntry>? initialCustomers;
  final Future<AdminCustomerEntry> Function(Map<String, dynamic> payload)?
      onAddCustomerOverride;
  final Future<AdminCustomerEntry> Function(
    String customerId,
    Map<String, dynamic> payload,
  )? onEditCustomerOverride;
  final Future<void> Function(
    String customerId,
    Map<String, dynamic> payload,
  )? onAddVehicleOverride;

  @override
  ConsumerState<AdminCustomersScreen> createState() =>
      _AdminCustomersScreenState();
}

class _AdminCustomersScreenState extends ConsumerState<AdminCustomersScreen> {
  String _searchQuery = '';
  CustomerType? _filterType;
  bool _isLoading = false;
  String? _errorMessage;
  List<AdminCustomerEntry> _customers = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialCustomers != null) {
      _customers = List.from(widget.initialCustomers!);
    } else {
      _loadCustomersFromDb();
    }
  }

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadCustomersFromDb() async {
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
      final data = await client
          .from('customers')
          .select('*, vehicles(license_plate), service_orders(id)')
          .order('created_at', ascending: false);

      final mapped = (data as List).map((row) {
        final vehiclesList = (row['vehicles'] as List? ?? [])
            .map((v) => (v['license_plate'] as String?) ?? '')
            .where((p) => p.isNotEmpty)
            .toList();

        final orderCount = (row['service_orders'] as List? ?? []).length;
        final isGuest = (row['is_guest'] as bool?) ?? false;
        final custTypeStr = (row['customer_type'] as String?) ?? 'individual';

        return AdminCustomerEntry(
          id: row['id'] as String,
          fullName: (row['full_name'] as String?) ?? 'Unnamed Customer',
          phoneNumber: (row['phone_number'] as String?) ?? '-',
          email: (row['email'] as String?) ?? (isGuest ? 'Walk-in Guest' : '-'),
          customerType: isGuest ? CustomerType.guest : CustomerType.registered,
          accountTier: custTypeStr,
          companyName: row['company_name'] as String?,
          vehicles: vehiclesList,
          totalVisits: orderCount,
          lastVisitDate: orderCount == 0
              ? 'No visits yet'
              : '$orderCount service order${orderCount == 1 ? '' : 's'}',
        );
      }).toList();

      if (mounted) {
        setState(() {
          _customers = mapped;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  void _openCustomerIntakeModal() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AdminNewCustomerSheet(
        onAddCustomerOverride: widget.onAddCustomerOverride,
        onCustomerAdded: (newCustomer) {
          setState(() {
            _customers = [newCustomer, ..._customers];
          });
          if (widget.onAddCustomerOverride == null) {
            _loadCustomersFromDb();
          }
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Customer "${newCustomer.fullName}" saved.'),
                backgroundColor: AppColors.success,
              ),
            );
          }
        },
      ),
    );
  }

  void _openServiceOrderIntakeForCustomer(AdminCustomerEntry customer) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CustomerIntakeModal(
        initialCustomerId: customer.id,
        onIntakeCompleted: (_) => _loadCustomersFromDb(),
      ),
    );
  }

  void _openEditCustomerSheet(
    AdminCustomerEntry customer, {
    int initialTab = 0,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AdminEditCustomerSheet(
        customer: customer,
        initialTab: initialTab,
        onEditCustomerOverride: widget.onEditCustomerOverride,
        onAddVehicleOverride: widget.onAddVehicleOverride,
        onCustomerUpdated: (updated) {
          setState(() {
            _customers = _customers
                .map((c) => c.id == updated.id ? updated : c)
                .toList();
          });
          if (widget.onEditCustomerOverride == null) {
            _loadCustomersFromDb();
          }
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Customer "${updated.fullName}" updated.'),
                backgroundColor: AppColors.success,
              ),
            );
          }
        },
        onVehicleAdded: (plate) {
          setState(() {
            _customers = _customers.map((c) {
              if (c.id != customer.id) return c;
              final updatedPlates =
                  c.vehicles.contains(plate) ? c.vehicles : [...c.vehicles, plate];
              return AdminCustomerEntry(
                id: c.id,
                fullName: c.fullName,
                phoneNumber: c.phoneNumber,
                email: c.email,
                customerType: c.customerType,
                accountTier: c.accountTier,
                companyName: c.companyName,
                vehicles: updatedPlates,
                totalVisits: c.totalVisits,
                lastVisitDate: c.lastVisitDate,
              );
            }).toList();
          });
          if (widget.onAddVehicleOverride == null) {
            _loadCustomersFromDb();
          }
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Vehicle "$plate" added to ${customer.fullName}.',
                ),
                backgroundColor: AppColors.success,
              ),
            );
          }
        },
      ),
    );
  }

  List<AdminCustomerEntry> get _filteredCustomers {
    return _customers.where((c) {
      if (_filterType != null && c.customerType != _filterType) return false;
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return c.fullName.toLowerCase().contains(q) ||
          c.phoneNumber.contains(q) ||
          (c.companyName?.toLowerCase().contains(q) ?? false) ||
          c.vehicles.any((v) => v.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    final filtered = _filteredCustomers;
    final registeredCount = _customers
        .where((c) => c.customerType == CustomerType.registered)
        .length;
    final guestCount =
        _customers.where((c) => c.customerType == CustomerType.guest).length;

    return ResponsiveRoleScaffold(
      roleTitle: 'Customer Registry',
      userName: userName,
      userSubtitle: 'Workshop Director',
      showBackButton: true,
      onBack: () => context.go(RoutePaths.admin),
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      currentIndex: 1,
      onNavIndexChanged: (i) => RoleNavigation.navigate(
        context,
        RoleNavigation.adminNavItems,
        i,
        currentIndex: 1,
      ),
      navItems: RoleNavigation.adminNavItems,
      telemetryNotice: 'DISPATCH TELEMETRY ACTIVE',
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh, size: 20),
          onPressed: _loadCustomersFromDb,
          tooltip: 'Refresh Registry',
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_errorMessage != null) ...[
                  PitCard(
                    accentBorderLeft: AppColors.danger,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: AppTypography.bodySmall(
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _loadCustomersFromDb,
                          child: const Text('RETRY'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                AdminCustomerSummaryStrip(
                  totalCount: _customers.length,
                  registeredCount: registeredCount,
                  guestCount: guestCount,
                ),
                const SizedBox(height: 20),
                _buildToolbar(),
                const SizedBox(height: 12),
                _buildFilterChips(),
                const SizedBox(height: 18),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.all(40.0),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.accentRed,
                      ),
                    ),
                  )
                else if (filtered.isEmpty)
                  _buildEmptyCard(isDark)
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final customer = filtered[index];
                      return AdminCustomerRowCard(
                        customer: customer,
                        onEditCustomer: () =>
                            _openEditCustomerSheet(customer, initialTab: 0),
                        onAddVehicle: () =>
                            _openEditCustomerSheet(customer, initialTab: 1),
                        onIntakeServiceOrder: () =>
                            _openServiceOrderIntakeForCustomer(customer),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToolbar() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 500;
        final searchField = TextFormField(
          key: const Key('admin-customer-search-input'),
          onChanged: (val) => setState(() => _searchQuery = val),
          decoration: InputDecoration(
            hintText: 'Search by client name, company, phone, plate...',
            prefixIcon: const Icon(Icons.search, size: 20),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed: () => setState(() => _searchQuery = ''),
                  )
                : null,
          ),
        );

        final addBtn = ElevatedButton.icon(
          key: const Key('new-customer-button'),
          onPressed: _openCustomerIntakeModal,
          icon: const Icon(Icons.person_add, size: 18),
          label: const Text('NEW CUSTOMER'),
        );

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              searchField,
              const SizedBox(height: 10),
              addBtn,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: searchField),
            const SizedBox(width: 12),
            addBtn,
          ],
        );
      },
    );
  }

  Widget _buildFilterChips() {
    return Wrap(
      spacing: 8,
      children: [
        FilterChip(
          label: const Text('All Customers'),
          selected: _filterType == null,
          onSelected: (_) => setState(() => _filterType = null),
        ),
        FilterChip(
          label: const Text('Registered Only'),
          selected: _filterType == CustomerType.registered,
          onSelected: (_) =>
              setState(() => _filterType = CustomerType.registered),
        ),
        FilterChip(
          label: const Text('Guest Walk-ins'),
          selected: _filterType == CustomerType.guest,
          onSelected: (_) => setState(() => _filterType = CustomerType.guest),
        ),
      ],
    );
  }

  Widget _buildEmptyCard(bool isDark) {
    return PitCard(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.people_outline,
              size: 40,
              color:
                  isDark ? AppColors.textMutedDark : AppColors.textMutedLight,
            ),
            const SizedBox(height: 12),
            Text(
              _customers.isEmpty
                  ? 'No customers in the registry yet.'
                  : 'No customers match the current query.',
              style: AppTypography.bodyMedium(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
