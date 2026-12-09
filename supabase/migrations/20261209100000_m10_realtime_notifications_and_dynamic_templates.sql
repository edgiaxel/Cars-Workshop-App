-- Migration: 20261209100000_m10_realtime_notifications_and_dynamic_templates.sql
-- Milestone: M10 - Live Realtime Top-Popup Notifications, Complete Action Notification Coverage,
--                  Dynamic Service Templates & Packages, and Scoped/Custom Inspection & QC Workflows

-- ============================================================================
-- 1. REALTIME REPLICA IDENTITY & NOTIFICATION HELPERS
-- ============================================================================

ALTER TABLE public.notifications REPLICA IDENTITY FULL;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
EXCEPTION WHEN duplicate_object OR undefined_object THEN
  NULL;
END $$;

CREATE OR REPLACE FUNCTION public._format_idr_cents(p_cents BIGINT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_rupiah BIGINT;
BEGIN
  v_rupiah := GREATEST(0, COALESCE(p_cents, 0)) / 100;
  RETURN 'Rp ' || REPLACE(TO_CHAR(v_rupiah, 'FM999,999,999,990'), ',', '.');
END;
$$;

CREATE OR REPLACE FUNCTION public._notify_mechanics(
  p_idempotency_prefix TEXT,
  p_title TEXT,
  p_message TEXT,
  p_type public.notification_type DEFAULT 'assignment',
  p_entity_type public.notification_entity_type DEFAULT NULL,
  p_entity_id UUID DEFAULT NULL,
  p_metadata JSONB DEFAULT '{}'::jsonb
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_mech RECORD;
BEGIN
  FOR v_mech IN
    SELECT id FROM public.profiles WHERE role = 'mechanic'
  LOOP
    PERFORM public._safe_notify(
      p_idempotency_prefix || '_' || v_mech.id::text,
      v_mech.id,
      'mechanic',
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

-- ============================================================================
-- 2. DYNAMIC SERVICE TEMPLATES & PACKAGES CATALOG
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.service_templates (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  template_kind TEXT NOT NULL DEFAULT 'template'
    CHECK (template_kind IN ('template', 'package')),
  category TEXT NOT NULL DEFAULT 'general',
  description TEXT,
  estimated_duration_minutes INT NOT NULL DEFAULT 60
    CHECK (estimated_duration_minutes > 0),
  base_labor_price_cents BIGINT NOT NULL DEFAULT 0
    CHECK (base_labor_price_cents >= 0),
  inspection_items JSONB NOT NULL DEFAULT '[]'::jsonb,
  default_estimate_items JSONB NOT NULL DEFAULT '[]'::jsonb,
  default_operations JSONB NOT NULL DEFAULT '[]'::jsonb,
  default_qc_items JSONB NOT NULL DEFAULT '[]'::jsonb,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  is_system BOOLEAN NOT NULL DEFAULT FALSE,
  sort_order INT NOT NULL DEFAULT 100,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_service_templates_kind_active
  ON public.service_templates(template_kind, is_active, sort_order, name);

DROP TRIGGER IF EXISTS on_service_templates_updated ON public.service_templates;
CREATE TRIGGER on_service_templates_updated
  BEFORE UPDATE ON public.service_templates
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

ALTER TABLE public.service_templates ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users read active service templates" ON public.service_templates;
CREATE POLICY "Authenticated users read active service templates"
  ON public.service_templates
  FOR SELECT
  TO authenticated
  USING (is_active = TRUE OR public.current_user_role() = 'admin');

DROP POLICY IF EXISTS "Admins manage service templates" ON public.service_templates;
CREATE POLICY "Admins manage service templates"
  ON public.service_templates
  FOR ALL
  TO authenticated
  USING (public.current_user_role() = 'admin')
  WITH CHECK (public.current_user_role() = 'admin');

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.service_templates;
EXCEPTION WHEN duplicate_object OR undefined_object THEN
  NULL;
END $$;

-- Seed 11 real-world workshop service templates and bundled packages
INSERT INTO public.service_templates (
  code, name, template_kind, category, description,
  estimated_duration_minutes, base_labor_price_cents,
  inspection_items, default_estimate_items, default_operations, default_qc_items,
  is_active, is_system, sort_order
) VALUES
(
  'TPL-OIL',
  'Oil Change Service',
  'template',
  'oil',
  'Focused engine oil and oil filter replacement with drain plug and under-body leak inspection.',
  30,
  15000000,
  '[
    {"category":"Oil & Engine","item_name":"Engine Oil","required":true},
    {"category":"Oil & Engine","item_name":"Oil Filter","required":true},
    {"category":"Oil & Engine","item_name":"Drain Plug & Leak Check","required":true}
  ]'::jsonb,
  '[
    {"item_type":"labor","description":"Engine Oil & Filter Replacement Labor","quantity":1,"unit_price_cents":15000000},
    {"item_type":"part","description":"Synthetic Engine Oil 5W-30 (4L)","quantity":1,"unit_price_cents":42000000},
    {"item_type":"part","description":"OEM Oil Filter","quantity":1,"unit_price_cents":8500000}
  ]'::jsonb,
  '[
    {"title":"Engine Oil & Filter Service","description":"Drain old engine oil, replace oil filter, install new drain washer, refill synthetic oil, and verify zero leaks.","estimated_duration_minutes":30,"checklists":["Drain used engine oil safely","Install new oil filter and torque drain plug","Fill fresh oil to dipstick spec and inspect for leaks"]}
  ]'::jsonb,
  '[
    {"category":"Fluids","item_name":"Oil level verified on dipstick & drain plug leak-free"},
    {"category":"Safety","item_name":"Oil cap secured & service reminder sticker updated"}
  ]'::jsonb,
  TRUE, TRUE, 10
),
(
  'TPL-BRAKE',
  'Brake Service',
  'template',
  'brakes',
  'Focused brake pad, rotor, caliper slide, and brake fluid inspection and service.',
  45,
  20000000,
  '[
    {"category":"Brakes","item_name":"Front Brake Pads","required":true},
    {"category":"Brakes","item_name":"Rear Brake Pads","required":true},
    {"category":"Brakes","item_name":"Rotors & Calipers","required":true},
    {"category":"Brakes","item_name":"Brake Fluid","required":true}
  ]'::jsonb,
  '[
    {"item_type":"labor","description":"Brake Pad Inspection, Cleaning & Service Labor","quantity":1,"unit_price_cents":20000000},
    {"item_type":"part","description":"Front Ceramic Brake Pad Set","quantity":1,"unit_price_cents":55000000}
  ]'::jsonb,
  '[
    {"title":"Brake System Inspection & Service","description":"Clean brake hardware, service pads/calipers, inspect rotor surface, and verify pedal feel.","estimated_duration_minutes":45,"checklists":["Measure pad thickness and rotor runout","Clean and lubricate caliper guide pins","Torque wheel lug nuts and test brake pedal pressure"]}
  ]'::jsonb,
  '[
    {"category":"Mechanical","item_name":"Brake pedal firmness & stopping response verified"},
    {"category":"Fluids","item_name":"Brake fluid level & reservoir cap secure"},
    {"category":"Safety","item_name":"Wheel lug nuts torqued to specification"}
  ]'::jsonb,
  TRUE, TRUE, 20
),
(
  'TPL-TIRE',
  'Tire Service',
  'template',
  'tires',
  'Tire tread, valve stems, tire pressure calibration, wheel balance, and alignment check.',
  45,
  17500000,
  '[
    {"category":"Tires & Wheels","item_name":"Tire Tread Depth","required":true},
    {"category":"Tires & Wheels","item_name":"Tire Pressure & Valves","required":true},
    {"category":"Tires & Wheels","item_name":"Wheel Balance","required":true},
    {"category":"Tires & Wheels","item_name":"Wheel Alignment","required":true}
  ]'::jsonb,
  '[
    {"item_type":"labor","description":"Tire Rotation, Balancing & Pressure Calibration","quantity":1,"unit_price_cents":17500000}
  ]'::jsonb,
  '[
    {"title":"Tire & Wheel Balance Service","description":"Inspect tread wear across all corners, balance wheel assemblies, and set cold tire pressures.","estimated_duration_minutes":45,"checklists":["Measure tread depth across all 4 tires","Spin-balance wheels and check valve stems","Torque lug nuts and calibrate tire pressure"]}
  ]'::jsonb,
  '[
    {"category":"Safety","item_name":"All 4 wheel lug nuts torqued & valve caps fitted"},
    {"category":"Mechanical","item_name":"Steering tracking straight with zero wheel vibration"}
  ]'::jsonb,
  TRUE, TRUE, 30
),
(
  'TPL-GEN-PART',
  'General Component Replacement',
  'template',
  'component',
  'Targeted inspection and replacement of a single worn component (belt, hose, mount, sensor, bulb, wiper).',
  45,
  20000000,
  '[
    {"category":"Component Scope","item_name":"Target Component Condition","required":true},
    {"category":"Component Scope","item_name":"Mounting & Fasteners","required":true},
    {"category":"Component Scope","item_name":"Post-Swap Function Check","required":true}
  ]'::jsonb,
  '[
    {"item_type":"labor","description":"General Component Removal & Replacement Labor","quantity":1,"unit_price_cents":20000000}
  ]'::jsonb,
  '[
    {"title":"Targeted Component Replacement","description":"Remove faulty component, install replacement part, torque fasteners, and verify operational function.","estimated_duration_minutes":45,"checklists":["Inspect surrounding brackets and connectors","Install replacement component to spec","Verify operation under load or idle"]}
  ]'::jsonb,
  '[
    {"category":"Mechanical","item_name":"Replaced component mounted securely and functioning properly"},
    {"category":"Safety","item_name":"Surrounding fasteners and covers reinstalled cleanly"}
  ]'::jsonb,
  TRUE, TRUE, 40
),
(
  'TPL-MAINT',
  'General Maintenance',
  'template',
  'maintenance',
  'Routine preventive maintenance covering fluids, air filter, battery state, brakes, and tire pressure.',
  60,
  25000000,
  '[
    {"category":"Fluids & Essentials","item_name":"Engine Oil","required":true},
    {"category":"Fluids & Essentials","item_name":"Coolant","required":true},
    {"category":"Fluids & Essentials","item_name":"Air Filter","required":true},
    {"category":"Fluids & Essentials","item_name":"Battery Health","required":true},
    {"category":"Fluids & Essentials","item_name":"Brake Fluid","required":true},
    {"category":"Fluids & Essentials","item_name":"Tire Pressure","required":true}
  ]'::jsonb,
  '[
    {"item_type":"labor","description":"General Preventive Maintenance Service","quantity":1,"unit_price_cents":25000000},
    {"item_type":"part","description":"Engine Air Filter Element","quantity":1,"unit_price_cents":16000000}
  ]'::jsonb,
  '[
    {"title":"General Preventive Maintenance","description":"Service fluids, inspect air filter, test battery health, and top up essential reservoirs.","estimated_duration_minutes":60,"checklists":["Inspect and top up engine oil, coolant, and brake fluid","Inspect or replace engine air filter","Test battery voltage and calibrate tire pressures"]}
  ]'::jsonb,
  '[
    {"category":"Fluids","item_name":"All essential fluids within spec and leak-free"},
    {"category":"Electrical","item_name":"Battery terminals tight and charging voltage healthy"},
    {"category":"Safety","item_name":"Lights, wipers, and tire pressures verified"}
  ]'::jsonb,
  TRUE, TRUE, 50
),
(
  'TPL-CLEANUP',
  'Vehicle Clean Up & Detailing',
  'template',
  'cleanup',
  'Exterior wash, interior vacuum and trim care, engine bay surface wipe-down, and glass check.',
  60,
  18000000,
  '[
    {"category":"Clean Up","item_name":"Exterior Wash & Body Check","required":true},
    {"category":"Clean Up","item_name":"Interior Vacuum & Trim","required":true},
    {"category":"Clean Up","item_name":"Engine Bay Surface Clean","required":true},
    {"category":"Clean Up","item_name":"Glass & Wipers","required":true}
  ]'::jsonb,
  '[
    {"item_type":"labor","description":"Full Exterior & Interior Clean Up Package","quantity":1,"unit_price_cents":18000000}
  ]'::jsonb,
  '[
    {"title":"Exterior & Interior Vehicle Clean Up","description":"Wash exterior panels, vacuum cabin, dress trim, clean engine bay surfaces, and inspect glass/wipers.","estimated_duration_minutes":60,"checklists":["Two-bucket exterior wash and microfiber dry","Vacuum cabin carpets, seats, and clean glass","Wipe engine bay plastics cleanly avoiding sensors"]}
  ]'::jsonb,
  '[
    {"category":"Cosmetics","item_name":"Exterior panels streak-free & cabin thoroughly vacuumed"},
    {"category":"Cosmetics","item_name":"Glass clear and floor mats properly seated"}
  ]'::jsonb,
  TRUE, TRUE, 60
),
(
  'PKG-TUNEUP',
  'Full Tune-Up Package',
  'package',
  'tune_up',
  'Complete engine tune-up package: oil, spark plugs, air filter, throttle body clean, fuel check, coolant, and battery.',
  90,
  45000000,
  '[
    {"category":"Powertrain & Ignition","item_name":"Engine Oil","required":true},
    {"category":"Powertrain & Ignition","item_name":"Spark Plugs","required":true},
    {"category":"Powertrain & Ignition","item_name":"Air Filter","required":true},
    {"category":"Powertrain & Ignition","item_name":"Throttle Body & Idle","required":true},
    {"category":"Powertrain & Ignition","item_name":"Fuel System","required":true},
    {"category":"Powertrain & Ignition","item_name":"Coolant","required":true},
    {"category":"Powertrain & Ignition","item_name":"Battery Health","required":true}
  ]'::jsonb,
  '[
    {"item_type":"package","description":"Full Engine Tune-Up Service Package","quantity":1,"unit_price_cents":45000000},
    {"item_type":"part","description":"Iridium Spark Plug Set (4 pcs)","quantity":1,"unit_price_cents":38000000},
    {"item_type":"part","description":"Throttle Body Cleaner & Intake Kit","quantity":1,"unit_price_cents":12000000}
  ]'::jsonb,
  '[
    {"title":"Ignition & Intake Tune-Up","description":"Replace spark plugs and air filter, clean throttle body, and reset idle trim.","estimated_duration_minutes":60,"checklists":["Inspect ignition coils and replace spark plugs to torque","Clean throttle body and replace air filter","Verify idle stability and OBD live fuel trims"]},
    {"title":"Fluids & Battery Check","description":"Service oil, check coolant concentration, and load-test battery.","estimated_duration_minutes":30,"checklists":["Verify engine oil and coolant condition","Load-test battery and clean terminals"]}
  ]'::jsonb,
  '[
    {"category":"Mechanical","item_name":"Smooth idle, crisp throttle response & zero misfire codes"},
    {"category":"Fluids","item_name":"Engine oil and coolant levels verified"},
    {"category":"Electrical","item_name":"Battery voltage and alternator output in spec"}
  ]'::jsonb,
  TRUE, TRUE, 70
),
(
  'PKG-FULL-BRAKE',
  'Full Set Brake Replacement',
  'package',
  'brakes',
  'Complete front and rear brake overhaul package including pads, rotors, caliper pins, and full brake fluid flush.',
  90,
  40000000,
  '[
    {"category":"Full Brake Set","item_name":"Front Brake Pads","required":true},
    {"category":"Full Brake Set","item_name":"Rear Brake Pads","required":true},
    {"category":"Full Brake Set","item_name":"Front & Rear Rotors","required":true},
    {"category":"Full Brake Set","item_name":"Caliper Pins & Boots","required":true},
    {"category":"Full Brake Set","item_name":"Brake Fluid Flush","required":true}
  ]'::jsonb,
  '[
    {"item_type":"package","description":"Full Set 4-Corner Brake Replacement & Flush","quantity":1,"unit_price_cents":40000000},
    {"item_type":"part","description":"Front & Rear Brake Pad Sets","quantity":2,"unit_price_cents":52000000},
    {"item_type":"part","description":"DOT 4 Brake Fluid (1L)","quantity":1,"unit_price_cents":11000000}
  ]'::jsonb,
  '[
    {"title":"4-Corner Brake Pad & Rotor Replacement","description":"Replace front/rear pads and rotors, service caliper slides, and bed-in brakes.","estimated_duration_minutes":60,"checklists":["Replace front and rear pads and service rotors","Grease caliper slide pins and inspect dust boots","Torque caliper brackets and wheel lugs to spec"]},
    {"title":"Complete Brake Fluid Bleed","description":"Bleed all four corners with fresh DOT 4 brake fluid and verify firm pedal.","estimated_duration_minutes":30,"checklists":["Flush old brake fluid across all 4 calipers","Verify zero air bubbles and firm pedal feel"]}
  ]'::jsonb,
  '[
    {"category":"Mechanical","item_name":"4-corner braking test smooth with zero noise or pull"},
    {"category":"Fluids","item_name":"DOT 4 reservoir topped up and bleeder screws dry"},
    {"category":"Safety","item_name":"All 4 wheel lug nuts torqued to spec"}
  ]'::jsonb,
  TRUE, TRUE, 80
),
(
  'PKG-4-TIRES',
  '4-Tire Replacement & Alignment Package',
  'package',
  'tires',
  'Complete 4-tire swap package with valve stems, 4-wheel spin balancing, 4-wheel alignment, and pressure calibration.',
  75,
  35000000,
  '[
    {"category":"4-Tire Package","item_name":"All 4 Tire Tread & Sidewall","required":true},
    {"category":"4-Tire Package","item_name":"Wheel Rims & Lug Nuts","required":true},
    {"category":"4-Tire Package","item_name":"4-Wheel Balancing","required":true},
    {"category":"4-Tire Package","item_name":"4-Wheel Alignment","required":true},
    {"category":"4-Tire Package","item_name":"Tire Pressure Calibration","required":true}
  ]'::jsonb,
  '[
    {"item_type":"package","description":"4-Tire Mount, Balance & Alignment Package","quantity":1,"unit_price_cents":35000000},
    {"item_type":"part","description":"Performance Tire 225/45 R18","quantity":4,"unit_price_cents":165000000},
    {"item_type":"part","description":"High-Pressure Valve Stem Kit (4 pcs)","quantity":1,"unit_price_cents":8000000}
  ]'::jsonb,
  '[
    {"title":"4-Tire Mount & Spin Balance","description":"Dismount old tires, install new valve stems, mount 4 new tires, and spin-balance.","estimated_duration_minutes":45,"checklists":["Install new valve stems and mount all 4 tires","Spin-balance all 4 wheels within 5g tolerance","Torque lug nuts in star pattern"]},
    {"title":"4-Wheel Alignment & Road Calibration","description":"Set camber, caster, and toe to manufacturer alignment targets.","estimated_duration_minutes":30,"checklists":["Align front and rear toe/camber angles","Center steering wheel and verify straight tracking"]}
  ]'::jsonb,
  '[
    {"category":"Safety","item_name":"All 4 wheel lug nuts torqued and tire pressures calibrated"},
    {"category":"Mechanical","item_name":"Alignment printout within spec and steering centered"}
  ]'::jsonb,
  TRUE, TRUE, 90
),
(
  'PKG-ENGINE-SWAP',
  'Engine Overhaul / Replacement Package',
  'package',
  'engine',
  'Heavy powertrain package covering engine assembly, mounts, cooling hoses, wiring harness, fluids, exhaust seals, and road test.',
  360,
  250000000,
  '[
    {"category":"Engine Package","item_name":"Engine Compression & Block","required":true},
    {"category":"Engine Package","item_name":"Engine Mounts & Subframe","required":true},
    {"category":"Engine Package","item_name":"Cooling System & Hoses","required":true},
    {"category":"Engine Package","item_name":"Wiring Harness & Sensors","required":true},
    {"category":"Engine Package","item_name":"Oil & Coolant Fill","required":true},
    {"category":"Engine Package","item_name":"Exhaust Manifold & Seals","required":true},
    {"category":"Engine Package","item_name":"Idle & Road Test Check","required":true}
  ]'::jsonb,
  '[
    {"item_type":"package","description":"Engine Overhaul / Replacement Master Labor","quantity":1,"unit_price_cents":250000000},
    {"item_type":"part","description":"Engine Gasket & Seal Overhaul Kit","quantity":1,"unit_price_cents":185000000},
    {"item_type":"part","description":"Synthetic Oil, Coolant & Filter Bundle","quantity":1,"unit_price_cents":68000000}
  ]'::jsonb,
  '[
    {"title":"Engine Removal, Mount & Assembly","description":"Pull engine assembly, replace mounts and gaskets, and torque bellhousing and subframe.","estimated_duration_minutes":240,"checklists":["Verify block, mounts, and subframe integrity","Torque flywheel, bellhousing, and mount bolts","Reconnect wiring harness, fuel lines, and exhaust"]},
    {"title":"Fluid Prime, Bleed & Thermal Test","description":"Fill engine oil and coolant, bleed cooling loop, and verify operating temp and zero leaks.","estimated_duration_minutes":120,"checklists":["Prime oil pressure and bleed cooling system","Check OBD diagnostics and warm-idle leaks","Perform controlled road test and re-inspect"]}
  ]'::jsonb,
  '[
    {"category":"Mechanical","item_name":"Engine mounts, belts & exhaust seals tight with zero knocks"},
    {"category":"Fluids","item_name":"Oil pressure, coolant level & cooling fan cycling verified"},
    {"category":"Electrical","item_name":"ECU scan clean with zero fault codes"},
    {"category":"Safety","item_name":"Subframe bolts torqued and fuel/coolant hoses dry"}
  ]'::jsonb,
  TRUE, TRUE, 100
),
(
  'TPL-FULL-INSPECT',
  'Full Multi-Point Inspection (5 Categories)',
  'template',
  'full_inspection',
  'Comprehensive 17-point diagnostic inspection across Powertrain, Brakes & Suspension, Electrical, Fluids & Filters, and Tires & Chassis.',
  45,
  15000000,
  '[
    {"category":"Powertrain","item_name":"Engine Oil","required":true},
    {"category":"Powertrain","item_name":"Transmission","required":true},
    {"category":"Powertrain","item_name":"Coolant","required":true},
    {"category":"Powertrain","item_name":"Spark Plugs","required":true},
    {"category":"Brakes & Suspension","item_name":"Front Brake Pads","required":true},
    {"category":"Brakes & Suspension","item_name":"Rear Brake Pads","required":true},
    {"category":"Brakes & Suspension","item_name":"Rotors","required":true},
    {"category":"Brakes & Suspension","item_name":"Brake Fluid","required":true},
    {"category":"Electrical & Battery","item_name":"Battery Health","required":true},
    {"category":"Electrical & Battery","item_name":"Alternator","required":true},
    {"category":"Electrical & Battery","item_name":"Headlights","required":true},
    {"category":"Fluids & Filters","item_name":"Air Filter","required":true},
    {"category":"Fluids & Filters","item_name":"Cabin Filter","required":true},
    {"category":"Fluids & Filters","item_name":"Steering Fluid","required":true},
    {"category":"Tires & Chassis","item_name":"Tire Tread Depth","required":true},
    {"category":"Tires & Chassis","item_name":"Wheel Alignment","required":true},
    {"category":"Tires & Chassis","item_name":"Exhaust","required":true}
  ]'::jsonb,
  '[
    {"item_type":"labor","description":"Full 17-Point Comprehensive Inspection","quantity":1,"unit_price_cents":15000000}
  ]'::jsonb,
  '[
    {"title":"Comprehensive Multi-Point Service","description":"Execute approved multi-system workshop repairs and post-service checks.","estimated_duration_minutes":60,"checklists":["Verify component tolerances & safety","Complete operation & torque verification"]}
  ]'::jsonb,
  '[
    {"category":"Mechanical","item_name":"Braking system test & pedal firmness"},
    {"category":"Fluids","item_name":"Engine oil, coolant & brake fluid levels"},
    {"category":"Electrical","item_name":"Headlights, indicators & battery terminals"},
    {"category":"Safety","item_name":"Torque spec verification on wheel nuts"},
    {"category":"Cosmetics","item_name":"Vehicle clean, floor mats & protective film removed"}
  ]'::jsonb,
  TRUE, TRUE, 110
)
ON CONFLICT (code) DO NOTHING;

