import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/reminders/models/maintenance_reminder.dart';
import 'package:pitmate/features/reminders/presentation/customer_reminders_screen.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

import 'widgets/admin_reminder_cards.dart';
import 'widgets/admin_reminder_dialogs.dart';

/// Admin Service Reminders Queue screen.
///
/// Data flow:
/// - Fetches reminders by status filter via [reminderRepositoryProvider].
/// - Allows processing due reminders (emitting customer notifications),
///   manually scheduling reminders via [NewReminderDialog], or generating
///   standard follow-ups from closed orders via [GenerateRemindersFromOrderDialog].
///
/// UI widgets live in [admin_reminder_cards.dart] and [admin_reminder_dialogs.dart].
class AdminRemindersScreen extends ConsumerStatefulWidget {
  const AdminRemindersScreen({super.key});

  @override
  ConsumerState<AdminRemindersScreen> createState() =>
      _AdminRemindersScreenState();
}

class _AdminRemindersScreenState extends ConsumerState<AdminRemindersScreen> {
  bool _isLoading = true;
  bool _isProcessing = false;
  String _selectedStatusFilter = 'all';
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
      final list = await repo.fetchAdminReminders(status: _selectedStatusFilter);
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

  Future<void> _processDueReminders() async {
    setState(() => _isProcessing = true);
    try {
      final repo = ref.read(reminderRepositoryProvider);
      final count = await repo.processDueReminders();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Processed due reminders: $count customer notifications emitted',
            ),
          ),
        );
      }
      _loadReminders();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Processing error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _openNewReminderDialog() async {
    final repo = ref.read(reminderRepositoryProvider);
    final created = await showDialog<MaintenanceReminder>(
      context: context,
      builder: (ctx) => NewReminderDialog(repository: repo),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Maintenance reminder "${created.title}" created.'),
          backgroundColor: AppColors.success,
        ),
      );
      await _loadReminders();
    }
  }

  Future<void> _openGenerateFromOrderDialog() async {
    final repo = ref.read(reminderRepositoryProvider);
    final count = await showDialog<int>(
      context: context,
      builder: (ctx) => GenerateRemindersFromOrderDialog(repository: repo),
    );
    if (count != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? 'Generated $count maintenance reminder(s) from service order.'
                : 'Reminders already exist for that service order.',
          ),
          backgroundColor: count > 0 ? AppColors.success : AppColors.info,
        ),
      );
      await _loadReminders();
    }
  }

  void _onNavChanged(int index) {
    RoleNavigation.navigate(
      context,
      RoleNavigation.adminNavItems,
      index,
      currentIndex: 12,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return ResponsiveRoleScaffold(
      roleTitle: 'Service Reminders Queue',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 12,
      onNavIndexChanged: _onNavChanged,
      navItems: RoleNavigation.adminNavItems,
      telemetryNotice: '${_reminders.length} QUEUED REMINDERS',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          key: const Key('refresh_admin_reminders_button'),
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh',
          onPressed: _loadReminders,
        ),
      ],
      body: Column(
        children: [
          AdminRemindersFilterBar(
            selectedFilter: _selectedStatusFilter,
            isProcessing: _isProcessing,
            onFilterChanged: (status) {
              setState(() => _selectedStatusFilter = status);
              _loadReminders();
            },
            onOpenNewReminder: _openNewReminderDialog,
            onOpenGenerateFromOrder: _openGenerateFromOrderDialog,
            onProcessDue: _processDueReminders,
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Text(
                          _errorMessage!,
                          style: AppTypography.bodyMedium(color: AppColors.danger),
                        ),
                      )
                    : _reminders.isEmpty
                        ? Center(
                            child: Text(
                              'No reminders found matching filter',
                              style: AppTypography.bodyMedium(
                                color: subtextColor,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _reminders.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) =>
                                AdminReminderCard(item: _reminders[index]),
                          ),
          ),
        ],
      ),
    );
  }
}
