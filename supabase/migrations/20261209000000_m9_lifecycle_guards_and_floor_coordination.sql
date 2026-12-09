-- Migration: 20261209000000_m9_lifecycle_guards_and_floor_coordination.sql
-- Milestone: M9 - Lifecycle State Guards, Inspection Assignment, Admin Floor Coordination,
--                 and Bounded Inventory/Task Controls

-- ============================================================================
-- 1. ADMIN NOTIFICATION FAN-OUT HELPER & RLS INSPECTION VISIBILITY FIX
-- ============================================================================

CREATE OR REPLACE FUNCTION public._notify_admins(
  p_idempotency_prefix TEXT,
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
DECLARE
  v_admin RECORD;
BEGIN
  FOR v_admin IN
    SELECT id FROM public.profiles WHERE role = 'admin'
  LOOP
    PERFORM public._safe_notify(
      p_idempotency_prefix || '_' || v_admin.id::text,
      v_admin.id,
      'admin',
      p_title,
      p_message,
      p_type,
      p_entity_type,
      p_entity_id,
      p_metadata
    );
  END LOOP;
END;
$$;

-- Allow mechanics to read service_orders associated with active unassigned inspections
-- so vehicle details and order numbers display cleanly in Mechanic Home Queue.
CREATE OR REPLACE FUNCTION public.is_mechanic_assigned_to_order(p_order_id UUID)
RETURNS BOOLEAN AS $$
BEGIN
  RETURN EXISTS (
    SELECT 1 FROM public.mechanic_assignments ma
    WHERE ma.service_order_id = p_order_id AND ma.mechanic_id = auth.uid()
  )
  OR EXISTS (
    SELECT 1 FROM public.service_order_tasks t
    WHERE t.service_order_id = p_order_id AND t.assigned_mechanic_id = auth.uid()
  )
  OR EXISTS (
    SELECT 1 FROM public.inspections i
    WHERE i.service_order_id = p_order_id
      AND (
        i.mechanic_id = auth.uid()
        OR (i.mechanic_id IS NULL AND i.status IN ('assigned', 'in_progress'))
      )
  );
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 2. INTAKE & INSPECTION LIFECYCLE GUARDS
-- ============================================================================

DROP FUNCTION IF EXISTS public.create_service_order_intake(
  UUID, UUID, INT, TEXT, public.intake_type, UUID, TEXT, TEXT, TEXT
);

CREATE OR REPLACE FUNCTION public.create_service_order_intake(
  p_customer_id UUID,
  p_vehicle_id UUID,
  p_odometer INT,
  p_customer_complaint TEXT,
  p_intake_type public.intake_type DEFAULT 'walk_in',
  p_booking_id UUID DEFAULT NULL,
  p_fuel_level TEXT DEFAULT NULL,
  p_initial_notes TEXT DEFAULT NULL,
  p_assigned_bay TEXT DEFAULT 'Bay 01',
  p_mechanic_id UUID DEFAULT NULL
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

  IF p_odometer IS NULL OR p_odometer < 0 THEN
    RAISE EXCEPTION 'Odometer must be non-negative';
  END IF;

  IF p_mechanic_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.profiles
      WHERE id = p_mechanic_id AND role = 'mechanic'
    ) THEN
      RAISE EXCEPTION 'Selected inspection mechanic is not valid';
    END IF;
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
    IF v_booking.status != 'confirmed' THEN
      RAISE EXCEPTION 'Booking must be verified/confirmed before check-in (current status: %)', v_booking.status;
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
    service_order_id, mechanic_id, status, created_at, updated_at
  ) VALUES (
    v_new_order.id, p_mechanic_id, 'assigned', NOW(), NOW()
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

  IF p_mechanic_id IS NOT NULL THEN
    PERFORM public._safe_notify(
      'inspection_assigned_' || v_inspection_id::text || '_' || p_mechanic_id::text,
      p_mechanic_id,
      'mechanic',
      'Inspection Assigned: ' || v_new_order.order_number,
      'Initial vehicle inspection is assigned to you at ' || COALESCE(v_resolved_bay_name, 'workshop floor') || '.',
      'assignment'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_new_order.id,
      jsonb_build_object('inspection_id', v_inspection_id, 'order_number', v_new_order.order_number)
    );
  END IF;

  RETURN v_new_order;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.assign_inspection_mechanic(
  p_inspection_id UUID,
  p_mechanic_id UUID
)
RETURNS public.inspections AS $$
DECLARE
  v_insp public.inspections;
  v_order public.service_orders;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can assign inspection mechanics';
  END IF;

  IF p_mechanic_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.profiles WHERE id = p_mechanic_id AND role = 'mechanic'
  ) THEN
    RAISE EXCEPTION 'Valid mechanic profile is required';
  END IF;

  SELECT * INTO v_insp FROM public.inspections WHERE id = p_inspection_id FOR UPDATE;
  IF v_insp.id IS NULL THEN
    RAISE EXCEPTION 'Inspection % not found', p_inspection_id;
  END IF;

  IF v_insp.status IN ('completed', 'reviewed') THEN
    RAISE EXCEPTION 'Cannot reassign a completed or reviewed inspection';
  END IF;

  UPDATE public.inspections
  SET mechanic_id = p_mechanic_id,
      updated_at = NOW()
  WHERE id = p_inspection_id
  RETURNING * INTO v_insp;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_insp.service_order_id;
  IF v_order.id IS NOT NULL THEN
    PERFORM public._safe_notify(
      'inspection_reassigned_' || v_insp.id::text || '_' || p_mechanic_id::text,
      p_mechanic_id,
      'mechanic',
      'Inspection Assigned: ' || v_order.order_number,
      'Vehicle inspection for ' || v_order.order_number || ' has been assigned to you.',
      'assignment'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('inspection_id', v_insp.id, 'order_number', v_order.order_number)
    );
  END IF;

  RETURN v_insp;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.claim_inspection(
  p_inspection_id UUID
)
RETURNS public.inspections AS $$
DECLARE
  v_insp public.inspections;
  v_order public.service_orders;
  v_caller_role public.user_role;