-- ============================================================================
-- 3. ADDITIVE TEMPLATE & WORKFLOW SCOPE COLUMNS
-- ============================================================================

ALTER TABLE public.bookings
  ADD COLUMN IF NOT EXISTS service_template_id UUID REFERENCES public.service_templates(id) ON DELETE SET NULL;

ALTER TABLE public.service_orders
  ADD COLUMN IF NOT EXISTS service_template_id UUID REFERENCES public.service_templates(id) ON DELETE SET NULL;

ALTER TABLE public.service_orders
  ADD COLUMN IF NOT EXISTS workflow_mode TEXT NOT NULL DEFAULT 'scoped'
  CHECK (workflow_mode IN ('scoped', 'full', 'custom'));

ALTER TABLE public.inspections
  ADD COLUMN IF NOT EXISTS template_id UUID REFERENCES public.service_templates(id) ON DELETE SET NULL;

ALTER TABLE public.inspections
  ADD COLUMN IF NOT EXISTS template_name TEXT;

ALTER TABLE public.inspections
  ADD COLUMN IF NOT EXISTS checklist_schema JSONB;

-- ============================================================================
-- 4. TEMPLATE & DYNAMIC CHECKLIST MANAGEMENT RPCS
-- ============================================================================

CREATE OR REPLACE FUNCTION public.upsert_service_template(
  p_id UUID DEFAULT NULL,
  p_code TEXT DEFAULT NULL,
  p_name TEXT DEFAULT NULL,
  p_template_kind TEXT DEFAULT 'template',
  p_category TEXT DEFAULT 'general',
  p_description TEXT DEFAULT NULL,
  p_estimated_duration_minutes INT DEFAULT 60,
  p_base_labor_price_cents BIGINT DEFAULT 0,
  p_inspection_items JSONB DEFAULT '[]'::jsonb,
  p_default_estimate_items JSONB DEFAULT '[]'::jsonb,
  p_default_operations JSONB DEFAULT '[]'::jsonb,
  p_default_qc_items JSONB DEFAULT '[]'::jsonb,
  p_is_active BOOLEAN DEFAULT TRUE,
  p_sort_order INT DEFAULT 100
) RETURNS public.service_templates
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_code TEXT;
  v_name TEXT;
  v_kind TEXT;
  v_row public.service_templates;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can manage service templates';
  END IF;

  v_name := NULLIF(BTRIM(p_name), '');
  IF v_name IS NULL THEN
    RAISE EXCEPTION 'Template name is required';
  END IF;

  v_kind := LOWER(COALESCE(NULLIF(BTRIM(p_template_kind), ''), 'template'));
  IF v_kind NOT IN ('template', 'package') THEN
    RAISE EXCEPTION 'Invalid template kind: %', v_kind;
  END IF;

  IF p_estimated_duration_minutes IS NULL OR p_estimated_duration_minutes <= 0 THEN
    RAISE EXCEPTION 'Estimated duration must be positive';
  END IF;

  IF p_base_labor_price_cents IS NULL OR p_base_labor_price_cents < 0 THEN
    RAISE EXCEPTION 'Base labor price cannot be negative';
  END IF;

  IF p_inspection_items IS NULL OR jsonb_typeof(p_inspection_items) != 'array' OR jsonb_array_length(p_inspection_items) = 0 THEN
    RAISE EXCEPTION 'Template must define at least one inspection check item';
  END IF;

  v_code := UPPER(NULLIF(BTRIM(p_code), ''));
  IF v_code IS NULL THEN
    v_code := CASE WHEN v_kind = 'package' THEN 'PKG-' ELSE 'TPL-' END ||
              UPPER(LEFT(REGEXP_REPLACE(v_name, '[^A-Za-z0-9]', '', 'g'), 8)) || '-' ||
              LPAD(FLOOR(RANDOM() * 900 + 100)::text, 3, '0');
  END IF;

  IF p_id IS NOT NULL THEN
    UPDATE public.service_templates
    SET code = v_code,
        name = v_name,
        template_kind = v_kind,
        category = COALESCE(NULLIF(BTRIM(p_category), ''), 'general'),
        description = NULLIF(BTRIM(p_description), ''),
        estimated_duration_minutes = p_estimated_duration_minutes,
        base_labor_price_cents = p_base_labor_price_cents,
        inspection_items = p_inspection_items,
        default_estimate_items = COALESCE(p_default_estimate_items, '[]'::jsonb),
        default_operations = COALESCE(p_default_operations, '[]'::jsonb),
        default_qc_items = COALESCE(p_default_qc_items, '[]'::jsonb),
        is_active = COALESCE(p_is_active, TRUE),
        sort_order = COALESCE(p_sort_order, 100),
        updated_at = NOW()
    WHERE id = p_id
    RETURNING * INTO v_row;

    IF v_row.id IS NULL THEN
      RAISE EXCEPTION 'Service template % not found', p_id;
    END IF;
  ELSE
    INSERT INTO public.service_templates (
      code, name, template_kind, category, description,
      estimated_duration_minutes, base_labor_price_cents,
      inspection_items, default_estimate_items, default_operations, default_qc_items,
      is_active, is_system, sort_order, created_by
    ) VALUES (
      v_code, v_name, v_kind,
      COALESCE(NULLIF(BTRIM(p_category), ''), 'general'),
      NULLIF(BTRIM(p_description), ''),
      p_estimated_duration_minutes, p_base_labor_price_cents,
      p_inspection_items,
      COALESCE(p_default_estimate_items, '[]'::jsonb),
      COALESCE(p_default_operations, '[]'::jsonb),
      COALESCE(p_default_qc_items, '[]'::jsonb),
      COALESCE(p_is_active, TRUE), FALSE, COALESCE(p_sort_order, 100), auth.uid()
    ) RETURNING * INTO v_row;
  END IF;

  RETURN v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.toggle_service_template_active(
  p_template_id UUID,
  p_is_active BOOLEAN
) RETURNS public.service_templates
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_row public.service_templates;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can toggle templates';
  END IF;

  UPDATE public.service_templates
  SET is_active = COALESCE(p_is_active, TRUE),
      updated_at = NOW()
  WHERE id = p_template_id
  RETURNING * INTO v_row;

  IF v_row.id IS NULL THEN
    RAISE EXCEPTION 'Service template % not found', p_template_id;
  END IF;

  RETURN v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_inspection_checklist_schema(
  p_inspection_id UUID,
  p_checklist_schema JSONB,
  p_template_id UUID DEFAULT NULL,
  p_template_name TEXT DEFAULT NULL
) RETURNS public.inspections
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role public.user_role := public.current_user_role();
  v_insp public.inspections;
  v_tpl public.service_templates;
  v_resolved_name TEXT;
