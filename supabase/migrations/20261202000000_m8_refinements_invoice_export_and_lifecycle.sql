-- Migration: 20261202000000_m8_refinements_invoice_export_and_lifecycle.sql
-- Milestone: M8 - Refinement, Lifecycle Fixes, Editable PPN & Workshop Settings, Invoice Export Payload

-- ============================================================================
-- 1. WORKSHOP SETTINGS EXTENSION (Editable PPN & Printable Invoice Metadata)
-- ============================================================================

ALTER TABLE public.workshop_settings
  ADD COLUMN IF NOT EXISTS workshop_name TEXT NOT NULL DEFAULT 'PITMATE AUTOCARE',
  ADD COLUMN IF NOT EXISTS workshop_address TEXT NOT NULL DEFAULT 'Jl. Otomotif Raya No. 88, Jakarta Selatan',
  ADD COLUMN IF NOT EXISTS workshop_phone TEXT NOT NULL DEFAULT '021-8899-7766',
  ADD COLUMN IF NOT EXISTS warranty_notes TEXT NOT NULL DEFAULT E'- Garansi 14 Hari / 500 KM *\n- Wajib membawa nota ini saat klaim\n*) Mana yg tercapai terlebih dahulu',
  ADD COLUMN IF NOT EXISTS footer_note TEXT NOT NULL DEFAULT '---Terima kasih atas kesetiaan dan kepercayaan Anda kepada kami---';

INSERT INTO public.workshop_settings (id, tax_percent, max_discount_percent)
VALUES (1, 11.00, 10.00)
ON CONFLICT (id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.update_workshop_settings(
  p_tax_percent NUMERIC,
  p_workshop_name TEXT DEFAULT NULL,
  p_workshop_address TEXT DEFAULT NULL,
  p_workshop_phone TEXT DEFAULT NULL,
  p_warranty_notes TEXT DEFAULT NULL,
  p_footer_note TEXT DEFAULT NULL
) RETURNS public.workshop_settings
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_settings public.workshop_settings;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can update workshop settings';
  END IF;

  IF p_tax_percent IS NULL OR p_tax_percent < 0 OR p_tax_percent > 100 THEN
    RAISE EXCEPTION 'Tax percent must be between 0 and 100';
  END IF;

  INSERT INTO public.workshop_settings (
    id, tax_percent, workshop_name, workshop_address, workshop_phone, warranty_notes, footer_note, updated_at, updated_by
  ) VALUES (
    1,
    p_tax_percent,
    COALESCE(NULLIF(BTRIM(p_workshop_name), ''), 'PITMATE AUTOCARE'),
    COALESCE(NULLIF(BTRIM(p_workshop_address), ''), 'Jl. Otomotif Raya No. 88, Jakarta Selatan'),
    COALESCE(NULLIF(BTRIM(p_workshop_phone), ''), '021-8899-7766'),
    COALESCE(NULLIF(BTRIM(p_warranty_notes), ''), E'- Garansi 14 Hari / 500 KM *\n- Wajib membawa nota ini saat klaim\n*) Mana yg tercapai terlebih dahulu'),
    COALESCE(NULLIF(BTRIM(p_footer_note), ''), '---Terima kasih atas kesetiaan dan kepercayaan Anda kepada kami---'),
    NOW(),
    auth.uid()
  )
  ON CONFLICT (id) DO UPDATE SET
    tax_percent = p_tax_percent,
    workshop_name = COALESCE(NULLIF(BTRIM(p_workshop_name), ''), public.workshop_settings.workshop_name),
    workshop_address = COALESCE(NULLIF(BTRIM(p_workshop_address), ''), public.workshop_settings.workshop_address),
    workshop_phone = COALESCE(NULLIF(BTRIM(p_workshop_phone), ''), public.workshop_settings.workshop_phone),
    warranty_notes = COALESCE(NULLIF(BTRIM(p_warranty_notes), ''), public.workshop_settings.warranty_notes),
    footer_note = COALESCE(NULLIF(BTRIM(p_footer_note), ''), public.workshop_settings.footer_note),
    updated_at = NOW(),
    updated_by = auth.uid()
  RETURNING * INTO v_settings;

  RETURN v_settings;
END;
$$;

-- ============================================================================
-- 2. SAFE NOTIFICATION HELPER
-- ============================================================================

CREATE OR REPLACE FUNCTION public._safe_notify(
  p_idempotency_key TEXT,
  p_recipient_user_id UUID,
  p_recipient_role TEXT,
  p_title TEXT,
  p_message TEXT,
  p_type public.notification_type DEFAULT 'service_status',
  p_entity_type public.notification_entity_type DEFAULT NULL,
  p_entity_id UUID DEFAULT NULL,
  p_metadata JSONB DEFAULT '{}'::jsonb
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_recipient_user_id IS NULL THEN
    RETURN;
  END IF;

  PERFORM public.create_notification_event(
    p_idempotency_key,
    p_recipient_user_id,
    p_recipient_role,
    p_title,
    p_message,
    p_type,
    p_entity_type,
    p_entity_id,
    COALESCE(p_metadata, '{}'::jsonb)
  );
EXCEPTION WHEN OTHERS THEN
  -- Never abort transactional business workflows if notification delivery hits a dedup/constraint edge case.
  NULL;
END;
$$;

-- ============================================================================
-- 3. AUTH SIGNUP CUSTOMER AUTO-PROVISIONING & SELF-HEALING RPC
-- ============================================================================

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger AS $$
DECLARE
  v_full_name TEXT;
  v_phone TEXT;
  v_cust_type public.customer_type;
  v_company_name TEXT;
BEGIN
  v_full_name := COALESCE(
    NULLIF(BTRIM(NEW.raw_user_meta_data->>'full_name'), ''),
    split_part(COALESCE(NEW.email, 'User'), '@', 1),
    'User'
  );
  v_phone := NULLIF(BTRIM(COALESCE(NEW.raw_user_meta_data->>'phone_number', NEW.raw_user_meta_data->>'phone', '')), '');
  v_cust_type := CASE
    WHEN COALESCE(NEW.raw_user_meta_data->>'customer_type', 'individual') = 'company'
      THEN 'company'::public.customer_type
    ELSE 'individual'::public.customer_type
  END;
  v_company_name := NULLIF(BTRIM(COALESCE(NEW.raw_user_meta_data->>'company_name', '')), '');

  INSERT INTO public.profiles (id, full_name, phone_number, avatar_url, role)
  VALUES (
    NEW.id,
    v_full_name,
    v_phone,
    NEW.raw_user_meta_data->>'avatar_url',
    'customer'::public.user_role
  )
  ON CONFLICT (id) DO UPDATE SET
    full_name = EXCLUDED.full_name,
    phone_number = COALESCE(EXCLUDED.phone_number, public.profiles.phone_number),
    avatar_url = COALESCE(EXCLUDED.avatar_url, public.profiles.avatar_url);

  IF NOT EXISTS (SELECT 1 FROM public.customers WHERE profile_id = NEW.id) THEN
    BEGIN
      INSERT INTO public.customers (
        profile_id, full_name, phone_number, email, customer_type, company_name, is_guest
      ) VALUES (
        NEW.id, v_full_name, v_phone, NEW.email, v_cust_type, v_company_name, false
      );
    EXCEPTION WHEN unique_violation THEN
      -- Retry without conflicting phone_number so auth signup never fails.
      INSERT INTO public.customers (
        profile_id, full_name, phone_number, email, customer_type, company_name, is_guest
      ) VALUES (
        NEW.id, v_full_name, NULL, NEW.email, v_cust_type, v_company_name, false
      );
    END;
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.ensure_customer_record(
  p_full_name TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_customer_type TEXT DEFAULT 'individual',
  p_company_name TEXT DEFAULT NULL
) RETURNS public.customers
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_profile public.profiles;
  v_email TEXT;
  v_cust public.customers;
  v_ctype public.customer_type;
  v_name TEXT;
  v_phone TEXT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT * INTO v_cust FROM public.customers WHERE profile_id = v_uid LIMIT 1;
  IF v_cust.id IS NOT NULL THEN
    RETURN v_cust;
  END IF;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid;
  SELECT email INTO v_email FROM auth.users WHERE id = v_uid;

  v_name := COALESCE(
    NULLIF(BTRIM(p_full_name), ''),
    NULLIF(BTRIM(v_profile.full_name), ''),
    split_part(COALESCE(v_email, 'Customer'), '@', 1),
    'Customer'
  );
  v_phone := COALESCE(NULLIF(BTRIM(p_phone), ''), NULLIF(BTRIM(v_profile.phone_number), ''));
  v_ctype := CASE WHEN p_customer_type = 'company' THEN 'company'::public.customer_type ELSE 'individual'::public.customer_type END;

  BEGIN
    INSERT INTO public.customers (
      profile_id, full_name, phone_number, email, customer_type, company_name, is_guest
    ) VALUES (
      v_uid, v_name, v_phone, v_email, v_ctype, NULLIF(BTRIM(p_company_name), ''), false
    ) RETURNING * INTO v_cust;
  EXCEPTION WHEN unique_violation THEN
    INSERT INTO public.customers (
      profile_id, full_name, phone_number, email, customer_type, company_name, is_guest
    ) VALUES (
      v_uid, v_name, NULL, v_email, v_ctype, NULLIF(BTRIM(p_company_name), ''), false
    ) RETURNING * INTO v_cust;
  END;

  RETURN v_cust;
END;
$$;

-- ============================================================================
-- 4. MECHANIC EARNINGS RLS & MARK PAID RPC
-- ============================================================================

DROP POLICY IF EXISTS "Mechanics view own earnings" ON public.mechanic_earnings;
CREATE POLICY "Mechanics view own earnings"
  ON public.mechanic_earnings
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.mechanic_earning_allocations mea
      WHERE mea.earning_id = mechanic_earnings.id
        AND mea.mechanic_id = auth.uid()
    )
  );