BEGIN
  v_caller_role := public.current_user_role();
  IF v_caller_role NOT IN ('mechanic', 'admin') THEN
    RAISE EXCEPTION 'Unauthorized: only mechanic or admin can claim inspections';
  END IF;

  SELECT * INTO v_insp FROM public.inspections WHERE id = p_inspection_id FOR UPDATE;
  IF v_insp.id IS NULL THEN
    RAISE EXCEPTION 'Inspection % not found', p_inspection_id;
  END IF;

  IF v_insp.status IN ('completed', 'reviewed') THEN
    RAISE EXCEPTION 'Inspection is already completed (status: %)', v_insp.status;
  END IF;

  IF v_insp.mechanic_id IS NOT NULL AND v_insp.mechanic_id != auth.uid() AND v_caller_role != 'admin' THEN
    RAISE EXCEPTION 'Inspection is already assigned to another mechanic';
  END IF;

  UPDATE public.inspections
  SET mechanic_id = COALESCE(mechanic_id, auth.uid()),
      status = CASE
        WHEN status = 'assigned' THEN 'in_progress'::public.inspection_status
        ELSE status
      END,
      started_at = COALESCE(started_at, NOW()),
      updated_at = NOW()
  WHERE id = p_inspection_id
  RETURNING * INTO v_insp;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_insp.service_order_id FOR UPDATE;
  IF v_order.id IS NOT NULL AND v_order.status IN ('intake_pending', 'inspection_pending') THEN
    UPDATE public.service_orders
    SET status = 'inspection_in_progress',
        updated_at = NOW()
    WHERE id = v_order.id;

    INSERT INTO public.service_order_status_history (
      service_order_id, from_status, to_status, changed_by, notes
    ) VALUES (
      v_order.id, v_order.status, 'inspection_in_progress', auth.uid(),
      'Mechanic claimed and started vehicle inspection'
    );
  END IF;

  RETURN v_insp;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.submit_inspection(
  p_inspection_id UUID,
  p_summary TEXT,
  p_mechanic_id UUID DEFAULT NULL
)
RETURNS public.inspections AS $$
DECLARE
  v_inspection public.inspections;
  v_order public.service_orders;
  v_findings_count INT;
  v_caller_role public.user_role;
BEGIN
  v_caller_role := public.current_user_role();
  IF v_caller_role NOT IN ('admin', 'mechanic') THEN
    RAISE EXCEPTION 'Unauthorized: only mechanic or admin can submit inspections';
  END IF;

  SELECT * INTO v_inspection FROM public.inspections WHERE id = p_inspection_id FOR UPDATE;
  IF v_inspection.id IS NULL THEN
    RAISE EXCEPTION 'Inspection session not found';
  END IF;

  IF v_inspection.status IN ('completed', 'reviewed') THEN
    RAISE EXCEPTION 'Inspection has already been submitted (status: %)', v_inspection.status;
  END IF;

  IF v_caller_role = 'mechanic' AND v_inspection.mechanic_id IS NOT NULL AND v_inspection.mechanic_id != auth.uid() THEN
    RAISE EXCEPTION 'Unauthorized: inspection belongs to another mechanic';
  END IF;

  SELECT COUNT(*) INTO v_findings_count FROM public.inspection_findings WHERE inspection_id = p_inspection_id;
  IF v_findings_count = 0 THEN
    RAISE EXCEPTION 'Cannot submit inspection without recording diagnostic findings';
  END IF;

  UPDATE public.inspections
  SET status = 'completed',
      summary = COALESCE(NULLIF(BTRIM(p_summary), ''), summary),
      mechanic_id = COALESCE(mechanic_id, p_mechanic_id, auth.uid()),
      completed_at = NOW(),
      updated_at = NOW()
  WHERE id = p_inspection_id
  RETURNING * INTO v_inspection;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_inspection.service_order_id FOR UPDATE;
  IF v_order.id IS NOT NULL THEN
    IF v_order.status IN ('intake_pending', 'inspection_pending', 'inspection_in_progress', 'inspection_completed') THEN
      UPDATE public.service_orders
      SET status = 'estimate_pending',
          updated_at = NOW()
      WHERE id = v_order.id;

      INSERT INTO public.service_order_status_history (
        service_order_id, from_status, to_status, changed_by, notes
      ) VALUES (
        v_order.id, v_order.status, 'estimate_pending', auth.uid(),
        'Inspection completed and submitted for estimate review'
      );
    END IF;

    PERFORM public._notify_admins(
      'insp_submit_' || v_inspection.id::text,
      'Inspection Submitted: ' || v_order.order_number,
      'Mechanic submitted ' || v_findings_count::text || ' diagnostic finding(s) for ' || v_order.order_number || '.',
      'service_status'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('inspection_id', v_inspection.id, 'order_number', v_order.order_number, 'order_status', v_order.status)
    );
  END IF;

  RETURN v_inspection;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 3. ESTIMATE PUBLISH & AUTHORIZATION GUARDS
-- ============================================================================

CREATE OR REPLACE FUNCTION public.publish_estimate_to_customer(
  p_estimate_id UUID
)
RETURNS public.estimates AS $$
DECLARE
  v_est public.estimates;
  v_order public.service_orders;
  v_item_count INT;
  v_cust_profile_id UUID;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can publish estimates';
  END IF;

  SELECT * INTO v_est FROM public.estimates WHERE id = p_estimate_id FOR UPDATE;
  IF v_est.id IS NULL THEN
    RAISE EXCEPTION 'Estimate % not found', p_estimate_id;
  END IF;

  IF v_est.status != 'draft' THEN
    RAISE EXCEPTION 'Estimate is already % and cannot be re-published', v_est.status;
  END IF;

  SELECT COUNT(*) INTO v_item_count FROM public.estimate_items WHERE estimate_id = p_estimate_id;
  IF v_item_count = 0 THEN
    RAISE EXCEPTION 'Cannot publish an empty estimate without line items';
  END IF;

  IF NOT COALESCE(v_est.is_supplementary, false) THEN
    IF EXISTS (
      SELECT 1 FROM public.estimates
      WHERE service_order_id = v_est.service_order_id
        AND id != p_estimate_id
        AND NOT COALESCE(is_supplementary, false)
        AND status IN ('sent', 'approved', 'partially_approved')
    ) THEN
      RAISE EXCEPTION 'A primary estimate for this service order is already sent or approved';
    END IF;
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_est.service_order_id FOR UPDATE;
  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'Service order not found for estimate';
  END IF;

  UPDATE public.estimates
  SET status = 'sent',
      updated_at = NOW()
  WHERE id = p_estimate_id
  RETURNING * INTO v_est;

  IF NOT COALESCE(v_est.is_supplementary, false)
     AND v_order.status IN ('inspection_completed', 'estimate_pending', 'estimate_rejected') THEN
    IF v_order.status != 'estimate_pending' THEN
      UPDATE public.service_orders
      SET status = 'estimate_pending',
          updated_at = NOW()
      WHERE id = v_order.id;

      INSERT INTO public.service_order_status_history (
        service_order_id, from_status, to_status, changed_by, notes
      ) VALUES (
        v_order.id, v_order.status, 'estimate_pending', auth.uid(),
        'Estimate published to customer'
      );
    END IF;
  END IF;

  SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_order.customer_id;
  PERFORM public._safe_notify(
    'estimate_sent_' || v_est.id::text,
    v_cust_profile_id,
    'customer',
    CASE
      WHEN COALESCE(v_est.is_supplementary, false) THEN 'Supplementary Estimate Ready: ' || v_order.order_number
      ELSE 'Service Estimate Ready: ' || v_order.order_number
    END,
    'Please review and authorize estimate revision #' || v_est.revision_number::text || ' for ' || v_order.order_number || '.',
    'estimate_ready'::public.notification_type,
    'estimate'::public.notification_entity_type,
    v_est.id,
    jsonb_build_object('estimate_id', v_est.id, 'service_order_id', v_order.id, 'order_number', v_order.order_number)
  );

  RETURN v_est;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.authorize_estimate_items(
  p_estimate_id UUID,
  p_approved_item_ids UUID[],
  p_rejected_item_ids UUID[],
  p_notes TEXT DEFAULT NULL
)
RETURNS public.estimates AS $$
DECLARE
  v_est public.estimates;
  v_order public.service_orders;
  v_cust_profile UUID;
  v_new_status public.estimate_status;
  v_pending_or_rejected INT;
  v_approved_count INT;
  v_target_order_status public.service_order_status;