BEGIN
  IF v_role NOT IN ('admin', 'mechanic') THEN
    RAISE EXCEPTION 'Unauthorized: only admin or mechanic can customize inspection checklists';
  END IF;

  IF p_checklist_schema IS NULL OR jsonb_typeof(p_checklist_schema) != 'array' OR jsonb_array_length(p_checklist_schema) = 0 THEN
    RAISE EXCEPTION 'Inspection checklist must contain at least one check item';
  END IF;

  SELECT * INTO v_insp FROM public.inspections WHERE id = p_inspection_id FOR UPDATE;
  IF v_insp.id IS NULL THEN
    RAISE EXCEPTION 'Inspection % not found', p_inspection_id;
  END IF;

  IF v_insp.status IN ('completed', 'reviewed') THEN
    RAISE EXCEPTION 'Cannot customize checklist after inspection has been submitted (status: %)', v_insp.status;
  END IF;

  IF v_role = 'mechanic' AND v_insp.mechanic_id IS NOT NULL AND v_insp.mechanic_id != auth.uid() THEN
    RAISE EXCEPTION 'Unauthorized: inspection belongs to another mechanic';
  END IF;

  IF p_template_id IS NOT NULL THEN
    SELECT * INTO v_tpl FROM public.service_templates WHERE id = p_template_id;
  END IF;

  v_resolved_name := COALESCE(NULLIF(BTRIM(p_template_name), ''), v_tpl.name, 'Custom Checklist');

  UPDATE public.inspections
  SET checklist_schema = p_checklist_schema,
      template_id = COALESCE(p_template_id, template_id),
      template_name = v_resolved_name,
      updated_at = NOW()
  WHERE id = p_inspection_id
  RETURNING * INTO v_insp;

  UPDATE public.service_orders
  SET service_template_id = COALESCE(p_template_id, service_template_id),
      workflow_mode = CASE
        WHEN p_template_id IS NOT NULL AND v_tpl.code = 'TPL-FULL-INSPECT' THEN 'full'
        WHEN p_template_id IS NULL THEN 'custom'
        ELSE 'scoped'
      END,
      updated_at = NOW()
  WHERE id = v_insp.service_order_id;

  RETURN v_insp;
