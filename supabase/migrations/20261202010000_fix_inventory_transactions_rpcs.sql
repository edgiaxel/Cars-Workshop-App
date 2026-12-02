-- Migration: 20261202010000_fix_inventory_transactions_rpcs.sql
-- Fixes inventory_transactions INSERT column mismatches introduced in
-- 20261125000000_audit_remediation_schema_and_security.sql (quantity_delta/notes
-- instead of quantity_change, balance_after_on_hand, balance_after_reserved, reason).

CREATE OR REPLACE FUNCTION public.consume_and_return_parts(
  p_task_id UUID,
  p_part_id UUID,
  p_consumed_qty INT,
  p_returned_qty INT
)
RETURNS JSONB AS $$
DECLARE
  v_task public.service_order_tasks;
  v_part public.parts;
  v_balance public.inventory_balances;
  v_user_id UUID;
  v_total_released INT;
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

  SELECT * INTO v_part FROM public.parts WHERE id = p_part_id;
  IF v_part.id IS NULL THEN
    RAISE EXCEPTION 'Part not found';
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

  RETURN jsonb_build_object(
    'success', true,
    'quantity_on_hand', v_balance.quantity_on_hand,
    'quantity_reserved', v_balance.quantity_reserved
  );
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
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can reject part requests';
  END IF;

  SELECT * INTO v_req FROM public.part_requests WHERE id = p_request_id FOR UPDATE;
  IF v_req.id IS NULL THEN
    RAISE EXCEPTION 'Part request not found';
  END IF;

  IF v_req.quantity_fulfilled > 0 THEN
    UPDATE public.inventory_balances
    SET quantity_reserved = GREATEST(0, quantity_reserved - v_req.quantity_fulfilled),
        updated_at = NOW()
    WHERE part_id = v_req.part_id
    RETURNING * INTO v_balance;

    INSERT INTO public.inventory_transactions (
      part_id, transaction_type, quantity_change, balance_after_on_hand, balance_after_reserved,
      unit_cost_cents, total_cost_cents, reason, reference_id, performed_by
    ) VALUES (
      v_req.part_id, 'reservation_release', v_req.quantity_fulfilled,
      COALESCE(v_balance.quantity_on_hand, 0), COALESCE(v_balance.quantity_reserved, 0),
      0, 0, COALESCE(p_reason, 'Part request rejected/cancelled'), v_req.id::text, auth.uid()
    );
  END IF;

  UPDATE public.part_requests
  SET status = 'rejected',
      notes = COALESCE(p_reason, notes),
      updated_at = NOW()
  WHERE id = p_request_id
  RETURNING * INTO v_req;

  RETURN v_req;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

GRANT EXECUTE ON FUNCTION public.consume_and_return_parts(UUID, UUID, INT, INT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_part_request(UUID, TEXT) TO authenticated;