CREATE OR REPLACE FUNCTION public.mark_mechanic_earning_paid(
  p_earning_id UUID
) RETURNS public.mechanic_earnings
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_earning public.mechanic_earnings;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can mark mechanic earnings paid';
  END IF;

  UPDATE public.mechanic_earnings
  SET status = 'paid'::public.earning_status
  WHERE id = p_earning_id
  RETURNING * INTO v_earning;

  IF v_earning.id IS NULL THEN
    RAISE EXCEPTION 'Mechanic earning % not found', p_earning_id;
  END IF;

  RETURN v_earning;
END;
$$;

-- ============================================================================
-- 5. INTAKE & BAY OCCUPATION HARDENING
-- ============================================================================

CREATE OR REPLACE FUNCTION public.create_service_order_intake(
  p_customer_id UUID,
  p_vehicle_id UUID,
  p_odometer INT,
  p_customer_complaint TEXT,
  p_intake_type public.intake_type DEFAULT 'walk_in',
  p_booking_id UUID DEFAULT NULL,
  p_fuel_level TEXT DEFAULT NULL,
  p_initial_notes TEXT DEFAULT NULL,
  p_assigned_bay TEXT DEFAULT 'Bay 01'
)
RETURNS public.service_orders AS $$
DECLARE
  v_order_number TEXT;
  v_seq INT;
  v_year_month TEXT;
  v_new_order public.service_orders;
  v_inspection_id UUID;
  v_booking public.bookings;
  v_bay public.workshop_bays;
  v_resolved_bay_name TEXT := p_assigned_bay;
  v_cust_profile_id UUID;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can perform service order intake';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.service_orders
    WHERE vehicle_id = p_vehicle_id
      AND status NOT IN ('completed', 'closed', 'cancelled')
  ) THEN
    RAISE EXCEPTION 'Vehicle already has an active service order';
  END IF;

  IF p_booking_id IS NOT NULL THEN
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF v_booking.id IS NULL THEN
      RAISE EXCEPTION 'Booking % not found', p_booking_id;
    END IF;
    IF v_booking.status IN ('checked_in', 'cancelled', 'rejected') THEN
      RAISE EXCEPTION 'Booking cannot be checked in (current status: %)', v_booking.status;
    END IF;
  END IF;

  IF p_assigned_bay IS NOT NULL AND BTRIM(p_assigned_bay) <> '' THEN
    SELECT * INTO v_bay
    FROM public.workshop_bays
    WHERE LOWER(name) = LOWER(BTRIM(p_assigned_bay))
       OR LOWER(name) LIKE LOWER(BTRIM(p_assigned_bay)) || ' -%'
    ORDER BY bay_number ASC
    LIMIT 1
    FOR UPDATE;

    IF v_bay.id IS NOT NULL THEN
      IF v_bay.status IN ('occupied', 'maintenance') THEN
        RAISE EXCEPTION 'Bay % is currently %', v_bay.name, v_bay.status;
      END IF;
      v_resolved_bay_name := v_bay.name;
    END IF;
  END IF;

  v_year_month := to_char(NOW() AT TIME ZONE 'Asia/Jakarta', 'YYYYMM');
  SELECT COALESCE(COUNT(*), 0) + 1 INTO v_seq
  FROM public.service_orders
  WHERE order_number LIKE 'SO-' || v_year_month || '-%';

  v_order_number := 'SO-' || v_year_month || '-' || LPAD(v_seq::text, 4, '0');
  WHILE EXISTS (SELECT 1 FROM public.service_orders WHERE order_number = v_order_number) LOOP
    v_seq := v_seq + 1;
    v_order_number := 'SO-' || v_year_month || '-' || LPAD(v_seq::text, 4, '0');
  END LOOP;

  UPDATE public.vehicles
  SET mileage = GREATEST(COALESCE(mileage, 0), p_odometer),
      updated_at = NOW()
  WHERE id = p_vehicle_id;

  IF p_booking_id IS NOT NULL THEN
    UPDATE public.bookings
    SET status = 'checked_in',
        updated_at = NOW()
    WHERE id = p_booking_id;
  END IF;

  INSERT INTO public.service_orders (
    order_number, customer_id, vehicle_id, booking_id, intake_type,
    odometer, customer_complaint, fuel_level, initial_notes,
    status, assigned_bay
  ) VALUES (
    v_order_number, p_customer_id, p_vehicle_id, p_booking_id, p_intake_type,
    p_odometer, p_customer_complaint, p_fuel_level, p_initial_notes,
    'inspection_pending', v_resolved_bay_name
  ) RETURNING * INTO v_new_order;

  IF v_bay.id IS NOT NULL THEN
    UPDATE public.workshop_bays
    SET status = 'occupied',
        current_service_order_id = v_new_order.id,
        updated_at = NOW()
    WHERE id = v_bay.id;
  END IF;

  INSERT INTO public.inspections (
    service_order_id, status, created_at, updated_at
  ) VALUES (
    v_new_order.id, 'assigned', NOW(), NOW()
  ) RETURNING id INTO v_inspection_id;

  INSERT INTO public.service_order_status_history (
    service_order_id, from_status, to_status, changed_by, notes
  ) VALUES (
    v_new_order.id, NULL, 'inspection_pending', auth.uid(),
    COALESCE('Service order checked in at ' || v_resolved_bay_name, 'Service order created')
  );

  SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = p_customer_id;
  PERFORM public._safe_notify(
    'intake_' || v_new_order.id::text,
    v_cust_profile_id,
    'customer',
    'Vehicle Checked In: ' || v_new_order.order_number,
    'Your vehicle has been checked in and assigned to ' || COALESCE(v_resolved_bay_name, 'workshop floor') || ' for initial inspection.',
    'service_status'::public.notification_type,
    'service_order'::public.notification_entity_type,
    v_new_order.id,
    jsonb_build_object('order_number', v_new_order.order_number, 'bay', v_resolved_bay_name)
  );

  RETURN v_new_order;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 6. MULTI-MECHANIC DISPATCH & ADDITIONAL INSPECTION
-- ============================================================================

DROP FUNCTION IF EXISTS public.dispatch_order_operations(UUID, JSONB, UUID, INT);