END;
$$;

CREATE OR REPLACE FUNCTION public.add_qc_checklist_item(
  p_qc_inspection_id UUID,
  p_category TEXT,
  p_item_name TEXT
) RETURNS public.qc_checklist_items
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_qc public.qc_inspections;
  v_item public.qc_checklist_items;
  v_cat TEXT;
  v_name TEXT;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can add QC checklist items';
  END IF;

  SELECT * INTO v_qc FROM public.qc_inspections WHERE id = p_qc_inspection_id;
  IF v_qc.id IS NULL THEN
    RAISE EXCEPTION 'QC inspection % not found', p_qc_inspection_id;
  END IF;

  IF v_qc.status IN ('passed', 'failed') THEN
    RAISE EXCEPTION 'Cannot modify finalized QC inspection';
  END IF;

  v_cat := COALESCE(NULLIF(BTRIM(p_category), ''), 'Custom QC');
  v_name := NULLIF(BTRIM(p_item_name), '');
  IF v_name IS NULL THEN
    RAISE EXCEPTION 'QC check item name is required';
  END IF;

  INSERT INTO public.qc_checklist_items (qc_inspection_id, category, item_name, is_passed)
  VALUES (p_qc_inspection_id, v_cat, v_name, FALSE)
  RETURNING * INTO v_item;

  RETURN v_item;
END;
$$;

-- ============================================================================
-- 5. BOOKINGS EVENT TRIGGER (REALTIME NOTIFICATIONS ON ALL BOOKING ACTIONS)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.fn_notify_booking_events()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role public.user_role := public.current_user_role();
  v_cust_profile_id UUID;
  v_cust_name TEXT;
  v_veh_label TEXT;
  v_stamp TEXT;
BEGIN
  SELECT profile_id, full_name INTO v_cust_profile_id, v_cust_name
  FROM public.customers WHERE id = NEW.customer_id;

  SELECT TRIM(COALESCE(make, '') || ' ' || COALESCE(model, '') || ' [' || COALESCE(license_plate, '') || ']')
  INTO v_veh_label
  FROM public.vehicles WHERE id = NEW.vehicle_id;

  v_stamp := to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS');

  IF TG_OP = 'INSERT' THEN
    IF v_role = 'customer' THEN
      PERFORM public._notify_admins(
        'booking_new_' || NEW.id::text,
        'New Booking Request',
        COALESCE(v_cust_name, 'Customer') || ' requested ' || NEW.service_type || ' for ' || COALESCE(NULLIF(v_veh_label, '[]'), 'vehicle') || ' on ' || NEW.booking_date::text || ' (' || NEW.time_slot || ').',
        'service_status'::public.notification_type,
        'booking'::public.notification_entity_type,
        NEW.id,
        jsonb_build_object('booking_id', NEW.id, 'service_type', NEW.service_type, 'route', '/admin/bookings')
      );
    ELSIF v_role = 'admin' AND v_cust_profile_id IS NOT NULL THEN
      PERFORM public._safe_notify(
        'booking_admin_created_' || NEW.id::text,
        v_cust_profile_id,
        'customer',
        'Appointment Scheduled: ' || NEW.service_type,
        'Workshop scheduled ' || NEW.service_type || ' on ' || NEW.booking_date::text || ' (' || NEW.time_slot || ').',
        'service_status'::public.notification_type,
        'booking'::public.notification_entity_type,
        NEW.id,
        jsonb_build_object('booking_id', NEW.id, 'status', NEW.status::text, 'route', '/customer/appointments')
      );
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' AND NEW.status IS DISTINCT FROM OLD.status THEN
    IF NEW.status = 'confirmed' AND v_cust_profile_id IS NOT NULL THEN
      PERFORM public._safe_notify(
        'booking_confirmed_' || NEW.id::text || '_' || v_stamp,
        v_cust_profile_id,
        'customer',
        'Booking Confirmed',
        'Your ' || NEW.service_type || ' appointment on ' || NEW.booking_date::text || ' (' || NEW.time_slot || ') is confirmed.',
        'service_status'::public.notification_type,
        'booking'::public.notification_entity_type,
        NEW.id,
        jsonb_build_object('booking_id', NEW.id, 'status', 'confirmed', 'route', '/customer/appointments')
      );
    ELSIF NEW.status = 'rescheduled' AND v_cust_profile_id IS NOT NULL THEN
      PERFORM public._safe_notify(
        'booking_rescheduled_' || NEW.id::text || '_' || v_stamp,
        v_cust_profile_id,
        'customer',
        'Booking Rescheduled',
        'Your ' || NEW.service_type || ' appointment moved to ' || NEW.booking_date::text || ' (' || NEW.time_slot || ').',
        'service_status'::public.notification_type,
        'booking'::public.notification_entity_type,
        NEW.id,
        jsonb_build_object('booking_id', NEW.id, 'status', 'rescheduled', 'route', '/customer/appointments')
      );
    ELSIF NEW.status = 'rejected' AND v_cust_profile_id IS NOT NULL THEN
      PERFORM public._safe_notify(
        'booking_rejected_' || NEW.id::text || '_' || v_stamp,
        v_cust_profile_id,
        'customer',
        'Booking Declined',
        COALESCE(NULLIF(BTRIM(NEW.admin_notes), ''), 'Your appointment request for ' || NEW.booking_date::text || ' could not be accommodated.'),
        'service_status'::public.notification_type,
        'booking'::public.notification_entity_type,
        NEW.id,
        jsonb_build_object('booking_id', NEW.id, 'status', 'rejected', 'route', '/customer/appointments')
      );
    ELSIF NEW.status = 'cancelled' AND COALESCE(v_role::text, '') != 'admin' THEN
      PERFORM public._notify_admins(
        'booking_cancelled_' || NEW.id::text || '_' || v_stamp,
        'Booking Cancelled',
        COALESCE(v_cust_name, 'Customer') || ' cancelled ' || NEW.service_type || ' on ' || NEW.booking_date::text || '.',
        'service_status'::public.notification_type,
        'booking'::public.notification_entity_type,
        NEW.id,
        jsonb_build_object('booking_id', NEW.id, 'status', 'cancelled', 'route', '/admin/bookings')
      );
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_booking_events ON public.bookings;
CREATE TRIGGER trg_notify_booking_events
  AFTER INSERT OR UPDATE ON public.bookings
  FOR EACH ROW EXECUTE FUNCTION public.fn_notify_booking_events();

-- ============================================================================
-- 6. INTAKE, ADDITIONAL INSPECTION & INSPECTION WORKFLOW RPCS
-- ============================================================================