BEGIN
  SELECT * INTO v_est FROM public.estimates WHERE id = p_estimate_id FOR UPDATE;
  IF v_est.id IS NULL THEN
    RAISE EXCEPTION 'Estimate not found';
  END IF;

  IF v_est.status != 'sent' THEN
    RAISE EXCEPTION 'Estimate cannot be modified after authorization (current status: %)', v_est.status;
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_est.service_order_id FOR UPDATE;
  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'Service order not found';
  END IF;

  SELECT profile_id INTO v_cust_profile FROM public.customers WHERE id = v_order.customer_id;
  IF auth.uid() != v_cust_profile AND public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized to authorize this estimate';
  END IF;

  UPDATE public.estimate_items
  SET authorization_status = 'approved'
  WHERE estimate_id = p_estimate_id AND id = ANY(COALESCE(p_approved_item_ids, ARRAY[]::UUID[]));

  UPDATE public.estimate_items
  SET authorization_status = 'rejected'
  WHERE estimate_id = p_estimate_id AND id = ANY(COALESCE(p_rejected_item_ids, ARRAY[]::UUID[]));

  SELECT COUNT(*) FILTER (WHERE authorization_status = 'approved'),
         COUNT(*) FILTER (WHERE authorization_status != 'approved')
  INTO v_approved_count, v_pending_or_rejected
  FROM public.estimate_items
  WHERE estimate_id = p_estimate_id;

  IF v_approved_count = 0 THEN
    v_new_status := 'rejected';
  ELSIF v_pending_or_rejected > 0 THEN
    v_new_status := 'partially_approved';
  ELSE
    v_new_status := 'approved';
  END IF;

  UPDATE public.estimates
  SET status = v_new_status, updated_at = NOW()
  WHERE id = p_estimate_id
  RETURNING * INTO v_est;

  INSERT INTO public.estimate_authorizations (estimate_id, authorized_by, status, notes)
  VALUES (p_estimate_id, auth.uid(), v_new_status, p_notes);

  IF NOT COALESCE(v_est.is_supplementary, false) THEN
    v_target_order_status := CASE
      WHEN v_new_status IN ('approved', 'partially_approved') THEN 'estimate_approved'::public.service_order_status
      ELSE 'estimate_rejected'::public.service_order_status
    END;

    UPDATE public.service_orders
    SET status = v_target_order_status,
        updated_at = NOW()
    WHERE id = v_est.service_order_id;

    INSERT INTO public.service_order_status_history (
      service_order_id, from_status, to_status, changed_by, notes
    ) VALUES (
      v_order.id, v_order.status, v_target_order_status, auth.uid(),
      'Customer ' || v_new_status::text || ' estimate'
    );
  END IF;

  PERFORM public._notify_admins(
    'est_auth_' || v_est.id::text || '_' || v_new_status::text,
    'Estimate ' || UPPER(REPLACE(v_new_status::text, '_', ' ')) || ': ' || v_order.order_number,
    'Customer responded to estimate for ' || v_order.order_number || ' (' || v_new_status::text || ').',
    'service_status'::public.notification_type,
    'estimate'::public.notification_entity_type,
    v_est.id,
    jsonb_build_object('estimate_id', v_est.id, 'service_order_id', v_order.id, 'decision', v_new_status::text)
  );

  RETURN v_est;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 4. WORKSHOP DISPATCH & TASK EXECUTION GUARDS
-- ============================================================================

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

  IF p_tasks IS NULL OR jsonb_typeof(p_tasks) != 'array' OR jsonb_array_length(p_tasks) = 0 THEN
    RAISE EXCEPTION 'At least one task is required for dispatch';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = p_service_order_id FOR UPDATE;
  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'Service order not found';
  END IF;
  v_old_status := v_order.status;

  IF v_order.status NOT IN ('estimate_approved', 'in_progress') THEN
    RAISE EXCEPTION 'Service order % is in status "%" and cannot be dispatched', v_order.order_number, v_order.status;
  END IF;

  IF v_order.status = 'in_progress' AND NOT EXISTS (
    SELECT 1
    FROM public.estimate_items ei
    JOIN public.estimates e ON e.id = ei.estimate_id
    WHERE e.service_order_id = p_service_order_id
      AND e.status IN ('approved', 'partially_approved')
      AND ei.authorization_status = 'approved'
      AND NOT EXISTS (
        SELECT 1
        FROM public.service_order_tasks t
        WHERE t.service_order_id = p_service_order_id
          AND t.estimate_item_id = ei.id
      )
  ) THEN
    RAISE EXCEPTION 'Operations for service order % are already dispatched with no remaining undispatched approved items', v_order.order_number;
  END IF;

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

    IF v_est_item_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.service_order_tasks
      WHERE service_order_id = p_service_order_id
        AND estimate_item_id = v_est_item_id
    ) THEN
      RAISE EXCEPTION 'Estimate item % has already been dispatched for service order %', v_est_item_id, v_order.order_number;
    END IF;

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

CREATE OR REPLACE FUNCTION public.start_task_operation(
  p_task_id UUID,
  p_mechanic_id UUID DEFAULT NULL
)
RETURNS public.service_order_tasks AS $$
DECLARE
  v_task public.service_order_tasks;
  v_dep public.service_order_tasks;
  v_est_item public.estimate_items;
