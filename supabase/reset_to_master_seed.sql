-- ============================================================================
-- Manual Reset & Master Seed Script: reset_to_master_seed.sql
-- Purpose: Wipe all transactional data from public tables while keeping
--          auth.users, auth.identities, public.profiles, and registered
--          public.customers (profile_id IS NOT NULL), then populate all
--          non-transactional master data:
--            1. workshop_settings (branding, 11% PPN, 10% max discount)
--            2. workshop_bays (5 bays, all available)
--            3. mechanic_compensation_profiles (for existing mechanic profiles)
--            4. parts + inventory_balances + initial 'receiving' ledger
--               (prices in IDR cents = Rp * 100)
--            5. vehicles (full details for registered customers)
--
-- Prerequisites: Registered users must already exist (run seed.sql first if
--                starting from an empty auth.users table).
-- Run this in Supabase Dashboard -> SQL Editor.
-- ============================================================================

BEGIN;

-- 1. Clear all transactional & operational tables (keep users/profiles/registered customers)
TRUNCATE TABLE
  public.maintenance_reminders,
  public.notifications,
  public.notification_events,
  public.vehicle_handovers,
  public.payments,
  public.invoice_items,
  public.invoices,
  public.qc_checklist_items,
  public.qc_inspections,
  public.mechanic_payroll_adjustments,
  public.mechanic_earning_allocations,
  public.mechanic_earnings,
  public.mechanic_compensation_profiles,
  public.service_task_part_consumptions,
  public.part_requests,
  public.inventory_transactions,
  public.inventory_balances,
  public.parts,
  public.service_order_additional_findings,
  public.task_assistance_requests,
  public.mechanic_assignments,
  public.task_checklists,
  public.service_order_tasks,
  public.estimate_authorizations,
  public.estimate_items,
  public.estimates,
  public.inspection_findings,
  public.inspections,
  public.service_order_status_history,
  public.service_orders,
  public.bookings,
  public.vehicles
RESTART IDENTITY CASCADE;

-- 2. Remove walk-in/guest customers, keep registered user customer records
DELETE FROM public.customers
WHERE profile_id IS NULL;

-- 3. Workshop Settings (non-transactional singleton config)
INSERT INTO public.workshop_settings (
  id,
  tax_percent,
  max_discount_percent,
  workshop_name,
  workshop_address,
  workshop_phone,
  warranty_notes,
  footer_note,
  updated_at
) VALUES (
  1,
  11.00,
  10.00,
  'PITMATE AUTOCARE',
  'Jl. Otomotif Raya No. 88, Jakarta Selatan',
  '021-8899-7766',
  E'- Garansi 14 Hari / 500 KM *\n- Wajib membawa nota ini saat klaim\n*) Mana yg tercapai terlebih dahulu',
  '---Terima kasih atas kesetiaan dan kepercayaan Anda kepada kami---',
  NOW()
)
ON CONFLICT (id) DO UPDATE SET
  tax_percent = EXCLUDED.tax_percent,
  max_discount_percent = EXCLUDED.max_discount_percent,
  workshop_name = EXCLUDED.workshop_name,
  workshop_address = EXCLUDED.workshop_address,
  workshop_phone = EXCLUDED.workshop_phone,
  warranty_notes = EXCLUDED.warranty_notes,
  footer_note = EXCLUDED.footer_note,
  updated_at = NOW();

-- 4. Workshop Bays (5 standard bays, all available)
INSERT INTO public.workshop_bays (bay_number, name, status, current_service_order_id)
VALUES
  (1, 'Bay 01 - Quick Service', 'available', NULL),
  (2, 'Bay 02 - Diagnostic & Performance', 'available', NULL),
  (3, 'Bay 03 - Heavy Repair', 'available', NULL),
  (4, 'Bay 04 - Electrical & Electronics', 'available', NULL),
  (5, 'Bay 05 - Suspension & Brakes', 'available', NULL)
ON CONFLICT (bay_number) DO UPDATE SET
  name = EXCLUDED.name,
  status = 'available',
  current_service_order_id = NULL,
  updated_at = NOW();

-- 5. Mechanic Compensation Profiles (seed for all existing mechanic profiles)
INSERT INTO public.mechanic_compensation_profiles (
  mechanic_id,
  monthly_base_salary_cents,
  standard_incentive_percent,
  is_active
)
SELECT
  p.id,
  CASE
    WHEN p.full_name ILIKE '%Verstappen%' THEN 650000000 -- Rp 6,500,000
    ELSE 550000000                                     -- Rp 5,500,000
  END,
  CASE
    WHEN p.full_name ILIKE '%Verstappen%' THEN 12.00
    ELSE 10.00
  END,
  TRUE
FROM public.profiles p
WHERE p.role = 'mechanic'
ON CONFLICT (mechanic_id) DO UPDATE SET
  monthly_base_salary_cents = EXCLUDED.monthly_base_salary_cents,
  standard_incentive_percent = EXCLUDED.standard_incentive_percent,
  is_active = TRUE,
  updated_at = NOW();