DROP FUNCTION IF EXISTS public.create_service_order_intake(
  UUID, UUID, INT, TEXT, public.intake_type, UUID, TEXT, TEXT, TEXT, UUID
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
  p_mechanic_id UUID DEFAULT NULL,
  p_service_template_id UUID DEFAULT NULL,
  p_workflow_mode TEXT DEFAULT 'scoped',
  p_custom_checklist JSONB DEFAULT NULL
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
  v_resolved_template_id UUID := p_service_template_id;
  v_tpl public.service_templates;
  v_workflow_mode TEXT := COALESCE(NULLIF(BTRIM(p_workflow_mode), ''), 'scoped');
  v_checklist_schema JSONB := NULL;
  v_template_name TEXT := NULL;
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
    IF v_resolved_template_id IS NULL THEN
      v_resolved_template_id := v_booking.service_template_id;
    END IF;
  END IF;

  IF v_workflow_mode NOT IN ('scoped', 'full', 'custom') THEN
    v_workflow_mode := 'scoped';
  END IF;

  IF p_custom_checklist IS NOT NULL AND jsonb_typeof(p_custom_checklist) = 'array' AND jsonb_array_length(p_custom_checklist) > 0 THEN
    v_checklist_schema := p_custom_checklist;
    v_workflow_mode := 'custom';
    v_template_name := 'Custom Checklist';
  ELSIF v_resolved_template_id IS NOT NULL THEN
    SELECT * INTO v_tpl FROM public.service_templates WHERE id = v_resolved_template_id;
    IF v_tpl.id IS NULL THEN
      RAISE EXCEPTION 'Selected service template not found';
    END IF;
    v_checklist_schema := v_tpl.inspection_items;
    v_template_name := v_tpl.name;
    IF v_tpl.code = 'TPL-FULL-INSPECT' THEN
      v_workflow_mode := 'full';
    END IF;
  ELSIF v_workflow_mode = 'full' THEN
    SELECT * INTO v_tpl FROM public.service_templates WHERE code = 'TPL-FULL-INSPECT' LIMIT 1;
    IF v_tpl.id IS NOT NULL THEN
      v_resolved_template_id := v_tpl.id;
      v_checklist_schema := v_tpl.inspection_items;
      v_template_name := v_tpl.name;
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
    status, assigned_bay, service_template_id, workflow_mode
  ) VALUES (
    v_order_number, p_customer_id, p_vehicle_id, p_booking_id, p_intake_type,
    p_odometer, p_customer_complaint, p_fuel_level, p_initial_notes,
    'inspection_pending', v_resolved_bay_name, v_resolved_template_id, v_workflow_mode
  ) RETURNING * INTO v_new_order;

  IF v_bay.id IS NOT NULL THEN
    UPDATE public.workshop_bays
    SET status = 'occupied',
        current_service_order_id = v_new_order.id,
        updated_at = NOW()
    WHERE id = v_bay.id;
  END IF;

  INSERT INTO public.inspections (
    service_order_id, mechanic_id, status, template_id, template_name, checklist_schema, created_at, updated_at
  ) VALUES (
    v_new_order.id, p_mechanic_id, 'assigned', v_resolved_template_id, v_template_name, v_checklist_schema, NOW(), NOW()
  ) RETURNING id INTO v_inspection_id;

  INSERT INTO public.service_order_status_history (
    service_order_id, from_status, to_status, changed_by, notes
  ) VALUES (
    v_new_order.id, NULL, 'inspection_pending', auth.uid(),
    COALESCE('Service order checked in at ' || v_resolved_bay_name, 'Service order created') ||
    COALESCE(' (' || v_template_name || ')', '')
  );

  SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = p_customer_id;
  PERFORM public._safe_notify(
    'intake_' || v_new_order.id::text,
    v_cust_profile_id,
    'customer',
    'Vehicle Checked In: ' || v_new_order.order_number,
    'Your vehicle has been checked in at ' || COALESCE(v_resolved_bay_name, 'workshop floor') ||
      COALESCE(' for ' || v_template_name, ' for initial inspection') || '.',
    'service_status'::public.notification_type,
    'service_order'::public.notification_entity_type,
    v_new_order.id,
    jsonb_build_object(
      'order_number', v_new_order.order_number,
      'bay', v_resolved_bay_name,
      'template_name', v_template_name,
      'route', '/customer/tracking'
    )
  );

  IF p_mechanic_id IS NOT NULL THEN
    PERFORM public._safe_notify(
      'inspection_assigned_' || v_inspection_id::text || '_' || p_mechanic_id::text,
      p_mechanic_id,
      'mechanic',
      'New Service Inspection: ' || v_new_order.order_number,
      COALESCE(v_template_name, 'Vehicle inspection') || ' assigned to you at ' || COALESCE(v_resolved_bay_name, 'workshop floor') || '.',
      'assignment'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_new_order.id,
      jsonb_build_object(
        'inspection_id', v_inspection_id,
        'order_number', v_new_order.order_number,
        'route', '/mechanic/inspection?inspectionId=' || v_inspection_id::text
      )
    );
  ELSE
    PERFORM public._notify_mechanics(
      'inspection_pool_' || v_inspection_id::text,
      'New Inspection Available: ' || v_new_order.order_number,
      COALESCE(v_template_name, 'Vehicle inspection') || ' checked in at ' || COALESCE(v_resolved_bay_name, 'workshop floor') || ' and ready to claim.',
      'assignment'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_new_order.id,
      jsonb_build_object(
        'inspection_id', v_inspection_id,
        'order_number', v_new_order.order_number,
        'route', '/mechanic/inspection?inspectionId=' || v_inspection_id::text
      )
    );
  END IF;

  RETURN v_new_order;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP FUNCTION IF EXISTS public.create_additional_inspection(UUID, UUID, TEXT);

CREATE OR REPLACE FUNCTION public.create_additional_inspection(
  p_service_order_id UUID,
  p_mechanic_id UUID DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_template_id UUID DEFAULT NULL,
  p_checklist_schema JSONB DEFAULT NULL
) RETURNS public.inspections
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order public.service_orders;
  v_insp public.inspections;
  v_tpl public.service_templates;
  v_schema JSONB := p_checklist_schema;
  v_tpl_name TEXT := NULL;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can assign additional inspections';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = p_service_order_id;
  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'Service order % not found', p_service_order_id;
  END IF;

  IF p_template_id IS NOT NULL THEN
    SELECT * INTO v_tpl FROM public.service_templates WHERE id = p_template_id;
    IF v_tpl.id IS NOT NULL THEN
      v_tpl_name := v_tpl.name;
      IF v_schema IS NULL OR jsonb_typeof(v_schema) != 'array' OR jsonb_array_length(v_schema) = 0 THEN
        v_schema := v_tpl.inspection_items;
      END IF;
    END IF;
  ELSIF v_schema IS NOT NULL AND jsonb_typeof(v_schema) = 'array' AND jsonb_array_length(v_schema) > 0 THEN
    v_tpl_name := 'Custom Follow-Up';
  END IF;

  INSERT INTO public.inspections (
    service_order_id, mechanic_id, status, summary, template_id, template_name, checklist_schema, created_at, updated_at
  ) VALUES (
    p_service_order_id, p_mechanic_id, 'assigned'::public.inspection_status, NULLIF(BTRIM(p_notes), ''),
    p_template_id, v_tpl_name, v_schema, NOW(), NOW()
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
      jsonb_build_object(
        'inspection_id', v_insp.id,
        'order_number', v_order.order_number,
        'route', '/mechanic/inspection?inspectionId=' || v_insp.id::text
      )
    );
  ELSE
    PERFORM public._notify_mechanics(
      'add_inspection_pool_' || v_insp.id::text,
      'Follow-Up Inspection Open: ' || v_order.order_number,
      COALESCE(NULLIF(BTRIM(p_notes), ''), 'A follow-up inspection is ready to claim.'),
      'assignment'::public.notification_type,
      'service_order'::public.notification_entity_type,
      p_service_order_id,
      jsonb_build_object(
        'inspection_id', v_insp.id,
        'order_number', v_order.order_number,
        'route', '/mechanic/inspection?inspectionId=' || v_insp.id::text
      )
    );
  END IF;

  RETURN v_insp;
