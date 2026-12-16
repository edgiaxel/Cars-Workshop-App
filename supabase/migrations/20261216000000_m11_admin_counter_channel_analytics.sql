-- ============================================================================
-- Migration: 20261216000000_m11_admin_counter_channel_analytics.sql
-- Milestone: M11 - Admin Counter Authorization & 3-Segment Channel Analytics
-- Description:
--   1. Adds authorization_channel + preferred_payment_method to estimate_authorizations,
--      payment_channel to payments, and booking_channel + role trigger to bookings.
--   2. Adds resolve_order_transaction_channel(service_order_id) single source of truth
--      ('walk_in' | 'registered_admin' | 'registered_app').
--   3. Updates authorize_estimate_items, authorize_estimate, record_invoice_payment,
--      get_invoice_export_payload, get_workshop_daily_metrics, and
--      get_workshop_monthly_metrics with channel tracking and 3-segment analytics.
-- ============================================================================

-- 1. Additive Schema Columns & Backfill

ALTER TABLE public.estimate_authorizations
  ADD COLUMN IF NOT EXISTS authorization_channel TEXT NOT NULL DEFAULT 'customer_app';

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_estimate_authorizations_channel'
  ) THEN
    ALTER TABLE public.estimate_authorizations
      ADD CONSTRAINT chk_estimate_authorizations_channel
      CHECK (authorization_channel IN ('admin_counter', 'customer_app'));
  END IF;
END $$;

ALTER TABLE public.estimate_authorizations
  ADD COLUMN IF NOT EXISTS preferred_payment_method TEXT;

UPDATE public.estimate_authorizations ea
SET authorization_channel = CASE
  WHEN p.role = 'admin' THEN 'admin_counter'
  ELSE 'customer_app'
END
FROM public.profiles p
WHERE p.id = ea.authorized_by;

ALTER TABLE public.payments
  ADD COLUMN IF NOT EXISTS payment_channel TEXT NOT NULL DEFAULT 'admin_counter';

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_payments_channel'
  ) THEN
    ALTER TABLE public.payments
      ADD CONSTRAINT chk_payments_channel
      CHECK (payment_channel IN ('admin_counter', 'customer_app'));
  END IF;
END $$;

UPDATE public.payments pay
SET payment_channel = CASE
  WHEN p.role = 'customer' THEN 'customer_app'
  ELSE 'admin_counter'
END
FROM public.profiles p
WHERE p.id = pay.recorded_by;

ALTER TABLE public.bookings
  ADD COLUMN IF NOT EXISTS booking_channel TEXT NOT NULL DEFAULT 'customer_app';

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_bookings_channel'
  ) THEN
    ALTER TABLE public.bookings
      ADD CONSTRAINT chk_bookings_channel
      CHECK (booking_channel IN ('admin_counter', 'customer_app'));
  END IF;
END $$;

UPDATE public.bookings b
SET booking_channel = CASE
  WHEN c.profile_id IS NULL OR COALESCE(c.is_guest, FALSE) THEN 'admin_counter'
  ELSE 'customer_app'
END
FROM public.customers c
WHERE c.id = b.customer_id;

CREATE OR REPLACE FUNCTION public.set_booking_channel_from_role()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NOT NULL THEN
    NEW.booking_channel := CASE
      WHEN public.current_user_role() = 'admin' THEN 'admin_counter'
      ELSE 'customer_app'
    END;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_bookings_set_channel ON public.bookings;
CREATE TRIGGER trg_bookings_set_channel
  BEFORE INSERT ON public.bookings
  FOR EACH ROW
  EXECUTE FUNCTION public.set_booking_channel_from_role();


-- 2. Single-Source-of-Truth Order Transaction Channel Resolver

CREATE OR REPLACE FUNCTION public.resolve_order_transaction_channel(
  p_service_order_id UUID
)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_is_guest BOOLEAN := FALSE;
  v_profile_id UUID;
  v_booking_channel TEXT;