BEGIN
  IF public.current_user_role() NOT IN ('admin', 'mechanic') THEN
    RAISE EXCEPTION 'Unauthorized: only admin or mechanic can start tasks';
  END IF;

  SELECT * INTO v_task FROM public.service_order_tasks WHERE id = p_task_id FOR UPDATE;
  IF v_task.id IS NULL THEN
    RAISE EXCEPTION 'Task not found';
  END IF;

  IF v_task.status = 'completed' THEN
    RAISE EXCEPTION 'Cannot start a completed task';
  END IF;

  IF v_task.estimate_item_id IS NOT NULL THEN
    SELECT * INTO v_est_item FROM public.estimate_items WHERE id = v_task.estimate_item_id;
    IF v_est_item.id IS NOT NULL AND v_est_item.authorization_status != 'approved' THEN
      RAISE EXCEPTION 'Cannot start task: linked estimate item is not approved (status: %)', v_est_item.authorization_status;
    END IF;
  END IF;

  IF v_task.depends_on_task_id IS NOT NULL THEN
    SELECT * INTO v_dep FROM public.service_order_tasks WHERE id = v_task.depends_on_task_id;
    IF v_dep.id IS NOT NULL AND v_dep.status != 'completed' THEN
      RAISE EXCEPTION 'Cannot start task: prerequisite task "%" is not completed (status: %)', v_dep.title, v_dep.status;
    END IF;
  END IF;

  UPDATE public.service_order_tasks
  SET status = 'in_progress',
      started_at = COALESCE(started_at, NOW()),
      assigned_mechanic_id = COALESCE(assigned_mechanic_id, p_mechanic_id, auth.uid()),
      pause_reason = NULL,
      updated_at = NOW()
  WHERE id = p_task_id
  RETURNING * INTO v_task;

  UPDATE public.service_orders
  SET status = 'in_progress',
      updated_at = NOW()
  WHERE id = v_task.service_order_id
    AND status != 'in_progress';

  RETURN v_task;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.complete_task_operation(
  p_task_id UUID
)
RETURNS public.service_order_tasks AS $$
DECLARE
  v_task public.service_order_tasks;
  v_order public.service_orders;
  v_remaining_tasks INT;
  v_incomplete_checks INT;
BEGIN
  IF public.current_user_role() NOT IN ('admin', 'mechanic') THEN
    RAISE EXCEPTION 'Unauthorized: only admin or mechanic can complete tasks';
  END IF;

  SELECT * INTO v_task FROM public.service_order_tasks WHERE id = p_task_id FOR UPDATE;
  IF v_task.id IS NULL THEN
    RAISE EXCEPTION 'Task not found';
  END IF;

  IF v_task.status = 'completed' THEN
    RAISE EXCEPTION 'Task is already completed';
  END IF;

  SELECT COUNT(*) INTO v_incomplete_checks
  FROM public.task_checklists
  WHERE task_id = p_task_id AND is_completed = false;

  IF v_incomplete_checks > 0 THEN
    RAISE EXCEPTION 'Cannot complete task: % checklist items remain uncompleted', v_incomplete_checks;
  END IF;

  UPDATE public.service_order_tasks
  SET status = 'completed',
      completed_at = NOW(),
      updated_at = NOW()
  WHERE id = p_task_id
  RETURNING * INTO v_task;

  PERFORM public.generate_task_mechanic_incentives(p_task_id);

  SELECT COUNT(*) INTO v_remaining_tasks
  FROM public.service_order_tasks
  WHERE service_order_id = v_task.service_order_id
    AND status != 'completed';

  IF v_remaining_tasks = 0 THEN
    SELECT * INTO v_order FROM public.service_orders WHERE id = v_task.service_order_id FOR UPDATE;
    IF v_order.id IS NOT NULL AND v_order.status = 'in_progress' THEN
      UPDATE public.service_orders
      SET status = 'qc_pending',
          updated_at = NOW()
      WHERE id = v_task.service_order_id;

      INSERT INTO public.service_order_status_history (
        service_order_id, from_status, to_status, changed_by, notes
      ) VALUES (
        v_order.id, v_order.status, 'qc_pending', auth.uid(),
        'All repair operations completed; ready for Quality Control'
      );

      PERFORM public._notify_admins(
        'qc_ready_' || v_order.id::text || '_' || v_task.id::text,
        'Ready for QC: ' || v_order.order_number,
        'All workshop tasks on ' || v_order.order_number || ' are complete and ready for Quality Control.',
        'qc_result'::public.notification_type,
        'service_order'::public.notification_entity_type,
        v_order.id,
        jsonb_build_object('order_number', v_order.order_number)
      );
    END IF;
  END IF;

  RETURN v_task;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 5. ASSISTANCE REQUESTS & ADDITIONAL FINDINGS COORDINATION
-- ============================================================================

CREATE OR REPLACE FUNCTION public.request_task_assistance(
  p_task_id UUID,
  p_reason TEXT,
  p_helper_id UUID DEFAULT NULL
)
RETURNS public.task_assistance_requests AS $$
DECLARE
  v_task public.service_order_tasks;
  v_order public.service_orders;
  v_request public.task_assistance_requests;
BEGIN
  IF public.current_user_role() NOT IN ('mechanic', 'admin') THEN
    RAISE EXCEPTION 'Unauthorized: only mechanic or admin can request assistance';
  END IF;

  IF NULLIF(BTRIM(p_reason), '') IS NULL THEN
    RAISE EXCEPTION 'Assistance reason is required';
  END IF;

  SELECT * INTO v_task FROM public.service_order_tasks WHERE id = p_task_id;
  IF v_task.id IS NULL THEN
    RAISE EXCEPTION 'Task not found';
  END IF;

  IF v_task.status = 'completed' THEN
    RAISE EXCEPTION 'Cannot request assistance on a completed task';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_task.service_order_id;
  IF v_order.id IS NULL OR v_order.status IN ('completed', 'closed', 'cancelled') THEN
    RAISE EXCEPTION 'Cannot request assistance on an inactive or completed service order';
  END IF;

  INSERT INTO public.task_assistance_requests (
    task_id, requested_by, helper_mechanic_id, reason, status
  ) VALUES (
    p_task_id, auth.uid(), p_helper_id, BTRIM(p_reason), 'pending'
  ) RETURNING * INTO v_request;

  PERFORM public._notify_admins(
    'assist_req_' || v_request.id::text,
    'Assistance Requested: ' || v_order.order_number,
    'Task "' || v_task.title || '": ' || BTRIM(p_reason),
    'service_status'::public.notification_type,
    'service_order'::public.notification_entity_type,
    v_order.id,
    jsonb_build_object('assistance_request_id', v_request.id, 'task_id', p_task_id, 'order_number', v_order.order_number)
  );

  RETURN v_request;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.resolve_task_assistance(
  p_request_id UUID,
  p_status public.assistance_status DEFAULT 'resolved',
  p_helper_id UUID DEFAULT NULL
)
RETURNS public.task_assistance_requests AS $$
DECLARE
  v_req public.task_assistance_requests;
  v_task public.service_order_tasks;
  v_order public.service_orders;
  v_effective_helper UUID;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can resolve task assistance requests';
  END IF;

  SELECT * INTO v_req FROM public.task_assistance_requests WHERE id = p_request_id FOR UPDATE;
  IF v_req.id IS NULL THEN
    RAISE EXCEPTION 'Assistance request % not found', p_request_id;
  END IF;

  IF v_req.status = 'resolved' THEN
    RAISE EXCEPTION 'Assistance request is already resolved';
  END IF;

  v_effective_helper := COALESCE(p_helper_id, v_req.helper_mechanic_id);
  IF v_effective_helper IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.profiles WHERE id = v_effective_helper AND role = 'mechanic'
    ) THEN
      RAISE EXCEPTION 'Selected helper is not a valid mechanic profile';
    END IF;
  END IF;

  SELECT * INTO v_task FROM public.service_order_tasks WHERE id = v_req.task_id;
  SELECT * INTO v_order FROM public.service_orders WHERE id = v_task.service_order_id;

  UPDATE public.task_assistance_requests
  SET status = p_status,
      helper_mechanic_id = v_effective_helper,
      resolved_at = CASE WHEN p_status IN ('accepted', 'resolved') THEN NOW() ELSE resolved_at END
  WHERE id = p_request_id
  RETURNING * INTO v_req;

  IF v_effective_helper IS NOT NULL AND p_status IN ('accepted', 'resolved') AND v_task.id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.mechanic_assignments
      WHERE service_order_id = v_task.service_order_id
        AND task_id = v_task.id
        AND mechanic_id = v_effective_helper
    ) THEN
      INSERT INTO public.mechanic_assignments (
        service_order_id, task_id, mechanic_id, is_lead, role_description
      ) VALUES (
        v_task.service_order_id,
        v_task.id,
        v_effective_helper,
        false,
        'Assistance helper assigned to "' || v_task.title || '"'
      );
    END IF;

    PERFORM public._safe_notify(
      'assist_helper_' || v_req.id::text || '_' || v_effective_helper::text,
      v_effective_helper,
      'mechanic',
      'Assistance Assigned: ' || COALESCE(v_order.order_number, ''),
      'You have been assigned to assist on "' || v_task.title || '": ' || v_req.reason,
      'assignment'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_task.service_order_id,
      jsonb_build_object('assistance_request_id', v_req.id, 'task_id', v_task.id)
    );
  END IF;

  IF v_order.id IS NOT NULL THEN
    PERFORM public._safe_notify(
      'assist_update_' || v_req.id::text || '_' || p_status::text,
      v_req.requested_by,
      'mechanic',
      'Assistance ' || INITCAP(p_status::text) || ': ' || v_order.order_number,
      'Admin marked assistance on "' || COALESCE(v_task.title, 'task') || '" as ' || p_status::text || '.',
      'service_status'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('assistance_request_id', v_req.id, 'task_id', v_task.id, 'status', p_status::text)
    );
  END IF;

  RETURN v_req;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.report_additional_finding(
  p_service_order_id UUID,
  p_task_id UUID,
  p_title TEXT,
  p_description TEXT,
  p_severity public.severity_level DEFAULT 'medium'
)
RETURNS public.service_order_additional_findings AS $$
DECLARE
  v_order public.service_orders;
  v_task public.service_order_tasks;
  v_finding public.service_order_additional_findings;