END;
$$;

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
      'inspection_reassigned_' || v_insp.id::text || '_' || p_mechanic_id::text || '_' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS'),
      p_mechanic_id,
      'mechanic',
      'Inspection Assigned: ' || v_order.order_number,
      'Vehicle inspection for ' || v_order.order_number || ' has been assigned to you.',
      'assignment'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object(
        'inspection_id', v_insp.id,
        'order_number', v_order.order_number,
        'route', '/mechanic/inspection?inspectionId=' || v_insp.id::text
      )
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
  v_cust_profile_id UUID;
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
  IF v_order.id IS NOT NULL THEN
    IF v_order.status IN ('intake_pending', 'inspection_pending') THEN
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

    PERFORM public._notify_admins(
      'insp_claim_' || v_insp.id::text,
      'Inspection Claimed: ' || v_order.order_number,
      'Technician claimed and started diagnostics for ' || v_order.order_number || '.',
      'service_status'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object(
        'inspection_id', v_insp.id,
        'order_number', v_order.order_number,
        'route', '/admin/inspection-review?orderId=' || v_order.id::text
      )
    );

    SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_order.customer_id;
    PERFORM public._safe_notify(
      'insp_started_cust_' || v_insp.id::text,
      v_cust_profile_id,
      'customer',
      'Inspection Started: ' || v_order.order_number,
      'A technician has started inspecting your vehicle (' || v_order.order_number || ').',
      'service_status'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('order_number', v_order.order_number, 'route', '/customer/tracking')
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
  v_cust_profile_id UUID;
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
      'Mechanic submitted ' || v_findings_count::text || ' diagnostic finding(s) for ' || v_order.order_number || '. Ready for estimate.',
      'service_status'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object(
        'inspection_id', v_inspection.id,
        'order_number', v_order.order_number,
        'order_status', v_order.status,
        'route', '/admin/inspection-review?orderId=' || v_order.id::text
      )
    );

    SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_order.customer_id;
    PERFORM public._safe_notify(
      'insp_submit_cust_' || v_inspection.id::text,
      v_cust_profile_id,
      'customer',
      'Inspection Complete: ' || v_order.order_number,
      'Diagnostic inspection is complete. Your repair estimate is now being prepared.',
      'service_status'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('order_number', v_order.order_number, 'route', '/customer/tracking')
    );
  END IF;

  RETURN v_inspection;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 7. ESTIMATES, DISPATCH & WORKSHOP TASK EXECUTION NOTIFICATIONS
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
      WHEN COALESCE(v_est.is_supplementary, false) THEN 'Supplementary Estimate Approval Needed: ' || v_order.order_number
      ELSE 'Estimate Approval Required: ' || v_order.order_number
    END,
    'Estimate revision #' || v_est.revision_number::text || ' (' || public._format_idr_cents(v_est.total_cents) || ') is ready for your approval.',
    'estimate_ready'::public.notification_type,
    'estimate'::public.notification_entity_type,
    v_est.id,
    jsonb_build_object(
      'estimate_id', v_est.id,
      'service_order_id', v_order.id,
      'order_number', v_order.order_number,
      'route', '/customer/estimates?estimateId=' || v_est.id::text || '&orderId=' || v_order.id::text
    )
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

  v_admin_route := CASE
    WHEN v_new_status IN ('approved', 'partially_approved') THEN '/admin/floor'
    ELSE '/admin/inspection-review?orderId=' || v_order.id::text
  END;

  PERFORM public._notify_admins(
    'est_auth_' || v_est.id::text || '_' || v_new_status::text,
    'Estimate ' || UPPER(REPLACE(v_new_status::text, '_', ' ')) || ': ' || v_order.order_number,
    'Customer responded to estimate for ' || v_order.order_number || ' (' || v_new_status::text || ').',
    'service_status'::public.notification_type,
    'estimate'::public.notification_entity_type,
    v_est.id,
    jsonb_build_object(
      'estimate_id', v_est.id,
      'service_order_id', v_order.id,
      'decision', v_new_status::text,
      'route', v_admin_route
    )
  );

  RETURN v_est;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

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
        jsonb_build_object(
          'task_id', v_task_id,
          'order_number', v_order.order_number,
          'route', '/mechanic/operation?taskId=' || v_task_id::text
        )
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
          jsonb_build_object('order_number', v_order.order_number, 'route', '/mechanic')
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
    'Repair Dispatched: ' || v_order.order_number,
    'Technicians are assigned and working on service order ' || v_order.order_number || '.',
    'service_status'::public.notification_type,
    'service_order'::public.notification_entity_type,
    p_service_order_id,
    jsonb_build_object('order_number', v_order.order_number, 'route', '/customer/tracking')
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
  v_order public.service_orders;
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

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_task.service_order_id;
  IF v_order.id IS NOT NULL THEN
    PERFORM public._notify_admins(
      'task_start_' || v_task.id::text || '_' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS'),
      'Operation Started: ' || v_order.order_number,
      'Technician started "' || v_task.title || '" on ' || v_order.order_number || '.',
      'service_status'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('task_id', v_task.id, 'order_number', v_order.order_number, 'route', '/admin/floor')
    );
  END IF;

  RETURN v_task;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.pause_task_operation(
  p_task_id UUID,
  p_reason TEXT
)
RETURNS public.service_order_tasks AS $$
DECLARE
  v_task public.service_order_tasks;
  v_order public.service_orders;
BEGIN
  IF public.current_user_role() NOT IN ('admin', 'mechanic') THEN
    RAISE EXCEPTION 'Unauthorized: only admin or mechanic can pause tasks';
  END IF;

  UPDATE public.service_order_tasks
  SET status = 'paused',
      paused_at = NOW(),
      pause_reason = NULLIF(BTRIM(p_reason), ''),
      updated_at = NOW()
  WHERE id = p_task_id
  RETURNING * INTO v_task;

  IF v_task.id IS NULL THEN
    RAISE EXCEPTION 'Task not found';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_task.service_order_id;
  IF v_order.id IS NOT NULL THEN
    PERFORM public._notify_admins(
      'task_pause_' || v_task.id::text || '_' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS'),
      'Operation Paused: ' || v_order.order_number,
      '"' || v_task.title || '" paused' || COALESCE(': ' || NULLIF(BTRIM(p_reason), ''), '.'),
      'service_status'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('task_id', v_task.id, 'order_number', v_order.order_number, 'route', '/admin/floor')
    );
  END IF;

  RETURN v_task;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.resume_task_operation(
  p_task_id UUID
)
RETURNS public.service_order_tasks AS $$
DECLARE
  v_task public.service_order_tasks;
  v_order public.service_orders;