CREATE OR REPLACE FUNCTION public.dispatch_order_operations(
  p_service_order_id UUID,
  p_tasks JSONB,
  p_lead_mechanic_id UUID DEFAULT NULL,
  p_bay_number INT DEFAULT NULL,
  p_helper_mechanic_ids UUID[] DEFAULT ARRAY[]::UUID[]
)
RETURNS public.service_orders AS $$
DECLARE
  v_order public.service_orders;
  v_old_status public.service_order_status;
  v_task JSONB;
  v_task_id UUID;
  v_task_mech_id UUID;
  v_est_item_id UUID;
  v_helper_id UUID;
  v_checklist_item TEXT;
  v_seq INT;
  v_cust_profile_id UUID;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can dispatch workshop operations';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = p_service_order_id FOR UPDATE;
  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'Service order not found';
  END IF;
  v_old_status := v_order.status;

  IF p_bay_number IS NOT NULL THEN
    PERFORM public.assign_vehicle_bay(p_service_order_id, p_bay_number);
  END IF;

  IF p_lead_mechanic_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.mechanic_assignments
      WHERE service_order_id = p_service_order_id
        AND task_id IS NULL
        AND mechanic_id = p_lead_mechanic_id
        AND is_lead = true
    ) THEN
      INSERT INTO public.mechanic_assignments (
        service_order_id, mechanic_id, is_lead, role_description
      ) VALUES (
        p_service_order_id, p_lead_mechanic_id, true, 'Lead Performance Technician'
      );
    END IF;
  END IF;

  IF p_helper_mechanic_ids IS NOT NULL THEN
    FOREACH v_helper_id IN ARRAY p_helper_mechanic_ids
    LOOP
      IF v_helper_id IS NOT NULL AND (p_lead_mechanic_id IS NULL OR v_helper_id != p_lead_mechanic_id) THEN
        IF NOT EXISTS (
          SELECT 1 FROM public.mechanic_assignments
          WHERE service_order_id = p_service_order_id
            AND task_id IS NULL
            AND mechanic_id = v_helper_id
        ) THEN
          INSERT INTO public.mechanic_assignments (
            service_order_id, mechanic_id, is_lead, role_description
          ) VALUES (
            p_service_order_id, v_helper_id, false, 'Support Technician'
          );
        END IF;
      END IF;
    END LOOP;
  END IF;

  SELECT COALESCE(MAX(sequence_order), 0) + 1 INTO v_seq
  FROM public.service_order_tasks
  WHERE service_order_id = p_service_order_id;

  FOR v_task IN SELECT * FROM jsonb_array_elements(p_tasks)
  LOOP
    v_task_mech_id := COALESCE(NULLIF(v_task->>'assigned_mechanic_id', '')::uuid, p_lead_mechanic_id);
    v_est_item_id := NULLIF(v_task->>'estimate_item_id', '')::uuid;

    INSERT INTO public.service_order_tasks (
      service_order_id,
      estimate_item_id,
      title,
      description,
      estimated_duration_minutes,
      priority,
      status,
      sequence_order,
      depends_on_task_id,
      assigned_mechanic_id
    ) VALUES (
      p_service_order_id,
      v_est_item_id,
      v_task->>'title',
      v_task->>'description',
      COALESCE((v_task->>'estimated_duration_minutes')::int, 60),
      COALESCE((v_task->>'priority')::public.task_priority, 'medium'::public.task_priority),
      COALESCE((v_task->>'status')::public.task_status, 'assigned'::public.task_status),
      v_seq,
      NULLIF(v_task->>'depends_on_task_id', '')::uuid,
      v_task_mech_id
    ) RETURNING id INTO v_task_id;

    IF v_task ? 'checklists' AND jsonb_typeof(v_task->'checklists') = 'array' THEN
      FOR v_checklist_item IN SELECT * FROM jsonb_array_elements_text(v_task->'checklists')
      LOOP
        INSERT INTO public.task_checklists (task_id, item_description)
        VALUES (v_task_id, v_checklist_item);
      END LOOP;
    END IF;

    IF v_task_mech_id IS NOT NULL THEN
      PERFORM public._safe_notify(
        'dispatch_task_' || v_task_id::text || '_' || v_task_mech_id::text,
        v_task_mech_id,
        'mechanic',
        'Task Assigned: ' || (v_task->>'title'),
        'Service order ' || v_order.order_number || ' operation "' || (v_task->>'title') || '" is ready in your queue.',
        'assignment'::public.notification_type,
        'service_order'::public.notification_entity_type,
        p_service_order_id,
        jsonb_build_object('task_id', v_task_id, 'order_number', v_order.order_number)
      );
    END IF;

    v_seq := v_seq + 1;
  END LOOP;

  IF p_helper_mechanic_ids IS NOT NULL THEN
    FOREACH v_helper_id IN ARRAY p_helper_mechanic_ids
    LOOP
      IF v_helper_id IS NOT NULL THEN
        PERFORM public._safe_notify(
          'dispatch_helper_' || p_service_order_id::text || '_' || v_helper_id::text || '_' || v_seq::text,
          v_helper_id,
          'mechanic',
          'Support Role Assigned: ' || v_order.order_number,
          'You were assigned as a support mechanic on service order ' || v_order.order_number || '.',
          'assignment'::public.notification_type,
          'service_order'::public.notification_entity_type,
          p_service_order_id,
          jsonb_build_object('order_number', v_order.order_number)
        );
      END IF;
    END LOOP;
  END IF;

  UPDATE public.service_orders
  SET status = 'in_progress',
      updated_at = NOW()
  WHERE id = p_service_order_id
  RETURNING * INTO v_order;

  IF v_old_status != 'in_progress' THEN
    INSERT INTO public.service_order_status_history (
      service_order_id, from_status, to_status, changed_by, notes
    ) VALUES (
      p_service_order_id, v_old_status, 'in_progress', auth.uid(),
      'Operations dispatched to workshop floor'
    );
  END IF;

  SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_order.customer_id;
  PERFORM public._safe_notify(
    'repair_started_' || p_service_order_id::text || '_' || v_seq::text,
    v_cust_profile_id,
    'customer',
    'Repair Started: ' || v_order.order_number,
    'Technicians have started work on service order ' || v_order.order_number || '.',
    'service_status'::public.notification_type,
    'service_order'::public.notification_entity_type,
    p_service_order_id,
    jsonb_build_object('order_number', v_order.order_number)
  );

  RETURN v_order;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.create_additional_inspection(
  p_service_order_id UUID,
  p_mechanic_id UUID DEFAULT NULL,
  p_notes TEXT DEFAULT NULL
) RETURNS public.inspections
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order public.service_orders;
  v_insp public.inspections;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can assign additional inspections';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = p_service_order_id;
  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'Service order % not found', p_service_order_id;
  END IF;

  INSERT INTO public.inspections (
    service_order_id, mechanic_id, status, summary, created_at, updated_at
  ) VALUES (
    p_service_order_id, p_mechanic_id, 'assigned'::public.inspection_status, NULLIF(BTRIM(p_notes), ''), NOW(), NOW()
  ) RETURNING * INTO v_insp;

  IF p_mechanic_id IS NOT NULL THEN
    PERFORM public._safe_notify(
      'add_inspection_' || v_insp.id::text,
      p_mechanic_id,
      'mechanic',
      'Additional Inspection Assigned: ' || v_order.order_number,
      COALESCE(NULLIF(BTRIM(p_notes), ''), 'Please complete follow-up inspection and submit findings.'),
      'assignment'::public.notification_type,
      'service_order'::public.notification_entity_type,
      p_service_order_id,
      jsonb_build_object('inspection_id', v_insp.id, 'order_number', v_order.order_number)
    );
  END IF;

  RETURN v_insp;
END;
$$;

-- ============================================================================
-- 7. QUALITY CONTROL HARDENING & NOTIFICATIONS
-- ============================================================================

CREATE OR REPLACE FUNCTION public.submit_order_for_qc(
  p_service_order_id UUID,
  p_inspector_id UUID
) RETURNS UUID AS $$
DECLARE
  v_qc_id UUID;
  v_order public.service_orders;
BEGIN
  IF public.current_user_role() NOT IN ('admin', 'mechanic') THEN
    RAISE EXCEPTION 'Unauthorized: only admin or mechanic can submit for QC';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = p_service_order_id;
  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'Service order % not found', p_service_order_id;
  END IF;

  INSERT INTO public.qc_inspections (service_order_id, inspector_id, status)
  VALUES (p_service_order_id, COALESCE(p_inspector_id, auth.uid()), 'in_progress')
  RETURNING id INTO v_qc_id;

  INSERT INTO public.qc_checklist_items (qc_inspection_id, category, item_name, is_passed) VALUES
    (v_qc_id, 'Mechanical', 'Braking system test & pedal firmness', false),
    (v_qc_id, 'Fluids', 'Engine oil, coolant & brake fluid levels', false),
    (v_qc_id, 'Electrical', 'Headlights, indicators & battery terminals', false),
    (v_qc_id, 'Safety', 'Torque spec verification on wheel nuts', false),
    (v_qc_id, 'Cosmetics', 'Vehicle clean, floor mats & protective film removed', false);

  UPDATE public.service_orders SET status = 'qc_pending', updated_at = NOW() WHERE id = p_service_order_id;

  IF v_order.status != 'qc_pending' THEN
    INSERT INTO public.service_order_status_history (
      service_order_id, from_status, to_status, changed_by, notes
    ) VALUES (
      p_service_order_id, v_order.status, 'qc_pending', auth.uid(), 'Submitted for Quality Control'
    );
  END IF;

  RETURN v_qc_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.record_qc_result(
  p_qc_inspection_id UUID,
  p_status public.qc_status,
  p_notes TEXT DEFAULT NULL,
  p_failure_reason TEXT DEFAULT NULL,
  p_items JSONB DEFAULT NULL
) RETURNS BOOLEAN AS $$
DECLARE
  v_order public.service_orders;
  v_item JSONB;
  v_cust_profile_id UUID;
  v_lead_mech_id UUID;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can record QC result';
  END IF;

  SELECT so.* INTO v_order
  FROM public.qc_inspections qi
  JOIN public.service_orders so ON so.id = qi.service_order_id
  WHERE qi.id = p_qc_inspection_id;

  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'QC inspection % not found', p_qc_inspection_id;
  END IF;

  UPDATE public.qc_inspections
  SET status = p_status,
      notes = COALESCE(p_notes, notes),
      failure_reason = CASE WHEN p_status = 'failed' THEN p_failure_reason ELSE NULL END,
      completed_at = CASE WHEN p_status IN ('passed', 'failed') THEN NOW() ELSE completed_at END,
      updated_at = NOW()
  WHERE id = p_qc_inspection_id;

  IF p_items IS NOT NULL AND jsonb_array_length(p_items) > 0 THEN
    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
      UPDATE public.qc_checklist_items
      SET is_passed = (v_item->>'is_passed')::boolean,
          notes = v_item->>'notes',
          checked_at = NOW()
      WHERE id = (v_item->>'id')::uuid AND qc_inspection_id = p_qc_inspection_id;
    END LOOP;
  END IF;

  IF p_status = 'passed' THEN
    UPDATE public.service_orders SET status = 'completed', updated_at = NOW() WHERE id = v_order.id;

    INSERT INTO public.service_order_status_history (
      service_order_id, from_status, to_status, changed_by, notes
    ) VALUES (
      v_order.id, v_order.status, 'completed', auth.uid(), COALESCE(p_notes, 'Passed final Quality Control')
    );

    SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_order.customer_id;
    PERFORM public._safe_notify(
      'qc_pass_' || p_qc_inspection_id::text,
      v_cust_profile_id,
      'customer',
      'Quality Control Passed: ' || v_order.order_number,
      'Your vehicle passed final Quality Control inspection and is ready for invoicing and handover.',
      'qc_result'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('order_number', v_order.order_number, 'qc_id', p_qc_inspection_id)
    );
  ELSIF p_status = 'failed' THEN
    UPDATE public.service_orders SET status = 'in_progress', updated_at = NOW() WHERE id = v_order.id;

    INSERT INTO public.service_order_status_history (
      service_order_id, from_status, to_status, changed_by, notes
    ) VALUES (
      v_order.id, v_order.status, 'in_progress', auth.uid(), COALESCE(p_failure_reason, 'QC failed, returned to repair')
    );

    SELECT mechanic_id INTO v_lead_mech_id
    FROM public.mechanic_assignments
    WHERE service_order_id = v_order.id AND is_lead = true
    LIMIT 1;

    PERFORM public._safe_notify(
      'qc_fail_' || p_qc_inspection_id::text,
      v_lead_mech_id,
      'mechanic',
      'QC Rework Required: ' || v_order.order_number,
      COALESCE(p_failure_reason, 'Vehicle returned from Quality Control for rework.'),
      'qc_result'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('order_number', v_order.order_number, 'qc_id', p_qc_inspection_id)
    );
  END IF;

  RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 8. INVOICE GENERATION (MULTI-ESTIMATE + PACKAGE ITEM FIX) & EXPORT PAYLOAD