BEGIN
  SELECT
    COALESCE(c.is_guest, FALSE),
    c.profile_id,
    b.booking_channel
  INTO v_is_guest, v_profile_id, v_booking_channel
  FROM public.service_orders so
  JOIN public.customers c ON c.id = so.customer_id
  LEFT JOIN public.bookings b ON b.id = so.booking_id
  WHERE so.id = p_service_order_id;

  IF NOT FOUND THEN
    RETURN 'registered_admin';
  END IF;

  IF v_is_guest THEN
    RETURN 'walk_in';
  END IF;

  IF v_profile_id IS NOT NULL AND (
    EXISTS (
      SELECT 1
      FROM public.estimates e
      JOIN public.estimate_authorizations ea ON ea.estimate_id = e.id
      LEFT JOIN public.profiles p ON p.id = ea.authorized_by
      WHERE e.service_order_id = p_service_order_id
        AND COALESCE(
          ea.authorization_channel,
          CASE WHEN p.role = 'customer' THEN 'customer_app' ELSE 'admin_counter' END
        ) = 'customer_app'
    )
    OR EXISTS (
      SELECT 1
      FROM public.invoices inv
      JOIN public.payments pay ON pay.invoice_id = inv.id
      LEFT JOIN public.profiles p ON p.id = pay.recorded_by
      WHERE inv.service_order_id = p_service_order_id
        AND pay.payment_status = 'completed'
        AND COALESCE(
          pay.payment_channel,
          CASE WHEN p.role = 'customer' THEN 'customer_app' ELSE 'admin_counter' END
        ) = 'customer_app'
    )
    OR (v_booking_channel IS NOT NULL AND v_booking_channel = 'customer_app')
  ) THEN
    RETURN 'registered_app';
  END IF;

  RETURN 'registered_admin';
END;
$$;

GRANT EXECUTE ON FUNCTION public.resolve_order_transaction_channel(UUID) TO authenticated;


-- 3. Estimate Authorization RPCs (Admin Counter + Customer App)

DROP FUNCTION IF EXISTS public.authorize_estimate_items(UUID, UUID[], UUID[], TEXT);

CREATE OR REPLACE FUNCTION public.authorize_estimate_items(
  p_estimate_id UUID,
  p_approved_item_ids UUID[],
  p_rejected_item_ids UUID[],
  p_notes TEXT DEFAULT NULL,
  p_preferred_payment_method TEXT DEFAULT NULL
)
RETURNS public.estimates AS $$
DECLARE
  v_est public.estimates;
  v_order public.service_orders;
  v_cust_profile UUID;
  v_role public.user_role := public.current_user_role();
  v_channel TEXT;
  v_preferred_method TEXT;
  v_new_status public.estimate_status;
  v_pending_or_rejected INT;
  v_approved_count INT;
  v_target_order_status public.service_order_status;
  v_admin_route TEXT;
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
  IF v_role != 'admin' AND (v_cust_profile IS NULL OR auth.uid() != v_cust_profile) THEN
    RAISE EXCEPTION 'Unauthorized to authorize this estimate';
  END IF;

  v_channel := CASE WHEN v_role = 'admin' THEN 'admin_counter' ELSE 'customer_app' END;
  v_preferred_method := NULLIF(TRIM(COALESCE(p_preferred_payment_method, '')), '');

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

  INSERT INTO public.estimate_authorizations (
    estimate_id, authorized_by, status, notes, authorization_channel, preferred_payment_method
  )
  VALUES (
    p_estimate_id, auth.uid(), v_new_status, p_notes, v_channel, v_preferred_method
  );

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
      CASE
        WHEN v_channel = 'admin_counter' THEN 'Admin counter ' || v_new_status::text || ' estimate'
        ELSE 'Customer ' || v_new_status::text || ' estimate'
      END
    );
  END IF;

  IF v_channel = 'admin_counter' AND v_cust_profile IS NOT NULL THEN
    PERFORM public._safe_notify(
      'est_auth_cust_' || v_est.id::text || '_' || v_new_status::text,
      v_cust_profile,
      'customer',
      'Estimate ' || UPPER(REPLACE(v_new_status::text, '_', ' ')) || ': ' || v_order.order_number,
      'Workshop counter recorded your decision (' || REPLACE(v_new_status::text, '_', ' ') || ') for ' || v_order.order_number || '.',
      'service_status'::public.notification_type,
      'estimate'::public.notification_entity_type,
      v_est.id,
      jsonb_build_object(
        'estimate_id', v_est.id,
        'service_order_id', v_order.id,
        'decision', v_new_status::text,
        'authorization_channel', v_channel,
        'route', '/customer/estimates?estimateId=' || v_est.id::text || '&orderId=' || v_order.id::text
      )
    );
  END IF;

  v_admin_route := CASE
    WHEN v_new_status IN ('approved', 'partially_approved') THEN '/admin/floor'
    ELSE '/admin/inspection-review?orderId=' || v_order.id::text
  END;

  PERFORM public._notify_admins(
    'est_auth_' || v_est.id::text || '_' || v_new_status::text,
    'Estimate ' || UPPER(REPLACE(v_new_status::text, '_', ' ')) || ': ' || v_order.order_number,
    CASE
      WHEN v_channel = 'admin_counter' THEN 'Authorized at Admin Counter for ' || v_order.order_number || ' (' || v_new_status::text || ').'
      ELSE 'Customer responded to estimate for ' || v_order.order_number || ' (' || v_new_status::text || ').'
    END,
    'service_status'::public.notification_type,
    'estimate'::public.notification_entity_type,
    v_est.id,
    jsonb_build_object(
      'estimate_id', v_est.id,
      'service_order_id', v_order.id,
      'decision', v_new_status::text,
      'authorization_channel', v_channel,
      'route', v_admin_route
    )
  );

  RETURN v_est;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