BEGIN
  IF public.current_user_role() NOT IN ('admin', 'mechanic') THEN
    RAISE EXCEPTION 'Unauthorized: only admin or mechanic can resume tasks';
  END IF;

  UPDATE public.service_order_tasks
  SET status = 'in_progress',
      pause_reason = NULL,
      updated_at = NOW()
  WHERE id = p_task_id
  RETURNING * INTO v_task;

  IF v_task.id IS NULL THEN
    RAISE EXCEPTION 'Task not found';
  END IF;

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_task.service_order_id;
  IF v_order.id IS NOT NULL THEN
    PERFORM public._notify_admins(
      'task_resume_' || v_task.id::text || '_' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS'),
      'Operation Resumed: ' || v_order.order_number,
      'Technician resumed "' || v_task.title || '" on ' || v_order.order_number || '.',
      'service_status'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('task_id', v_task.id, 'order_number', v_order.order_number, 'route', '/admin/floor')
    );
  END IF;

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
  v_cust_profile_id UUID;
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

  SELECT * INTO v_order FROM public.service_orders WHERE id = v_task.service_order_id FOR UPDATE;

  IF v_remaining_tasks = 0 THEN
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
        jsonb_build_object('order_number', v_order.order_number, 'route', '/admin/quality-control')
      );

      SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_order.customer_id;
      PERFORM public._safe_notify(
        'repairs_done_qc_' || v_order.id::text || '_' || v_task.id::text,
        v_cust_profile_id,
        'customer',
        'Repairs Complete - Quality Check: ' || v_order.order_number,
        'All assigned work is finished and undergoing final workshop Quality Control.',
        'qc_result'::public.notification_type,
        'service_order'::public.notification_entity_type,
        v_order.id,
        jsonb_build_object('order_number', v_order.order_number, 'route', '/customer/tracking')
      );
    END IF;
  ELSIF v_order.id IS NOT NULL THEN
    PERFORM public._notify_admins(
      'task_done_' || v_task.id::text || '_' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS'),
      'Task Completed: ' || v_order.order_number,
      '"' || v_task.title || '" completed (' || v_remaining_tasks::text || ' task remaining).',
      'service_status'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('task_id', v_task.id, 'order_number', v_order.order_number, 'route', '/admin/floor')
    );
  END IF;

  RETURN v_task;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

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
    jsonb_build_object(
      'assistance_request_id', v_request.id,
      'task_id', p_task_id,
      'order_number', v_order.order_number,
      'route', '/admin/floor'
    )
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
      jsonb_build_object(
        'assistance_request_id', v_req.id,
        'task_id', v_task.id,
        'route', '/mechanic/operation?taskId=' || v_task.id::text
      )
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
      jsonb_build_object(
        'assistance_request_id', v_req.id,
        'task_id', v_task.id,
        'status', p_status::text,
        'route', '/mechanic/operation?taskId=' || v_task.id::text
      )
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
    jsonb_build_object(
      'finding_id', v_finding.id,
      'task_id', p_task_id,
      'order_number', v_order.order_number,
      'route', '/admin/floor'
    )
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
    jsonb_build_object('finding_id', v_finding.id, 'status', p_status, 'route', '/mechanic')
  );

  RETURN v_finding;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 8. INVENTORY REQUESTS, CONSUMPTION & LOW-STOCK ALERTS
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
    jsonb_build_object(
      'request_id', v_req.id,
      'task_id', p_task_id,
      'order_number', v_order.order_number,
      'route', '/admin/part-requests'
    )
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
    jsonb_build_object(
      'request_id', v_req.id,
      'part_id', v_req.part_id,
      'task_id', v_req.task_id,
      'issued_qty', p_quantity_to_fulfill,
      'route', '/mechanic/operation?taskId=' || v_req.task_id::text
    )
  );

  IF v_part.minimum_stock > 0 AND v_balance.quantity_available <= v_part.minimum_stock THEN
    PERFORM public._notify_admins(
      'low_stock_' || v_part.id::text || '_' || v_balance.quantity_available::text || '_' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS'),
      'Low Stock Alert: ' || v_part.name,
      v_part.name || ' (' || v_part.sku || ') is down to ' || v_balance.quantity_available::text || ' available (min ' || v_part.minimum_stock::text || ').',
      'system'::public.notification_type,
      'part_request'::public.notification_entity_type,
      v_part.id,
      jsonb_build_object('part_id', v_part.id, 'available', v_balance.quantity_available, 'route', '/admin/inventory')
    );
  END IF;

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
    jsonb_build_object(
      'request_id', v_req.id,
      'task_id', v_req.task_id,
      'route', '/mechanic/operation?taskId=' || v_req.task_id::text
    )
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
    v_part.name || ': Consumed ' || p_consumed_qty::text || ', Returned ' || p_returned_qty::text || ' (' || v_task.title || ').',
    'service_status'::public.notification_type,
    'service_order'::public.notification_entity_type,
    v_order.id,
    jsonb_build_object(
      'task_id', p_task_id,
      'part_id', p_part_id,
      'consumed', p_consumed_qty,
      'returned', p_returned_qty,
      'route', '/admin/part-requests'
    )
  );

  RETURN jsonb_build_object(
    'success', true,
    'quantity_on_hand', v_balance.quantity_on_hand,
    'quantity_reserved', v_balance.quantity_reserved
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.adjust_stock(
  p_part_id UUID,
  p_quantity_change INT,
  p_reason TEXT
)
RETURNS JSONB AS $$
DECLARE
  v_part public.parts;
  v_balance public.inventory_balances;
  v_user_id UUID;
  v_tx_type public.inventory_transaction_type;
BEGIN
  IF p_reason IS NULL OR TRIM(p_reason) = '' THEN
    RAISE EXCEPTION 'A specific reason is mandatory for stock adjustment';
  END IF;

  SELECT * INTO v_part FROM public.parts WHERE id = p_part_id;
  IF v_part.id IS NULL THEN
    RAISE EXCEPTION 'Part not found';
  END IF;

  SELECT * INTO v_balance FROM public.inventory_balances WHERE part_id = p_part_id FOR UPDATE;
  IF v_balance.part_id IS NULL THEN
    RAISE EXCEPTION 'Inventory balance record not found';
  END IF;

  IF (v_balance.quantity_on_hand + p_quantity_change) < v_balance.quantity_reserved THEN
    RAISE EXCEPTION 'Cannot adjust stock: result would cause negative available stock (reserved: % units)', v_balance.quantity_reserved;
  END IF;

  IF (v_balance.quantity_on_hand + p_quantity_change) < 0 THEN
    RAISE EXCEPTION 'Cannot adjust stock: result would cause negative physical on-hand stock';
  END IF;

  UPDATE public.inventory_balances
  SET quantity_on_hand = quantity_on_hand + p_quantity_change,
      updated_at = NOW()
  WHERE part_id = p_part_id
  RETURNING * INTO v_balance;

  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    SELECT id INTO v_user_id FROM public.profiles WHERE role = 'admin' LIMIT 1;
  END IF;

  v_tx_type := CASE WHEN p_quantity_change < 0 AND LOWER(p_reason) LIKE '%damage%' THEN 'damaged'::public.inventory_transaction_type ELSE 'adjustment'::public.inventory_transaction_type END;

  INSERT INTO public.inventory_transactions (
    part_id,
    transaction_type,
    quantity_change,
    balance_after_on_hand,
    balance_after_reserved,
    unit_cost_cents,
    total_cost_cents,
    reason,
    performed_by
  ) VALUES (
    p_part_id,
    v_tx_type,
    p_quantity_change,
    v_balance.quantity_on_hand,
    v_balance.quantity_reserved,
    v_part.purchase_cost_cents,
    ABS(p_quantity_change * v_part.purchase_cost_cents),
    p_reason,
    v_user_id
  );

  IF v_part.minimum_stock > 0 AND v_balance.quantity_available <= v_part.minimum_stock THEN
    PERFORM public._notify_admins(
      'low_stock_adj_' || v_part.id::text || '_' || v_balance.quantity_available::text || '_' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS'),
      'Low Stock Alert: ' || v_part.name,
      v_part.name || ' (' || v_part.sku || ') is at ' || v_balance.quantity_available::text || ' available (min ' || v_part.minimum_stock::text || ').',
      'system'::public.notification_type,
      'part_request'::public.notification_entity_type,
      v_part.id,
      jsonb_build_object('part_id', v_part.id, 'available', v_balance.quantity_available, 'route', '/admin/inventory')
    );
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'part_id', p_part_id,
    'new_on_hand', v_balance.quantity_on_hand,
    'new_available', v_balance.quantity_available
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ============================================================================
-- 9. SCOPED QUALITY CONTROL & COMPLETE BILLING / HANDOVER / EARNINGS NOTIFICATIONS
-- ============================================================================

CREATE OR REPLACE FUNCTION public.submit_order_for_qc(
  p_service_order_id UUID,
  p_inspector_id UUID
) RETURNS UUID AS $$
DECLARE
  v_qc_id UUID;
  v_order public.service_orders;
  v_tpl public.service_templates;
  v_qc_item JSONB;
  v_inserted_count INT := 0;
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

  IF v_order.service_template_id IS NOT NULL THEN
    SELECT * INTO v_tpl FROM public.service_templates WHERE id = v_order.service_template_id;
    IF v_tpl.id IS NOT NULL AND jsonb_typeof(v_tpl.default_qc_items) = 'array' AND jsonb_array_length(v_tpl.default_qc_items) > 0 THEN
      FOR v_qc_item IN SELECT * FROM jsonb_array_elements(v_tpl.default_qc_items)
      LOOP
        INSERT INTO public.qc_checklist_items (qc_inspection_id, category, item_name, is_passed)
        VALUES (
          v_qc_id,
          COALESCE(NULLIF(BTRIM(v_qc_item->>'category'), ''), 'General'),
          COALESCE(NULLIF(BTRIM(v_qc_item->>'item_name'), ''), 'Quality Verification'),
          false
        );
        v_inserted_count := v_inserted_count + 1;
      END LOOP;
    END IF;
  END IF;

  IF v_inserted_count = 0 THEN
    INSERT INTO public.qc_checklist_items (qc_inspection_id, category, item_name, is_passed) VALUES
      (v_qc_id, 'Mechanical', 'Braking system test & pedal firmness', false),
      (v_qc_id, 'Fluids', 'Engine oil, coolant & brake fluid levels', false),
      (v_qc_id, 'Electrical', 'Headlights, indicators & battery terminals', false),
      (v_qc_id, 'Safety', 'Torque spec verification on wheel nuts', false),
      (v_qc_id, 'Cosmetics', 'Vehicle clean, floor mats & protective film removed', false);
  END IF;

  UPDATE public.service_orders SET status = 'qc_pending', updated_at = NOW() WHERE id = p_service_order_id;

  IF v_order.status != 'qc_pending' THEN
    INSERT INTO public.service_order_status_history (
      service_order_id, from_status, to_status, changed_by, notes
    ) VALUES (
      p_service_order_id, v_order.status, 'qc_pending', auth.uid(), 'Submitted for Quality Control'
    );
  END IF;

  IF public.current_user_role() = 'mechanic' THEN
    PERFORM public._notify_admins(
      'qc_submitted_' || v_qc_id::text,
      'QC Session Ready: ' || v_order.order_number,
      'Service order ' || v_order.order_number || ' was submitted for Quality Control.',
      'qc_result'::public.notification_type,
      'qc_inspection'::public.notification_entity_type,
      v_qc_id,
      jsonb_build_object('order_number', v_order.order_number, 'qc_id', v_qc_id, 'route', '/admin/quality-control')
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
  v_mech RECORD;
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

  SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_order.customer_id;

  IF p_status = 'passed' THEN
    UPDATE public.service_orders SET status = 'completed', updated_at = NOW() WHERE id = v_order.id;

    INSERT INTO public.service_order_status_history (
      service_order_id, from_status, to_status, changed_by, notes
    ) VALUES (
      v_order.id, v_order.status, 'completed', auth.uid(), COALESCE(p_notes, 'Passed final Quality Control')
    );

    PERFORM public._safe_notify(
      'qc_pass_' || p_qc_inspection_id::text,
      v_cust_profile_id,
      'customer',
      'Quality Control Passed: ' || v_order.order_number,
      'Your vehicle passed final Quality Control inspection and is ready for invoicing and handover.',
      'qc_result'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('order_number', v_order.order_number, 'qc_id', p_qc_inspection_id, 'route', '/customer/tracking')
    );

    PERFORM public._notify_admins(
      'qc_pass_admin_' || p_qc_inspection_id::text,
      'QC Passed - Ready to Invoice: ' || v_order.order_number,
      v_order.order_number || ' passed Quality Control. Generate final invoice for customer payment.',
      'qc_result'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('order_number', v_order.order_number, 'qc_id', p_qc_inspection_id, 'route', '/admin/invoices')
    );
  ELSIF p_status = 'failed' THEN
    UPDATE public.service_orders SET status = 'in_progress', updated_at = NOW() WHERE id = v_order.id;

    INSERT INTO public.service_order_status_history (
      service_order_id, from_status, to_status, changed_by, notes
    ) VALUES (
      v_order.id, v_order.status, 'in_progress', auth.uid(), COALESCE(p_failure_reason, 'QC failed, returned to repair')
    );

    FOR v_mech IN
      SELECT DISTINCT m_id FROM (
        SELECT mechanic_id AS m_id FROM public.mechanic_assignments WHERE service_order_id = v_order.id
        UNION
        SELECT assigned_mechanic_id AS m_id FROM public.service_order_tasks WHERE service_order_id = v_order.id
      ) sub WHERE m_id IS NOT NULL
    LOOP
      PERFORM public._safe_notify(
        'qc_fail_' || p_qc_inspection_id::text || '_' || v_mech.m_id::text,
        v_mech.m_id,
        'mechanic',
        'QC Rework Required: ' || v_order.order_number,
        COALESCE(p_failure_reason, 'Vehicle returned from Quality Control for rework.'),
        'qc_result'::public.notification_type,
        'service_order'::public.notification_entity_type,
        v_order.id,
        jsonb_build_object('order_number', v_order.order_number, 'qc_id', p_qc_inspection_id, 'route', '/mechanic')
      );
    END LOOP;

    PERFORM public._safe_notify(
      'qc_fail_cust_' || p_qc_inspection_id::text,
      v_cust_profile_id,
      'customer',
      'Quality Rework In Progress: ' || v_order.order_number,
      'Our team spotted an item during final Quality Control and is correcting it before handover.',
      'qc_result'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('order_number', v_order.order_number, 'qc_id', p_qc_inspection_id, 'route', '/customer/tracking')
    );
  END IF;

  RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.return_to_repair_from_qc(
  p_qc_inspection_id UUID,
  p_correction_notes TEXT
) RETURNS BOOLEAN AS $$
DECLARE
  v_order public.service_orders;
  v_cust_profile_id UUID;
  v_mech RECORD;
  v_stamp TEXT := to_char(clock_timestamp(), 'YYYYMMDDHH24MISSMS');
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can fail QC';
  END IF;

  SELECT so.* INTO v_order
  FROM public.qc_inspections qi
  JOIN public.service_orders so ON so.id = qi.service_order_id
  WHERE qi.id = p_qc_inspection_id;

  IF v_order.id IS NULL THEN
    RAISE EXCEPTION 'QC inspection % not found', p_qc_inspection_id;
  END IF;

  UPDATE public.qc_inspections
  SET status = 'failed',
      failure_reason = p_correction_notes,
      correction_notes = p_correction_notes,
      completed_at = NOW(),
      updated_at = NOW()
  WHERE id = p_qc_inspection_id;

  UPDATE public.service_order_tasks
  SET status = 'in_progress',
      completed_at = NULL,
      updated_at = NOW()
  WHERE service_order_id = v_order.id
    AND status = 'completed';

  UPDATE public.service_orders SET status = 'in_progress', updated_at = NOW() WHERE id = v_order.id;

  INSERT INTO public.service_order_status_history (
    service_order_id, from_status, to_status, changed_by, notes
  ) VALUES (
    v_order.id, v_order.status, 'in_progress', auth.uid(), COALESCE(NULLIF(BTRIM(p_correction_notes), ''), 'Returned to repair from QC')
  );

  FOR v_mech IN
    SELECT DISTINCT m_id FROM (
      SELECT mechanic_id AS m_id FROM public.mechanic_assignments WHERE service_order_id = v_order.id
      UNION
      SELECT assigned_mechanic_id AS m_id FROM public.service_order_tasks WHERE service_order_id = v_order.id
    ) sub WHERE m_id IS NOT NULL
  LOOP
    PERFORM public._safe_notify(
      'qc_return_' || p_qc_inspection_id::text || '_' || v_mech.m_id::text || '_' || v_stamp,
      v_mech.m_id,
      'mechanic',
      'QC Rework Required: ' || v_order.order_number,
      COALESCE(NULLIF(BTRIM(p_correction_notes), ''), 'Task reopened from Quality Control for correction.'),
      'qc_result'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_order.id,
      jsonb_build_object('order_number', v_order.order_number, 'qc_id', p_qc_inspection_id, 'route', '/mechanic')
    );
  END LOOP;

  SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_order.customer_id;
  PERFORM public._safe_notify(
    'qc_return_cust_' || p_qc_inspection_id::text || '_' || v_stamp,
    v_cust_profile_id,
    'customer',
    'Quality Rework In Progress: ' || v_order.order_number,
    'Our workshop team is performing a Quality Control adjustment on your vehicle.',
    'qc_result'::public.notification_type,
    'service_order'::public.notification_entity_type,
    v_order.id,
    jsonb_build_object('order_number', v_order.order_number, 'route', '/customer/tracking')
  );

  RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP FUNCTION IF EXISTS public.generate_service_order_invoice(
  UUID, NUMERIC, BIGINT, BIGINT, BIGINT, UUID, TEXT
);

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
    'Payment Required: ' || v_invoice_number,
    'Invoice ' || v_invoice_number || ' (' || public._format_idr_cents(v_total_amount) || ') for ' || v_order.order_number || ' is ready for payment.',
    'invoice_issued'::public.notification_type,
    'invoice'::public.notification_entity_type,
    v_invoice_id,
    jsonb_build_object(
      'invoice_number', v_invoice_number,
      'order_number', v_order.order_number,
      'total_amount_cents', v_total_amount,
      'route', '/customer/invoices'
    )
  );

  RETURN v_invoice_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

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
      'route', '/admin/invoices'
    )
  );

  RETURN v_payment_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.record_invoice_refund(
  p_payment_id UUID,
  p_refund_amount_cents BIGINT,
  p_refund_reason TEXT
) RETURNS UUID AS $$
DECLARE
  v_orig public.payments;
  v_inv public.invoices;
  v_already_refunded BIGINT;
  v_remaining_refundable BIGINT;
  v_refund_id UUID;
  v_refund_number TEXT;
  v_cust_profile_id UUID;
