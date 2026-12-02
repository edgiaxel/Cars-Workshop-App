import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/mechanic/data/models/mechanic_compensation_model.dart';
import 'package:pitmate/features/mechanic/data/repositories/mechanic_compensation_repository.dart';
import 'package:pitmate/features/mechanic/presentation/mechanic_earnings_screen.dart';

class FakeMechanicCompensationRepository extends MechanicCompensationRepository {
  FakeMechanicCompensationRepository({
    this.profiles = const [],
    this.allocations = const [],
    this.adjustments = const [],
  });

  final List<MechanicCompensationProfile> profiles;
  final List<MechanicEarningAllocation> allocations;
  final List<MechanicPayrollAdjustment> adjustments;

  @override
  Future<List<MechanicCompensationProfile>> fetchProfiles() async => profiles;

  @override
  Future<List<MechanicEarningAllocation>> fetchAllocationsForMechanic(
    String mechanicId,
  ) async =>
      allocations;

  @override
  Future<List<MechanicPayrollAdjustment>> fetchAdjustments([
    String? mechanicId,
  ]) async =>
      adjustments;
}

void main() {
  testWidgets('MechanicEarningsScreen renders estimated monthly earnings card and ledger', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: MechanicEarningsScreen(),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(MechanicEarningsScreen), findsOneWidget);
    expect(find.text('MECHANIC COMPENSATION'), findsOneWidget);
    expect(find.text('ESTIMATED MONTHLY EARNINGS'), findsOneWidget);
    expect(find.text('BASE SALARY'), findsOneWidget);
    expect(find.text('ACCRUED INCENTIVES'), findsOneWidget);
  });

  testWidgets('handles unconfigured profile cleanly without fake saved defaults', (tester) async {
    final repo = FakeMechanicCompensationRepository(
      profiles: [
        MechanicCompensationProfile(
          mechanicId: 'mech-1',
          baseSalaryCents: 0,
          incentivePercentage: 15.0,
          updatedAt: DateTime(2026, 12, 1),
          mechanicName: 'Dani Pit',
          isConfigured: false,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: MechanicEarningsScreen(
            compensationRepository: repo,
            mechanicIdOverride: 'mech-1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('banner_profile_unconfigured')), findsOneWidget);
    expect(find.text('Not Configured'), findsOneWidget);
    expect(find.textContaining('15.0%'), findsNothing);
    expect(find.textContaining('65.0%'), findsNothing);
  });

  testWidgets('displays allocations with orderNumber, taskTitle, split role, status badge, and CurrencyFormatter on 375px mobile', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final repo = FakeMechanicCompensationRepository(
      profiles: [
        MechanicCompensationProfile(
          mechanicId: 'mech-1',
          baseSalaryCents: 500000000,
          incentivePercentage: 15.0,
          updatedAt: DateTime(2026, 12, 1),
          mechanicName: 'Dani Pit',
          isConfigured: true,
        ),
      ],
      allocations: [
        MechanicEarningAllocation(
          id: 'alloc-1',
          earningId: 'earn-1',
          mechanicId: 'mech-1',
          allocatedCents: 21000000,
          sharePercentage: 65.0,
          roleInTask: 'lead',
          createdAt: DateTime(2026, 12, 1),
          taskTitle: 'Engine Timing Chain Service',
          orderNumber: 'SO-202612-0001',
          earningStatus: 'paid',
        ),
        MechanicEarningAllocation(
          id: 'alloc-2',
          earningId: 'earn-2',
          mechanicId: 'mech-1',
          allocatedCents: 7500000,
          sharePercentage: 35.0,
          roleInTask: 'helper',
          createdAt: DateTime(2026, 12, 1),
          taskTitle: null,
          orderNumber: null,
          earningStatus: 'approved',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: MechanicEarningsScreen(
            compensationRepository: repo,
            mechanicIdOverride: 'mech-1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('banner_profile_unconfigured')), findsNothing);
    expect(find.text(CurrencyFormatter.formatIdr(500000000)), findsOneWidget);

    expect(find.text('Engine Timing Chain Service'), findsOneWidget);
    expect(find.text('SO-202612-0001 • LEAD (65%)'), findsOneWidget);
    expect(find.text('PAID'), findsOneWidget);
    expect(find.text(CurrencyFormatter.formatIdr(21000000)), findsOneWidget);

    expect(find.text('Operation'), findsOneWidget);
    expect(find.text('Service Order • HELPER (35%)'), findsOneWidget);
    expect(find.text('APPROVED'), findsOneWidget);
    expect(find.text(CurrencyFormatter.formatIdr(7500000)), findsOneWidget);
  });
}