-- ============================================================================

DROP FUNCTION IF EXISTS public.generate_service_order_invoice(UUID, NUMERIC, BIGINT, BIGINT, BIGINT, UUID);

CREATE OR REPLACE FUNCTION public.generate_service_order_invoice(
  p_service_order_id UUID,
  p_tax_percent NUMERIC DEFAULT NULL,
  p_discount_cents BIGINT DEFAULT 0,
  p_deposit_cents BIGINT DEFAULT 0,
  p_insurance_cents BIGINT DEFAULT 0,
  p_admin_id UUID DEFAULT NULL,
  p_discount_reason TEXT DEFAULT NULL
) RETURNS UUID AS $$
DECLARE
  v_order public.service_orders;
  v_settings public.workshop_settings;
  v_existing_id UUID;
  v_invoice_id UUID;
  v_invoice_number TEXT;
  v_subtotal_labor BIGINT := 0;
  v_subtotal_parts BIGINT := 0;
  v_gross_subtotal BIGINT := 0;
  v_tax_pct NUMERIC(5,2);
  v_max_disc_cents BIGINT;
  v_taxable_subtotal BIGINT := 0;
  v_tax_amount BIGINT := 0;
  v_total_amount BIGINT := 0;
  v_has_approved_estimates BOOLEAN := FALSE;
  v_item RECORD;
  v_task RECORD;
  v_part RECORD;
  v_mapped_type TEXT;
  v_linked_task_id UUID;
  v_cust_profile_id UUID;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can generate invoices';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = p_service_order_id;
  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'Service order % not found', p_service_order_id;
  END IF;

  IF v_order.status NOT IN ('completed', 'closed') THEN
    RAISE EXCEPTION 'Service order must pass QC (status completed) before invoicing';
  END IF;

  SELECT id INTO v_existing_id FROM public.invoices
  WHERE service_order_id = p_service_order_id AND status != 'cancelled'
  LIMIT 1;
  IF v_existing_id IS NOT NULL THEN
    RAISE EXCEPTION 'An active invoice already exists for service order %', p_service_order_id;
  END IF;

  SELECT * INTO v_settings FROM public.workshop_settings WHERE id = 1;
  v_tax_pct := COALESCE(p_tax_percent, v_settings.tax_percent, 11.00);

  SELECT EXISTS (
    SELECT 1
    FROM public.estimates e
    JOIN public.estimate_items ei ON ei.estimate_id = e.id
    WHERE e.service_order_id = p_service_order_id
      AND e.status IN ('approved', 'partially_approved')
      AND ei.authorization_status = 'approved'
  ) INTO v_has_approved_estimates;

  IF v_has_approved_estimates THEN
    SELECT
      COALESCE(SUM(ei.total_price_cents) FILTER (WHERE ei.item_type IN ('labor', 'package', 'fee')), 0),
      COALESCE(SUM(ei.total_price_cents) FILTER (WHERE ei.item_type = 'part'), 0)
    INTO v_subtotal_labor, v_subtotal_parts
    FROM public.estimates e
    JOIN public.estimate_items ei ON ei.estimate_id = e.id
    WHERE e.service_order_id = p_service_order_id
      AND e.status IN ('approved', 'partially_approved')
      AND ei.authorization_status = 'approved';
  ELSE
    SELECT COALESCE(SUM(GREATEST(500000, COALESCE(estimated_duration_minutes, 60) * 15000)), 0)
    INTO v_subtotal_labor
    FROM public.service_order_tasks
    WHERE service_order_id = p_service_order_id;

    SELECT COALESCE(SUM(c.quantity_consumed * p.selling_price_cents), 0)
    INTO v_subtotal_parts
    FROM public.service_task_part_consumptions c
    JOIN public.parts p ON c.part_id = p.id
    WHERE c.service_order_id = p_service_order_id AND c.quantity_consumed > 0;
  END IF;

  v_gross_subtotal := v_subtotal_labor + v_subtotal_parts;

  IF COALESCE(p_discount_cents, 0) > 0 THEN
    IF p_discount_reason IS NULL OR TRIM(p_discount_reason) = '' THEN
      RAISE EXCEPTION 'Discount reason is required when applying a discount';
    END IF;
    v_max_disc_cents := FLOOR((v_gross_subtotal * COALESCE(v_settings.max_discount_percent, 10.00)) / 100.0)::BIGINT;
    IF p_discount_cents > v_max_disc_cents THEN
      RAISE EXCEPTION 'Discount % exceeds maximum allowed limit (% percent = %)', p_discount_cents, v_settings.max_discount_percent, v_max_disc_cents;
    END IF;
  END IF;

  v_taxable_subtotal := GREATEST(0, v_gross_subtotal - COALESCE(p_discount_cents, 0));
  v_tax_amount := ROUND((v_taxable_subtotal * v_tax_pct) / 100.0)::BIGINT;
  v_total_amount := GREATEST(0, (v_taxable_subtotal + v_tax_amount) - COALESCE(p_insurance_cents, 0));
  v_invoice_number := 'INV-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Jakarta', 'YYYYMMDD') || '-' || LPAD(FLOOR(RANDOM() * 9000 + 1000)::TEXT, 4, '0');
  WHILE EXISTS (SELECT 1 FROM public.invoices WHERE invoice_number = v_invoice_number) LOOP
    v_invoice_number := 'INV-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Jakarta', 'YYYYMMDD') || '-' || LPAD(FLOOR(RANDOM() * 9000 + 1000)::TEXT, 4, '0');
  END LOOP;

  INSERT INTO public.invoices (
    invoice_number, service_order_id, customer_id, status,
    subtotal_labor_cents, subtotal_parts_cents, tax_percent, tax_amount_cents,
    discount_cents, discount_reason, discount_authorized_by,
    deposit_applied_cents, insurance_coverage_cents,
    total_amount_cents, amount_paid_cents, finalized_at, finalized_by
  ) VALUES (
    v_invoice_number, p_service_order_id, v_order.customer_id, 'issued',
    v_subtotal_labor, v_subtotal_parts, v_tax_pct, v_tax_amount,
    COALESCE(p_discount_cents, 0), p_discount_reason,
    CASE WHEN COALESCE(p_discount_cents, 0) > 0 THEN COALESCE(p_admin_id, auth.uid()) ELSE NULL END,
    COALESCE(p_deposit_cents, 0), COALESCE(p_insurance_cents, 0),
    v_total_amount, COALESCE(p_deposit_cents, 0), NOW(), COALESCE(p_admin_id, auth.uid())
  ) RETURNING id INTO v_invoice_id;

  IF v_has_approved_estimates THEN
    FOR v_item IN
      SELECT ei.*
      FROM public.estimates e
      JOIN public.estimate_items ei ON ei.estimate_id = e.id
      WHERE e.service_order_id = p_service_order_id
        AND e.status IN ('approved', 'partially_approved')
        AND ei.authorization_status = 'approved'
      ORDER BY e.revision_number ASC, ei.created_at ASC
    LOOP
      v_mapped_type := CASE
        WHEN v_item.item_type IN ('labor', 'part', 'fee', 'discount') THEN v_item.item_type
        ELSE 'labor'
      END;

      SELECT id INTO v_linked_task_id
      FROM public.service_order_tasks
      WHERE service_order_id = p_service_order_id
        AND estimate_item_id = v_item.id
      LIMIT 1;

      INSERT INTO public.invoice_items (
        invoice_id, item_type, description, quantity, unit_price_cents, total_price_cents, task_id
      ) VALUES (
        v_invoice_id, v_mapped_type, v_item.description, v_item.quantity, v_item.unit_price_cents, v_item.total_price_cents, v_linked_task_id
      );
    END LOOP;
  ELSE
    FOR v_task IN
      SELECT id, title, GREATEST(500000, COALESCE(estimated_duration_minutes, 60) * 15000) AS labor_cents
      FROM public.service_order_tasks WHERE service_order_id = p_service_order_id
    LOOP
      INSERT INTO public.invoice_items (invoice_id, item_type, description, quantity, unit_price_cents, total_price_cents, task_id)
      VALUES (v_invoice_id, 'labor', v_task.title, 1, v_task.labor_cents, v_task.labor_cents, v_task.id);
    END LOOP;

    FOR v_part IN
      SELECT p.id AS part_id, p.name AS part_name, c.quantity_consumed, p.selling_price_cents
      FROM public.service_task_part_consumptions c
      JOIN public.parts p ON c.part_id = p.id
      WHERE c.service_order_id = p_service_order_id AND c.quantity_consumed > 0
    LOOP
      INSERT INTO public.invoice_items (invoice_id, item_type, description, quantity, unit_price_cents, total_price_cents, part_id)
      VALUES (v_invoice_id, 'part', v_part.part_name, v_part.quantity_consumed, v_part.selling_price_cents, (v_part.quantity_consumed * v_part.selling_price_cents), v_part.part_id);
    END LOOP;
  END IF;

  SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_order.customer_id;
  PERFORM public._safe_notify(
    'invoice_issued_' || v_invoice_id::text,
    v_cust_profile_id,
    'customer',
    'Invoice Issued: ' || v_invoice_number,
    'Invoice ' || v_invoice_number || ' for order ' || v_order.order_number || ' is ready for review and payment.',
    'invoice_issued'::public.notification_type,
    'invoice'::public.notification_entity_type,
    v_invoice_id,
    jsonb_build_object('invoice_number', v_invoice_number, 'order_number', v_order.order_number, 'total_amount_cents', v_total_amount)
  );

  RETURN v_invoice_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- Complete invoice template payload RPC (Admin OR owning Customer)