BEGIN
  IF public.current_user_role() != 'admin' THEN
    RAISE EXCEPTION 'Unauthorized: only admin can issue refunds';
  END IF;

  IF p_refund_reason IS NULL OR TRIM(p_refund_reason) = '' THEN
    RAISE EXCEPTION 'Refund reason is required';
  END IF;

  SELECT * INTO v_orig FROM public.payments WHERE id = p_payment_id FOR UPDATE;
  IF v_orig.id IS NULL OR v_orig.payment_status != 'completed' THEN
    RAISE EXCEPTION 'Original completed payment not found';
  END IF;

  SELECT COALESCE(SUM(amount_cents), 0) INTO v_already_refunded
  FROM public.payments
  WHERE refunded_payment_id = p_payment_id AND payment_status = 'refunded';

  v_remaining_refundable := v_orig.amount_cents - v_already_refunded;
  IF p_refund_amount_cents <= 0 OR p_refund_amount_cents > v_remaining_refundable THEN
    RAISE EXCEPTION 'Refund amount (%) exceeds remaining refundable balance (%)', p_refund_amount_cents, v_remaining_refundable;
  END IF;

  v_refund_number := 'REF-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Jakarta', 'YYYYMMDD') || '-' || LPAD(FLOOR(RANDOM() * 9000 + 1000)::TEXT, 4, '0');

  INSERT INTO public.payments (
    payment_number, invoice_id, amount_cents, payment_method, payment_status,
    refunded_payment_id, refund_reason, recorded_by
  ) VALUES (
    v_refund_number, v_orig.invoice_id, p_refund_amount_cents, v_orig.payment_method, 'refunded',
    p_payment_id, p_refund_reason, auth.uid()
  ) RETURNING id INTO v_refund_id;

  UPDATE public.invoices
  SET amount_paid_cents = GREATEST(0, amount_paid_cents - p_refund_amount_cents),
      status = CASE
        WHEN GREATEST(0, amount_paid_cents - p_refund_amount_cents) = 0 THEN 'issued'::public.invoice_status
        ELSE 'partially_paid'::public.invoice_status
      END,
      updated_at = NOW()
  WHERE id = v_orig.invoice_id
  RETURNING * INTO v_inv;

  IF v_inv.id IS NOT NULL THEN
    SELECT profile_id INTO v_cust_profile_id FROM public.customers WHERE id = v_inv.customer_id;
    PERFORM public._safe_notify(
      'refund_' || v_refund_id::text,
      v_cust_profile_id,
      'customer',
      'Refund Recorded: ' || v_inv.invoice_number,
      'Refund ' || v_refund_number || ' (' || public._format_idr_cents(p_refund_amount_cents) || ') issued: ' || p_refund_reason,
      'payment_received'::public.notification_type,
      'invoice'::public.notification_entity_type,
      v_inv.id,
      jsonb_build_object('refund_id', v_refund_id, 'route', '/customer/invoices')
    );
  END IF;

  RETURN v_refund_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.mark_mechanic_earning_paid(
  p_earning_id UUID
) RETURNS public.mechanic_earnings
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_earning public.mechanic_earnings;
  v_alloc RECORD;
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

  FOR v_alloc IN
    SELECT mechanic_id, allocated_cents
    FROM public.mechanic_earning_allocations
    WHERE earning_id = p_earning_id
  LOOP
    PERFORM public._safe_notify(
      'earning_paid_' || p_earning_id::text || '_' || v_alloc.mechanic_id::text,
      v_alloc.mechanic_id,
      'mechanic',
      'Incentive Paid',
      'Workshop incentive payout of ' || public._format_idr_cents(v_alloc.allocated_cents) || ' has been marked paid.',
      'payment_received'::public.notification_type,
      'service_order'::public.notification_entity_type,
      v_earning.service_order_id,
      jsonb_build_object('earning_id', p_earning_id, 'allocated_cents', v_alloc.allocated_cents, 'route', '/mechanic/earnings')
    );
  END LOOP;

  RETURN v_earning;
END;
$$;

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
    jsonb_build_object('handover_id', v_handover_id, 'order_number', v_order.order_number, 'route', '/customer/tracking')
  );

  RETURN v_handover_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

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
        jsonb_build_object('vehicle_id', v_rec.vehicle_id, 'reminder_id', v_rec.id, 'route', '/customer/reminders')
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
    jsonb_build_object('vehicle_id', p_vehicle_id, 'reminder_id', v_rem.id, 'route', '/customer/reminders')
  );

  RETURN v_rem;
END;
$$;

-- ============================================================================
-- 10. CUSTOMER TRACKING WITH SERVICE TEMPLATE METADATA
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
  v_template_name TEXT;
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

  IF v_order.service_template_id IS NOT NULL THEN
    SELECT name INTO v_template_name FROM public.service_templates WHERE id = v_order.service_template_id;
  END IF;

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
    jsonb_build_object('stage', 'Diagnostic Inspection', 'completed', v_stage_index >= 3, 'active', v_stage_index = 2),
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
    'service_template_id', v_order.service_template_id,
    'service_template_name', v_template_name,
    'workflow_mode', v_order.workflow_mode,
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
-- 11. GRANTS
-- ============================================================================

GRANT SELECT ON public.service_templates TO authenticated;
GRANT ALL ON public.service_templates TO service_role;

GRANT EXECUTE ON FUNCTION public.upsert_service_template(UUID, TEXT, TEXT, TEXT, TEXT, TEXT, INT, BIGINT, JSONB, JSONB, JSONB, JSONB, BOOLEAN, INT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.toggle_service_template_active(UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_inspection_checklist_schema(UUID, JSONB, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_qc_checklist_item(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_service_order_intake(UUID, UUID, INT, TEXT, public.intake_type, UUID, TEXT, TEXT, TEXT, UUID, UUID, TEXT, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_additional_inspection(UUID, UUID, TEXT, UUID, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.assign_inspection_mechanic(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_inspection(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_inspection(UUID, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.publish_estimate_to_customer(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.authorize_estimate_items(UUID, UUID[], UUID[], TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.dispatch_order_operations(UUID, JSONB, UUID, INT, UUID[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_task_operation(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.pause_task_operation(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resume_task_operation(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_task_operation(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_task_assistance(UUID, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_task_assistance(UUID, public.assistance_status, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.report_additional_finding(UUID, UUID, TEXT, TEXT, public.severity_level) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_additional_finding_status(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_part_for_task(UUID, UUID, INT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.fulfill_part_request(UUID, INT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_part_request(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.consume_and_return_parts(UUID, UUID, INT, INT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.adjust_stock(UUID, INT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_order_for_qc(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_qc_result(UUID, public.qc_status, TEXT, TEXT, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.return_to_repair_from_qc(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.generate_service_order_invoice(UUID, NUMERIC, BIGINT, BIGINT, BIGINT, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_invoice_payment(UUID, BIGINT, public.payment_method, TEXT, BIGINT, BIGINT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_invoice_refund(UUID, BIGINT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mark_mechanic_earning_paid(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_vehicle_handover(UUID, UUID, JSONB, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.process_due_reminders() TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_maintenance_reminder(UUID, UUID, public.reminder_type, TEXT, DATE, INTEGER, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_customer_service_tracking(UUID, UUID) TO authenticated;