BEGIN
  IF public.current_user_role() NOT IN ('mechanic', 'admin') THEN
    RAISE EXCEPTION 'Unauthorized: only mechanic or admin can report additional findings';
  END IF;

  IF NULLIF(BTRIM(p_title), '') IS NULL OR NULLIF(BTRIM(p_description), '') IS NULL THEN
    RAISE EXCEPTION 'Finding title and description are required';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = p_service_order_id;
  IF v_order.id IS NULL OR v_order.status IN ('completed', 'closed', 'cancelled') THEN
    RAISE EXCEPTION 'Cannot report findings on a completed or closed service order';
  END IF;

  IF p_task_id IS NOT NULL THEN
    SELECT * INTO v_task FROM public.service_order_tasks WHERE id = p_task_id;
    IF v_task.id IS NULL THEN
      RAISE EXCEPTION 'Related task not found';
    END IF;
    IF v_task.status = 'completed' THEN
      RAISE EXCEPTION 'Cannot report additional findings on a completed task';
    END IF;
  END IF;

  INSERT INTO public.service_order_additional_findings (
    service_order_id, task_id, reported_by, title, description, severity, status
  ) VALUES (
    p_service_order_id, p_task_id, auth.uid(), BTRIM(p_title), BTRIM(p_description), p_severity, 'reported'
  ) RETURNING * INTO v_finding;

  PERFORM public._notify_admins(
    'add_finding_' || v_finding.id::text,
    'Additional Finding: ' || v_order.order_number,
    BTRIM(p_title) || ' (' || p_severity::text || ') reported on ' || v_order.order_number || '.',
    'service_status'::public.notification_type,
    'service_order'::public.notification_entity_type,
    v_order.id,
    jsonb_build_object('finding_id', v_finding.id, 'task_id', p_task_id, 'order_number', v_order.order_number)
  );

  RETURN v_finding;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.update_additional_finding_status(
  p_finding_id UUID,
  p_status TEXT
)
RETURNS public.service_order_additional_findings AS $$
DECLARE
  v_finding public.service_order_additional_findings;
  v_order public.service_orders;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can update additional finding status';
  END IF;

  IF p_status NOT IN ('reported', 'reviewed', 'estimated', 'resolved', 'dismissed') THEN
    RAISE EXCEPTION 'Invalid additional finding status: %', p_status;
  END IF;

  UPDATE public.service_order_additional_findings
  SET status = p_status
  WHERE id = p_finding_id
  RETURNING * INTO v_finding;

  IF v_finding.id IS NULL THEN
    RAISE EXCEPTION 'Additional finding % not found', p_finding_id;
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_finding.service_order_id;
  PERFORM public._safe_notify(
    'finding_status_' || v_finding.id::text || '_' || p_status,
    v_finding.reported_by,
    'mechanic',
    'Finding Updated: ' || COALESCE(v_order.order_number, ''),
    'Finding "' || v_finding.title || '" marked as ' || p_status || '.',
    'service_status'::public.notification_type,
    'service_order'::public.notification_entity_type,
    v_finding.service_order_id,
    jsonb_build_object('finding_id', v_finding.id, 'status', p_status)
  );

  RETURN v_finding;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 6. PART REQUESTS, ISSUANCE & CONSUMPTION/RETURN BOUNDS
-- ============================================================================

CREATE OR REPLACE FUNCTION public.request_part_for_task(
  p_task_id UUID,
  p_part_id UUID,
  p_quantity INT,
  p_notes TEXT DEFAULT NULL
)
RETURNS public.part_requests AS $$
DECLARE
  v_task public.service_order_tasks;
  v_order public.service_orders;
  v_part public.parts;
  v_req public.part_requests;
  v_user_id UUID;