CREATE OR REPLACE FUNCTION public.get_invoice_export_payload(
  p_invoice_id UUID
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role public.user_role := public.current_user_role();
  v_inv public.invoices;
  v_order public.service_orders;
  v_customer public.customers;
  v_vehicle public.vehicles;
  v_settings public.workshop_settings;
  v_handover public.vehicle_handovers;
  v_admin_name TEXT;
  v_lead_mechanic TEXT;
  v_mechanics JSONB;
  v_labor_items JSONB;
  v_part_items JSONB;
  v_payments JSONB;
  v_latest_method TEXT;
  v_cash_tendered BIGINT := 0;
  v_change_given BIGINT := 0;
  v_next_reminder public.maintenance_reminders;
  v_customer_code TEXT;
  v_notes_text TEXT;
BEGIN
  SELECT * INTO v_inv FROM public.invoices WHERE id = p_invoice_id;
  IF v_inv.id IS NULL THEN
    RAISE EXCEPTION 'Invoice % not found', p_invoice_id;
  END IF;

  SELECT * INTO v_customer FROM public.customers WHERE id = v_inv.customer_id;
  IF v_role != 'admin' THEN
    IF v_role != 'customer' OR v_customer.profile_id != auth.uid() THEN
      RAISE EXCEPTION 'Unauthorized: access denied to invoice %', p_invoice_id;
    END IF;
  END IF;

  SELECT * INTO v_settings FROM public.workshop_settings WHERE id = 1;
  SELECT * INTO v_order FROM public.service_orders WHERE id = v_inv.service_order_id;
  SELECT * INTO v_vehicle FROM public.vehicles WHERE id = v_order.vehicle_id;
  SELECT * INTO v_handover FROM public.vehicle_handovers WHERE service_order_id = v_order.id LIMIT 1;

  SELECT full_name INTO v_admin_name
  FROM public.profiles
  WHERE id = COALESCE(v_handover.responsible_admin_id, v_inv.finalized_by);

  SELECT COALESCE(
    (SELECT jsonb_agg(DISTINCT m.full_name)
     FROM (
       SELECT p.full_name
       FROM public.mechanic_assignments ma
       JOIN public.profiles p ON p.id = ma.mechanic_id
       WHERE ma.service_order_id = v_order.id
       UNION
       SELECT p.full_name
       FROM public.service_order_tasks t
       JOIN public.profiles p ON p.id = t.assigned_mechanic_id
       WHERE t.service_order_id = v_order.id
       UNION
       SELECT p.full_name
       FROM public.inspections i
       JOIN public.profiles p ON p.id = i.mechanic_id
       WHERE i.service_order_id = v_order.id
     ) m),
    '[]'::jsonb
  ) INTO v_mechanics;

  SELECT p.full_name INTO v_lead_mechanic
  FROM public.mechanic_assignments ma
  JOIN public.profiles p ON p.id = ma.mechanic_id
  WHERE ma.service_order_id = v_order.id AND ma.is_lead = true
  LIMIT 1;

  IF v_lead_mechanic IS NULL AND jsonb_array_length(v_mechanics) > 0 THEN
    v_lead_mechanic := v_mechanics->>0;
  END IF;

  SELECT COALESCE(jsonb_agg(sub ORDER BY sub.seq), '[]'::jsonb) INTO v_labor_items
  FROM (
    SELECT
      ROW_NUMBER() OVER (ORDER BY ii.created_at ASC) AS seq,
      COALESCE(NULLIF(UPPER(LEFT(REGEXP_REPLACE(ii.description, '[^A-Za-z0-9]', '', 'g'), 6)), ''), 'JASA') || '-' || LPAD(ROW_NUMBER() OVER (ORDER BY ii.created_at ASC)::text, 2, '0') AS code,
      ii.description,
      COALESCE(mp.full_name, v_lead_mechanic, '-') AS mechanic_name,
      ii.quantity,
      ii.unit_price_cents,
      0::bigint AS discount_cents,
      ii.total_price_cents AS line_total_cents
    FROM public.invoice_items ii
    LEFT JOIN public.service_order_tasks t ON t.id = ii.task_id
    LEFT JOIN public.profiles mp ON mp.id = t.assigned_mechanic_id
    WHERE ii.invoice_id = v_inv.id
      AND ii.item_type IN ('labor', 'fee')
  ) sub;

  SELECT COALESCE(jsonb_agg(sub ORDER BY sub.seq), '[]'::jsonb) INTO v_part_items
  FROM (
    SELECT
      ROW_NUMBER() OVER (ORDER BY ii.created_at ASC) AS seq,
      COALESCE(p.sku, 'PART-' || LPAD(ROW_NUMBER() OVER (ORDER BY ii.created_at ASC)::text, 2, '0')) AS code,
      ii.description,
      ii.quantity,
      ii.unit_price_cents,
      0::bigint AS discount_cents,
      ii.total_price_cents AS line_total_cents
    FROM public.invoice_items ii
    LEFT JOIN public.parts p ON p.id = ii.part_id
    WHERE ii.invoice_id = v_inv.id
      AND ii.item_type = 'part'
  ) sub;

  SELECT COALESCE(jsonb_agg(sub ORDER BY sub.created_at ASC), '[]'::jsonb) INTO v_payments
  FROM (
    SELECT
      pay.payment_number,
      pay.payment_method::text AS payment_method,
      pay.amount_cents,
      COALESCE(pay.cash_tendered_cents, pay.amount_cents) AS tendered_cents,
      COALESCE(pay.change_given_cents, 0) AS change_cents,
      pay.created_at AS paid_at
    FROM public.payments pay
    WHERE pay.invoice_id = v_inv.id
      AND pay.payment_status = 'completed'
  ) sub;

  SELECT UPPER(REPLACE(pay.payment_method::text, '_', ' ')),
         COALESCE(pay.cash_tendered_cents, pay.amount_cents),
         COALESCE(pay.change_given_cents, 0)
  INTO v_latest_method, v_cash_tendered, v_change_given
  FROM public.payments pay
  WHERE pay.invoice_id = v_inv.id
    AND pay.payment_status = 'completed'
  ORDER BY pay.created_at DESC
  LIMIT 1;

  IF v_inv.outstanding_balance_cents > 0 OR v_latest_method IS NULL THEN
    v_latest_method := 'TEMPO';
  END IF;

  SELECT * INTO v_next_reminder
  FROM public.maintenance_reminders
  WHERE (service_order_id = v_order.id OR vehicle_id = v_vehicle.id)
    AND status != 'dismissed'
  ORDER BY created_at DESC
  LIMIT 1;

  v_customer_code := 'CUST-' || UPPER(LEFT(REPLACE(v_customer.id::text, '-', ''), 6));
  v_notes_text := COALESCE(NULLIF(BTRIM(v_inv.notes), ''), NULLIF(BTRIM(v_handover.notes), ''), NULLIF(BTRIM(v_order.initial_notes), ''), '-');

  RETURN jsonb_build_object(
    'workshop', jsonb_build_object(
      'name', COALESCE(v_settings.workshop_name, 'PITMATE AUTOCARE'),
      'address', COALESCE(v_settings.workshop_address, 'Jl. Otomotif Raya No. 88, Jakarta Selatan'),
      'phone', COALESCE(v_settings.workshop_phone, '021-8899-7766'),
      'tax_percent', COALESCE(v_settings.tax_percent, 11.00),
      'warranty_notes', COALESCE(v_settings.warranty_notes, E'- Garansi 14 Hari / 500 KM *\n- Wajib membawa nota ini saat klaim\n*) Mana yg tercapai terlebih dahulu'),
      'footer_note', COALESCE(v_settings.footer_note, '---Terima kasih atas kesetiaan dan kepercayaan Anda kepada kami---')
    ),
    'invoice', jsonb_build_object(
      'id', v_inv.id,
      'invoice_number', v_inv.invoice_number,
      'status', v_inv.status::text,
      'issued_at', COALESCE(v_inv.finalized_at, v_inv.created_at),
      'subtotal_labor_cents', v_inv.subtotal_labor_cents,
      'subtotal_parts_cents', v_inv.subtotal_parts_cents,
      'subtotal_cents', v_inv.subtotal_labor_cents + v_inv.subtotal_parts_cents,
      'tax_percent', v_inv.tax_percent,
      'tax_amount_cents', v_inv.tax_amount_cents,
      'discount_cents', v_inv.discount_cents,
      'deposit_applied_cents', v_inv.deposit_applied_cents,
      'insurance_coverage_cents', v_inv.insurance_coverage_cents,
      'total_amount_cents', v_inv.total_amount_cents,
      'amount_paid_cents', v_inv.amount_paid_cents,
      'balance_due_cents', v_inv.outstanding_balance_cents,
      'cash_tendered_cents', v_cash_tendered,
      'change_given_cents', v_change_given,
      'notes', v_notes_text
    ),
    'order', jsonb_build_object(
      'id', v_order.id,
      'order_number', v_order.order_number,
      'created_at', v_order.created_at,
      'completed_at', COALESCE(v_handover.handover_timestamp, v_order.updated_at),
      'complaint_summary', COALESCE(NULLIF(BTRIM(v_order.customer_complaint), ''), '-'),
      'mileage_in', COALESCE(v_vehicle.mileage, v_order.odometer, 0),
      'assigned_bay', v_order.assigned_bay
    ),
    'customer', jsonb_build_object(
      'id', v_customer.id,
      'code', v_customer_code,
      'full_name', v_customer.full_name,
      'phone', COALESCE(v_customer.phone_number, '-'),
      'email', COALESCE(v_customer.email, '-'),
      'customer_type', v_customer.customer_type::text,
      'company_name', v_customer.company_name
    ),
    'vehicle', jsonb_build_object(
      'id', v_vehicle.id,
      'license_plate', v_vehicle.license_plate,
      'brand', v_vehicle.make,
      'model', v_vehicle.model,
      'year', v_vehicle.year,
      'engine_type', COALESCE(NULLIF(BTRIM(v_vehicle.engine_type), ''), '-'),
      'vin', COALESCE(NULLIF(BTRIM(v_vehicle.vin), ''), '-'),
      'color', COALESCE(v_vehicle.color, '-'),
      'current_mileage', COALESCE(v_vehicle.mileage, v_order.odometer, 0)
    ),
    'admin_name', COALESCE(v_admin_name, 'Admin Kasir'),
    'mechanics', v_mechanics,
    'labor_items', v_labor_items,
    'part_items', v_part_items,
    'payments', v_payments,
    'payment_method_label', v_latest_method,
    'next_service', jsonb_build_object(
      'due_date', COALESCE(v_next_reminder.due_date, ((COALESCE(v_inv.finalized_at, v_inv.created_at) AT TIME ZONE 'Asia/Jakarta')::date + INTERVAL '6 months')::date),
      'due_mileage', COALESCE(v_next_reminder.due_odometer_km, COALESCE(v_vehicle.mileage, v_order.odometer, 0) + 10000)
    )
  );
END;
$$;

-- ============================================================================
-- 9. PAYMENT OWNERSHIP HARDENING & NOTIFICATIONS
-- ============================================================================

CREATE OR REPLACE FUNCTION public.record_invoice_payment(
  p_invoice_id UUID,
  p_amount_cents BIGINT,
  p_payment_method public.payment_method,
  p_reference_number TEXT DEFAULT NULL,
  p_cash_tendered_cents BIGINT DEFAULT NULL,
  p_change_cents BIGINT DEFAULT 0,
  p_admin_id UUID DEFAULT NULL
) RETURNS UUID AS $$
DECLARE
  v_inv public.invoices;
  v_payment_id UUID;
  v_payment_number TEXT;
  v_recorded_by UUID;
  v_role public.user_role;
  v_cust_profile_id UUID;
BEGIN
  v_role := public.current_user_role();
  IF v_role = 'mechanic' THEN
    RAISE EXCEPTION 'Unauthorized: mechanics cannot record payments';
  END IF;
  IF v_role = 'customer' AND p_payment_method = 'cash' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can record cash payments';
  END IF;

  SELECT * INTO v_inv FROM public.invoices WHERE id = p_invoice_id FOR UPDATE;
  IF v_inv.id IS NULL THEN
    RAISE EXCEPTION 'Invoice % not found', p_invoice_id;
  END IF;

  SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_inv.customer_id;

  IF v_role = 'customer' AND (v_cust_profile_id IS NULL OR v_cust_profile_id != auth.uid()) THEN
    RAISE EXCEPTION 'Unauthorized: customers can only pay their own invoices';
  END IF;

  IF p_amount_cents <= 0 THEN
    RAISE EXCEPTION 'Payment amount must be positive';
  END IF;

  IF p_amount_cents > v_inv.outstanding_balance_cents THEN
    RAISE EXCEPTION 'Overpayment rejected: amount (%) exceeds outstanding balance (%)', p_amount_cents, v_inv.outstanding_balance_cents;
  END IF;

  v_recorded_by := COALESCE(p_admin_id, auth.uid());
  v_payment_number := 'PAY-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Jakarta', 'YYYYMMDD') || '-' || LPAD(FLOOR(RANDOM() * 9000 + 1000)::TEXT, 4, '0');
  WHILE EXISTS (SELECT 1 FROM public.payments WHERE payment_number = v_payment_number) LOOP
    v_payment_number := 'PAY-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Jakarta', 'YYYYMMDD') || '-' || LPAD(FLOOR(RANDOM() * 9000 + 1000)::TEXT, 4, '0');
  END LOOP;

  INSERT INTO public.payments (
    payment_number, invoice_id, amount_cents, payment_method, payment_status,
    reference_number, cash_tendered_cents, change_given_cents, recorded_by
  ) VALUES (
    v_payment_number, p_invoice_id, p_amount_cents, p_payment_method, 'completed',
    COALESCE(p_reference_number, 'SIM-' || LPAD(FLOOR(RANDOM() * 900000 + 100000)::TEXT, 6, '0')),
    p_cash_tendered_cents, COALESCE(p_change_cents, 0), v_recorded_by
  ) RETURNING id INTO v_payment_id;

  UPDATE public.invoices
  SET amount_paid_cents = amount_paid_cents + p_amount_cents,
      status = CASE
        WHEN (amount_paid_cents + p_amount_cents) >= total_amount_cents THEN 'paid'::public.invoice_status
        ELSE 'partially_paid'::public.invoice_status
      END,
      updated_at = NOW()
  WHERE id = p_invoice_id
  RETURNING * INTO v_inv;

  IF v_inv.status = 'paid' THEN
    UPDATE public.mechanic_earnings
    SET status = 'approved'
    WHERE service_order_id = v_inv.service_order_id
      AND status = 'accrued';
  END IF;

  PERFORM public._safe_notify(
    'payment_rcvd_' || v_payment_id::text,
    v_cust_profile_id,
    'customer',
    'Payment Confirmed: ' || v_inv.invoice_number,
    'Payment ' || v_payment_number || ' recorded for invoice ' || v_inv.invoice_number || '.',
    'payment_received'::public.notification_type,
    'invoice'::public.notification_entity_type,
    v_inv.id,
    jsonb_build_object('payment_id', v_payment_id, 'payment_number', v_payment_number, 'amount_cents', p_amount_cents)
  );

  RETURN v_payment_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 10. HANDOVER CLOSURE + AUTO MAINTENANCE REMINDERS + STATUS HISTORY
