import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/reminders/data/reminder_repository.dart';
import 'package:pitmate/features/reminders/models/maintenance_reminder.dart';
import 'package:pitmate/features/reminders/presentation/widgets/customer_reminder_card.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

final reminderRepositoryProvider = Provider<ReminderRepository>((ref) {
  return ReminderRepository();
});

/// Customer Maintenance Reminders screen (Route: [RoutePaths.customerReminders]).
///
/// Loads active mileage/date reminders via [ReminderRepository] and displays each
/// item using [CustomerReminderCard] with Dismiss and Book Service actions.
class CustomerRemindersScreen extends ConsumerStatefulWidget {
  const CustomerRemindersScreen({super.key});

  @override
  ConsumerState<CustomerRemindersScreen> createState() => _CustomerRemindersScreenState();
}

class _CustomerRemindersScreenState extends ConsumerState<CustomerRemindersScreen> {
  bool _isLoading = true;
  List<MaintenanceReminder> _reminders = [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadReminders();
  }

  Future<void> _loadReminders() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(reminderRepositoryProvider);
      final customerId = await repo.getCurrentCustomerId();
      final list =
          customerId != null ? await repo.fetchCustomerReminders(customerId) : <MaintenanceReminder>[];
      if (mounted) {
        setState(() {
          _reminders = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleDismiss(String reminderId) async {
    final success = await ref.read(reminderRepositoryProvider).dismissReminder(reminderId);
    if (success) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Maintenance reminder dismissed')),
        );
      }
      _loadReminders();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);
    final userName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return ResponsiveRoleScaffold(
      roleTitle: 'Maintenance Reminders',
      userName: userName,
      userSubtitle: 'Verified Customer',
      currentIndex: 6,
      onNavIndexChanged: (index) => RoleNavigation.navigate(
        context,
        RoleNavigation.customerNavItems,
        index,
        currentIndex: 6,
      ),
      navItems: RoleNavigation.customerNavItems,
      telemetryNotice: _reminders.isNotEmpty ? '${_reminders.length} ACTIVE REMINDERS' : null,
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          key: const Key('refresh_reminders_button'),
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh Reminders',
          onPressed: _loadReminders,
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? _buildErrorState(textColor, subtextColor)
              : _reminders.isEmpty
                  ? _buildEmptyState(textColor, subtextColor)
                  : RefreshIndicator(
                      onRefresh: _loadReminders,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                        itemCount: _reminders.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, index) {
                          final item = _reminders[index];
                          return CustomerReminderCard(
                            reminder: item,
                            onDismiss: () => _handleDismiss(item.id),
                          );
                        },
                      ),
                    ),
    );
  }

  Widget _buildErrorState(Color textColor, Color subtextColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: AppColors.danger),
            const SizedBox(height: 12),
            Text('Unable to load reminders', style: AppTypography.headlineSmall(color: textColor)),
            const SizedBox(height: 6),
            Text(_errorMessage!, style: AppTypography.bodySmall(color: subtextColor)),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadReminders, child: const Text('Try Again')),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(Color textColor, Color subtextColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle_outline, size: 64, color: AppColors.success),
            ),
            const SizedBox(height: 20),
            Text('All Vehicles Fully Serviced', style: AppTypography.headlineMedium(color: textColor)),
            const SizedBox(height: 8),
            Text(
              'No upcoming routine maintenance or interval alerts are pending. Proactive reminders will automatically appear based on time and mileage intervals.',
              style: AppTypography.bodyMedium(color: subtextColor),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
