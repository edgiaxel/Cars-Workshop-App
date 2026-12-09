-- ============================================================================
-- Full Seed Script: seed_full.sql
-- Purpose: Populates PitMate with a complete, realistic dataset for all 3 roles
--          (Admin, Mechanic, Customer) including:
--            - Auth users, profiles, registered & walk-in customers
--            - Workshop settings, 5 bays, mechanic compensation profiles
--            - 12 spare parts with stock balances & movement ledger (IDR cents = Rp * 100)
--            - Full-detail vehicles (registered + walk-in)
--            - Bookings (pending, confirmed, checked_in, cancelled)
--            - Completed & handed-over service order history (registered + walk-in)
--            - Active in-progress, estimate_pending, and inspection_pending orders
--            - Inspections, findings, estimates, tasks, checklists, part requests
--            - Mechanic earnings (paid & accrued), QC inspections, invoices, payments
--            - Vehicle handovers, notifications, and maintenance reminders
--
-- Safe to re-run in Supabase Dashboard -> SQL Editor.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- Helper to ensure auth user, identity, and profile exist
CREATE OR REPLACE FUNCTION public.create_seed_user(
  p_email TEXT,
  p_password TEXT,
  p_full_name TEXT,
  p_role public.user_role,
  p_phone TEXT DEFAULT NULL
) RETURNS UUID AS $$
DECLARE
  v_user_id UUID;
BEGIN
  SELECT id INTO v_user_id FROM auth.users WHERE email = p_email;

  IF v_user_id IS NULL THEN
    v_user_id := gen_random_uuid();

    INSERT INTO auth.users (
      id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token
    ) VALUES (
      v_user_id,
      '00000000-0000-0000-0000-000000000000',
      'authenticated',
      'authenticated',
      p_email,
      extensions.crypt(p_password, extensions.gen_salt('bf')),
      NOW(),
      '{"provider":"email","providers":["email"]}'::jsonb,
      jsonb_build_object('full_name', p_full_name, 'phone_number', p_phone, 'role', p_role::text),
      NOW(),
      NOW(),
      ''
    );

    INSERT INTO auth.identities (
      id, user_id, identity_data, provider, provider_id, created_at, updated_at
    ) VALUES (
      gen_random_uuid(),
      v_user_id,
      jsonb_build_object('sub', v_user_id::text, 'email', p_email),
      'email',
      v_user_id::text,
      NOW(),
      NOW()
    );
  ELSE
    UPDATE auth.users
    SET encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf')),
        email_confirmed_at = NOW(),
        raw_user_meta_data = jsonb_build_object('full_name', p_full_name, 'phone_number', p_phone, 'role', p_role::text)
    WHERE id = v_user_id;
  END IF;

  INSERT INTO public.profiles (id, full_name, phone_number, role)
  VALUES (v_user_id, p_full_name, p_phone, p_role)
  ON CONFLICT (id) DO UPDATE SET
    full_name = EXCLUDED.full_name,
    phone_number = EXCLUDED.phone_number,
    role = EXCLUDED.role;

  RETURN v_user_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

BEGIN;

-- 1. Reset transactional & master tables cleanly before seeding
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

DELETE FROM public.customers WHERE profile_id IS NULL;

