-- Migration: 20261202020000_fix_get_invoice_export_payload.sql
-- Fixes ORDER BY sub.created_at ASC typo in get_invoice_export_payload
-- (subquery aliases pay.created_at AS paid_at).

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

  SELECT COALESCE(jsonb_agg(sub ORDER BY sub.paid_at ASC), '[]'::jsonb) INTO v_payments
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

GRANT EXECUTE ON FUNCTION public.get_invoice_export_payload(UUID) TO authenticated;