-- 6. Master Data: Spare Parts, Inventory Balances, and Initial Stock-In Ledger
DO $$
DECLARE
  v_admin_id UUID;
  v_part_record RECORD;
BEGIN
  SELECT id INTO v_admin_id
  FROM public.profiles
  WHERE role = 'admin'
  ORDER BY created_at ASC
  LIMIT 1;

  -- Fallback to any profile if no admin exists yet
  IF v_admin_id IS NULL THEN
    SELECT id INTO v_admin_id FROM public.profiles ORDER BY created_at ASC LIMIT 1;
  END IF;

  -- Insert 12 spare parts across all 5 UI categories:
  -- lubricants, filters, brakes, fluids, ignition
  -- Monetary values in PitMate are IDR cents (Rp * 100)
  FOR v_part_record IN
    SELECT * FROM (VALUES
      ('OIL-SYN-5W30', 'Fully Synthetic Engine Oil 5W-30 (1L)', 'lubricants', 'liter', 9500000, 14500000, 12, 48),
      ('OIL-SYN-0W20', 'Fully Synthetic Eco Oil 0W-20 (1L)',   'lubricants', 'liter', 11000000, 16500000, 10, 36),
      ('OIL-ATF-WS',   'Automatic Transmission Fluid WS (1L)',  'lubricants', 'liter', 12500000, 18500000, 8,  20),
      ('FLT-OIL-TYT',  'OEM Spin-On Oil Filter',                'filters',    'pcs',   4500000,  8500000,  10, 30),
      ('FLT-AIR-STD',  'Engine Air Intake Filter Element',      'filters',    'pcs',   8500000,  15000000, 6,  18),
      ('FLT-CAB-CRB',  'Activated Carbon Cabin AC Filter',      'filters',    'pcs',   9000000,  16500000, 5,  4),  -- Low stock alert test
      ('BRK-PAD-FRT',  'Ceramic Front Brake Pad Set',           'brakes',     'set',   32000000, 48500000, 4,  12),
      ('BRK-PAD-RR',   'Ceramic Rear Brake Pad Set',            'brakes',     'set',   28000000, 42000000, 4,  10),
      ('BRK-DSC-FRT',  'Ventilated Front Brake Rotor (Pair)',   'brakes',     'pair',  65000000, 95000000, 2,  6),
      ('FLD-BRK-DOT4', 'DOT 4 High-Temp Brake Fluid (500ml)',   'fluids',     'bottle',6500000,  11000000, 6,  24),
      ('FLD-CLT-LLC',  'Long-Life Pre-Mixed Coolant (1L)',      'fluids',     'liter', 5500000,  9500000,  8,  30),
      ('IGN-SPK-IRD',  'Iridium Spark Plug (Single)',           'ignition',   'pcs',   11500000, 17500000, 8,  6)   -- Low stock alert test
    ) AS t(sku, name, category, uom, cost_cents, price_cents, min_stock, init_qty)
  LOOP
    INSERT INTO public.parts (
      sku, name, category, unit_of_measurement,
      purchase_cost_cents, selling_price_cents, minimum_stock
    ) VALUES (
      v_part_record.sku,
      v_part_record.name,
      v_part_record.category,
      v_part_record.uom,
      v_part_record.cost_cents,
      v_part_record.price_cents,
      v_part_record.min_stock
    )
    ON CONFLICT (sku) DO UPDATE SET
      name = EXCLUDED.name,
      category = EXCLUDED.category,
      unit_of_measurement = EXCLUDED.unit_of_measurement,
      purchase_cost_cents = EXCLUDED.purchase_cost_cents,
      selling_price_cents = EXCLUDED.selling_price_cents,
      minimum_stock = EXCLUDED.minimum_stock,
      updated_at = NOW();

    INSERT INTO public.inventory_balances (part_id, quantity_on_hand, quantity_reserved)
    SELECT id, v_part_record.init_qty, 0
    FROM public.parts WHERE sku = v_part_record.sku
    ON CONFLICT (part_id) DO UPDATE SET
      quantity_on_hand = EXCLUDED.quantity_on_hand,
      quantity_reserved = 0,
      updated_at = NOW();

    IF v_admin_id IS NOT NULL THEN
      INSERT INTO public.inventory_transactions (
        part_id,
        transaction_type,
        quantity_change,
        balance_after_on_hand,
        balance_after_reserved,
        unit_cost_cents,
        total_cost_cents,
        reason,
        reference_id,
        performed_by
      )
      SELECT
        id,
        'receiving',
        v_part_record.init_qty,
        v_part_record.init_qty,
        0,
        v_part_record.cost_cents,
        v_part_record.init_qty * v_part_record.cost_cents,
        'Initial master seed stock receiving',
        'SEED-MASTER-INIT',
        v_admin_id
      FROM public.parts WHERE sku = v_part_record.sku;
    END IF;
  END LOOP;
END $$;