-- ============================================================================

CREATE OR REPLACE FUNCTION public.record_vehicle_handover(
  p_service_order_id UUID,
  p_admin_id UUID,
  p_checklist JSONB DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_payment_override_reason TEXT DEFAULT NULL
) RETURNS UUID AS $$
DECLARE
  v_handover_id UUID;
  v_order public.service_orders;
  v_outstanding BIGINT;
  v_cust_profile_id UUID;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can record handover';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = p_service_order_id FOR UPDATE;
  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'Service order % not found', p_service_order_id;
  END IF;

  SELECT outstanding_balance_cents INTO v_outstanding
  FROM public.invoices
  WHERE service_order_id = p_service_order_id AND status != 'cancelled'
  ORDER BY created_at DESC LIMIT 1;

  IF v_outstanding IS NOT NULL AND v_outstanding > 0 AND (p_payment_override_reason IS NULL OR TRIM(p_payment_override_reason) = '') THEN
    RAISE EXCEPTION 'Cannot handover vehicle with outstanding balance of % cents without authorized override reason', v_outstanding;
  END IF;

  INSERT INTO public.vehicle_handovers (
    service_order_id, customer_id, responsible_admin_id,
    payment_override_reason, checklist, notes
  ) VALUES (
    p_service_order_id, v_order.customer_id, COALESCE(p_admin_id, auth.uid()),
    p_payment_override_reason,
    COALESCE(p_checklist, '{"vehicle_cleaned": true, "personal_items_returned": true, "old_parts_presented": true, "keys_returned": true}'::jsonb),
    p_notes
  ) RETURNING id INTO v_handover_id;

  UPDATE public.service_orders
  SET status = 'closed', assigned_bay = NULL, updated_at = NOW()
  WHERE id = p_service_order_id;

  UPDATE public.workshop_bays
  SET status = 'available', current_service_order_id = NULL, updated_at = NOW()
  WHERE current_service_order_id = p_service_order_id;

  -- Generate 6-month & +10,000 KM maintenance reminders automatically at handover.
  PERFORM public.generate_service_order_reminders(p_service_order_id);

  INSERT INTO public.service_order_status_history (
    service_order_id, from_status, to_status, changed_by, notes
  ) VALUES (
    p_service_order_id, v_order.status, 'closed', COALESCE(p_admin_id, auth.uid()),
    COALESCE(NULLIF(BTRIM(p_notes), ''), 'Vehicle handed over and service closed')
  );

  SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_order.customer_id;
  PERFORM public._safe_notify(
    'handover_done_' || v_handover_id::text,
    v_cust_profile_id,
    'customer',
    'Vehicle Handed Over: ' || v_order.order_number,
    'Your service order ' || v_order.order_number || ' is complete. Upcoming maintenance reminders have been scheduled.',
    'handover_ready'::public.notification_type,
    'service_order'::public.notification_entity_type,
    p_service_order_id,
    jsonb_build_object('handover_id', v_handover_id, 'order_number', v_order.order_number)
  );

  RETURN v_handover_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 11. REMINDERS HARDENING & MANUAL REMINDER CREATION
