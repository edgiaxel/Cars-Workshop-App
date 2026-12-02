import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pitmate/features/admin/presentation/admin_mechanic_earnings_screen.dart';
import 'package:pitmate/features/mechanic/data/models/mechanic_compensation_model.dart';
import 'package:pitmate/features/mechanic/data/repositories/mechanic_compensation_repository.dart';

class _FakeMechanicCompensationRepository
    implements MechanicCompensationRepository {
  _FakeMechanicCompensationRepository({
    required this.profiles,
    required this.allocations,
    required this.adjustments,
  });

  final List<MechanicCompensationProfile> profiles;
  final List<MechanicEarningAllocation> allocations;
  final List<MechanicPayrollAdjustment> adjustments;
  final List<String> markedPaidEarningIds = [];

  @override
  Future<List<MechanicCompensationProfile>> fetchProfiles() async =>
      List<MechanicCompensationProfile>.from(profiles);

  @override
  Future<List<MechanicEarningAllocation>> fetchAllEarningAllocations() async =>
      List<MechanicEarningAllocation>.from(allocations);

  @override
  Future<List<MechanicEarningAllocation>> fetchAllocationsForMechanic(
    String mechanicId,
  ) async =>
      allocations.where((a) => a.mechanicId == mechanicId).toList();

  @override
  Future<List<MechanicPayrollAdjustment>> fetchAdjustments([
    String? mechanicId,
  ]) async =>
      List<MechanicPayrollAdjustment>.from(adjustments);

  @override
  Future<void> markEarningPaid(String earningId) async {
    markedPaidEarningIds.add(earningId);
    for (var i = 0; i < allocations.length; i++) {
      final a = allocations[i];
      if (a.earningId == earningId) {
        allocations[i] = MechanicEarningAllocation(
          id: a.id,
          earningId: a.earningId,
          mechanicId: a.mechanicId,
          allocatedCents: a.allocatedCents,
          sharePercentage: a.sharePercentage,
          roleInTask: a.roleInTask,
          createdAt: a.createdAt,
          taskTitle: a.taskTitle,
          orderNumber: a.orderNumber,
          earningStatus: 'paid',
          mechanicName: a.mechanicName,
        );
      }
    }
  }

  @override
  Future<void> updateProfile({
    required String mechanicId,
    required int baseSalaryCents,
    required double incentivePercentage,
    required double defaultLeadSharePercentage,
  }) async {}

  @override
  Future<MechanicPayrollAdjustment> adjustCompensation({
    required String mechanicId,
    required int amountCents,
    required String type,
    required String reason,
  }) async {
    final adj = MechanicPayrollAdjustment(
      id: 'adj-new',
      mechanicId: mechanicId,
      amountCents: amountCents,
      adjustmentType: type,
      reason: reason,
      createdAt: DateTime(2026, 12, 1),
    );
    adjustments.insert(0, adj);
    return adj;
  }

  @override
  Future<Map<String, dynamic>> generateTaskIncentives({
    required String taskId,
  }) async =>
      const {};
}

void main() {
  testWidgets('AdminMechanicEarningsScreen renders telemetry cards and profile headers', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AdminMechanicEarningsScreen(),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(AdminMechanicEarningsScreen), findsOneWidget);
    expect(find.text('MECHANIC COMPENSATION'), findsOneWidget);
    expect(find.text('TOTAL BASE PAYROLL'), findsOneWidget);
    expect(find.text('NET ADJUSTMENTS'), findsOneWidget);
    expect(find.text('ACTIVE MECHANICS'), findsOneWidget);
  });

  testWidgets('shows NOT CONFIGURED vs EDIT COMP and marks accrued incentive paid', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(1280, 1024);
    addTearDown(tester.view.resetPhysicalSize);

    final repo = _FakeMechanicCompensationRepository(
      profiles: [
        MechanicCompensationProfile(
          mechanicId: 'mech-configured-1',
          mechanicName: 'Charles Leclerc',
          mechanicEmail: 'charles@pitmate.id',
          baseSalaryCents: 600000000,
          incentivePercentage: 15.0,
          defaultLeadSharePercentage: 65.0,
          isConfigured: true,
          updatedAt: DateTime(2026, 12, 1),
        ),
        MechanicCompensationProfile(
          mechanicId: 'mech-unconfigured-2',
          mechanicName: 'Sergio Perez',
          mechanicEmail: 'sergio@pitmate.id',
          baseSalaryCents: 0,
          incentivePercentage: 15.0,
          defaultLeadSharePercentage: 65.0,
          isConfigured: false,
          updatedAt: DateTime(2026, 12, 1),
        ),
      ],
      allocations: [
        MechanicEarningAllocation(
          id: 'alloc-1',
          earningId: 'earn-100',
          mechanicId: 'mech-configured-1',
          allocatedCents: 3250000,
          sharePercentage: 65.0,
          roleInTask: 'lead',
          createdAt: DateTime(2026, 12, 1),
          taskTitle: 'Front Brake Pad Replacement',
          orderNumber: 'SO-2026-0881',
          earningStatus: 'approved',
          mechanicName: 'Charles Leclerc',
        ),
      ],
      adjustments: const [],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AdminMechanicEarningsScreen(repository: repo),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('NOT CONFIGURED'), findsOneWidget);
    expect(find.text('CONFIGURE'), findsOneWidget);
    expect(find.text('EDIT COMP'), findsOneWidget);

    expect(find.text('ACCRUED & APPROVED OPERATION INCENTIVES'), findsOneWidget);
    expect(find.text('SO-2026-0881'), findsOneWidget);
    expect(find.text('Front Brake Pad Replacement'), findsOneWidget);
    expect(find.text('LEAD (65%)'), findsOneWidget);
    expect(find.text('APPROVED'), findsOneWidget);

    final payBtn = find.byKey(const Key('btn_mark_earning_paid_earn-100'));
    await tester.ensureVisible(payBtn);
    await tester.tap(payBtn);
    await tester.pumpAndSettle();

    expect(repo.markedPaidEarningIds, ['earn-100']);
    expect(find.text('PAID'), findsOneWidget);
    expect(find.byKey(const Key('btn_mark_earning_paid_earn-100')), findsNothing);
  });

  testWidgets('AdminMechanicEarningsScreen renders cleanly at 375px mobile width', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetPhysicalSize);

    final repo = _FakeMechanicCompensationRepository(
      profiles: [
        MechanicCompensationProfile(
          mechanicId: 'mech-m1',
          mechanicName: 'Sergio Perez',
          mechanicEmail: 'sergio@pitmate.id',
          baseSalaryCents: 0,
          incentivePercentage: 15.0,
          isConfigured: false,
          updatedAt: DateTime(2026, 12, 1),
        ),
      ],
      allocations: [
        MechanicEarningAllocation(
          id: 'alloc-m1',
          earningId: 'earn-m1',
          mechanicId: 'mech-m1',
          allocatedCents: 1750000,
          sharePercentage: 35.0,
          roleInTask: 'helper',
          createdAt: DateTime(2026, 12, 1),
          taskTitle: 'Suspension Geometry Alignment',
          orderNumber: 'SO-2026-0999',
          earningStatus: 'accrued',
          mechanicName: 'Sergio Perez',
        ),
      ],
      adjustments: const [],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AdminMechanicEarningsScreen(repository: repo),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('NOT CONFIGURED'), findsOneWidget);
    expect(find.byKey(const Key('btn_mark_earning_paid_earn-m1')), findsOneWidget);
  });
}