-- 7. Master Data: Vehicles for Registered Customers (with full details)
DO $$
DECLARE
  v_axel_cust_id UUID;
  v_aston_cust_id UUID;
  v_bmw_cust_id UUID;
BEGIN
  SELECT c.id INTO v_axel_cust_id
  FROM public.customers c
  LEFT JOIN public.profiles p ON p.id = c.profile_id
  WHERE c.email = 'lexazeed@gmail.com' OR p.phone_number = '+6281234567890'
  LIMIT 1;

  SELECT c.id INTO v_aston_cust_id
  FROM public.customers c
  LEFT JOIN public.profiles p ON p.id = c.profile_id
  WHERE c.email = 'motorsport@astonmartin.com' OR p.phone_number = '+442079460001'
  LIMIT 1;

  SELECT c.id INTO v_bmw_cust_id
  FROM public.customers c
  LEFT JOIN public.profiles p ON p.id = c.profile_id
  WHERE c.email = 'motorsport@bmw-m.com' OR p.phone_number = '+498938200000'
  LIMIT 1;

  IF v_axel_cust_id IS NOT NULL THEN
    INSERT INTO public.vehicles (
      customer_id, license_plate, make, model, year,
      vin, engine_type, transmission, mileage, color, notes
    ) VALUES
      (
        v_axel_cust_id, 'B 1234 PM', 'Toyota', 'Innova Zenix Hybrid', 2024,
        'MHFAB12G0R0100234', 'M20A-FXS 2.0L Hybrid', 'e-CVT', 24500, 'Platinum White Pearl',
        'Primary family MPV. Prefers 0W-20 synthetic oil.'
      ),
      (
        v_axel_cust_id, 'B 8899 AX', 'Honda', 'Civic Type R FL5', 2023,
        'JHMFL5640PX000889', 'K20C1 2.0L VTEC Turbo', '6-Speed Manual', 11200, 'Championship White',
        'Weekend track car. Check brake pad thickness on every visit.'
      )
    ON CONFLICT (license_plate) DO UPDATE SET
      customer_id = EXCLUDED.customer_id,
      make = EXCLUDED.make,
      model = EXCLUDED.model,
      year = EXCLUDED.year,
      vin = EXCLUDED.vin,
      engine_type = EXCLUDED.engine_type,
      transmission = EXCLUDED.transmission,
      mileage = EXCLUDED.mileage,
      color = EXCLUDED.color,
      notes = EXCLUDED.notes,
      updated_at = NOW();
  END IF;

  IF v_aston_cust_id IS NOT NULL THEN
    INSERT INTO public.vehicles (
      customer_id, license_plate, make, model, year,
      vin, engine_type, transmission, mileage, color, notes
    ) VALUES
      (
        v_aston_cust_id, 'B 14 AMR', 'Aston Martin', 'Vantage F1 Edition', 2024,
        'SCFRMFAW8RGL00014', '4.0L Twin-Turbo V8', '8-Speed Automatic', 8400, 'Aston Martin Racing Green',
        'Team VIP support vehicle. Requires DOT 4 high-temp brake fluid.'
      ),
      (
        v_aston_cust_id, 'B 18 AMR', 'Aston Martin', 'DBX707', 2023,
        'SD7V80005P000018', '4.0L Twin-Turbo V8', '9-Speed Wet-Clutch Auto', 19300, 'Satin Titanium Grey',
        'Crew transport SUV. Regular 10,000 km inspection schedule.'
      )
    ON CONFLICT (license_plate) DO UPDATE SET
      customer_id = EXCLUDED.customer_id,
      make = EXCLUDED.make,
      model = EXCLUDED.model,
      year = EXCLUDED.year,
      vin = EXCLUDED.vin,
      engine_type = EXCLUDED.engine_type,
      transmission = EXCLUDED.transmission,
      mileage = EXCLUDED.mileage,
      color = EXCLUDED.color,
      notes = EXCLUDED.notes,
      updated_at = NOW();
  END IF;

  IF v_bmw_cust_id IS NOT NULL THEN
    INSERT INTO public.vehicles (
      customer_id, license_plate, make, model, year,
      vin, engine_type, transmission, mileage, color, notes
    ) VALUES
      (
        v_bmw_cust_id, 'B 300 BMW', 'BMW', 'M3 Competition G80', 2024,
        'WBS43AY010FM00300', 'S58 3.0L Twin-Turbo I6', '8-Speed M Steptronic', 15600, 'Isle of Man Green',
        'Performance fleet demo unit. Torque wheel nuts to 140 Nm.'
      )
    ON CONFLICT (license_plate) DO UPDATE SET
      customer_id = EXCLUDED.customer_id,
      make = EXCLUDED.make,
      model = EXCLUDED.model,
      year = EXCLUDED.year,
      vin = EXCLUDED.vin,
      engine_type = EXCLUDED.engine_type,
      transmission = EXCLUDED.transmission,
      mileage = EXCLUDED.mileage,
      color = EXCLUDED.color,
      notes = EXCLUDED.notes,
      updated_at = NOW();
  END IF;
END $$;

COMMIT;