BEGIN
  IF public.current_user_role() NOT IN ('mechanic', 'admin') THEN
    RAISE EXCEPTION 'Unauthorized: only mechanic or admin can request parts';
  END IF;

  IF p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION 'Requested quantity must be greater than zero';
  END IF;

  SELECT * INTO v_task FROM public.service_order_tasks WHERE id = p_task_id;
  IF v_task.id IS NULL THEN
    RAISE EXCEPTION 'Task not found';
  END IF;

  IF v_task.status = 'completed' THEN
    RAISE EXCEPTION 'Cannot request parts on a completed task';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_task.service_order_id;
  IF v_order.id IS NULL OR v_order.status IN ('completed', 'closed', 'cancelled') THEN
    RAISE EXCEPTION 'Cannot request parts on a completed or closed service order';
  END IF;

  SELECT * INTO v_part FROM public.parts WHERE id = p_part_id;
  IF v_part.id IS NULL THEN
    RAISE EXCEPTION 'Part not found';
  END IF;

  v_user_id := COALESCE(auth.uid(), v_task.assigned_mechanic_id);

  INSERT INTO public.part_requests (
    service_order_id,
    task_id,
    part_id,
    requested_by,
    quantity_requested,
    quantity_fulfilled,
    status,
    notes
  ) VALUES (
    v_task.service_order_id,
    p_task_id,
    p_part_id,
    v_user_id,
    p_quantity,
    0,
    'pending',
    NULLIF(BTRIM(p_notes), '')
  )
  RETURNING * INTO v_req;

  PERFORM public._notify_admins(
    'part_req_' || v_req.id::text,
    'Part Request: ' || v_order.order_number,
    p_quantity::text || 'x ' || v_part.name || ' requested for task "' || v_task.title || '".',
    'service_status'::public.notification_type,
    'part_request'::public.notification_entity_type,
    v_req.id,
    jsonb_build_object('request_id', v_req.id, 'task_id', p_task_id, 'order_number', v_order.order_number)
  );

  RETURN v_req;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.fulfill_part_request(
  p_request_id UUID,
  p_quantity_to_fulfill INT
)
RETURNS public.part_requests AS $$
DECLARE
  v_req public.part_requests;
  v_part public.parts;
  v_balance public.inventory_balances;
  v_order public.service_orders;
  v_user_id UUID;
  v_new_fulfilled INT;
  v_remaining INT;
  v_status public.part_request_status;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can fulfill part requests';
  END IF;

  SELECT * INTO v_req FROM public.part_requests WHERE id = p_request_id FOR UPDATE;
  IF v_req.id IS NULL THEN
    RAISE EXCEPTION 'Part request not found';
  END IF;

  IF v_req.status IN ('fulfilled', 'rejected', 'unavailable') THEN
    RAISE EXCEPTION 'Part request is already in terminal status: %', v_req.status;
  END IF;

  IF p_quantity_to_fulfill IS NULL OR p_quantity_to_fulfill <= 0 THEN
    RAISE EXCEPTION 'Fulfillment quantity must be greater than zero';
  END IF;

  v_remaining := v_req.quantity_requested - v_req.quantity_fulfilled;
  IF p_quantity_to_fulfill > v_remaining THEN
    RAISE EXCEPTION 'Cannot issue % units: only % remaining on this request', p_quantity_to_fulfill, v_remaining;
  END IF;

  SELECT * INTO v_balance FROM public.inventory_balances WHERE part_id = v_req.part_id FOR UPDATE;
  IF v_balance.part_id IS NULL OR v_balance.quantity_available < p_quantity_to_fulfill THEN
    RAISE EXCEPTION 'Insufficient stock: only % available, but % requested for fulfillment', COALESCE(v_balance.quantity_available, 0), p_quantity_to_fulfill;
  END IF;

  SELECT * INTO v_part FROM public.parts WHERE id = v_req.part_id;
  SELECT * INTO v_order FROM public.service_orders WHERE id = v_req.service_order_id;

  UPDATE public.inventory_balances
  SET quantity_reserved = quantity_reserved + p_quantity_to_fulfill,
      updated_at = NOW()
  WHERE part_id = v_req.part_id
  RETURNING * INTO v_balance;

  v_new_fulfilled := v_req.quantity_fulfilled + p_quantity_to_fulfill;
  IF v_new_fulfilled >= v_req.quantity_requested THEN
    v_status := 'fulfilled';
  ELSE
    v_status := 'partially_fulfilled';
  END IF;

  UPDATE public.part_requests
  SET quantity_fulfilled = v_new_fulfilled,
      status = v_status,
      updated_at = NOW()
  WHERE id = p_request_id
  RETURNING * INTO v_req;

  v_user_id := auth.uid();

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
  ) VALUES (
    v_req.part_id,
    'issue',
    p_quantity_to_fulfill,
    v_balance.quantity_on_hand,
    v_balance.quantity_reserved,
    v_part.purchase_cost_cents,
    (p_quantity_to_fulfill * v_part.purchase_cost_cents),
    'Issued for task part request',
    v_req.id::text,
    v_user_id
  );

  PERFORM public._safe_notify(
    'part_issued_' || v_req.id::text || '_' || v_new_fulfilled::text,
    v_req.requested_by,
    'mechanic',
    'Parts Issued: ' || COALESCE(v_order.order_number, ''),
    p_quantity_to_fulfill::text || 'x ' || v_part.name || ' issued to your task queue.',
    'service_status'::public.notification_type,
    'part_request'::public.notification_entity_type,
    v_req.id,
    jsonb_build_object('request_id', v_req.id, 'part_id', v_req.part_id, 'issued_qty', p_quantity_to_fulfill)
  );

  RETURN v_req;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.reject_part_request(
  p_request_id UUID,
  p_reason TEXT DEFAULT NULL
)
RETURNS public.part_requests AS $$
DECLARE
  v_req public.part_requests;
  v_balance public.inventory_balances;
  v_part public.parts;
  v_recorded_for_task INT := 0;
  v_releasable INT := 0;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can reject part requests';
  END IF;

  SELECT * INTO v_req FROM public.part_requests WHERE id = p_request_id FOR UPDATE;
  IF v_req.id IS NULL THEN
    RAISE EXCEPTION 'Part request not found';
  END IF;

  IF v_req.status IN ('fulfilled', 'rejected') THEN
    RAISE EXCEPTION 'Cannot reject part request in status: %', v_req.status;
  END IF;

  SELECT * INTO v_part FROM public.parts WHERE id = v_req.part_id;

  IF v_req.quantity_fulfilled > 0 THEN
    SELECT COALESCE(SUM(quantity_issued), 0) INTO v_recorded_for_task
    FROM public.service_task_part_consumptions
    WHERE task_id = v_req.task_id AND part_id = v_req.part_id;

    SELECT * INTO v_balance FROM public.inventory_balances WHERE part_id = v_req.part_id FOR UPDATE;
    v_releasable := LEAST(
      GREATEST(0, v_req.quantity_fulfilled - v_recorded_for_task),
      COALESCE(v_balance.quantity_reserved, 0)
    );

    IF v_releasable > 0 THEN
      UPDATE public.inventory_balances
      SET quantity_reserved = quantity_reserved - v_releasable,
          updated_at = NOW()
      WHERE part_id = v_req.part_id
      RETURNING * INTO v_balance;

      INSERT INTO public.inventory_transactions (
        part_id, transaction_type, quantity_change, balance_after_on_hand, balance_after_reserved,
        unit_cost_cents, total_cost_cents, reason, reference_id, performed_by
      ) VALUES (
        v_req.part_id, 'reservation_release', v_releasable,
        COALESCE(v_balance.quantity_on_hand, 0), COALESCE(v_balance.quantity_reserved, 0),
        0, 0, COALESCE(p_reason, 'Part request rejected/cancelled'), v_req.id::text, auth.uid()
      );
    END IF;
  END IF;

  UPDATE public.part_requests
  SET status = 'rejected',
      notes = COALESCE(NULLIF(BTRIM(p_reason), ''), notes),
      updated_at = NOW()
  WHERE id = p_request_id
  RETURNING * INTO v_req;

  PERFORM public._safe_notify(
    'part_rejected_' || v_req.id::text,
    v_req.requested_by,
    'mechanic',
    'Part Request Rejected',
    COALESCE(v_part.name, 'Part') || ' request rejected' || COALESCE(': ' || NULLIF(BTRIM(p_reason), ''), '.'),
    'service_status'::public.notification_type,
    'part_request'::public.notification_entity_type,
    v_req.id,
    jsonb_build_object('request_id', v_req.id)
  );

  RETURN v_req;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.consume_and_return_parts(
  p_task_id UUID,
  p_part_id UUID,
  p_consumed_qty INT,
  p_returned_qty INT
)
RETURNS JSONB AS $$
DECLARE
  v_task public.service_order_tasks;
  v_order public.service_orders;
  v_part public.parts;
  v_balance public.inventory_balances;
  v_user_id UUID;
  v_total_released INT;
  v_total_fulfilled INT := 0;
  v_total_recorded INT := 0;
  v_remaining_recordable INT := 0;
  v_unit_cost BIGINT;
  v_total_cost BIGINT;