-- 2. Workshop Settings
INSERT INTO public.workshop_settings (
  id, tax_percent, max_discount_percent,
  workshop_name, workshop_address, workshop_phone, warranty_notes, footer_note
) VALUES (
  1, 11.00, 10.00,
  'PITMATE AUTOCARE',
  'Jl. Otomotif Raya No. 88, Jakarta Selatan',
  '021-8899-7766',
  E'- Garansi 14 Hari / 500 KM *\n- Wajib membawa nota ini saat klaim\n*) Mana yg tercapai terlebih dahulu',
  '---Terima kasih atas kesetiaan dan kepercayaan Anda kepada kami---'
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

-- 3. Workshop Bays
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

-- 4. Seed Users, Customers, Vehicles, Parts & Full Working Transactions
DO $$
DECLARE
  -- Profiles
  v_admin_id UUID;
  v_verstappen_id UUID;
  v_perez_id UUID;
  v_axel_id UUID;
  v_aston_id UUID;
  v_bmw_id UUID;

  -- Customers (Registered + Walk-in)
  v_axel_cust_id UUID;
  v_aston_cust_id UUID;
  v_bmw_cust_id UUID;
  v_budi_walkin_id UUID;
  v_logistik_walkin_id UUID;

  -- Vehicles
  v_veh_innova UUID;
  v_veh_civic UUID;
  v_veh_vantage UUID;
  v_veh_dbx UUID;
  v_veh_m3 UUID;
  v_veh_budi_avanza UUID;
  v_veh_logistik_elf UUID;

  -- Parts
  v_part_oil_5w30 UUID;
  v_part_oil_0w20 UUID;
  v_part_oil_atf UUID;
  v_part_flt_oil UUID;
  v_part_flt_air UUID;
  v_part_flt_cab UUID;
  v_part_brk_frt UUID;
  v_part_brk_rr UUID;
  v_part_brk_dsc UUID;
  v_part_fld_brk UUID;
  v_part_fld_clt UUID;
  v_part_ign_spk UUID;

  -- Bookings
  v_bk_axel_hist UUID;
  v_bk_aston_active UUID;
  v_bk_axel_upcoming UUID;
  v_bk_bmw_pending UUID;
  v_bk_aston_cancelled UUID;

  -- Service Orders
  v_so_1 UUID; -- Closed (Axel)
  v_so_2 UUID; -- Closed (Walk-in PT Logistik)
  v_so_3 UUID; -- In Progress (Aston Martin, Bay 01)
  v_so_4 UUID; -- Estimate Pending (BMW, Bay 02)
  v_so_5 UUID; -- Inspection Pending (Walk-in Budi, Bay 03)

  -- Inspections
  v_insp_1 UUID;
  v_insp_2 UUID;
  v_insp_3 UUID;
  v_insp_4 UUID;
  v_insp_5 UUID;

  -- Estimates & Items
  v_est_1 UUID;
  v_est_2 UUID;
  v_est_3 UUID;
  v_est_4 UUID;
  v_est_1_item_1 UUID;
  v_est_1_item_2 UUID;
  v_est_2_item_1 UUID;
  v_est_3_item_1 UUID;
  v_est_3_item_2 UUID;
  v_est_3_item_3 UUID;

  -- Tasks
  v_t1_1 UUID;
  v_t1_2 UUID;
  v_t2_1 UUID;
  v_t3_1 UUID;
  v_t3_2 UUID;
  v_t3_3 UUID;

  -- Earnings
  v_earn_1 UUID;
  v_earn_2 UUID;

  -- QC & Invoices
  v_qc_1 UUID;
  v_qc_2 UUID;
  v_inv_1 UUID;
  v_inv_2 UUID;
BEGIN
  -- 4.1 Auth Users & Profiles
  v_admin_id      := public.create_seed_user('admin@pitmate.co', '000000', 'Toto Wolf', 'admin', '+628110000001');
  v_verstappen_id := public.create_seed_user('verstappen@pitmate.co', '000000', 'Max Verstappen', 'mechanic', '+628110000002');
  v_perez_id      := public.create_seed_user('perez@pitmate.co', '000000', 'Sergio Perez', 'mechanic', '+628110000003');
  v_axel_id       := public.create_seed_user('lexazeed@gmail.com', '000000', 'Axel Zeed', 'customer', '+6281234567890');
  v_aston_id      := public.create_seed_user('motorsport@astonmartin.com', '000000', 'Aston Martin', 'customer', '+442079460001');
  v_bmw_id        := public.create_seed_user('motorsport@bmw-m.com', '000000', 'BMW', 'customer', '+498938200000');

  -- 4.2 Mechanic Compensation Profiles
  INSERT INTO public.mechanic_compensation_profiles (mechanic_id, monthly_base_salary_cents, standard_incentive_percent, is_active)
  VALUES
    (v_verstappen_id, 650000000, 12.00, TRUE),
    (v_perez_id,      550000000, 10.00, TRUE);

  -- 4.3 Registered Customers
  INSERT INTO public.customers (profile_id, full_name, phone_number, email, customer_type, is_guest)
  VALUES (v_axel_id, 'Axel Zeed', '+6281234567890', 'lexazeed@gmail.com', 'individual', FALSE)
  ON CONFLICT (phone_number) DO UPDATE SET
    profile_id = EXCLUDED.profile_id, full_name = EXCLUDED.full_name, email = EXCLUDED.email, is_guest = FALSE
  RETURNING id INTO v_axel_cust_id;

  INSERT INTO public.customers (profile_id, full_name, phone_number, email, customer_type, company_name, is_guest)
  VALUES (v_aston_id, 'Aston Martin', '+442079460001', 'motorsport@astonmartin.com', 'company', 'Aston Martin F1 Team', FALSE)
  ON CONFLICT (phone_number) DO UPDATE SET
    profile_id = EXCLUDED.profile_id, full_name = EXCLUDED.full_name, email = EXCLUDED.email, company_name = EXCLUDED.company_name, is_guest = FALSE
  RETURNING id INTO v_aston_cust_id;

  INSERT INTO public.customers (profile_id, full_name, phone_number, email, customer_type, company_name, is_guest)
  VALUES (v_bmw_id, 'BMW', '+498938200000', 'motorsport@bmw-m.com', 'company', 'BMW M Motorsport', FALSE)
  ON CONFLICT (phone_number) DO UPDATE SET
    profile_id = EXCLUDED.profile_id, full_name = EXCLUDED.full_name, email = EXCLUDED.email, company_name = EXCLUDED.company_name, is_guest = FALSE
  RETURNING id INTO v_bmw_cust_id;

  -- 4.4 Walk-In / Guest Customers
  INSERT INTO public.customers (profile_id, full_name, phone_number, email, customer_type, is_guest)
  VALUES (NULL, 'Budi Santoso (Walk-In)', '+6281399887766', 'budi.santoso@example.com', 'individual', TRUE)
  RETURNING id INTO v_budi_walkin_id;

  INSERT INTO public.customers (profile_id, full_name, phone_number, email, customer_type, company_name, is_guest)
  VALUES (NULL, 'Hendra Wijaya', '+6281188776655', 'fleet@logistiknusantara.co.id', 'company', 'PT Logistik Nusantara', TRUE)
  RETURNING id INTO v_logistik_walkin_id;

  -- 4.5 Vehicles (Full Details)
  INSERT INTO public.vehicles (customer_id, license_plate, make, model, year, vin, engine_type, transmission, mileage, color, notes)
  VALUES (v_axel_cust_id, 'B 1234 PM', 'Toyota', 'Innova Zenix Hybrid', 2024, 'MHFAB12G0R0100234', 'M20A-FXS 2.0L Hybrid', 'e-CVT', 24500, 'Platinum White Pearl', 'Primary family MPV. Prefers 0W-20 synthetic oil.')
  RETURNING id INTO v_veh_innova;

  INSERT INTO public.vehicles (customer_id, license_plate, make, model, year, vin, engine_type, transmission, mileage, color, notes)
  VALUES (v_axel_cust_id, 'B 8899 AX', 'Honda', 'Civic Type R FL5', 2023, 'JHMFL5640PX000889', 'K20C1 2.0L VTEC Turbo', '6-Speed Manual', 11200, 'Championship White', 'Weekend track car. Check brake pad thickness on every visit.')
  RETURNING id INTO v_veh_civic;

  INSERT INTO public.vehicles (customer_id, license_plate, make, model, year, vin, engine_type, transmission, mileage, color, notes)
  VALUES (v_aston_cust_id, 'B 14 AMR', 'Aston Martin', 'Vantage F1 Edition', 2024, 'SCFRMFAW8RGL00014', '4.0L Twin-Turbo V8', '8-Speed Automatic', 8400, 'Aston Martin Racing Green', 'Team VIP support vehicle. Requires DOT 4 high-temp brake fluid.')
  RETURNING id INTO v_veh_vantage;

  INSERT INTO public.vehicles (customer_id, license_plate, make, model, year, vin, engine_type, transmission, mileage, color, notes)
  VALUES (v_aston_cust_id, 'B 18 AMR', 'Aston Martin', 'DBX707', 2023, 'SD7V80005P000018', '4.0L Twin-Turbo V8', '9-Speed Wet-Clutch Auto', 19300, 'Satin Titanium Grey', 'Crew transport SUV. Regular 10,000 km inspection schedule.')
  RETURNING id INTO v_veh_dbx;

  INSERT INTO public.vehicles (customer_id, license_plate, make, model, year, vin, engine_type, transmission, mileage, color, notes)
  VALUES (v_bmw_cust_id, 'B 300 BMW', 'BMW', 'M3 Competition G80', 2024, 'WBS43AY010FM00300', 'S58 3.0L Twin-Turbo I6', '8-Speed M Steptronic', 15600, 'Isle of Man Green', 'Performance fleet demo unit. Torque wheel nuts to 140 Nm.')
  RETURNING id INTO v_veh_m3;

  INSERT INTO public.vehicles (customer_id, license_plate, make, model, year, vin, engine_type, transmission, mileage, color, notes)
  VALUES (v_budi_walkin_id, 'B 2468 KLM', 'Toyota', 'Avanza Veloz', 2022, 'MHKAA1BA0N0024680', '2NR-VE 1.5L', 'CVT', 46200, 'Metallic Black', 'Walk-in customer. Reported front suspension knocking.')
  RETURNING id INTO v_veh_budi_avanza;

  INSERT INTO public.vehicles (customer_id, license_plate, make, model, year, vin, engine_type, transmission, mileage, color, notes)
  VALUES (v_logistik_walkin_id, 'B 9102 TDA', 'Isuzu', 'Traga Box', 2021, 'MHCNMR71H10009102', '4JA1-L 2.5L Diesel', '5-Speed Manual', 89500, 'Arc White', 'Commercial delivery fleet. Priority turnaround.')
  RETURNING id INTO v_veh_logistik_elf;

  -- 4.6 Spare Parts & Initial Balances
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('OIL-SYN-5W30', 'Fully Synthetic Engine Oil 5W-30 (1L)', 'lubricants', 'liter', 9500000, 14500000, 12) RETURNING id INTO v_part_oil_5w30;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('OIL-SYN-0W20', 'Fully Synthetic Eco Oil 0W-20 (1L)', 'lubricants', 'liter', 11000000, 16500000, 10) RETURNING id INTO v_part_oil_0w20;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('OIL-ATF-WS', 'Automatic Transmission Fluid WS (1L)', 'lubricants', 'liter', 12500000, 18500000, 8) RETURNING id INTO v_part_oil_atf;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('FLT-OIL-TYT', 'OEM Spin-On Oil Filter', 'filters', 'pcs', 4500000, 8500000, 10) RETURNING id INTO v_part_flt_oil;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('FLT-AIR-STD', 'Engine Air Intake Filter Element', 'filters', 'pcs', 8500000, 15000000, 6) RETURNING id INTO v_part_flt_air;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('FLT-CAB-CRB', 'Activated Carbon Cabin AC Filter', 'filters', 'pcs', 9000000, 16500000, 5) RETURNING id INTO v_part_flt_cab;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('BRK-PAD-FRT', 'Ceramic Front Brake Pad Set', 'brakes', 'set', 32000000, 48500000, 4) RETURNING id INTO v_part_brk_frt;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('BRK-PAD-RR', 'Ceramic Rear Brake Pad Set', 'brakes', 'set', 28000000, 42000000, 4) RETURNING id INTO v_part_brk_rr;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('BRK-DSC-FRT', 'Ventilated Front Brake Rotor (Pair)', 'brakes', 'pair', 65000000, 95000000, 2) RETURNING id INTO v_part_brk_dsc;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('FLD-BRK-DOT4', 'DOT 4 High-Temp Brake Fluid (500ml)', 'fluids', 'bottle', 6500000, 11000000, 6) RETURNING id INTO v_part_fld_brk;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('FLD-CLT-LLC', 'Long-Life Pre-Mixed Coolant (1L)', 'fluids', 'liter', 5500000, 9500000, 8) RETURNING id INTO v_part_fld_clt;
  INSERT INTO public.parts (sku, name, category, unit_of_measurement, purchase_cost_cents, selling_price_cents, minimum_stock)
  VALUES ('IGN-SPK-IRD', 'Iridium Spark Plug (Single)', 'ignition', 'pcs', 11500000, 17500000, 8) RETURNING id INTO v_part_ign_spk;

  -- Balances reflect initial stock minus completed consumptions, plus active reservation on BRK-PAD-FRT (1 set)
  INSERT INTO public.inventory_balances (part_id, quantity_on_hand, quantity_reserved) VALUES
    (v_part_oil_5w30, 44, 0),
    (v_part_oil_0w20, 32, 0),
    (v_part_oil_atf,  20, 0),
    (v_part_flt_oil,  28, 0),
    (v_part_flt_air,  18, 0),
    (v_part_flt_cab,  4,  0), -- Low stock
    (v_part_brk_frt,  12, 1), -- 1 reserved for SO-202612-0003 (11 available)
    (v_part_brk_rr,   10, 0),
    (v_part_brk_dsc,  6,  0),
    (v_part_fld_brk,  24, 0),
    (v_part_fld_clt,  30, 0),
    (v_part_ign_spk,  6,  0); -- Low stock

  -- Initial Receiving Ledger
  INSERT INTO public.inventory_transactions (part_id, transaction_type, quantity_change, balance_after_on_hand, balance_after_reserved, unit_cost_cents, total_cost_cents, reason, reference_id, performed_by, created_at)
  SELECT id, 'receiving',
    CASE sku
      WHEN 'OIL-SYN-5W30' THEN 48 WHEN 'OIL-SYN-0W20' THEN 36 WHEN 'OIL-ATF-WS' THEN 20
      WHEN 'FLT-OIL-TYT' THEN 30  WHEN 'FLT-AIR-STD' THEN 18  WHEN 'FLT-CAB-CRB' THEN 4
      WHEN 'BRK-PAD-FRT' THEN 12  WHEN 'BRK-PAD-RR' THEN 10   WHEN 'BRK-DSC-FRT' THEN 6
      WHEN 'FLD-BRK-DOT4' THEN 24 WHEN 'FLD-CLT-LLC' THEN 30  WHEN 'IGN-SPK-IRD' THEN 6
    END,
    CASE sku
      WHEN 'OIL-SYN-5W30' THEN 48 WHEN 'OIL-SYN-0W20' THEN 36 WHEN 'OIL-ATF-WS' THEN 20
      WHEN 'FLT-OIL-TYT' THEN 30  WHEN 'FLT-AIR-STD' THEN 18  WHEN 'FLT-CAB-CRB' THEN 4
      WHEN 'BRK-PAD-FRT' THEN 12  WHEN 'BRK-PAD-RR' THEN 10   WHEN 'BRK-DSC-FRT' THEN 6
      WHEN 'FLD-BRK-DOT4' THEN 24 WHEN 'FLD-CLT-LLC' THEN 30  WHEN 'IGN-SPK-IRD' THEN 6
    END,
    0, purchase_cost_cents,
    purchase_cost_cents * CASE sku
      WHEN 'OIL-SYN-5W30' THEN 48 WHEN 'OIL-SYN-0W20' THEN 36 WHEN 'OIL-ATF-WS' THEN 20
      WHEN 'FLT-OIL-TYT' THEN 30  WHEN 'FLT-AIR-STD' THEN 18  WHEN 'FLT-CAB-CRB' THEN 4
      WHEN 'BRK-PAD-FRT' THEN 12  WHEN 'BRK-PAD-RR' THEN 10   WHEN 'BRK-DSC-FRT' THEN 6
      WHEN 'FLD-BRK-DOT4' THEN 24 WHEN 'FLD-CLT-LLC' THEN 30  WHEN 'IGN-SPK-IRD' THEN 6
    END,
    'Initial workshop warehouse receiving', 'PO-202612-001', v_admin_id, NOW() - INTERVAL '10 days'
  FROM public.parts;

  -- 4.7 Bookings (Checked-In, Upcoming Confirmed, Upcoming Pending, Cancelled)
  INSERT INTO public.bookings (customer_id, vehicle_id, booking_date, time_slot, service_type, customer_notes, admin_notes, status, created_at)
  VALUES (v_axel_cust_id, v_veh_innova, (CURRENT_DATE - INTERVAL '3 days')::date, '09:00 - 10:00', 'Periodic 20,000 KM Service', 'Please use 0W-20 synthetic oil and check AC filter.', 'Checked in on time.', 'checked_in', NOW() - INTERVAL '4 days')
  RETURNING id INTO v_bk_axel_hist;

  INSERT INTO public.bookings (customer_id, vehicle_id, booking_date, time_slot, service_type, customer_notes, admin_notes, status, created_at)
  VALUES (v_aston_cust_id, v_veh_vantage, CURRENT_DATE, '09:00 - 10:00', 'Brake & Oil Performance Service', 'Squeaking front brakes under heavy braking.', 'Assigned to Bay 01.', 'checked_in', NOW() - INTERVAL '1 day')
  RETURNING id INTO v_bk_aston_active;

  INSERT INTO public.bookings (customer_id, vehicle_id, booking_date, time_slot, service_type, customer_notes, admin_notes, status, created_at)
  VALUES (v_axel_cust_id, v_veh_civic, (CURRENT_DATE + INTERVAL '2 days')::date, '10:30 - 11:30', 'Pre-Trackday Inspection', 'Full fluid & torque check before Sentul session.', 'Bay 02 reserved.', 'confirmed', NOW() - INTERVAL '6 hours')
  RETURNING id INTO v_bk_axel_upcoming;

  INSERT INTO public.bookings (customer_id, vehicle_id, booking_date, time_slot, service_type, customer_notes, status, created_at)
  VALUES (v_bmw_cust_id, v_veh_m3, (CURRENT_DATE + INTERVAL '4 days')::date, '13:30 - 14:30', '15,000 KM General Checkup', 'Routine checkup and diagnostic scan.', 'pending', NOW() - INTERVAL '2 hours')
  RETURNING id INTO v_bk_bmw_pending;

  INSERT INTO public.bookings (customer_id, vehicle_id, booking_date, time_slot, service_type, customer_notes, admin_notes, status, created_at)
  VALUES (v_aston_cust_id, v_veh_dbx, (CURRENT_DATE - INTERVAL '1 day')::date, '15:00 - 16:00', 'AC & Cabin Filter Service', 'Rescheduling to next week.', 'Customer cancelled due to team travel.', 'cancelled', NOW() - INTERVAL '2 days')
  RETURNING id INTO v_bk_aston_cancelled;

  -- =========================================================================
  -- 4.8 SERVICE ORDER 1: Closed & Handed Over (Axel Zeed - Innova Zenix)
  -- =========================================================================
  INSERT INTO public.service_orders (order_number, customer_id, vehicle_id, booking_id, intake_type, odometer, customer_complaint, fuel_level, initial_notes, status, assigned_bay, created_at, updated_at)
  VALUES ('SO-202612-0001', v_axel_cust_id, v_veh_innova, v_bk_axel_hist, 'booking', 24500, 'Routine 20,000 KM periodic maintenance and AC smell check.', '3/4', 'No exterior scratches at intake.', 'closed', NULL, NOW() - INTERVAL '3 days', NOW() - INTERVAL '2 days')
  RETURNING id INTO v_so_1;

  INSERT INTO public.service_order_status_history (service_order_id, from_status, to_status, changed_by, notes, created_at) VALUES
    (v_so_1, NULL, 'inspection_pending', v_admin_id, 'Booking checked in', NOW() - INTERVAL '3 days'),
    (v_so_1, 'inspection_pending', 'inspection_completed', v_verstappen_id, 'Inspection completed', NOW() - INTERVAL '3 days' + INTERVAL '45 minutes'),
    (v_so_1, 'inspection_completed', 'estimate_approved', v_axel_id, 'Customer approved estimate', NOW() - INTERVAL '3 days' + INTERVAL '1 hour'),
    (v_so_1, 'estimate_approved', 'in_progress', v_admin_id, 'Dispatched to Bay 01', NOW() - INTERVAL '3 days' + INTERVAL '1 hour 15 minutes'),
    (v_so_1, 'in_progress', 'qc_pending', v_verstappen_id, 'All tasks completed', NOW() - INTERVAL '2 days' - INTERVAL '3 hours'),
    (v_so_1, 'qc_pending', 'completed', v_admin_id, 'QC passed', NOW() - INTERVAL '2 days' - INTERVAL '2 hours'),
    (v_so_1, 'completed', 'closed', v_admin_id, 'Paid and handed over to customer', NOW() - INTERVAL '2 days');

  INSERT INTO public.inspections (service_order_id, mechanic_id, status, summary, started_at, completed_at, reviewed_by, reviewed_at)
  VALUES (v_so_1, v_verstappen_id, 'reviewed', 'Engine oil dark; oil filter due for replacement. Brakes and tires in good condition.', NOW() - INTERVAL '3 days' + INTERVAL '10 minutes', NOW() - INTERVAL '3 days' + INTERVAL '45 minutes', v_admin_id, NOW() - INTERVAL '3 days' + INTERVAL '50 minutes')
  RETURNING id INTO v_insp_1;

  INSERT INTO public.inspection_findings (inspection_id, category, item_name, condition, severity, notes, recommended_action) VALUES
    (v_insp_1, 'Engine & Fluids', 'Engine Oil & Filter', 'fair', 'medium', 'Oil viscosity degraded at 24,500 km.', 'Replace 4L 0W-20 oil and OEM oil filter'),
    (v_insp_1, 'Brakes', 'Front & Rear Brake Pads', 'good', 'low', '75% pad thickness remaining.', 'Monitor on next visit');

  INSERT INTO public.estimates (service_order_id, inspection_id, revision_number, status, subtotal_cents, tax_percent, tax_cents, discount_cents, total_cents, notes, created_by)
  VALUES (v_so_1, v_insp_1, 1, 'approved', 114500000, 11.00, 12595000, 0, 127095000, '20,000 KM Periodic Service Package', v_admin_id)
  RETURNING id INTO v_est_1;

  INSERT INTO public.estimate_items (estimate_id, item_type, description, quantity, unit_price_cents, total_price_cents, is_optional, authorization_status)
  VALUES (v_est_1, 'labor', 'Periodic 20,000 KM Engine & Chassis Service', 1, 25000000, 25000000, FALSE, 'approved') RETURNING id INTO v_est_1_item_1;
  INSERT INTO public.estimate_items (estimate_id, item_type, description, quantity, unit_price_cents, total_price_cents, is_optional, authorization_status)
  VALUES (v_est_1, 'labor', 'AC Evaporator & Cabin Inspection', 1, 15000000, 15000000, FALSE, 'approved') RETURNING id INTO v_est_1_item_2;
  INSERT INTO public.estimate_items (estimate_id, item_type, description, quantity, unit_price_cents, total_price_cents, is_optional, authorization_status)
  VALUES
    (v_est_1, 'part', 'Fully Synthetic Eco Oil 0W-20 (1L)', 4, 16500000, 66000000, FALSE, 'approved'),
    (v_est_1, 'part', 'OEM Spin-On Oil Filter', 1, 8500000, 8500000, FALSE, 'approved');

  INSERT INTO public.estimate_authorizations (estimate_id, authorized_by, status, notes, authorized_at)
  VALUES (v_est_1, v_axel_id, 'approved', 'Approved via customer app', NOW() - INTERVAL '3 days' + INTERVAL '1 hour');

  INSERT INTO public.service_order_tasks (service_order_id, estimate_item_id, title, description, estimated_duration_minutes, actual_duration_minutes, priority, status, sequence_order, assigned_mechanic_id, started_at, completed_at)
  VALUES (v_so_1, v_est_1_item_1, 'Engine Oil & Filter Replacement', 'Drain old oil, replace spin-on filter, refill 4L 0W-20.', 45, 40, 'medium', 'completed', 1, v_verstappen_id, NOW() - INTERVAL '3 days' + INTERVAL '1 hour 20 minutes', NOW() - INTERVAL '2 days' - INTERVAL '4 hours')
  RETURNING id INTO v_t1_1;

  INSERT INTO public.service_order_tasks (service_order_id, estimate_item_id, title, description, estimated_duration_minutes, actual_duration_minutes, priority, status, sequence_order, assigned_mechanic_id, started_at, completed_at)
  VALUES (v_so_1, v_est_1_item_2, 'AC Cooling & Cabin Check', 'Inspect AC vent temperature and blower airflow.', 30, 25, 'low', 'completed', 2, v_perez_id, NOW() - INTERVAL '2 days' - INTERVAL '4 hours', NOW() - INTERVAL '2 days' - INTERVAL '3 hours')
  RETURNING id INTO v_t1_2;

  INSERT INTO public.task_checklists (task_id, item_description, is_completed, completed_at, completed_by) VALUES
    (v_t1_1, 'Drain old engine oil and replace drain plug washer', TRUE, NOW() - INTERVAL '2 days' - INTERVAL '4 hours', v_verstappen_id),
    (v_t1_1, 'Install OEM oil filter & refill 4L 0W-20', TRUE, NOW() - INTERVAL '2 days' - INTERVAL '4 hours', v_verstappen_id),
    (v_t1_2, 'Measure cabin vent temperature (6.5°C OK)', TRUE, NOW() - INTERVAL '2 days' - INTERVAL '3 hours', v_perez_id);

  INSERT INTO public.mechanic_assignments (service_order_id, task_id, mechanic_id, is_lead, role_description) VALUES
    (v_so_1, v_t1_1, v_verstappen_id, TRUE, 'Lead Mechanic'),
    (v_so_1, v_t1_2, v_perez_id, FALSE, 'Helper Mechanic');

  INSERT INTO public.part_requests (service_order_id, task_id, part_id, requested_by, quantity_requested, quantity_fulfilled, status, notes) VALUES
    (v_so_1, v_t1_1, v_part_oil_0w20, v_verstappen_id, 4, 4, 'fulfilled', 'Issued for 20k service'),
    (v_so_1, v_t1_1, v_part_flt_oil,  v_verstappen_id, 1, 1, 'fulfilled', 'Issued for 20k service');

  INSERT INTO public.service_task_part_consumptions (service_order_id, task_id, part_id, quantity_issued, quantity_consumed, quantity_returned, unit_cost_cents, total_cost_cents, recorded_by) VALUES
    (v_so_1, v_t1_1, v_part_oil_0w20, 4, 4, 0, 11000000, 44000000, v_verstappen_id),
    (v_so_1, v_t1_1, v_part_flt_oil,  1, 1, 0, 4500000,  4500000,  v_verstappen_id);

  INSERT INTO public.inventory_transactions (part_id, transaction_type, quantity_change, balance_after_on_hand, balance_after_reserved, unit_cost_cents, total_cost_cents, reason, reference_id, performed_by, created_at) VALUES
    (v_part_oil_0w20, 'consumption', -4, 32, 0, 11000000, 44000000, 'Consumed on SO-202612-0001', v_t1_1::text, v_verstappen_id, NOW() - INTERVAL '2 days' - INTERVAL '4 hours'),
    (v_part_flt_oil,  'consumption', -1, 29, 0, 4500000,  4500000,  'Consumed on SO-202612-0001', v_t1_1::text, v_verstappen_id, NOW() - INTERVAL '2 days' - INTERVAL '4 hours');

  INSERT INTO public.mechanic_earnings (service_order_id, task_id, total_eligible_labor_cents, total_incentive_pool_cents, status)
  VALUES (v_so_1, v_t1_1, 40000000, 4800000, 'paid') RETURNING id INTO v_earn_1;

  INSERT INTO public.mechanic_earning_allocations (earning_id, mechanic_id, split_percentage, allocated_cents) VALUES
    (v_earn_1, v_verstappen_id, 70.00, 3360000),
    (v_earn_1, v_perez_id,      30.00, 1440000);

  INSERT INTO public.qc_inspections (service_order_id, inspector_id, status, notes, completed_at)
  VALUES (v_so_1, v_admin_id, 'passed', 'All 5 QC checks passed cleanly.', NOW() - INTERVAL '2 days' - INTERVAL '2 hours')
  RETURNING id INTO v_qc_1;

  INSERT INTO public.qc_checklist_items (qc_inspection_id, category, item_name, is_passed, checked_at) VALUES
    (v_qc_1, 'Mechanical', 'Braking system test & pedal firmness', TRUE, NOW() - INTERVAL '2 days' - INTERVAL '2 hours'),
    (v_qc_1, 'Fluids', 'Engine oil, coolant & brake fluid levels', TRUE, NOW() - INTERVAL '2 days' - INTERVAL '2 hours'),
    (v_qc_1, 'Electrical', 'Headlights, indicators & battery terminals', TRUE, NOW() - INTERVAL '2 days' - INTERVAL '2 hours'),
    (v_qc_1, 'Safety', 'Torque spec verification on wheel nuts', TRUE, NOW() - INTERVAL '2 days' - INTERVAL '2 hours'),
    (v_qc_1, 'Cosmetics', 'Vehicle clean, floor mats & protective film removed', TRUE, NOW() - INTERVAL '2 days' - INTERVAL '2 hours');

  INSERT INTO public.invoices (invoice_number, service_order_id, customer_id, status, subtotal_labor_cents, subtotal_parts_cents, tax_percent, tax_amount_cents, discount_cents, total_amount_cents, amount_paid_cents, finalized_at, finalized_by, notes)
  VALUES ('INV-202612-0001', v_so_1, v_axel_cust_id, 'paid', 40000000, 74500000, 11.00, 12595000, 0, 127095000, 127095000, NOW() - INTERVAL '2 days', v_admin_id, 'Paid in full via QRIS.')
  RETURNING id INTO v_inv_1;

  INSERT INTO public.invoice_items (invoice_id, item_type, description, quantity, unit_price_cents, total_price_cents, part_id, task_id) VALUES
    (v_inv_1, 'labor', 'Periodic 20,000 KM Engine & Chassis Service', 1, 25000000, 25000000, NULL, v_t1_1),
    (v_inv_1, 'labor', 'AC Evaporator & Cabin Inspection', 1, 15000000, 15000000, NULL, v_t1_2),
    (v_inv_1, 'part',  'Fully Synthetic Eco Oil 0W-20 (1L)', 4, 16500000, 66000000, v_part_oil_0w20, v_t1_1),
    (v_inv_1, 'part',  'OEM Spin-On Oil Filter', 1, 8500000, 8500000, v_part_flt_oil, v_t1_1);

  INSERT INTO public.payments (payment_number, invoice_id, amount_cents, payment_method, payment_status, reference_number, notes, recorded_by, created_at)
  VALUES ('PAY-202612-0001', v_inv_1, 127095000, 'qris', 'completed', 'QRIS-20261202-001', 'Settled via QRIS counter.', v_admin_id, NOW() - INTERVAL '2 days');

  INSERT INTO public.vehicle_handovers (service_order_id, customer_id, responsible_admin_id, handover_timestamp, customer_confirmed, notes)
  VALUES (v_so_1, v_axel_cust_id, v_admin_id, NOW() - INTERVAL '2 days', TRUE, 'Keys and printed invoice handed to Axel Zeed.');

  -- =========================================================================
  -- 4.9 SERVICE ORDER 2: Closed & Handed Over (Walk-In PT Logistik)
  -- =========================================================================
  INSERT INTO public.service_orders (order_number, customer_id, vehicle_id, intake_type, odometer, customer_complaint, fuel_level, initial_notes, status, assigned_bay, created_at, updated_at)
  VALUES ('SO-202612-0002', v_logistik_walkin_id, v_veh_logistik_elf, 'walk_in', 89500, 'Diesel oil change and routine fleet safety check.', '1/2', 'Walk-in corporate driver.', 'closed', NULL, NOW() - INTERVAL '1 day', NOW() - INTERVAL '18 hours')
  RETURNING id INTO v_so_2;

  INSERT INTO public.inspections (service_order_id, mechanic_id, status, summary, started_at, completed_at, reviewed_by, reviewed_at)
  VALUES (v_so_2, v_perez_id, 'reviewed', 'Diesel engine oil due; filter replaced.', NOW() - INTERVAL '23 hours', NOW() - INTERVAL '22 hours', v_admin_id, NOW() - INTERVAL '21 hours')
  RETURNING id INTO v_insp_2;

  INSERT INTO public.estimates (service_order_id, inspection_id, revision_number, status, subtotal_cents, tax_percent, tax_cents, discount_cents, total_cents, notes, created_by)
  VALUES (v_so_2, v_insp_2, 1, 'approved', 101500000, 11.00, 11165000, 0, 112665000, 'Fleet Diesel Oil & Filter Service', v_admin_id)
  RETURNING id INTO v_est_2;

  INSERT INTO public.estimate_items (estimate_id, item_type, description, quantity, unit_price_cents, total_price_cents, is_optional, authorization_status)
  VALUES (v_est_2, 'labor', 'Commercial Diesel Oil & Chassis Lubrication', 1, 35000000, 35000000, FALSE, 'approved') RETURNING id INTO v_est_2_item_1;
  INSERT INTO public.estimate_items (estimate_id, item_type, description, quantity, unit_price_cents, total_price_cents, is_optional, authorization_status)
  VALUES
    (v_est_2, 'part', 'Fully Synthetic Engine Oil 5W-30 (1L)', 4, 14500000, 58000000, FALSE, 'approved'),
    (v_est_2, 'part', 'OEM Spin-On Oil Filter', 1, 8500000, 8500000, FALSE, 'approved');

  INSERT INTO public.service_order_tasks (service_order_id, estimate_item_id, title, description, estimated_duration_minutes, actual_duration_minutes, priority, status, sequence_order, assigned_mechanic_id, started_at, completed_at)
  VALUES (v_so_2, v_est_2_item_1, 'Diesel Oil Change & Chassis Lube', 'Drain oil, replace filter, grease chassis joints.', 60, 50, 'high', 'completed', 1, v_perez_id, NOW() - INTERVAL '21 hours', NOW() - INTERVAL '20 hours')
  RETURNING id INTO v_t2_1;

  INSERT INTO public.mechanic_assignments (service_order_id, task_id, mechanic_id, is_lead, role_description)
  VALUES (v_so_2, v_t2_1, v_perez_id, TRUE, 'Lead Mechanic');

  INSERT INTO public.service_task_part_consumptions (service_order_id, task_id, part_id, quantity_issued, quantity_consumed, quantity_returned, unit_cost_cents, total_cost_cents, recorded_by) VALUES
    (v_so_2, v_t2_1, v_part_oil_5w30, 4, 4, 0, 9500000, 38000000, v_perez_id),
    (v_so_2, v_t2_1, v_part_flt_oil,  1, 1, 0, 4500000, 4500000,  v_perez_id);

  INSERT INTO public.inventory_transactions (part_id, transaction_type, quantity_change, balance_after_on_hand, balance_after_reserved, unit_cost_cents, total_cost_cents, reason, reference_id, performed_by, created_at) VALUES
    (v_part_oil_5w30, 'consumption', -4, 44, 0, 9500000, 38000000, 'Consumed on SO-202612-0002', v_t2_1::text, v_perez_id, NOW() - INTERVAL '20 hours'),
    (v_part_flt_oil,  'consumption', -1, 28, 0, 4500000, 4500000,  'Consumed on SO-202612-0002', v_t2_1::text, v_perez_id, NOW() - INTERVAL '20 hours');

  -- Accrued earning (unpaid) so Admin can test Compensation -> MARK PAID
  INSERT INTO public.mechanic_earnings (service_order_id, task_id, total_eligible_labor_cents, total_incentive_pool_cents, status)
  VALUES (v_so_2, v_t2_1, 35000000, 3500000, 'accrued') RETURNING id INTO v_earn_2;
  INSERT INTO public.mechanic_earning_allocations (earning_id, mechanic_id, split_percentage, allocated_cents)
  VALUES (v_earn_2, v_perez_id, 100.00, 3500000);

  INSERT INTO public.qc_inspections (service_order_id, inspector_id, status, notes, completed_at)
  VALUES (v_so_2, v_admin_id, 'passed', 'Fleet unit cleared for delivery.', NOW() - INTERVAL '19 hours')
  RETURNING id INTO v_qc_2;

  INSERT INTO public.qc_checklist_items (qc_inspection_id, category, item_name, is_passed, checked_at) VALUES
    (v_qc_2, 'Mechanical', 'Braking system test & pedal firmness', TRUE, NOW() - INTERVAL '19 hours'),
    (v_qc_2, 'Fluids', 'Engine oil, coolant & brake fluid levels', TRUE, NOW() - INTERVAL '19 hours'),
    (v_qc_2, 'Electrical', 'Headlights, indicators & battery terminals', TRUE, NOW() - INTERVAL '19 hours'),
    (v_qc_2, 'Safety', 'Torque spec verification on wheel nuts', TRUE, NOW() - INTERVAL '19 hours'),
    (v_qc_2, 'Cosmetics', 'Vehicle clean, floor mats & protective film removed', TRUE, NOW() - INTERVAL '19 hours');

  INSERT INTO public.invoices (invoice_number, service_order_id, customer_id, status, subtotal_labor_cents, subtotal_parts_cents, tax_percent, tax_amount_cents, discount_cents, total_amount_cents, amount_paid_cents, finalized_at, finalized_by, notes)
  VALUES ('INV-202612-0002', v_so_2, v_logistik_walkin_id, 'paid', 35000000, 66500000, 11.00, 11165000, 0, 112665000, 112665000, NOW() - INTERVAL '18 hours', v_admin_id, 'Cash settled by fleet driver.')
  RETURNING id INTO v_inv_2;

  INSERT INTO public.invoice_items (invoice_id, item_type, description, quantity, unit_price_cents, total_price_cents, part_id, task_id) VALUES
    (v_inv_2, 'labor', 'Commercial Diesel Oil & Chassis Lubrication', 1, 35000000, 35000000, NULL, v_t2_1),
    (v_inv_2, 'part',  'Fully Synthetic Engine Oil 5W-30 (1L)', 4, 14500000, 58000000, v_part_oil_5w30, v_t2_1),
    (v_inv_2, 'part',  'OEM Spin-On Oil Filter', 1, 8500000, 8500000, v_part_flt_oil, v_t2_1);

  INSERT INTO public.payments (payment_number, invoice_id, amount_cents, payment_method, payment_status, cash_tendered_cents, change_given_cents, notes, recorded_by, created_at)
  VALUES ('PAY-202612-0002', v_inv_2, 112665000, 'cash', 'completed', 115000000, 2335000, 'Cash tendered Rp 1,150,000.', v_admin_id, NOW() - INTERVAL '18 hours');

  INSERT INTO public.vehicle_handovers (service_order_id, customer_id, responsible_admin_id, handover_timestamp, customer_confirmed, notes)
  VALUES (v_so_2, v_logistik_walkin_id, v_admin_id, NOW() - INTERVAL '18 hours', TRUE, 'Signed by fleet driver.');

  -- =========================================================================
  -- 4.10 SERVICE ORDER 3: Active In-Progress on Bay 01 (Aston Martin Vantage)
  -- =========================================================================
  INSERT INTO public.service_orders (order_number, customer_id, vehicle_id, booking_id, intake_type, odometer, customer_complaint, fuel_level, initial_notes, status, assigned_bay, created_at)
  VALUES ('SO-202612-0003', v_aston_cust_id, v_veh_vantage, v_bk_aston_active, 'booking', 8400, 'Front brake squeal under heavy braking + oil check.', 'Full', 'VIP team vehicle.', 'in_progress', 'Bay 01 - Quick Service', NOW() - INTERVAL '3 hours')
  RETURNING id INTO v_so_3;

  UPDATE public.workshop_bays SET status = 'occupied', current_service_order_id = v_so_3 WHERE bay_number = 1;

  INSERT INTO public.inspections (service_order_id, mechanic_id, status, summary, started_at, completed_at, reviewed_by, reviewed_at)
  VALUES (v_so_3, v_verstappen_id, 'reviewed', 'Front brake pads worn to 2mm. Brake fluid moisture at 3%.', NOW() - INTERVAL '2 hours 45 minutes', NOW() - INTERVAL '2 hours 15 minutes', v_admin_id, NOW() - INTERVAL '2 hours')
  RETURNING id INTO v_insp_3;

  INSERT INTO public.inspection_findings (inspection_id, category, item_name, condition, severity, notes, recommended_action) VALUES
    (v_insp_3, 'Brakes', 'Front Brake Pads', 'critical', 'urgent', 'Pad thickness 2mm remaining.', 'Replace front ceramic brake pad set'),
    (v_insp_3, 'Fluids', 'Brake Fluid DOT 4', 'fair', 'medium', 'Moisture content elevated.', 'Flush and bleed with DOT 4 High-Temp');

  INSERT INTO public.estimates (service_order_id, inspection_id, revision_number, status, subtotal_cents, tax_percent, tax_cents, discount_cents, total_cents, notes, created_by)
  VALUES (v_so_3, v_insp_3, 1, 'approved', 129500000, 11.00, 14245000, 0, 143745000, 'Vantage Brake Overhaul & Road Test', v_admin_id)
  RETURNING id INTO v_est_3;

  INSERT INTO public.estimate_items (estimate_id, item_type, description, quantity, unit_price_cents, total_price_cents, is_optional, authorization_status)
  VALUES (v_est_3, 'labor', 'Front Brake Caliper Clean & Pad Replacement', 1, 35000000, 35000000, FALSE, 'approved') RETURNING id INTO v_est_3_item_1;
  INSERT INTO public.estimate_items (estimate_id, item_type, description, quantity, unit_price_cents, total_price_cents, is_optional, authorization_status)
  VALUES (v_est_3, 'labor', 'DOT 4 Brake Fluid Flush & Road Test', 1, 24000000, 24000000, FALSE, 'approved') RETURNING id INTO v_est_3_item_2;
  INSERT INTO public.estimate_items (estimate_id, item_type, description, quantity, unit_price_cents, total_price_cents, is_optional, authorization_status)
  VALUES (v_est_3, 'labor', 'Underbody & Suspension Torque Check', 1, 11000000, 11000000, FALSE, 'approved') RETURNING id INTO v_est_3_item_3;
  INSERT INTO public.estimate_items (estimate_id, item_type, description, quantity, unit_price_cents, total_price_cents, is_optional, authorization_status)
  VALUES
    (v_est_3, 'part', 'Ceramic Front Brake Pad Set', 1, 48500000, 48500000, FALSE, 'approved'),
    (v_est_3, 'part', 'DOT 4 High-Temp Brake Fluid (500ml)', 1, 11000000, 11000000, FALSE, 'approved');

  INSERT INTO public.service_order_tasks (service_order_id, estimate_item_id, title, description, estimated_duration_minutes, actual_duration_minutes, priority, status, sequence_order, assigned_mechanic_id, started_at, completed_at)
  VALUES (v_so_3, v_est_3_item_3, 'Underbody & Suspension Torque Check', 'Verify front subframe and wheel hub torque.', 30, 25, 'medium', 'completed', 1, v_perez_id, NOW() - INTERVAL '1 hour 30 minutes', NOW() - INTERVAL '1 hour')
  RETURNING id INTO v_t3_1;

  INSERT INTO public.service_order_tasks (service_order_id, estimate_item_id, title, description, estimated_duration_minutes, actual_duration_minutes, priority, status, sequence_order, assigned_mechanic_id, started_at)
  VALUES (v_so_3, v_est_3_item_1, 'Front Brake Caliper Clean & Pad Replacement', 'Remove calipers, clean pins, install ceramic pads.', 60, 20, 'urgent', 'in_progress', 2, v_verstappen_id, NOW() - INTERVAL '45 minutes')
  RETURNING id INTO v_t3_2;

  INSERT INTO public.service_order_tasks (service_order_id, estimate_item_id, title, description, estimated_duration_minutes, priority, status, sequence_order, depends_on_task_id, assigned_mechanic_id)
  VALUES (v_so_3, v_est_3_item_2, 'DOT 4 Brake Fluid Flush & Road Test', 'Pressure bleed all 4 corners and bed-in new pads.', 45, 'high', 'pending', 3, v_t3_2, v_verstappen_id)
  RETURNING id INTO v_t3_3;

  INSERT INTO public.task_checklists (task_id, item_description, is_completed, completed_at, completed_by) VALUES
    (v_t3_2, 'Measure rotor runout & thickness', TRUE, NOW() - INTERVAL '35 minutes', v_verstappen_id),
    (v_t3_2, 'Clean caliper guide pins & apply ceramic grease', TRUE, NOW() - INTERVAL '25 minutes', v_verstappen_id),
    (v_t3_2, 'Install new Ceramic Front Brake Pad Set & torque bolts', FALSE, NULL, NULL);

  INSERT INTO public.mechanic_assignments (service_order_id, task_id, mechanic_id, is_lead, role_description) VALUES
    (v_so_3, v_t3_2, v_verstappen_id, TRUE, 'Lead Mechanic'),
    (v_so_3, v_t3_2, v_perez_id,      FALSE, 'Helper Mechanic'),
    (v_so_3, v_t3_1, v_perez_id,      TRUE, 'Lead Mechanic');

  INSERT INTO public.part_requests (service_order_id, task_id, part_id, requested_by, quantity_requested, quantity_fulfilled, status, notes) VALUES
    (v_so_3, v_t3_2, v_part_brk_frt, v_verstappen_id, 1, 1, 'fulfilled', 'Reserved and issued to Bay 01'),
    (v_so_3, v_t3_3, v_part_fld_brk, v_verstappen_id, 1, 0, 'pending',   'Needed for brake bleed task');

  INSERT INTO public.inventory_transactions (part_id, transaction_type, quantity_change, balance_after_on_hand, balance_after_reserved, unit_cost_cents, total_cost_cents, reason, reference_id, performed_by, created_at)
  VALUES (v_part_brk_frt, 'reservation', 1, 12, 1, 32000000, 32000000, 'Reserved for SO-202612-0003', v_t3_2::text, v_admin_id, NOW() - INTERVAL '40 minutes');

  INSERT INTO public.service_order_additional_findings (service_order_id, task_id, reported_by, title, description, severity, status)
  VALUES (v_so_3, v_t3_2, v_verstappen_id, 'Front Left Dust Boot Hairline Crack', 'Minor crack observed on front left lower ball joint boot; no grease leak yet.', 'medium', 'reported');

  -- =========================================================================
  -- 4.11 SERVICE ORDER 4: Estimate Pending Approval on Bay 02 (BMW M3 G80)
  -- =========================================================================
  INSERT INTO public.service_orders (order_number, customer_id, vehicle_id, intake_type, odometer, customer_complaint, fuel_level, initial_notes, status, assigned_bay, created_at)
  VALUES ('SO-202612-0004', v_bmw_cust_id, v_veh_m3, 'walk_in', 15600, 'Slight misfire at high RPM and AC odor.', '1/2', 'Demo fleet unit.', 'estimate_pending', 'Bay 02 - Diagnostic & Performance', NOW() - INTERVAL '5 hours')
  RETURNING id INTO v_so_4;

  UPDATE public.workshop_bays SET status = 'occupied', current_service_order_id = v_so_4 WHERE bay_number = 2;

  INSERT INTO public.inspections (service_order_id, mechanic_id, status, summary, started_at, completed_at, reviewed_by, reviewed_at)
  VALUES (v_so_4, v_verstappen_id, 'reviewed', 'Cylinder 3 & 4 spark plugs fouled; cabin filter clogged.', NOW() - INTERVAL '4 hours 30 minutes', NOW() - INTERVAL '3 hours 45 minutes', v_admin_id, NOW() - INTERVAL '3 hours 30 minutes')
  RETURNING id INTO v_insp_4;

  INSERT INTO public.inspection_findings (inspection_id, category, item_name, condition, severity, notes, recommended_action) VALUES
    (v_insp_4, 'Ignition', 'Iridium Spark Plugs (6 cyl)', 'critical', 'urgent', 'Carbon fouling on cylinders 3 & 4.', 'Replace all 6 Iridium Spark Plugs'),
    (v_insp_4, 'HVAC', 'Cabin AC Filter', 'fair', 'medium', 'Restricted airflow and musty odor.', 'Replace Activated Carbon Cabin AC Filter'),
    (v_insp_4, 'Cooling', 'Coolant Reservoir', 'good', 'low', 'Level and concentration OK.', 'No action needed');

  INSERT INTO public.estimates (service_order_id, inspection_id, revision_number, status, subtotal_cents, tax_percent, tax_cents, discount_cents, total_cents, notes, created_by)
  VALUES (v_so_4, v_insp_4, 1, 'sent', 166500000, 11.00, 18315000, 0, 184815000, 'Awaiting BMW Motorsport approval', v_admin_id)
  RETURNING id INTO v_est_4;

  INSERT INTO public.estimate_items (estimate_id, item_type, description, quantity, unit_price_cents, total_price_cents, is_optional, authorization_status) VALUES
    (v_est_4, 'labor', '6-Cylinder Spark Plug Replacement & Ignition Test', 1, 45000000, 45000000, FALSE, 'pending'),
    (v_est_4, 'part',  'Iridium Spark Plug (Single)', 6, 17500000, 105000000, FALSE, 'pending'),
    (v_est_4, 'part',  'Activated Carbon Cabin AC Filter', 1, 16500000, 16500000, TRUE, 'pending');

  -- =========================================================================
  -- 4.12 SERVICE ORDER 5: Inspection Pending on Bay 03 (Walk-In Budi Santoso)
  -- =========================================================================
  INSERT INTO public.service_orders (order_number, customer_id, vehicle_id, intake_type, odometer, customer_complaint, fuel_level, initial_notes, status, assigned_bay, created_at)
  VALUES ('SO-202612-0005', v_budi_walkin_id, v_veh_budi_avanza, 'walk_in', 46200, 'Knocking sound from front suspension over speed bumps.', '1/4', 'Walk-in customer waiting in lounge.', 'inspection_pending', 'Bay 03 - Heavy Repair', NOW() - INTERVAL '30 minutes')
  RETURNING id INTO v_so_5;

  UPDATE public.workshop_bays SET status = 'occupied', current_service_order_id = v_so_5 WHERE bay_number = 3;

  INSERT INTO public.inspections (service_order_id, mechanic_id, status, summary)
  VALUES (v_so_5, v_perez_id, 'assigned', 'Assigned for front suspension & steering inspection.')
  RETURNING id INTO v_insp_5;

  -- =========================================================================
  -- 4.13 Notifications & Maintenance Reminders
  -- =========================================================================
  INSERT INTO public.notifications (user_id, role, title, message, type, entity_type, entity_id, is_read, created_at) VALUES
    (v_axel_id,       'customer', 'Service Completed & Handed Over', 'Your Toyota Innova Zenix Hybrid (B 1234 PM) service SO-202612-0001 is complete.', 'handover_ready', 'service_order', v_so_1, TRUE,  NOW() - INTERVAL '2 days'),
    (v_bmw_id,        'customer', 'Estimate Ready for Approval', 'Estimate for BMW M3 Competition G80 (SO-202612-0004) is ready for your review.', 'estimate_ready', 'estimate', v_est_4, FALSE, NOW() - INTERVAL '3 hours'),
    (v_aston_id,      'customer', 'Repair In Progress', 'Your Aston Martin Vantage (SO-202612-0003) is currently in Bay 01 - Quick Service.', 'service_status', 'service_order', v_so_3, FALSE, NOW() - INTERVAL '45 minutes'),
    (v_verstappen_id, 'mechanic', 'New Task Assigned', 'You are Lead Mechanic on SO-202612-0003 (Front Brake Pad Replacement).', 'assignment', 'service_order', v_so_3, FALSE, NOW() - INTERVAL '1 hour'),
    (v_perez_id,      'mechanic', 'New Inspection Assigned', 'Walk-in inspection SO-202612-0005 (Toyota Avanza Veloz) assigned on Bay 03.', 'assignment', 'service_order', v_so_5, FALSE, NOW() - INTERVAL '25 minutes'),
    (v_admin_id,      'admin',    'Low Stock Alert', 'Activated Carbon Cabin AC Filter (4 pcs) and Iridium Spark Plug (6 pcs) are below minimum stock.', 'system', 'part_request', NULL, FALSE, NOW() - INTERVAL '15 minutes');

  INSERT INTO public.maintenance_reminders (customer_id, vehicle_id, service_order_id, reminder_type, title, description, due_date, due_odometer_km, status) VALUES
    (v_axel_cust_id,  v_veh_innova,  v_so_1, 'mileage_odometer', 'Next 30,000 KM Periodic Service', 'Scheduled 6-month / 5,000 KM oil and filter change.', (CURRENT_DATE + INTERVAL '90 days')::date, 29500, 'pending'),
    (v_axel_cust_id,  v_veh_civic,   NULL,   'scheduled_date',   'Trackday Brake Fluid Flush', 'Recommended DOT 4 flush before next track event.', (CURRENT_DATE + INTERVAL '7 days')::date, 12000, 'pending'),
    (v_aston_cust_id, v_veh_dbx,     NULL,   'scheduled_date',   '10,000 KM Crew SUV Checkup', 'Overdue cabin AC filter & oil inspection.', (CURRENT_DATE - INTERVAL '3 days')::date, 20000, 'notified');

END $$;

COMMIT;

DROP FUNCTION IF EXISTS public.create_seed_user;