-- ============================================================================

CREATE OR REPLACE FUNCTION public.generate_service_order_reminders(p_service_order_id UUID)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order RECORD;
  v_vehicle RECORD;
  v_customer_id UUID;
  v_created_count INT := 0;
  v_due_date DATE;
  v_due_km INT;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can generate reminders';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = p_service_order_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Service order % not found', p_service_order_id;
  END IF;

  SELECT * INTO v_vehicle FROM public.vehicles WHERE id = v_order.vehicle_id;
  v_customer_id := v_order.customer_id;

  v_due_date := ((NOW() AT TIME ZONE 'Asia/Jakarta')::date + INTERVAL '6 months')::DATE;
  IF NOT EXISTS (
    SELECT 1 FROM public.maintenance_reminders
    WHERE vehicle_id = v_vehicle.id
      AND service_order_id = p_service_order_id
      AND reminder_type = 'scheduled_date'
  ) THEN
    INSERT INTO public.maintenance_reminders (
      customer_id, vehicle_id, service_order_id, reminder_type,
      title, description, due_date, status
    ) VALUES (
      v_customer_id, v_vehicle.id, p_service_order_id, 'scheduled_date',
      '6-Month Routine Maintenance Check',
      'Regular fluid levels, brake wear, and multi-point inspection for ' || v_vehicle.make || ' ' || v_vehicle.model,
      v_due_date, 'pending'
    );
    v_created_count := v_created_count + 1;
  END IF;

  IF v_vehicle.mileage IS NOT NULL AND v_vehicle.mileage > 0 THEN
    v_due_km := v_vehicle.mileage + 10000;
  ELSE
    v_due_km := 10000;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.maintenance_reminders
    WHERE vehicle_id = v_vehicle.id
      AND service_order_id = p_service_order_id
      AND reminder_type = 'mileage_odometer'
  ) THEN
    INSERT INTO public.maintenance_reminders (
      customer_id, vehicle_id, service_order_id, reminder_type,
      title, description, due_odometer_km, status
    ) VALUES (
      v_customer_id, v_vehicle.id, p_service_order_id, 'mileage_odometer',
      'Periodic 10,000 KM Engine & Filter Service',
      'Scheduled synthetic engine oil replacement and oil filter replacement at ' || v_due_km || ' KM.',
      v_due_km, 'pending'
    );
    v_created_count := v_created_count + 1;
  END IF;

  RETURN v_created_count;
END;
$$;