GRANT EXECUTE ON FUNCTION public.authorize_estimate_items(UUID, UUID[], UUID[], TEXT, TEXT) TO authenticated;


CREATE OR REPLACE FUNCTION public.authorize_estimate(
  p_estimate_id UUID,
  p_decision public.estimate_status,
  p_notes TEXT DEFAULT NULL,
  p_signature_token TEXT DEFAULT NULL
)
RETURNS public.estimates AS $$
DECLARE
  v_estimate public.estimates;
  v_order public.service_orders;
  v_cust_profile UUID;
  v_role public.user_role := public.current_user_role();
  v_channel TEXT;
BEGIN
  SELECT * INTO v_estimate FROM public.estimates WHERE id = p_estimate_id;
  IF v_estimate.id IS NULL THEN
    RAISE EXCEPTION 'Estimate not found';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_estimate.service_order_id;
  SELECT profile_id INTO v_cust_profile FROM public.customers WHERE id = v_order.customer_id;

  IF v_role != 'admin' AND (v_cust_profile IS NULL OR auth.uid() != v_cust_profile) THEN
    RAISE EXCEPTION 'Unauthorized to approve this estimate';
  END IF;

  v_channel := CASE WHEN v_role = 'admin' THEN 'admin_counter' ELSE 'customer_app' END;

  INSERT INTO public.estimate_authorizations (
    estimate_id, authorized_by, status, signature_token, notes, authorized_at, authorization_channel
  ) VALUES (
    p_estimate_id, auth.uid(), p_decision, p_signature_token, p_notes, NOW(), v_channel
  );

  UPDATE public.estimates
  SET status = p_decision,
      updated_at = NOW()
  WHERE id = p_estimate_id
  RETURNING * INTO v_estimate;

  IF p_decision = 'approved' OR p_decision = 'partially_approved' THEN
    UPDATE public.service_orders
    SET status = 'estimate_approved',
        updated_at = NOW()
    WHERE id = v_order.id;
  ELSIF p_decision = 'rejected' THEN
    UPDATE public.service_orders
    SET status = 'estimate_rejected',
        updated_at = NOW()
    WHERE id = v_order.id;
  END IF;

  RETURN v_estimate;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;