BEGIN
  IF public.current_user_role() NOT IN ('admin', 'mechanic') THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;

  IF p_consumed_qty < 0 OR p_returned_qty < 0 THEN
    RAISE EXCEPTION 'Consumed and returned quantities cannot be negative';
  END IF;

  v_total_released := p_consumed_qty + p_returned_qty;
  IF v_total_released = 0 THEN
    RAISE EXCEPTION 'At least one unit must be consumed or returned';
  END IF;

  SELECT * INTO v_task FROM public.service_order_tasks WHERE id = p_task_id;
  IF v_task.id IS NULL THEN
    RAISE EXCEPTION 'Task not found';
  END IF;

  IF v_task.status = 'completed' THEN
    RAISE EXCEPTION 'Cannot record part consumption or returns on a completed task';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_task.service_order_id;
  IF v_order.id IS NULL OR v_order.status IN ('completed', 'closed', 'cancelled') THEN
    RAISE EXCEPTION 'Cannot record part usage on a completed or closed service order';
  END IF;

  SELECT * INTO v_part FROM public.parts WHERE id = p_part_id;
  IF v_part.id IS NULL THEN
    RAISE EXCEPTION 'Part not found';
  END IF;

  SELECT COALESCE(SUM(quantity_fulfilled), 0) INTO v_total_fulfilled
  FROM public.part_requests
  WHERE task_id = p_task_id
    AND part_id = p_part_id
    AND status IN ('fulfilled', 'partially_fulfilled');

  SELECT COALESCE(SUM(quantity_issued), 0) INTO v_total_recorded
  FROM public.service_task_part_consumptions
  WHERE task_id = p_task_id
    AND part_id = p_part_id;

  v_remaining_recordable := v_total_fulfilled - v_total_recorded;
  IF v_total_released > v_remaining_recordable THEN
    RAISE EXCEPTION 'Cannot record % unit(s) of %: only % issued unit(s) remain unrecorded on this task',
      v_total_released, v_part.name, GREATEST(0, v_remaining_recordable);
  END IF;

  SELECT * INTO v_balance FROM public.inventory_balances WHERE part_id = p_part_id FOR UPDATE;
  IF v_balance.part_id IS NULL OR v_balance.quantity_reserved < v_total_released THEN
    RAISE EXCEPTION 'Cannot consume/return unreserved stock (reserved: %, requested: %)', COALESCE(v_balance.quantity_reserved, 0), v_total_released;
  END IF;

  IF v_balance.quantity_on_hand < p_consumed_qty THEN
    RAISE EXCEPTION 'Insufficient physical stock on hand (on hand: %, consumed: %)', v_balance.quantity_on_hand, p_consumed_qty;
  END IF;

  UPDATE public.inventory_balances
  SET quantity_on_hand = quantity_on_hand - p_consumed_qty,
      quantity_reserved = quantity_reserved - v_total_released,
      updated_at = NOW()
  WHERE part_id = p_part_id
  RETURNING * INTO v_balance;

  v_unit_cost := v_part.purchase_cost_cents;
  v_total_cost := p_consumed_qty * v_unit_cost;
  v_user_id := COALESCE(auth.uid(), v_task.assigned_mechanic_id);

  INSERT INTO public.service_task_part_consumptions (
    service_order_id, task_id, part_id, quantity_issued,
    quantity_consumed, quantity_returned, unit_cost_cents, total_cost_cents, recorded_by
  ) VALUES (
    v_task.service_order_id, p_task_id, p_part_id, v_total_released,
    p_consumed_qty, p_returned_qty, v_unit_cost, v_total_cost, v_user_id
  );

  IF p_consumed_qty > 0 THEN
    INSERT INTO public.inventory_transactions (
      part_id, transaction_type, quantity_change, balance_after_on_hand, balance_after_reserved,
      unit_cost_cents, total_cost_cents, reason, reference_id, performed_by
    ) VALUES (
      p_part_id, 'consumption', -p_consumed_qty, v_balance.quantity_on_hand, v_balance.quantity_reserved,
      v_unit_cost, v_total_cost, 'Consumed on task', p_task_id::text, v_user_id
    );
  END IF;

  IF p_returned_qty > 0 THEN
    INSERT INTO public.inventory_transactions (
      part_id, transaction_type, quantity_change, balance_after_on_hand, balance_after_reserved,
      unit_cost_cents, total_cost_cents, reason, reference_id, performed_by
    ) VALUES (
      p_part_id, 'return', p_returned_qty, v_balance.quantity_on_hand, v_balance.quantity_reserved,
      v_unit_cost, (p_returned_qty * v_unit_cost), 'Returned unused reserved part to stock', p_task_id::text, v_user_id
    );
  END IF;

  PERFORM public._notify_admins(
    'part_usage_' || p_task_id::text || '_' || p_part_id::text || '_' || (v_total_recorded + v_total_released)::text,
    'Part Usage Recorded: ' || v_order.order_number,
    v_part.name || ' — Consumed: ' || p_consumed_qty::text || ', Returned: ' || p_returned_qty::text || ' (' || v_task.title || ').',
    'service_status'::public.notification_type,
    'service_order'::public.notification_entity_type,
    v_order.id,
    jsonb_build_object('task_id', p_task_id, 'part_id', p_part_id, 'consumed', p_consumed_qty, 'returned', p_returned_qty)
  );

  RETURN jsonb_build_object(
    'success', true,
    'quantity_on_hand', v_balance.quantity_on_hand,
    'quantity_reserved', v_balance.quantity_reserved
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 7. CUSTOMER SERVICE TRACKING (EXPOSES ACTIVE/SUPPLEMENTARY SENT ESTIMATES)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_customer_service_tracking(
  p_customer_id UUID,
  p_order_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order RECORD;
  v_vehicle RECORD;
  v_tasks JSONB;
  v_findings JSONB;
  v_invoice RECORD;
  v_pending_estimate RECORD;
  v_timeline JSONB;
  v_stage_index INT := 0;
BEGIN
  IF public.current_user_role() != 'admin' AND NOT EXISTS (
    SELECT 1 FROM public.customers WHERE id = p_customer_id AND profile_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'Unauthorized: cannot access tracking data for another customer';
  END IF;

  IF p_order_id IS NOT NULL THEN
    SELECT * INTO v_order FROM public.service_orders
    WHERE id = p_order_id AND customer_id = p_customer_id;
  ELSE
    SELECT * INTO v_order FROM public.service_orders
    WHERE customer_id = p_customer_id
    ORDER BY CASE WHEN status NOT IN ('closed', 'cancelled') THEN 0 ELSE 1 END, created_at DESC
    LIMIT 1;
  END IF;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('has_active_order', false);
  END IF;

  SELECT make, model, year, license_plate, mileage INTO v_vehicle
  FROM public.vehicles WHERE id = v_order.vehicle_id;

  CASE v_order.status
    WHEN 'intake_pending' THEN v_stage_index := 0;
    WHEN 'inspection_pending' THEN v_stage_index := 1;
    WHEN 'inspection_in_progress' THEN v_stage_index := 2;
    WHEN 'inspection_completed' THEN v_stage_index := 2;
    WHEN 'estimate_pending' THEN v_stage_index := 3;
    WHEN 'estimate_rejected' THEN v_stage_index := 3;
    WHEN 'estimate_approved' THEN v_stage_index := 4;
    WHEN 'in_progress' THEN v_stage_index := 4;
    WHEN 'qc_pending' THEN v_stage_index := 5;
    WHEN 'completed' THEN v_stage_index := 6;
    WHEN 'closed' THEN v_stage_index := 7;
    ELSE v_stage_index := 1;
  END CASE;

  v_timeline := jsonb_build_array(
    jsonb_build_object('stage', 'Booking Intake', 'completed', v_stage_index >= 1, 'active', v_stage_index = 0),
    jsonb_build_object('stage', 'Vehicle Intake & Bay Arrival', 'completed', v_stage_index >= 2, 'active', v_stage_index = 1),
    jsonb_build_object('stage', 'Multi-Point Inspection', 'completed', v_stage_index >= 3, 'active', v_stage_index = 2),
    jsonb_build_object('stage', 'Estimate & Authorization', 'completed', v_stage_index >= 4, 'active', v_stage_index = 3),
    jsonb_build_object('stage', 'Active Workshop Repair', 'completed', v_stage_index >= 5, 'active', v_stage_index = 4),
    jsonb_build_object('stage', 'Quality Control Inspection', 'completed', v_stage_index >= 6, 'active', v_stage_index = 5),
    jsonb_build_object('stage', 'Ready for Delivery & Invoice', 'completed', v_stage_index >= 7, 'active', v_stage_index = 6),
    jsonb_build_object('stage', 'Delivered & Order Closed', 'completed', v_stage_index >= 7, 'active', v_stage_index = 7)
  );

  SELECT jsonb_agg(t_sub) INTO v_tasks FROM (
    SELECT t.id, t.title AS task_name, t.status, t.description
    FROM public.service_order_tasks t
    WHERE t.service_order_id = v_order.id
    ORDER BY t.created_at ASC
  ) t_sub;

  SELECT jsonb_agg(f_sub) INTO v_findings FROM (
    SELECT f.id, f.category, f.item_name, f.severity, f.notes AS description, f.recommended_action
    FROM public.inspection_findings f
    JOIN public.inspections i ON i.id = f.inspection_id
    WHERE i.service_order_id = v_order.id
    ORDER BY f.created_at ASC
  ) f_sub;

  SELECT id, invoice_number, status, total_amount_cents, amount_paid_cents, outstanding_balance_cents
  INTO v_invoice
  FROM public.invoices
  WHERE service_order_id = v_order.id
  ORDER BY created_at DESC LIMIT 1;

  SELECT id, COALESCE(is_supplementary, false) AS is_supplementary
  INTO v_pending_estimate
  FROM public.estimates
  WHERE service_order_id = v_order.id
    AND status = 'sent'
  ORDER BY COALESCE(is_supplementary, false) DESC, revision_number DESC, created_at DESC
  LIMIT 1;

  RETURN jsonb_build_object(
    'has_active_order', true,
    'order_id', v_order.id,
    'order_number', v_order.order_number,
    'status', v_order.status,
    'current_stage_index', v_stage_index,
    'created_at', v_order.created_at,
    'vehicle', jsonb_build_object(
      'make', v_vehicle.make,
      'model', v_vehicle.model,
      'year', v_vehicle.year,
      'license_plate', v_vehicle.license_plate,
      'mileage', v_vehicle.mileage
    ),
    'timeline', v_timeline,
    'tasks', COALESCE(v_tasks, '[]'::jsonb),
    'findings', COALESCE(v_findings, '[]'::jsonb),
    'has_pending_estimate', (v_pending_estimate.id IS NOT NULL),
    'pending_estimate_id', v_pending_estimate.id,
    'pending_estimate_is_supplementary', COALESCE(v_pending_estimate.is_supplementary, false),
    'invoice', CASE WHEN v_invoice.id IS NOT NULL THEN jsonb_build_object(
      'id', v_invoice.id,
      'invoice_number', v_invoice.invoice_number,
      'status', v_invoice.status,
      'total_amount_cents', v_invoice.total_amount_cents,
      'amount_paid_cents', v_invoice.amount_paid_cents,
      'outstanding_balance_cents', v_invoice.outstanding_balance_cents
    ) ELSE NULL END
  );
END;
$$;

-- ============================================================================
-- 8. GRANTS
-- ============================================================================

GRANT EXECUTE ON FUNCTION public.create_service_order_intake(UUID, UUID, INT, TEXT, public.intake_type, UUID, TEXT, TEXT, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.assign_inspection_mechanic(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_inspection(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_inspection(UUID, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.publish_estimate_to_customer(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.authorize_estimate_items(UUID, UUID[], UUID[], TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.dispatch_order_operations(UUID, JSONB, UUID, INT, UUID[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_task_operation(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_task_operation(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_task_assistance(UUID, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_task_assistance(UUID, public.assistance_status, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.report_additional_finding(UUID, UUID, TEXT, TEXT, public.severity_level) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_additional_finding_status(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_part_for_task(UUID, UUID, INT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.fulfill_part_request(UUID, INT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_part_request(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.consume_and_return_parts(UUID, UUID, INT, INT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_customer_service_tracking(UUID, UUID) TO authenticated;