CREATE OR REPLACE FUNCTION public.dismiss_maintenance_reminder(p_reminder_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role public.user_role := public.current_user_role();
  v_profile_id UUID;
BEGIN
  SELECT c.profile_id INTO v_profile_id
  FROM public.maintenance_reminders mr
  JOIN public.customers c ON c.id = mr.customer_id
  WHERE mr.id = p_reminder_id;

  IF v_role != 'admin' AND (v_profile_id IS NULL OR v_profile_id != auth.uid()) THEN
    RAISE EXCEPTION 'Unauthorized: cannot dismiss this reminder';
  END IF;

  UPDATE public.maintenance_reminders
  SET status = 'dismissed',
      dismissed_at = NOW(),
      updated_at = NOW()
  WHERE id = p_reminder_id;
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.process_due_reminders()
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_rec RECORD;
  v_cust RECORD;
  v_count INT := 0;
  v_idempotency TEXT;
  v_today DATE := (NOW() AT TIME ZONE 'Asia/Jakarta')::date;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can process due reminders';
  END IF;

  FOR v_rec IN
    SELECT r.*, v.make, v.model, v.license_plate
    FROM public.maintenance_reminders r
    JOIN public.vehicles v ON v.id = r.vehicle_id
    WHERE r.status = 'pending'
      AND (
        (r.reminder_type IN ('scheduled_date', 'seasonal', 'inspection_followup') AND r.due_date IS NOT NULL AND r.due_date <= v_today)
        OR (r.reminder_type = 'mileage_odometer' AND r.due_odometer_km IS NOT NULL AND r.due_odometer_km <= COALESCE(v.mileage, 0))
      )
  LOOP
    SELECT c.profile_id INTO v_cust FROM public.customers c WHERE c.id = v_rec.customer_id;
    IF v_cust.profile_id IS NOT NULL THEN
      v_idempotency := 'reminder_' || v_rec.id || '_' || TO_CHAR(v_today, 'YYYY-MM-DD');
      PERFORM public._safe_notify(
        v_idempotency,
        v_cust.profile_id,
        'customer',
        'Service Due: ' || v_rec.title,
        'Your ' || v_rec.make || ' ' || v_rec.model || ' (' || v_rec.license_plate || ') has reached its scheduled maintenance interval.',
        'reminder'::public.notification_type,
        'reminder'::public.notification_entity_type,
        v_rec.id,
        jsonb_build_object('vehicle_id', v_rec.vehicle_id, 'reminder_id', v_rec.id)
      );

      UPDATE public.maintenance_reminders
      SET status = 'notified',
          last_notified_at = NOW(),
          updated_at = NOW()
      WHERE id = v_rec.id;

      v_count := v_count + 1;
    END IF;
  END LOOP;

  RETURN v_count;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_maintenance_reminder(
  p_customer_id UUID,
  p_vehicle_id UUID,
  p_reminder_type public.reminder_type,
  p_title TEXT,
  p_due_date DATE DEFAULT NULL,
  p_due_mileage INTEGER DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_service_order_id UUID DEFAULT NULL
) RETURNS public.maintenance_reminders
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_rem public.maintenance_reminders;
  v_cust_profile_id UUID;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can create maintenance reminders';
  END IF;

  INSERT INTO public.maintenance_reminders (
    customer_id, vehicle_id, service_order_id, reminder_type,
    title, description, due_date, due_odometer_km, status
  ) VALUES (
    p_customer_id, p_vehicle_id, p_service_order_id, p_reminder_type,
    BTRIM(p_title), NULLIF(BTRIM(p_notes), ''), p_due_date, p_due_mileage, 'pending'
  ) RETURNING * INTO v_rem;

  SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = p_customer_id;
  PERFORM public._safe_notify(
    'manual_rem_' || v_rem.id::text,
    v_cust_profile_id,
    'customer',
    'Maintenance Reminder Scheduled: ' || v_rem.title,
    COALESCE(v_rem.description, 'A new maintenance reminder has been added for your vehicle.'),
    'reminder'::public.notification_type,
    'reminder'::public.notification_entity_type,
    v_rem.id,
    jsonb_build_object('vehicle_id', p_vehicle_id, 'reminder_id', v_rem.id)
  );

  RETURN v_rem;
END;
$$;

-- ============================================================================
-- 12. REPORTS TIMEZONE FIX (Asia/Jakarta) & COMPLETED ORDERS LIST
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_workshop_daily_metrics(
  report_date DATE DEFAULT (NOW() AT TIME ZONE 'Asia/Jakarta')::date
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_target_date DATE := COALESCE(report_date, (NOW() AT TIME ZONE 'Asia/Jakarta')::date);
  v_active_orders INT;
  v_completed_today INT;
  v_bays_occupied INT;
  v_total_bays INT;
  v_settled_cents BIGINT;
  v_outstanding_cents BIGINT;
  v_completed_orders JSONB;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can view daily metrics';
  END IF;

  SELECT COUNT(*) INTO v_active_orders
  FROM public.service_orders
  WHERE status NOT IN ('closed', 'cancelled');

  SELECT COUNT(*) INTO v_completed_today
  FROM public.service_orders
  WHERE status IN ('completed', 'closed')
    AND (updated_at AT TIME ZONE 'Asia/Jakarta')::date = v_target_date;

  SELECT GREATEST(COUNT(*), 1), COUNT(*) FILTER (WHERE status = 'occupied')
  INTO v_total_bays, v_bays_occupied
  FROM public.workshop_bays;

  SELECT COALESCE(SUM(amount_cents), 0) INTO v_settled_cents
  FROM public.payments
  WHERE payment_status = 'completed'
    AND (created_at AT TIME ZONE 'Asia/Jakarta')::date = v_target_date;

  SELECT COALESCE(SUM(outstanding_balance_cents), 0) INTO v_outstanding_cents
  FROM public.invoices
  WHERE status IN ('issued', 'partially_paid');

  SELECT COALESCE(jsonb_agg(sub ORDER BY sub.updated_at DESC), '[]'::jsonb)
  INTO v_completed_orders
  FROM (
    SELECT
      so.id,
      so.order_number,
      so.status::text AS status,
      COALESCE(v.license_plate, '-') AS license_plate,
      COALESCE(TRIM(v.make || ' ' || v.model), '-') AS vehicle_label,
      COALESCE(c.full_name, '-') AS customer_name,
      inv.invoice_number,
      COALESCE(inv.total_amount_cents, 0) AS total_amount_cents,
      COALESCE(inv.amount_paid_cents, 0) AS amount_paid_cents,
      so.updated_at
    FROM public.service_orders so
    LEFT JOIN public.vehicles v ON v.id = so.vehicle_id
    LEFT JOIN public.customers c ON c.id = so.customer_id
    LEFT JOIN LATERAL (
      SELECT invoice_number, total_amount_cents, amount_paid_cents
      FROM public.invoices
      WHERE service_order_id = so.id AND status != 'cancelled'
      ORDER BY created_at DESC
      LIMIT 1
    ) inv ON TRUE
    WHERE so.status IN ('completed', 'closed')
      AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date = v_target_date
  ) sub;

  RETURN jsonb_build_object(
    'report_date', v_target_date,
    'active_orders_count', v_active_orders,
    'completed_today_count', v_completed_today,
    'total_bays', v_total_bays,
    'bays_occupied', v_bays_occupied,
    'bay_occupancy_rate', ROUND((v_bays_occupied::numeric / v_total_bays::numeric) * 100, 1),
    'settled_revenue_cents', v_settled_cents,
    'outstanding_receivables_cents', v_outstanding_cents,
    'completed_orders', v_completed_orders
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_workshop_monthly_metrics(
  report_month DATE DEFAULT (NOW() AT TIME ZONE 'Asia/Jakarta')::date
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_target DATE := COALESCE(report_month, (NOW() AT TIME ZONE 'Asia/Jakarta')::date);
  v_month_start DATE := DATE_TRUNC('month', v_target)::DATE;
  v_month_end DATE := (DATE_TRUNC('month', v_target) + INTERVAL '1 month' - INTERVAL '1 day')::DATE;
  v_total_completed INT;
  v_gross_revenue_cents BIGINT;
  v_parts_cogs_cents BIGINT;
  v_labor_revenue_cents BIGINT;
  v_gross_margin_cents BIGINT;
  v_top_parts JSONB;
  v_mechanic_workload JSONB;
  v_completed_orders JSONB;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can view monthly metrics';
  END IF;

  SELECT COUNT(*) INTO v_total_completed
  FROM public.service_orders
  WHERE status IN ('completed', 'closed')
    AND (updated_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
    AND (updated_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end;

  SELECT COALESCE(SUM(amount_cents), 0) INTO v_gross_revenue_cents
  FROM public.payments
  WHERE payment_status = 'completed'
    AND (created_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
    AND (created_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end;

  SELECT COALESCE(SUM(total_cost_cents), 0) INTO v_parts_cogs_cents
  FROM public.service_task_part_consumptions
  WHERE (created_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
    AND (created_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end;

  SELECT COALESCE(SUM(subtotal_labor_cents), 0) INTO v_labor_revenue_cents
  FROM public.invoices
  WHERE status IN ('issued', 'partially_paid', 'paid')
    AND (COALESCE(finalized_at, created_at) AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
    AND (COALESCE(finalized_at, created_at) AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end;

  v_gross_margin_cents := GREATEST(0, v_gross_revenue_cents - v_parts_cogs_cents);

  SELECT jsonb_agg(sub) INTO v_top_parts FROM (
    SELECT p.sku, p.name, SUM(c.quantity_consumed) AS units_consumed, SUM(c.total_cost_cents) AS total_cogs_cents
    FROM public.service_task_part_consumptions c
    JOIN public.parts p ON p.id = c.part_id
    WHERE (c.created_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
      AND (c.created_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end
    GROUP BY p.sku, p.name
    ORDER BY units_consumed DESC
    LIMIT 5
  ) sub;

  SELECT jsonb_agg(m_sub) INTO v_mechanic_workload FROM (
    SELECT
      prof.id AS mechanic_id,
      prof.full_name,
      COALESCE((
        SELECT COUNT(DISTINCT t.id)
        FROM public.service_order_tasks t
        WHERE t.assigned_mechanic_id = prof.id
          AND t.status = 'completed'
          AND (t.completed_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
          AND (t.completed_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end
      ), 0) AS completed_tasks_count,
      COALESCE((
        SELECT SUM(alloc.allocated_cents)
        FROM public.mechanic_earning_allocations alloc
        WHERE alloc.mechanic_id = prof.id
          AND (alloc.created_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
          AND (alloc.created_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end
      ), 0) AS total_incentive_cents
    FROM public.profiles prof
    WHERE prof.role = 'mechanic'
    ORDER BY completed_tasks_count DESC
  ) m_sub;

  SELECT COALESCE(jsonb_agg(sub ORDER BY sub.updated_at DESC), '[]'::jsonb)
  INTO v_completed_orders
  FROM (
    SELECT
      so.id,
      so.order_number,
      so.status::text AS status,
      COALESCE(v.license_plate, '-') AS license_plate,
      COALESCE(TRIM(v.make || ' ' || v.model), '-') AS vehicle_label,
      COALESCE(c.full_name, '-') AS customer_name,
      inv.invoice_number,
      COALESCE(inv.total_amount_cents, 0) AS total_amount_cents,
      COALESCE(inv.amount_paid_cents, 0) AS amount_paid_cents,
      so.updated_at
    FROM public.service_orders so
    LEFT JOIN public.vehicles v ON v.id = so.vehicle_id
    LEFT JOIN public.customers c ON c.id = so.customer_id
    LEFT JOIN LATERAL (
      SELECT invoice_number, total_amount_cents, amount_paid_cents
      FROM public.invoices
      WHERE service_order_id = so.id AND status != 'cancelled'
      ORDER BY created_at DESC
      LIMIT 1
    ) inv ON TRUE
    WHERE so.status IN ('completed', 'closed')
      AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
      AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end
  ) sub;

  RETURN jsonb_build_object(
    'month_start', v_month_start,
    'month_end', v_month_end,
    'total_orders_completed', v_total_completed,
    'gross_revenue_cents', v_gross_revenue_cents,
    'parts_cogs_cents', v_parts_cogs_cents,
    'labor_revenue_cents', v_labor_revenue_cents,
    'gross_margin_cents', v_gross_margin_cents,
    'top_consumed_parts', COALESCE(v_top_parts, '[]'::jsonb),
    'mechanic_workload', COALESCE(v_mechanic_workload, '[]'::jsonb),
    'completed_orders', v_completed_orders
  );
END;
$$;