-- 4. Payment Channel Tracking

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
  v_payment_channel TEXT;
  v_cust_profile_id UUID;
  v_method_label TEXT;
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
  v_payment_channel := CASE WHEN v_role = 'customer' THEN 'customer_app' ELSE 'admin_counter' END;
  v_payment_number := 'PAY-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Jakarta', 'YYYYMMDD') || '-' || LPAD(FLOOR(RANDOM() * 9000 + 1000)::TEXT, 4, '0');
  WHILE EXISTS (SELECT 1 FROM public.payments WHERE payment_number = v_payment_number) LOOP
    v_payment_number := 'PAY-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Jakarta', 'YYYYMMDD') || '-' || LPAD(FLOOR(RANDOM() * 9000 + 1000)::TEXT, 4, '0');
  END LOOP;

  INSERT INTO public.payments (
    payment_number, invoice_id, amount_cents, payment_method, payment_status,
    reference_number, cash_tendered_cents, change_given_cents, recorded_by, payment_channel
  ) VALUES (
    v_payment_number, p_invoice_id, p_amount_cents, p_payment_method, 'completed',
    COALESCE(p_reference_number, 'SIM-' || LPAD(FLOOR(RANDOM() * 900000 + 100000)::TEXT, 6, '0')),
    p_cash_tendered_cents, COALESCE(p_change_cents, 0), v_recorded_by, v_payment_channel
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

  v_method_label := UPPER(REPLACE(p_payment_method::text, '_', ' '));

  PERFORM public._safe_notify(
    'payment_rcvd_' || v_payment_id::text,
    v_cust_profile_id,
    'customer',
    'Payment Confirmed: ' || v_inv.invoice_number,
    v_method_label || ' payment ' || v_payment_number || ' (' || public._format_idr_cents(p_amount_cents) || ') confirmed.',
    'payment_received'::public.notification_type,
    'invoice'::public.notification_entity_type,
    v_inv.id,
    jsonb_build_object(
      'payment_id', v_payment_id,
      'payment_number', v_payment_number,
      'amount_cents', p_amount_cents,
      'payment_channel', v_payment_channel,
      'route', '/customer/invoices'
    )
  );

  PERFORM public._notify_admins(
    'payment_rcvd_admin_' || v_payment_id::text,
    'Payment Received: ' || v_inv.invoice_number,
    v_method_label || ' settlement ' || public._format_idr_cents(p_amount_cents) || ' recorded (' || UPPER(REPLACE(v_inv.status::text, '_', ' ')) || ').',
    'payment_received'::public.notification_type,
    'invoice'::public.notification_entity_type,
    v_inv.id,
    jsonb_build_object(
      'payment_id', v_payment_id,
      'invoice_number', v_inv.invoice_number,
      'amount_cents', p_amount_cents,
      'payment_channel', v_payment_channel,
      'route', '/admin/invoices'
    )
  );

  RETURN v_payment_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;


-- 5. Printable Invoice Export Payload Channel Tagging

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
  v_latest_payment_channel TEXT;
  v_latest_auth_channel TEXT;
  v_transaction_channel TEXT;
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

  v_transaction_channel := public.resolve_order_transaction_channel(v_order.id);

  SELECT ea.authorization_channel INTO v_latest_auth_channel
  FROM public.estimates e
  JOIN public.estimate_authorizations ea ON ea.estimate_id = e.id
  WHERE e.service_order_id = v_order.id
  ORDER BY ea.authorized_at DESC
  LIMIT 1;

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

  SELECT COALESCE(jsonb_agg(sub ORDER BY sub.paid_at ASC), '[]'::jsonb) INTO v_payments
  FROM (
    SELECT
      pay.payment_number,
      pay.payment_method::text AS payment_method,
      pay.payment_channel,
      pay.amount_cents,
      COALESCE(pay.cash_tendered_cents, pay.amount_cents) AS tendered_cents,
      COALESCE(pay.change_given_cents, 0) AS change_cents,
      pay.created_at AS paid_at
    FROM public.payments pay
    WHERE pay.invoice_id = v_inv.id
      AND pay.payment_status = 'completed'
  ) sub;

  SELECT UPPER(REPLACE(pay.payment_method::text, '_', ' ')),
         pay.payment_channel,
         COALESCE(pay.cash_tendered_cents, pay.amount_cents),
         COALESCE(pay.change_given_cents, 0)
  INTO v_latest_method, v_latest_payment_channel, v_cash_tendered, v_change_given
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
      'company_name', v_customer.company_name,
      'is_guest', COALESCE(v_customer.is_guest, FALSE),
      'has_app_account', (v_customer.profile_id IS NOT NULL AND NOT COALESCE(v_customer.is_guest, FALSE))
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
    'transaction_channel', v_transaction_channel,
    'authorization_channel', v_latest_auth_channel,
    'payment_channel', v_latest_payment_channel,
    'next_service', jsonb_build_object(
      'due_date', COALESCE(v_next_reminder.due_date, ((COALESCE(v_inv.finalized_at, v_inv.created_at) AT TIME ZONE 'Asia/Jakarta')::date + INTERVAL '6 months')::date),
      'due_mileage', COALESCE(v_next_reminder.due_odometer_km, COALESCE(v_vehicle.mileage, v_order.odometer, 0) + 10000)
    )
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_invoice_export_payload(UUID) TO authenticated;


-- 6. Daily & Monthly Reports with 3-Segment Channel Analytics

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
  v_channel_breakdown JSONB;
  v_payment_method_breakdown JSONB;
  v_approval_channel_summary JSONB;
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
      public.resolve_order_transaction_channel(so.id) AS transaction_channel,
      COALESCE(inv.payment_channel, 'unpaid') AS payment_channel,
      so.updated_at
    FROM public.service_orders so
    LEFT JOIN public.vehicles v ON v.id = so.vehicle_id
    LEFT JOIN public.customers c ON c.id = so.customer_id
    LEFT JOIN LATERAL (
      SELECT
        i.invoice_number,
        i.total_amount_cents,
        i.amount_paid_cents,
        (
          SELECT pay.payment_channel
          FROM public.payments pay
          WHERE pay.invoice_id = i.id AND pay.payment_status = 'completed'
          ORDER BY pay.created_at DESC
          LIMIT 1
        ) AS payment_channel
      FROM public.invoices i
      WHERE i.service_order_id = so.id AND i.status != 'cancelled'
      ORDER BY i.created_at DESC
      LIMIT 1
    ) inv ON TRUE
    WHERE so.status IN ('completed', 'closed')
      AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date = v_target_date
  ) sub;

  WITH channels AS (
    SELECT unnest(ARRAY['walk_in', 'registered_admin', 'registered_app']) AS ch
  ),
  order_stats AS (
    SELECT
      public.resolve_order_transaction_channel(so.id) AS ch,
      COUNT(*) FILTER (
        WHERE so.status != 'cancelled'
          AND (
            (so.created_at AT TIME ZONE 'Asia/Jakarta')::date = v_target_date
            OR (so.status IN ('completed', 'closed') AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date = v_target_date)
          )
      ) AS orders_count,
      COUNT(*) FILTER (
        WHERE so.status IN ('completed', 'closed')
          AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date = v_target_date
      ) AS completed_orders_count
    FROM public.service_orders so
    GROUP BY 1
  ),
  rev_stats AS (
    SELECT
      public.resolve_order_transaction_channel(inv.service_order_id) AS ch,
      COALESCE(SUM(pay.amount_cents), 0)::BIGINT AS settled_revenue_cents,
      COUNT(DISTINCT inv.service_order_id) AS paid_orders_count
    FROM public.payments pay
    JOIN public.invoices inv ON inv.id = pay.invoice_id
    WHERE pay.payment_status = 'completed'
      AND (pay.created_at AT TIME ZONE 'Asia/Jakarta')::date = v_target_date
    GROUP BY 1
  )
  SELECT jsonb_object_agg(
    c.ch,
    jsonb_build_object(
      'orders_count', COALESCE(o.orders_count, 0),
      'completed_orders_count', COALESCE(o.completed_orders_count, 0),
      'settled_revenue_cents', COALESCE(r.settled_revenue_cents, 0),
      'average_ticket_cents', CASE
        WHEN COALESCE(r.paid_orders_count, 0) > 0
          THEN ROUND(COALESCE(r.settled_revenue_cents, 0)::numeric / r.paid_orders_count)::BIGINT
        ELSE 0
      END
    )
  )
  INTO v_channel_breakdown
  FROM channels c
  LEFT JOIN order_stats o ON o.ch = c.ch
  LEFT JOIN rev_stats r ON r.ch = c.ch;

  SELECT COALESCE(jsonb_agg(pm ORDER BY pm.total_cents DESC), '[]'::jsonb)
  INTO v_payment_method_breakdown
  FROM (
    SELECT
      pay.payment_method::text AS method,
      COUNT(*) AS count,
      COALESCE(SUM(pay.amount_cents), 0)::BIGINT AS total_cents,
      COALESCE(SUM(pay.amount_cents) FILTER (WHERE pay.payment_channel = 'admin_counter'), 0)::BIGINT AS admin_counter_cents,
      COALESCE(SUM(pay.amount_cents) FILTER (WHERE pay.payment_channel = 'customer_app'), 0)::BIGINT AS customer_app_cents
    FROM public.payments pay
    WHERE pay.payment_status = 'completed'
      AND (pay.created_at AT TIME ZONE 'Asia/Jakarta')::date = v_target_date
    GROUP BY pay.payment_method
  ) pm;

  SELECT jsonb_build_object(
    'admin_counter_count', COALESCE(COUNT(*) FILTER (WHERE authorization_channel = 'admin_counter'), 0),
    'customer_app_count', COALESCE(COUNT(*) FILTER (WHERE authorization_channel = 'customer_app'), 0)
  )
  INTO v_approval_channel_summary
  FROM public.estimate_authorizations
  WHERE status IN ('approved', 'partially_approved')
    AND (authorized_at AT TIME ZONE 'Asia/Jakarta')::date = v_target_date;

  RETURN jsonb_build_object(
    'report_date', v_target_date,
    'active_orders_count', v_active_orders,
    'completed_today_count', v_completed_today,
    'total_bays', v_total_bays,
    'bays_occupied', v_bays_occupied,
    'bay_occupancy_rate', ROUND((v_bays_occupied::numeric / v_total_bays::numeric) * 100, 1),
    'settled_revenue_cents', v_settled_cents,
    'outstanding_receivables_cents', v_outstanding_cents,
    'completed_orders', v_completed_orders,
    'channel_breakdown', COALESCE(v_channel_breakdown, '{}'::jsonb),
    'payment_method_breakdown', v_payment_method_breakdown,
    'approval_channel_summary', COALESCE(v_approval_channel_summary, '{"admin_counter_count":0,"customer_app_count":0}'::jsonb)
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
  v_channel_breakdown JSONB;
  v_payment_method_breakdown JSONB;
  v_approval_channel_summary JSONB;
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
      public.resolve_order_transaction_channel(so.id) AS transaction_channel,
      COALESCE(inv.payment_channel, 'unpaid') AS payment_channel,
      so.updated_at
    FROM public.service_orders so
    LEFT JOIN public.vehicles v ON v.id = so.vehicle_id
    LEFT JOIN public.customers c ON c.id = so.customer_id
    LEFT JOIN LATERAL (
      SELECT
        i.invoice_number,
        i.total_amount_cents,
        i.amount_paid_cents,
        (
          SELECT pay.payment_channel
          FROM public.payments pay
          WHERE pay.invoice_id = i.id AND pay.payment_status = 'completed'
          ORDER BY pay.created_at DESC
          LIMIT 1
        ) AS payment_channel
      FROM public.invoices i
      WHERE i.service_order_id = so.id AND i.status != 'cancelled'
      ORDER BY i.created_at DESC
      LIMIT 1
    ) inv ON TRUE
    WHERE so.status IN ('completed', 'closed')
      AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
      AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end
  ) sub;

  WITH channels AS (
    SELECT unnest(ARRAY['walk_in', 'registered_admin', 'registered_app']) AS ch
  ),
  order_stats AS (
    SELECT
      public.resolve_order_transaction_channel(so.id) AS ch,
      COUNT(*) FILTER (
        WHERE so.status != 'cancelled'
          AND (
            ((so.created_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start AND (so.created_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end)
            OR (so.status IN ('completed', 'closed') AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end)
          )
      ) AS orders_count,
      COUNT(*) FILTER (
        WHERE so.status IN ('completed', 'closed')
          AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
          AND (so.updated_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end
      ) AS completed_orders_count
    FROM public.service_orders so
    GROUP BY 1
  ),
  rev_stats AS (
    SELECT
      public.resolve_order_transaction_channel(inv.service_order_id) AS ch,
      COALESCE(SUM(pay.amount_cents), 0)::BIGINT AS settled_revenue_cents,
      COUNT(DISTINCT inv.service_order_id) AS paid_orders_count
    FROM public.payments pay
    JOIN public.invoices inv ON inv.id = pay.invoice_id
    WHERE pay.payment_status = 'completed'
      AND (pay.created_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
      AND (pay.created_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end
    GROUP BY 1
  )
  SELECT jsonb_object_agg(
    c.ch,
    jsonb_build_object(
      'orders_count', COALESCE(o.orders_count, 0),
      'completed_orders_count', COALESCE(o.completed_orders_count, 0),
      'settled_revenue_cents', COALESCE(r.settled_revenue_cents, 0),
      'average_ticket_cents', CASE
        WHEN COALESCE(r.paid_orders_count, 0) > 0
          THEN ROUND(COALESCE(r.settled_revenue_cents, 0)::numeric / r.paid_orders_count)::BIGINT
        ELSE 0
      END
    )
  )
  INTO v_channel_breakdown
  FROM channels c
  LEFT JOIN order_stats o ON o.ch = c.ch
  LEFT JOIN rev_stats r ON r.ch = c.ch;

  SELECT COALESCE(jsonb_agg(pm ORDER BY pm.total_cents DESC), '[]'::jsonb)
  INTO v_payment_method_breakdown
  FROM (
    SELECT
      pay.payment_method::text AS method,
      COUNT(*) AS count,
      COALESCE(SUM(pay.amount_cents), 0)::BIGINT AS total_cents,
      COALESCE(SUM(pay.amount_cents) FILTER (WHERE pay.payment_channel = 'admin_counter'), 0)::BIGINT AS admin_counter_cents,
      COALESCE(SUM(pay.amount_cents) FILTER (WHERE pay.payment_channel = 'customer_app'), 0)::BIGINT AS customer_app_cents
    FROM public.payments pay
    WHERE pay.payment_status = 'completed'
      AND (pay.created_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
      AND (pay.created_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end
    GROUP BY pay.payment_method
  ) pm;

  SELECT jsonb_build_object(
    'admin_counter_count', COALESCE(COUNT(*) FILTER (WHERE authorization_channel = 'admin_counter'), 0),
    'customer_app_count', COALESCE(COUNT(*) FILTER (WHERE authorization_channel = 'customer_app'), 0)
  )
  INTO v_approval_channel_summary
  FROM public.estimate_authorizations
  WHERE status IN ('approved', 'partially_approved')
    AND (authorized_at AT TIME ZONE 'Asia/Jakarta')::date >= v_month_start
    AND (authorized_at AT TIME ZONE 'Asia/Jakarta')::date <= v_month_end;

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
    'completed_orders', v_completed_orders,
    'channel_breakdown', COALESCE(v_channel_breakdown, '{}'::jsonb),
    'payment_method_breakdown', v_payment_method_breakdown,
    'approval_channel_summary', COALESCE(v_approval_channel_summary, '{"admin_counter_count":0,"customer_app_count":0}'::jsonb)
  );
END;
$$;
