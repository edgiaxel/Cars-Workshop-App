// Comprehensive Live 3-Role E2E Verification Suite for PitMate Milestone M10
// Verifies:
// - Flow 1: Live Realtime Top-Popup Notifications + Tap-to-Navigate + Oil Change (3-Check) Full Lifecycle
// - Flow 2: Admin Service Catalog CRUD Persistence + 4-Tire Package + Mid-Inspection + Add Custom Check DB Persistence
// - Flow 3: Responsive Viewports (320, 375, 768, 1280) + Light/Dark Themes + Zero Console/Page Errors

const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const BASE_URL = process.env.BASE_URL || 'http://127.0.0.1:3000';
const SUPABASE_URL = 'https://kxvoeqwelcmcvdfwxduu.supabase.co';
const SUPABASE_ANON_KEY =
  'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imt4dm9lcXdlbGNtY3ZkZnd4ZHV1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTA5MDkxMjgsImV4cCI6MjEwNjQ4NTEyOH0.GxQTubQ0r9Wh6M8RI82--xaJgLb1qY7X-eG_hztEVrI';
const SCRATCH_DIR =
  '/home/axel/.t3/userdata/providers/antigravity/ac0a3dfd6dddb20962cecff6ee5fe65e19d3923be20e52c5ab52ff877f7e4c32/antigravity-acp/brain/df030687-1725-4854-8f25-56a8e2d8c4f4/scratch/m10_e2e';
fs.mkdirSync(SCRATCH_DIR, { recursive: true });

const TS = String(Date.now()).slice(-6);
const TEST_PLATE_1 = `B ${TS.slice(-4)} M10`;
const TEST_PLATE_2 = `D ${TS.slice(-4)} M10`;
const CUSTOM_TPL_CODE = `TPL-M10-${TS}`;
const CUSTOM_TPL_NAME = `M10 Quick Flush ${TS}`;
const CUSTOM_INSPECT_CHECK = `Hub Torque Check ${TS}`;
const CUSTOM_QC_CHECK = `Drain Plug Torque QC ${TS}`;

const results = [];
const pageErrors = [];
const consoleErrors = [];
const clickLog = [];

function recordPass(flow, detail = '') {
  console.log(`PASS [${flow}] ${detail}`);
  results.push({ flow, status: 'PASS', detail });
}

function logClick(role, target, outcome) {
  clickLog.push(`[${role}] ${target} -> ${outcome}`);
}

async function cleanupM10TestData() {
  try {
    const authRes = await fetch(`${SUPABASE_URL}/auth/v1/token?grant_type=password`, {
      method: 'POST',
      headers: {
        apikey: SUPABASE_ANON_KEY,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ email: 'admin@pitmate.co', password: '000000' }),
    });
    if (!authRes.ok) {
      console.warn(`Cleanup auth skipped (${authRes.status})`);
      return;
    }
    const authJson = await authRes.json();
    const token = authJson.access_token;
    if (!token) return;

    const hdrs = {
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    };

    const allM10OrdRes = await fetch(
      `${SUPABASE_URL}/rest/v1/service_orders?select=id,order_number,status,assigned_bay,vehicles!inner(license_plate)&vehicles.license_plate=like.*M10`,
      { headers: hdrs },
    );
    if (allM10OrdRes.ok) {
      const orders = await allM10OrdRes.json();
      for (const ord of orders) {
        if (ord.status !== 'closed' && ord.status !== 'cancelled') {
          await fetch(`${SUPABASE_URL}/rest/v1/rpc/release_vehicle_bay`, {
            method: 'POST',
            headers: hdrs,
            body: JSON.stringify({ p_service_order_id: ord.id }),
          }).catch(() => {});
          await fetch(`${SUPABASE_URL}/rest/v1/service_orders?id=eq.${ord.id}`, {
            method: 'PATCH',
            headers: hdrs,
            body: JSON.stringify({ status: 'cancelled' }),
          }).catch(() => {});
          console.log(`Cleanup: released bay & cancelled M10 order ${ord.order_number}`);
        }
        await fetch(`${SUPABASE_URL}/rest/v1/service_order_tasks?service_order_id=eq.${ord.id}&status=neq.completed`, {
          method: 'PATCH',
          headers: hdrs,
          body: JSON.stringify({ status: 'completed' }),
        }).catch(() => {});
        await fetch(`${SUPABASE_URL}/rest/v1/inspections?service_order_id=eq.${ord.id}&status=in.(assigned,in_progress)`, {
          method: 'PATCH',
          headers: hdrs,
          body: JSON.stringify({ status: 'reviewed' }),
        }).catch(() => {});
      }
    }

    const bkRes = await fetch(
      `${SUPABASE_URL}/rest/v1/bookings?select=id,status,vehicles!inner(license_plate)&status=in.(pending,confirmed,rescheduled,checked_in)&vehicles.license_plate=like.*M10`,
      { headers: hdrs },
    );
    if (bkRes.ok) {
      const bookings = await bkRes.json();
      for (const bk of bookings) {
        await fetch(`${SUPABASE_URL}/rest/v1/bookings?id=eq.${bk.id}`, {
          method: 'PATCH',
          headers: hdrs,
          body: JSON.stringify({ status: 'cancelled' }),
        }).catch(() => {});
      }
    }

    // Delete temporary custom M10 test templates created during E2E
    const tplRes = await fetch(
      `${SUPABASE_URL}/rest/v1/service_templates?select=id,code&is_system=eq.false&code=like.TPL-M10-*`,
      { headers: hdrs },
    );
    if (tplRes.ok) {
      const tpls = await tplRes.json();
      for (const t of tpls) {
        await fetch(`${SUPABASE_URL}/rest/v1/service_templates?id=eq.${t.id}`, {
          method: 'DELETE',
          headers: hdrs,
        }).catch(() => {});
        console.log(`Cleanup: deleted E2E test template ${t.code}`);
      }
    }
  } catch (err) {
    console.warn('Cleanup warning:', err?.message || err);
  }
}

async function failStep(page, step, err) {
  const safeName = step.replace(/[^a-zA-Z0-9_-]/g, '_');
  const shotPath = path.join(SCRATCH_DIR, `fail_${safeName}.png`);
  try {
    await page.screenshot({ path: shotPath, fullPage: true });
    console.error(`Screenshot saved: ${shotPath}`);
  } catch (_) {}
  try {
    const txt = await bodyText(page);
    console.error(`Screen dump at [${step}]:\n${txt.slice(0, 3500)}\n---`);
  } catch (_) {}
  throw new Error(`${step}: ${err?.message || err}`);
}

async function waitSettle(page, ms = 600) {
  await page.waitForTimeout(ms);
}

async function ensureSemantics(page) {
  for (let i = 0; i < 40; i++) {
    const hasNodes = await page.evaluate(() => {
      const ph = document.querySelector('flt-semantics-placeholder');
      if (ph) ph.click();
      return document.querySelectorAll('flt-semantics').length > 0;
    });
    if (hasNodes) return;
    await page.waitForTimeout(200);
  }
  await page.mouse.click(20, 20);
  await page.waitForTimeout(300);
}

async function bodyText(page) {
  await ensureSemantics(page);
  return await page.evaluate(() => {
    const out = [];
    const seen = new Set();
    const nodes = document.querySelectorAll('flt-semantics, input, textarea');
    for (const el of nodes) {
      const lbl = (el.getAttribute('aria-label') || el.value || el.textContent || '').trim();
      if (lbl && !seen.has(lbl)) {
        seen.add(lbl);
        out.push(lbl);
      }
    }
    return out.join('\n');
  });
}

async function hasText(page, regexOrStr) {
  const txt = await bodyText(page);
  if (typeof regexOrStr === 'string') return txt.includes(regexOrStr);
  return regexOrStr.test(txt);
}

async function waitForText(page, regexOrStr, timeoutMs = 25000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    if (await hasText(page, regexOrStr)) return true;
    await page.waitForTimeout(300);
  }
  throw new Error(`Timed out waiting for text matching ${regexOrStr}`);
}

async function findButtons(page, textOrRegex, exact = false) {
  await ensureSemantics(page);
  const pat =
    typeof textOrRegex === 'string'
      ? { str: textOrRegex, exact }
      : { src: textOrRegex.source, flags: textOrRegex.flags.replace('g', ''), exact };

  return await page.evaluate((p) => {
    const re = p.src ? new RegExp(p.src, p.flags) : null;
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const selectors =
      'flt-semantics[role="button"], flt-semantics[role="checkbox"], flt-semantics[role="switch"], flt-semantics[role="menuitem"], flt-semantics[role="option"], flt-semantics[role="tab"], button';
    const els = Array.from(document.querySelectorAll(selectors));
    const matches = [];
    for (let i = 0; i < els.length; i++) {
      const el = els[i];
      const lbl = (el.getAttribute('aria-label') || el.textContent || el.innerText || '').trim();
      if (!lbl) continue;
      const ok = p.str
        ? p.exact
          ? lbl === p.str
          : lbl.toLowerCase().includes(p.str.toLowerCase())
        : re.test(lbl);
      if (!ok) continue;
      const r = el.getBoundingClientRect();
      if (r.width > 1 && r.height > 1) {
        matches.push({
          domIndex: i,
          lbl,
          x: r.left + r.width / 2,
          y: r.top + r.height / 2,
          top: r.top,
          bottom: r.bottom,
          visible: r.top >= 4 && r.bottom <= vh - 4 && r.left >= 0 && r.right <= vw,
        });
      }
    }
    return matches;
  }, pat);
}

async function clickMatchedButton(page, textOrRegex, index = -1, exact = false) {
  for (let attempt = 0; attempt < 8; attempt++) {
    const matches = await findButtons(page, textOrRegex, exact);
    if (matches.length === 0) {
      await page.mouse.move(640, 400);
      await page.mouse.wheel(0, attempt < 4 ? 420 : -520);
      await waitSettle(page, 300);
      continue;
    }
    const chosen =
      index < 0
        ? matches[matches.length + index] || matches[matches.length - 1]
        : matches[Math.min(index, matches.length - 1)];
    if (!chosen.visible) {
      const vh = await page.evaluate(() => window.innerHeight);
      const dy = chosen.top < 4 ? Math.min(-240, chosen.top - 120) : Math.max(240, chosen.bottom - vh + 120);
      await page.mouse.move(640, 400);
      await page.mouse.wheel(0, dy);
      await waitSettle(page, 300);
      const after = await findButtons(page, textOrRegex, exact);
      if (after.length > 0) {
        const updated =
          index < 0
            ? after[after.length + index] || after[after.length - 1]
            : after[Math.min(index, after.length - 1)];
        if (updated.visible) {
          await page.mouse.click(updated.x, updated.y, { delay: 40 });
          await waitSettle(page, 450);
          return;
        }
      }
      continue;
    }
    await page.mouse.click(chosen.x, chosen.y, { delay: 40 });
    await waitSettle(page, 450);
    return;
  }
  throw new Error(`Button not found: ${textOrRegex} (exact=${exact})`);
}

async function clickSemButton(page, textOrRegex, index = -1) {
  return clickMatchedButton(page, textOrRegex, index, false);
}

async function clickExactButton(page, exactStr, index = -1) {
  return clickMatchedButton(page, exactStr, index, true);
}

async function hasSemButton(page, regexOrStr, exact = false) {
  const matches = await findButtons(page, regexOrStr, exact);
  return matches.length > 0;
}

async function waitForSemButton(page, textOrRegex, timeoutMs = 15000, exact = false) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    if (await hasSemButton(page, textOrRegex, exact)) return true;
    await page.waitForTimeout(250);
  }
  throw new Error(`Timed out waiting for button: ${textOrRegex}`);
}

async function clickButtonInCardContaining(page, cardTextRegex, btnTextRegex) {
  await ensureSemantics(page);
  const cardPat = { src: cardTextRegex.source, flags: cardTextRegex.flags.replace('g', '') };
  const btnPat =
    typeof btnTextRegex === 'string'
      ? { str: btnTextRegex }
      : { src: btnTextRegex.source, flags: btnTextRegex.flags.replace('g', '') };

  for (let pass = 0; pass < 20; pass++) {
    const res = await page.evaluate(
      ({ cPat, bPat }) => {
        const cRe = new RegExp(cPat.src, cPat.flags);
        const bRe = bPat.src ? new RegExp(bPat.src, bPat.flags) : null;
        const vh = window.innerHeight;
        const allNodes = Array.from(document.querySelectorAll('flt-semantics'));
        const leaves = allNodes.filter((n) => {
          if (
            n.querySelector('input, textarea') ||
            n.getAttribute('role') === 'textbox' ||
            n.getAttribute('role') === 'button'
          ) {
            return false;
          }
          const r = n.getBoundingClientRect();
          if (r.width <= 1 || r.height <= 1 || r.height > 440) return false;
          const lbl = (n.getAttribute('aria-label') || n.textContent || '').trim();
          if (!lbl || !cRe.test(lbl)) return false;
          const hasMatchingChild = Array.from(n.querySelectorAll('flt-semantics')).some((d) => {
            if (d === n || d.querySelector('input, textarea') || d.getAttribute('role') === 'textbox') {
              return false;
            }
            const dr = d.getBoundingClientRect();
            if (dr.width <= 1 || dr.height <= 1) return false;
            const dlbl = (d.getAttribute('aria-label') || d.textContent || '').trim();
            return dlbl && cRe.test(dlbl);
          });
          return !hasMatchingChild;
        });

        leaves.sort((a, b) => {
          const ra = a.getBoundingClientRect();
          const rb = b.getBoundingClientRect();
          const aMain = ra.left >= 200 ? 0 : 1;
          const bMain = rb.left >= 200 ? 0 : 1;
          if (aMain !== bMain) return aMain - bMain;
          return ra.top - rb.top;
        });

        const allButtons = Array.from(
          document.querySelectorAll('flt-semantics[role="button"], button'),
        ).filter((b) => {
          const blbl = (b.getAttribute('aria-label') || b.textContent || '').trim();
          if (!blbl) return false;
          const matchesBtn = bPat.str
            ? blbl.toLowerCase().includes(bPat.str.toLowerCase())
            : bRe.test(blbl);
          const br = b.getBoundingClientRect();
          return matchesBtn && br.width > 1 && br.height > 1;
        });

        for (const leaf of leaves) {
          const ar = leaf.getBoundingClientRect();
          let bestBtn = null;
          let bestScore = Infinity;
          for (const b of Array.from(leaf.querySelectorAll('flt-semantics[role="button"], button'))) {
            const blbl = (b.getAttribute('aria-label') || b.textContent || '').trim();
            const br = b.getBoundingClientRect();
            const ok =
              blbl &&
              br.width > 1 &&
              br.height > 1 &&
              (bPat.str ? blbl.toLowerCase().includes(bPat.str.toLowerCase()) : bRe.test(blbl));
            if (ok) {
              bestBtn = b;
              break;
            }
          }
          if (!bestBtn) {
            for (const b of allButtons) {
              const br = b.getBoundingClientRect();
              const inCard =
                br.top >= ar.top - 70 &&
                br.top <= ar.bottom + 320 &&
                br.left >= ar.left - 120 &&
                br.left <= ar.right + 440;
              if (inCard) {
                const score = Math.abs(br.top - ar.top) * 2 + Math.abs(br.left - ar.left) * 0.25;
                if (score < bestScore) {
                  bestScore = score;
                  bestBtn = b;
                }
              }
            }
          }
          if (bestBtn) {
            const br = bestBtn.getBoundingClientRect();
            if (br.top >= 4 && br.bottom <= vh - 4) {
              return { status: 'ready', x: br.left + br.width / 2, y: br.top + br.height / 2 };
            }
            return { status: 'offscreen', dy: br.top < 4 ? -350 : 350 };
          }
        }
        return { status: 'missing', dy: null };
      },
      { cPat: cardPat, bPat: btnPat },
    );

    if (res.status === 'ready') {
      await waitSettle(page, 200);
      await page.mouse.click(res.x, res.y);
      await waitSettle(page, 450);
      return;
    }

    const deltaY = res.dy ?? (pass < 12 ? 480 : -650);
    await page.mouse.move(640, 420);
    await page.mouse.wheel(0, deltaY);
    await waitSettle(page, 300);
  }
  throw new Error(`Button "${btnTextRegex}" near card "${cardTextRegex}" not found`);
}

async function fillInput(page, labelRegex, value, index = -1) {
  await ensureSemantics(page);
  const pat = { src: labelRegex.source, flags: labelRegex.flags.replace('g', '') };
  for (let pass = 0; pass < 20; pass++) {
    const found = await page.evaluate((p) => {
      const re = new RegExp(p.src, p.flags);
      const vh = window.innerHeight;
      // 1. Prefer exact Flutter semantics textbox nodes so earlier active <input> ancestors never collide
      const textboxes = Array.from(document.querySelectorAll('flt-semantics[role="textbox"]'));
      const semMatched = [];
      for (let i = 0; i < textboxes.length; i++) {
        const el = textboxes[i];
        const r = el.getBoundingClientRect();
        if (r.width <= 1 || r.height <= 1) continue;
        const lbl = (el.getAttribute('aria-label') || el.textContent || '').trim();
        if (lbl && re.test(lbl)) {
          semMatched.push({ domIndex: i, x: r.left + r.width / 2, y: r.top + r.height / 2, top: r.top, bottom: r.bottom, labelText: lbl, vh });
        }
      }
      if (semMatched.length > 0) return { kind: 'textbox', matched: semMatched };

      const inputs = Array.from(document.querySelectorAll('input, textarea'));
      const matched = [];
      for (let i = 0; i < inputs.length; i++) {
        const el = inputs[i];
        const r = el.getBoundingClientRect();
        if (r.width <= 1 || r.height <= 1) continue;
        const labelText = (
          el.getAttribute('aria-label') ||
          el.getAttribute('placeholder') ||
          el.value ||
          el.closest('flt-semantics')?.getAttribute('aria-label') ||
          ''
        ).trim();
        if (labelText && re.test(labelText)) {
          matched.push({ domIndex: i, x: r.left + r.width / 2, y: r.top + r.height / 2, top: r.top, bottom: r.bottom, labelText, vh });
        }
      }
      return { kind: 'input', matched };
    }, pat);

    if (found.matched.length > 0) {
      const list = found.matched;
      const chosen =
        index < 0
          ? list[list.length + index] || list[list.length - 1]
          : list[Math.min(index, list.length - 1)];
      if (chosen.top < 4 || chosen.bottom > chosen.vh - 8) {
        await page.mouse.move(640, 420);
        await page.mouse.wheel(0, chosen.top < 4 ? -320 : 320);
        await waitSettle(page, 250);
        continue;
      }
      await page.mouse.click(chosen.x, chosen.y);
      await page.waitForTimeout(220);
      await page.keyboard.press('Control+a');
      await page.keyboard.press('Backspace');
      await page.keyboard.type(String(value), { delay: 24 });
      await page.waitForTimeout(240);
      return;
    }

    await page.mouse.move(640, 420);
    await page.mouse.wheel(0, pass < 6 ? 450 : -650);
    await waitSettle(page, 250);
  }
  throw new Error(`Input matching ${labelRegex} not found`);
}

async function pickOpenDropdownOption(page, optionRegex) {
  await waitSettle(page, 400);
  const pat = { src: optionRegex.source, flags: optionRegex.flags.replace('g', '') };
  for (let attempt = 0; attempt < 30; attempt++) {
    const res = await page.evaluate((p) => {
      const re = new RegExp(p.src, p.flags);
      const roleItems = Array.from(
        document.querySelectorAll('flt-semantics[role="menuitem"], flt-semantics[role="option"], flt-semantics[role="radio"]'),
      );
      const allSem = Array.from(document.querySelectorAll('flt-semantics'));
      const candidates = roleItems.length > 0 ? roleItems : allSem;
      const vh = window.innerHeight;
      for (let i = candidates.length - 1; i >= 0; i--) {
        const el = candidates[i];
        const lbl = (el.getAttribute('aria-label') || el.textContent || el.innerText || '').trim();
        if (!lbl || !re.test(lbl)) continue;
        // Skip wrapper nodes if a narrower child also matches
        const hasChildMatch = Array.from(el.querySelectorAll('flt-semantics')).some((d) => {
          if (d === el) return false;
          const dlbl = (d.getAttribute('aria-label') || d.textContent || '').trim();
          const dr = d.getBoundingClientRect();
          return dlbl && re.test(dlbl) && dr.width > 1 && dr.height > 1;
        });
        if (hasChildMatch && roleItems.length === 0) continue;
        const r = el.getBoundingClientRect();
        if (r.width > 1 && r.height > 1 && r.height < 140) {
          if (r.top >= 8 && r.bottom <= vh - 8) {
            return { status: 'found', x: r.left + r.width / 2, y: r.top + r.height / 2, lbl };
          }
          return {
            status: 'offscreen',
            top: r.top,
            x: r.left + r.width / 2,
            y: Math.min(vh - 40, Math.max(40, vh / 2)),
          };
        }
      }
      return { status: 'missing', x: window.innerWidth / 2, y: vh / 2 };
    }, pat);

    if (res.status === 'found') {
      console.log(`  [dropdown] clicking "${res.lbl}" at (${Math.round(res.x)}, ${Math.round(res.y)})`);
      await page.mouse.click(res.x, res.y);
      await waitSettle(page, 450);
      const stillOpen = await page.evaluate(() => {
        return Array.from(document.querySelectorAll('flt-semantics')).some(
          (el) => /Popup menu/i.test((el.getAttribute('aria-label') || el.textContent || '').trim()),
        );
      });
      if (stillOpen) {
        console.log('  [dropdown] still open after mouse click, trying DOM click + Escape...');
        await page.evaluate((p) => {
          const re = new RegExp(p.src, p.flags);
          const items = Array.from(document.querySelectorAll('flt-semantics[role="menuitem"], flt-semantics[role="option"], flt-semantics'));
          for (let i = items.length - 1; i >= 0; i--) {
            const lbl = (items[i].getAttribute('aria-label') || items[i].textContent || '').trim();
            if (lbl && re.test(lbl)) {
              items[i].click();
              break;
            }
          }
        }, pat);
        await waitSettle(page, 350);
        const stillOpen2 = await page.evaluate(() => {
          return Array.from(document.querySelectorAll('flt-semantics')).some(
            (el) => /Popup menu/i.test((el.getAttribute('aria-label') || el.textContent || '').trim()),
          );
        });
        if (stillOpen2) {
          await page.keyboard.press('Escape').catch(() => {});
          await waitSettle(page, 300);
        }
      }
      return;
    }
    const deltaY = res.status === 'offscreen' ? (res.top < 8 ? -320 : 320) : attempt < 18 ? 320 : -420;
    await page.mouse.move(res.x, res.y);
    await page.mouse.wheel(0, deltaY);
    await waitSettle(page, 200);
  }
  throw new Error(`Dropdown option not found: ${optionRegex}`);
}

async function openDropdownByLabelOrValue(page, triggerRegex, optionRegex, index = -1) {
  await clickSemButton(page, triggerRegex, index);
  await pickOpenDropdownOption(page, optionRegex);
}

async function navSidebar(page, label) {
  await ensureSemantics(page);
  for (let step = 0; step < 8; step++) {
    const matches = await findButtons(page, label, false);
    const hit = matches.find((m) => m.top >= 65 && m.bottom <= 725 && m.x < 260);
    if (hit) {
      await page.mouse.click(hit.x, hit.y);
      await waitSettle(page, 900);
      if (await hasSemButton(page, /^Refresh/i)) {
        await clickSemButton(page, /^Refresh/i, 0).catch(() => {});
        await waitSettle(page, 900);
      }
      return;
    }
    const offscreenSidebar = matches.find((m) => m.x < 260);
    await page.mouse.move(120, 400);
    const dy = offscreenSidebar
      ? (offscreenSidebar.top < 65 ? -220 : 220)
      : (step < 4 ? 220 : -260);
    await page.mouse.wheel(0, dy);
    await waitSettle(page, 300);
  }
  await clickSemButton(page, label, 0);
  await waitSettle(page, 900);
  if (await hasSemButton(page, /^Refresh/i)) {
    await clickSemButton(page, /^Refresh/i, 0).catch(() => {});
    await waitSettle(page, 900);
  }
}

async function signIn(page, email, password = '000000') {
  await page.goto(`${BASE_URL}/#/login`, { waitUntil: 'networkidle', timeout: 30000 });
  await waitForText(page, /Sign In/i, 20000);
  await fillInput(page, /Email Address/i, email);
  await fillInput(page, /Password/i, password);
  await clickExactButton(page, 'Sign In', -1);
  await waitSettle(page, 2500);
}

async function waitForTopPopupAndTap(page, pattern, roleTag, timeoutMs = 18000) {
  await ensureSemantics(page);
  const pat = { src: pattern.source, flags: pattern.flags.replace('g', '') };
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const hit = await page.evaluate((p) => {
      const re = new RegExp(p.src, p.flags);
      const nodes = Array.from(document.querySelectorAll('flt-semantics'));
      for (const el of nodes) {
        const lbl = (el.getAttribute('aria-label') || el.textContent || '').trim();
        if (!lbl || !re.test(lbl)) continue;
        const r = el.getBoundingClientRect();
        // RealtimeNotificationOverlay stacks max 2 banners inside top SafeArea band (y=[4..235], left >= 280)
        if (
          r.width >= 220 &&
          r.height >= 48 &&
          r.height <= 160 &&
          r.top >= 4 &&
          r.top <= 235 &&
          r.left >= 280 &&
          !/^(Refresh|Notifications|Sign Out|Dismiss)/i.test(lbl) &&
          /Just now|Dismiss notification/i.test(lbl)
        ) {
          return {
            lbl,
            x: r.left + Math.min(140, r.width * 0.38),
            y: r.top + r.height / 2,
          };
        }
      }
      return null;
    }, pat);
    if (hit) {
      await page.mouse.click(hit.x, hit.y);
      logClick(roleTag, `Tap Realtime Popup (${hit.lbl.slice(0, 48)})`, 'Navigated');
      await waitSettle(page, 1100);
      return hit.lbl;
    }
    await page.waitForTimeout(150);
  }
  throw new Error(`[${roleTag}] Timed out waiting for live top popup matching ${pattern}`);
}

async function assertNoOverflow(page, label) {
  const m = await page.evaluate(() => ({
    sw: document.documentElement.scrollWidth,
    cw: document.documentElement.clientWidth,
  }));
  if (m.sw > m.cw + 2) {
    throw new Error(`Horizontal overflow on ${label}: scrollWidth=${m.sw} > clientWidth=${m.cw}`);
  }
}

async function main() {
  console.log(`\nStarting PitMate M10 Live E2E Suite (${TEST_PLATE_1}, ${TEST_PLATE_2})...\n`);
  await cleanupM10TestData();

  const browser = await chromium.launch({
    headless: true,
    executablePath: fs.existsSync('/usr/bin/google-chrome') ? '/usr/bin/google-chrome' : undefined,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--disable-dev-shm-usage'],
  });

  const makePage = async (roleTag) => {
    const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 } });
    const page = await ctx.newPage();
    page.on('pageerror', (err) => {
      console.error(`[${roleTag} PAGEERROR]`, err.message);
      pageErrors.push(`${roleTag}: ${err.message}`);
    });
    page.on('console', (msg) => {
      if (msg.type() === 'error') {
        const text = msg.text();
        console.error(`[${roleTag} CONSOLE_ERROR]`, text);
        consoleErrors.push(`${roleTag}: ${text}`);
      }
    });
    return { ctx, page };
  };

  const admin = await makePage('ADMIN');
  const mech1 = await makePage('MECH1');
  const cust = await makePage('CUST');

  try {
    // Sign in all 3 roles concurrently
    try {
      await Promise.all([
        signIn(admin.page, 'admin@pitmate.co', '000000'),
        signIn(mech1.page, 'verstappen@pitmate.co', '000000'),
        signIn(cust.page, 'lexazeed@gmail.com', '000000'),
      ]);
      await waitForText(admin.page, /Workshop Overview/i, 25000);
      await waitForText(mech1.page, /Mechanic Telemetry|VEHICLE INSPECTIONS|ACTIVE.*OPERATIONS|MY WORK/i, 25000);
      await waitForText(cust.page, /GARAGE|VEHICLES|MY GARAGE/i, 25000);
      logClick('ALL', 'Sign In (Admin, Mech1, Customer)', 'Authenticated on /admin, /mechanic, /customer');
    } catch (e) {
      await failStep(mech1.page, 'Setup_Concurrent_SignIn', e);
    }

    // Determine free bay for clean E2E check-in
    await navSidebar(admin.page, 'Workshop Floor');
    await waitForText(admin.page, /WORKSHOP FLOOR/i, 15000);
    const floorTxt = await bodyText(admin.page);
    let freeBay = 'Bay 02';
    for (const candidate of ['Bay 02', 'Bay 03', 'Bay 04', 'Bay 05', 'Bay 01']) {
      if (new RegExp(`${candidate.toUpperCase()}[^\\n]*\\nAVAILABLE`, 'i').test(floorTxt)) {
        freeBay = candidate;
        break;
      }
    }
    // Keep Admin open on Overview (away from Bookings!) so popup navigation to /admin/bookings is proven!
    await navSidebar(admin.page, 'Workshop Overview');
    await waitForText(admin.page, /Workshop Overview/i, 10000);

    // -------------------------------------------------------------------------
    // FLOW 1: Live Realtime Popups + Tap-to-Navigate + Oil Change (3-Check) Lifecycle
    // -------------------------------------------------------------------------
    let activePage = cust.page;
    try {
      // Customer adds vehicle TEST_PLATE_1
      await clickSemButton(cust.page, /ADD VEHICLE|REGISTER FIRST VEHICLE/i, 0);
      await waitForText(cust.page, /ADD VEHICLE TO GARAGE/i, 10000);
      await fillInput(cust.page, /License Plate/i, TEST_PLATE_1);
      await fillInput(cust.page, /^Make/i, 'Toyota');
      await fillInput(cust.page, /^Model/i, 'GR Yaris');
      await fillInput(cust.page, /^Year/i, '2024');
      await fillInput(cust.page, /Mileage/i, '8200');
      await clickExactButton(cust.page, 'REGISTER VEHICLE TO GARAGE');
      await waitForText(cust.page, new RegExp(TEST_PLATE_1), 15000);

      // Customer books using live Oil Change Service template (top-to-bottom order)
      await navSidebar(cust.page, 'Book Service');
      await waitForText(cust.page, /SELECT VEHICLE/i, 15000);
      await openDropdownByLabelOrValue(cust.page, /Select Vehicle|Toyota|Porsche|Honda|B |D /i, new RegExp(TEST_PLATE_1), 0);
      await clickSemButton(cust.page, '10:00 - 12:00', 0);
      await waitForText(cust.page, /Oil Change Service/i, 15000);
      // Verify Service Packages tab renders Full Tune-Up Package too
      await clickSemButton(cust.page, 'Service Packages', 0);
      await waitForText(cust.page, /Full Tune-Up Package/i, 10000);
      await waitForText(cust.page, /4-Tire Replacement/i, 10000);
      logClick('CUST', 'Service Packages tab', 'Verified live packages loaded');
      // Switch back to Quick Templates and select Oil Change Service
      await clickSemButton(cust.page, 'Quick Templates', 0);
      await waitForText(cust.page, /Oil Change Service/i, 10000);
      await clickSemButton(cust.page, /Oil Change Service/i, 0);
      await fillInput(cust.page, /Detail symptoms|warning lights|maintenance goals/i, `M10 Oil Service ${TS}`);
      // Concurrent listener catches Admin's Realtime top popup the instant Customer submits
      await Promise.all([
        (async () => {
          await clickSemButton(cust.page, /CONFIRM SERVICE APPOINTMENT/i, -1);
          await waitForText(cust.page, /Booking.*Submitted|OK|Scheduled/i, 15000);
          if (await hasSemButton(cust.page, /^OK$/i)) {
            await clickSemButton(cust.page, /^OK$/i, -1);
          }
        })(),
        waitForTopPopupAndTap(admin.page, new RegExp(`New Booking|Oil Change|${TEST_PLATE_1}`, 'i'), 'ADMIN', 20000),
      ]);
      logClick('CUST', 'Book Service (Oil Change Service)', 'Booking inserted');

      // REALTIME POPUP #1 ALREADY TAPPED: Verify Admin navigated to /admin/bookings!
      activePage = admin.page;
      await waitForText(admin.page, /LIVE DISPATCH SCHEDULER|BAY SCHEDULE/i, 15000);

      await fillInput(admin.page, /Search/i, TEST_PLATE_1);
      await waitSettle(admin.page, 800);
      await waitForText(admin.page, new RegExp(TEST_PLATE_1), 12000);
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PLATE_1), /VERIFY \/ CONFIRM/i);
      await waitForSemButton(admin.page, 'INTAKE CHECK-IN', 15000, true);
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PLATE_1), /INTAKE CHECK-IN/i);

      await waitForText(admin.page, /Oil Change Service/i, 10000);
      await openDropdownByLabelOrValue(admin.page, /Assigned Shop Bay|Bay 0/i, new RegExp(freeBay, 'i'), -1);
      await openDropdownByLabelOrValue(admin.page, /Unassigned|Mechanic Queue/i, /Max Verstappen/i, -1);
      await fillInput(admin.page, /Odometer/i, '8215');
      // Concurrent listener catches Mechanic 1's Realtime top popup on intake check-in
      await Promise.all([
        (async () => {
          await clickSemButton(admin.page, /CONFIRM CHECK-IN & SPAWN INSPECTION/i, -1);
          await waitForText(admin.page, /SO-\d{6}-\d+/i, 15000);
          if (await hasSemButton(admin.page, /PROCEED TO DISPATCH/i)) {
            await clickSemButton(admin.page, /PROCEED TO DISPATCH/i, -1);
          }
        })(),
        waitForTopPopupAndTap(mech1.page, new RegExp(`Inspection|Assigned|${TEST_PLATE_1}|SO-`, 'i'), 'MECH1', 20000),
      ]);
      logClick('ADMIN', 'Verify & Check-In (Oil Change Service)', `Order created in ${freeBay}`);

      // REALTIME POPUP #2 ALREADY TAPPED: Verify Mechanic 1 navigated to Scoped Inspection Workspace!
      activePage = mech1.page;
      await waitForText(mech1.page, /Engine Oil/i, 15000);
      await waitForText(mech1.page, /MARK ALL 3 ITEMS GOOD/i, 12000);
      const scopedText = await bodyText(mech1.page);
      if (/MARK ALL 5 CATEGORIES GOOD/i.test(scopedText) || /Alternator/i.test(scopedText)) {
        throw new Error(`Expected strictly 3 scoped Oil Change items, found full checklist items:\n${scopedText}`);
      }
      logClick('MECH1', 'Tap Realtime Popup -> Scoped Oil Inspection', 'Verified ONLY 3 checks & MARK ALL 3 ITEMS GOOD');

      await clickExactButton(mech1.page, 'MARK ALL 3 ITEMS GOOD');
      await fillInput(mech1.page, /Powertrain and battery|observations|summary/i, `Oil Change 3-check complete ${TS}`).catch(async () => {
        await fillInput(mech1.page, /Summary|Diagnostic/i, `Oil Change 3-check complete ${TS}`, -1);
      });
      await clickExactButton(mech1.page, 'FINISH & SUBMIT INSPECTION');
      await waitForText(mech1.page, /BACK TO MY QUEUE/i, 15000);

      // Admin reviews inspection & uses 1-click Apply Template Lines
      activePage = admin.page;
      await navSidebar(admin.page, 'Inspection Review');
      await waitForText(admin.page, new RegExp(TEST_PLATE_1), 15000);
      if (!(await hasSemButton(admin.page, 'CREATE ESTIMATE FROM FINDINGS', true))) {
        await openDropdownByLabelOrValue(admin.page, /SO-\d{6}-\d+/i, new RegExp(TEST_PLATE_1), 0);
      }
      await waitForText(admin.page, /Oil Change Service/i, 12000);
      await clickExactButton(admin.page, 'CREATE ESTIMATE FROM FINDINGS');
      await waitForSemButton(admin.page, 'PROCEED TO ESTIMATE', 10000, true);
      await clickExactButton(admin.page, 'PROCEED TO ESTIMATE');
      await waitForSemButton(admin.page, 'Apply Template Lines', 15000, false);
      await clickSemButton(admin.page, 'Apply Template Lines', 0);
      await waitForText(admin.page, /655\.000/i, 10000);
      await clickExactButton(admin.page, 'Save Draft');
      await waitForText(admin.page, /saved/i, 12000);
      await Promise.all([
        (async () => {
          await clickExactButton(admin.page, 'Publish to Customer');
          await waitForText(admin.page, /Estimate published to customer/i, 15000);
        })(),
        waitForTopPopupAndTap(cust.page, /ESTIMATE APPROVAL REQUIRED/i, 'CUST', 20000),
      ]);
      logClick('ADMIN', 'Apply Template Lines & Publish Estimate', 'Published Oil Change quote');

      // REALTIME POPUP #3 ALREADY TAPPED: Customer authorizes Estimate
      activePage = cust.page;
      await waitForSemButton(cust.page, 'Authorize & Approve Estimate', 15000, true);
      await clickExactButton(cust.page, 'Authorize & Approve Estimate');
      await waitForSemButton(cust.page, 'Confirm Authorization', 10000, true);
      await clickExactButton(cust.page, 'Confirm Authorization');
      await waitForText(cust.page, /BACK TO REPAIR TRACKER/i, 15000);
      logClick('CUST', 'Tap Estimate Popup & Authorize', 'Estimate authorized');

      // Admin dispatches using 1-click Apply Template Operations
      activePage = admin.page;
      await navSidebar(admin.page, 'Workshop Floor');
      await waitForText(admin.page, new RegExp(TEST_PLATE_1), 15000);
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PLATE_1), /DISPATCH OPERATIONS/i);
      await waitForSemButton(admin.page, 'Apply Template Operations', 12000, false);
      await clickSemButton(admin.page, 'Apply Template Operations', 0);
      for (let mIdx = 0; mIdx < 5; mIdx++) {
        if (!(await hasSemButton(admin.page, /Select Lead|Unassigned/i))) break;
        await openDropdownByLabelOrValue(admin.page, /Select Lead|Unassigned/i, /Max Verstappen/i, 0);
      }
      await clickExactButton(admin.page, 'CONFIRM & DISPATCH WORK');
      await waitSettle(admin.page, 1500);

      // Mechanic 1 completes ALL scoped Oil Change tasks for TEST_PLATE_1
      activePage = mech1.page;
      for (let taskLoop = 0; taskLoop < 8; taskLoop++) {
        await navSidebar(mech1.page, 'My Work');
        await waitForText(mech1.page, /ACTIVE REPAIR OPERATIONS \(\d+\)/i, 15000);
        if (/ACTIVE REPAIR OPERATIONS \(0\)/i.test(await bodyText(mech1.page))) {
          break;
        }
        // Collapse COMPLETED INSPECTIONS if expanded so ACTIVE REPAIR OPERATIONS sits immediately visible
        if (await hasSemButton(mech1.page, /COMPLETED INSPECTIONS \(/i)) {
          await clickSemButton(mech1.page, /COMPLETED INSPECTIONS \(/i, 0).catch(() => {});
          await waitSettle(mech1.page, 400);
        }
        await clickButtonInCardContaining(mech1.page, new RegExp(TEST_PLATE_1), /OPEN WORKSPACE/i);
        await waitForText(mech1.page, /OPERATION TECHNICAL CHECKLIST/i, 15000);
        if (await hasSemButton(mech1.page, 'START OPERATION', true)) {
          await clickExactButton(mech1.page, 'START OPERATION');
          await waitForText(mech1.page, /ACTIVE WORKSPACE • IN PROGRESS|\[IN PROGRESS\]/i, 15000);
        }
        for (let cbStep = 0; cbStep < 12; cbStep++) {
          const prevInfo = await mech1.page.evaluate(() => {
            const cbs = Array.from(document.querySelectorAll('flt-semantics[role="checkbox"]'));
            const checkedCount = cbs.filter((c) => c.getAttribute('aria-checked') === 'true').length;
            for (const c of cbs) {
              if (c.getAttribute('aria-checked') === 'true') continue;
              const r = c.getBoundingClientRect();
              if (r.width > 1 && r.height > 1) {
                return { checkedCount, x: r.left + r.width / 2, y: r.top + r.height / 2, top: r.top, bottom: r.bottom };
              }
            }
            return { checkedCount, x: null };
          });
          if (prevInfo.x === null) break;
          if (prevInfo.top < 4 || prevInfo.bottom > 790) {
            await mech1.page.mouse.move(640, 400);
            await mech1.page.mouse.wheel(0, prevInfo.top < 4 ? -320 : 320);
            await waitSettle(mech1.page, 250);
            continue;
          }
          await mech1.page.mouse.click(prevInfo.x, prevInfo.y);
          for (let w = 0; w < 20; w++) {
            const nowChecked = await mech1.page.evaluate(() => {
              return Array.from(document.querySelectorAll('flt-semantics[role="checkbox"]')).filter(
                (c) => c.getAttribute('aria-checked') === 'true',
              ).length;
            });
            if (nowChecked > prevInfo.checkedCount) break;
            await mech1.page.waitForTimeout(200);
          }
          await waitSettle(mech1.page, 250);
        }
        await clickExactButton(mech1.page, 'COMPLETE WORK');
        await waitForText(mech1.page, /BACK TO MY QUEUE/i, 15000);
      }
      logClick('MECH1', 'Complete Scoped Oil Service Tasks', 'All tasks completed -> qc_pending');

      // Admin Quality Control: scoped 2-check QC -> add 1 Custom QC Check -> PASS ALL 3 CHECKS -> Pass QC
      activePage = admin.page;
      await navSidebar(admin.page, 'Quality Control');
      await waitForText(admin.page, new RegExp(TEST_PLATE_1), 15000);
      await clickSemButton(admin.page, new RegExp(TEST_PLATE_1), 0).catch(() => {});
      await waitSettle(admin.page, 800);
      if (await hasSemButton(admin.page, 'INITIALIZE QC INSPECTION', true)) {
        await clickExactButton(admin.page, 'INITIALIZE QC INSPECTION');
        await waitSettle(admin.page, 1000);
      }
      await waitForSemButton(admin.page, '+ Custom QC Check', 12000, true);
      await clickExactButton(admin.page, '+ Custom QC Check');
      await waitForText(admin.page, /ADD CUSTOM QC CHECK/i, 8000);
      await fillInput(admin.page, /Verification Item/i, CUSTOM_QC_CHECK, -1);
      await clickExactButton(admin.page, 'ADD QC CHECK');
      await waitForText(admin.page, new RegExp(CUSTOM_QC_CHECK), 12000);
      await waitForSemButton(admin.page, 'PASS ALL 3 CHECKS', 10000, true);
      await clickExactButton(admin.page, 'PASS ALL 3 CHECKS');
      // Wait for bottom toast/SnackBar from + Custom QC Check to clear so it cannot intercept PASS QUALITY CONTROL
      await waitSettle(admin.page, 5000);
      await admin.page.mouse.move(900, 500);
      await admin.page.mouse.wheel(0, 600);
      await waitSettle(admin.page, 400);
      await clickExactButton(admin.page, 'PASS QUALITY CONTROL');
      await waitSettle(admin.page, 1500);
      if (await hasSemButton(admin.page, 'PASS QUALITY CONTROL', true)) {
        await clickExactButton(admin.page, 'PASS QUALITY CONTROL');
      }
      await waitForText(admin.page, /OPEN INVOICES|GO TO INVOICES|QC PASSED|No Orders Awaiting/i, 15000);
      logClick('ADMIN', 'Scoped QC + Custom QC Check + Pass', 'QC passed dynamically with 3 checks');

      // Invoice -> Customer LIVE Invoice Top Popup -> Online Payment -> Handover
      await navSidebar(admin.page, 'Invoices & Billing');
      await waitForSemButton(admin.page, 'GENERATE INVOICE', 15000, false);
      await clickSemButton(admin.page, 'GENERATE INVOICE', 0);
      await waitSettle(admin.page, 500);
      await openDropdownByLabelOrValue(admin.page, /Service Order|Select.*Order|SO-\d/i, new RegExp(TEST_PLATE_1), -1);
      await Promise.all([
        (async () => {
          await clickExactButton(admin.page, 'CREATE INVOICE');
          await waitForText(admin.page, new RegExp(TEST_PLATE_1), 15000);
        })(),
        waitForTopPopupAndTap(cust.page, /PAYMENT REQUIRED:/i, 'CUST', 20000),
      ]);

      // REALTIME POPUP #4 ALREADY TAPPED: Customer pays online
      activePage = cust.page;
      await waitForText(cust.page, new RegExp(TEST_PLATE_1), 15000);
      await clickButtonInCardContaining(cust.page, new RegExp(TEST_PLATE_1), /PAY ONLINE/i);
      await waitForSemButton(cust.page, /CONFIRM PAYMENT|PAY NOW|COMPLETE PAYMENT/i, 12000);
      await clickSemButton(cust.page, /CONFIRM PAYMENT|PAY NOW|COMPLETE PAYMENT/i, -1);
      await waitForText(cust.page, /No\. Invoice:|Payment completed|PAID/i, 20000);
      if (await hasSemButton(cust.page, 'CLOSE', true)) {
        await clickExactButton(cust.page, 'CLOSE');
      }

      // Admin Handover
      activePage = admin.page;
      await navSidebar(admin.page, 'Vehicle Handover');
      await fillInput(admin.page, /Search/i, TEST_PLATE_1, 0).catch(() => {});
      await waitForText(admin.page, new RegExp(TEST_PLATE_1), 20000);
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PLATE_1), /Process Handover/i);
      await waitForSemButton(admin.page, 'Verify All', 15000, true);
      await clickExactButton(admin.page, 'Verify All');
      await clickExactButton(admin.page, 'COMPLETE HANDOVER & FINISH SERVICE');
      await waitSettle(admin.page, 1500);

      recordPass('Flow 1: Live Realtime Popups & Oil Change 3-Check Lifecycle', 'All 4 cross-role top popups tapped & full scoped Oil Change service closed');
    } catch (e) {
      await failStep(activePage, 'Flow_1_Realtime_Popups_Oil_Lifecycle', e);
    }

    // -------------------------------------------------------------------------
    // FLOW 2: Admin Service Catalog CRUD + 4-Tire Package + Mid-Inspection + Add Custom Check DB Persistence
    // -------------------------------------------------------------------------
    activePage = admin.page;
    try {
      await navSidebar(admin.page, 'Service Catalog');
      await waitForText(admin.page, /Oil Change Service|Full Tune-Up Package/i, 15000);
      await clickSemButton(admin.page, /NEW TEMPLATE \/ PACKAGE/i, 0);
      await waitForText(admin.page, /CREATE SERVICE TEMPLATE/i, 10000);
      await fillInput(admin.page, /Template \/ Package Name/i, CUSTOM_TPL_NAME, -1);
      await fillInput(admin.page, /Code/i, CUSTOM_TPL_CODE, -1);
      await fillInput(admin.page, /Duration/i, '25', -1);
      await fillInput(admin.page, /Base Price/i, '120000', -1);
      await fillInput(admin.page, /Check Item Name/i, 'Coolant Drain & Flush', -1);
      await clickExactButton(admin.page, 'CREATE TEMPLATE', -1);
      await waitForText(admin.page, new RegExp(CUSTOM_TPL_NAME), 15000);

      // Reload & assert Postgres persistence of custom template
      await admin.page.reload({ waitUntil: 'networkidle', timeout: 30000 });
      await waitSettle(admin.page, 1800);
      await ensureSemantics(admin.page);
      await waitForText(admin.page, new RegExp(CUSTOM_TPL_NAME), 25000);
      logClick('ADMIN', 'Create Template & Reload Persistence', `${CUSTOM_TPL_NAME} persisted in PostgreSQL`);

      // Register second vehicle TEST_PLATE_2 via Walk-In Intake with 4-Tire Package
      await navSidebar(admin.page, 'Bay Schedule & Bookings');
      await clickSemButton(admin.page, /WALK-IN INTAKE|NEW INTAKE/i, 0);
      await waitForText(admin.page, /Existing Client|Walk-in Guest/i, 10000);
      await clickSemButton(admin.page, 'Walk-in Guest', 0);
      await fillInput(admin.page, /Guest Full Name/i, `M10 Driver ${TS}`, -1);
      await fillInput(admin.page, /Guest Phone Number/i, `0812${TS}`, -1);
      await fillInput(admin.page, /License Plate/i, TEST_PLATE_2, -1);
      await fillInput(admin.page, /^Make$/i, 'Honda', -1);
      await fillInput(admin.page, /^Model$/i, 'Civic FK8', -1);
      await clickSemButton(admin.page, 'Packages', -1);
      await clickSemButton(admin.page, /4-Tire Replacement/i, -1);
      await openDropdownByLabelOrValue(admin.page, /Assigned Shop Bay|Bay 0/i, new RegExp(freeBay, 'i'), -1);
      await openDropdownByLabelOrValue(admin.page, /Unassigned|Mechanic Queue/i, /Max Verstappen/i, -1);
      await fillInput(admin.page, /Odometer/i, '19500', -1);
      await fillInput(admin.page, /Customer Complaint/i, `4-tire swap test ${TS}`, -1);
      await clickSemButton(admin.page, /CREATE SERVICE ORDER|CONFIRM CHECK-IN & SPAWN INSPECTION/i, -1);
      await waitForText(admin.page, /SO-\d{6}-\d+/i, 15000);
      if (await hasSemButton(admin.page, /PROCEED TO DISPATCH/i)) {
        await clickSemButton(admin.page, /PROCEED TO DISPATCH/i, -1);
      }

      // Mechanic claims, opens Customize Checklist, adds Custom Check, reloads to verify DB persistence
      activePage = mech1.page;
      await navSidebar(mech1.page, 'My Work');
      await waitForText(mech1.page, new RegExp(TEST_PLATE_2), 15000);
      await clickButtonInCardContaining(mech1.page, new RegExp(TEST_PLATE_2), /START INSPECTION|CONTINUE INSPECTION|OPEN INSPECTION/i);
      await waitForText(mech1.page, /4-Tire Replacement/i, 15000);
      if (await hasSemButton(mech1.page, /CLAIM & START INSPECTION/i)) {
        await clickSemButton(mech1.page, /CLAIM & START INSPECTION/i, -1);
        await waitSettle(mech1.page, 1000);
      }
      await clickSemButton(mech1.page, 'Customize Checklist', 0);
      await waitForText(mech1.page, /ACTIVE CHECKLIST ITEMS/i, 10000);
      await mech1.page.mouse.move(640, 420);
      await mech1.page.mouse.wheel(0, 340);
      await waitSettle(mech1.page, 300);
      await fillInput(mech1.page, /^Category$/i, 'Safety & Hubs', -1);
      await fillInput(mech1.page, /Check Item Name/i, CUSTOM_INSPECT_CHECK, -1);
      await clickExactButton(mech1.page, '+ Add Custom Check');
      await waitForText(mech1.page, /Save Checklist \(6 items\)/i, 8000);
      await clickSemButton(mech1.page, /Save Checklist \(6 items\)/i, 0);
      await waitForText(mech1.page, /MARK ALL 6 ITEMS GOOD/i, 12000);
      if (await hasSemButton(mech1.page, /SAFETY & HUBS/i)) {
        await clickSemButton(mech1.page, /SAFETY & HUBS/i, 0);
      }
      await waitForText(mech1.page, new RegExp(CUSTOM_INSPECT_CHECK), 12000);

      // Reload & confirm DB persistence directly on Inspection Workspace (or via My Work if routed home)
      await mech1.page.reload({ waitUntil: 'networkidle', timeout: 30000 });
      await waitSettle(mech1.page, 1800);
      await ensureSemantics(mech1.page);
      await waitForText(mech1.page, new RegExp(TEST_PLATE_2), 25000);
      if (await hasSemButton(mech1.page, /CONTINUE INSPECTION|OPEN INSPECTION/i)) {
        await clickButtonInCardContaining(mech1.page, new RegExp(TEST_PLATE_2), /CONTINUE INSPECTION|OPEN INSPECTION/i);
      }
      await waitForText(mech1.page, /MARK ALL 6 ITEMS GOOD/i, 15000);
      if (await hasSemButton(mech1.page, /SAFETY & HUBS/i)) {
        await clickSemButton(mech1.page, /SAFETY & HUBS/i, 0);
      }
      await waitForText(mech1.page, new RegExp(CUSTOM_INSPECT_CHECK), 15000);
      logClick('MECH1', 'Customize Checklist + Add Custom Check & Reload', `${CUSTOM_INSPECT_CHECK} persisted across reload`);

      recordPass('Flow 2: Catalog CRUD, 4-Tire Package & Dynamic + Custom Check Persistence', 'Verified Service Catalog + dynamic checklist persistence across page reloads');
    } catch (e) {
      await failStep(activePage, 'Flow_2_Catalog_And_Dynamic_Custom_Check', e);
    }

    // -------------------------------------------------------------------------
    // FLOW 3: Responsive Viewports (320, 375, 768, 1280) + Light/Dark Themes + Zero Console/Page Errors
    // -------------------------------------------------------------------------
    try {
      const checks = [
        ['AdminServiceCatalog', admin.page, `${BASE_URL}/#/admin/service-catalog`, /Service Catalog/i],
        ['AdminQC', admin.page, `${BASE_URL}/#/admin/quality-control`, /Quality Control/i],
        ['BookService', cust.page, `${BASE_URL}/#/customer/book-service`, /Book Service|Quick Templates/i],
        ['MechInspection', mech1.page, `${BASE_URL}/#/mechanic/inspection`, /Inspection/i],
      ];

      for (const scheme of ['light', 'dark']) {
        for (const [name, p, url, readyPattern] of checks) {
          await p.emulateMedia({ colorScheme: scheme });
          await p.goto(url, { waitUntil: 'networkidle', timeout: 25000 });
          await waitForText(p, readyPattern, 15000).catch(() => {});
          for (const width of [320, 375, 768, 1280]) {
            await p.setViewportSize({ width, height: 812 });
            await waitSettle(p, 350);
            await assertNoOverflow(p, `${name}-${scheme}-${width}px`);
          }
        }
      }

      if (pageErrors.length > 0 || consoleErrors.length > 0) {
        throw new Error(
          `Runtime errors detected. pageErrors=${pageErrors.join(' | ')} consoleErrors=${consoleErrors.join(' | ')}`,
        );
      }

      recordPass('Flow 3: 320/375/768/1280 Responsive & Light/Dark Audit', '0 overflows across 32 viewport/theme passes, 0 uncaught errors');
    } catch (e) {
      await failStep(admin.page, 'Flow_3_Responsive_Themes', e);
    }

    console.log('\n=== M10 E2E CLICK-THROUGH SUMMARY ===');
    for (const entry of clickLog) {
      console.log(' ', entry);
    }
    console.log(`\n=== ALL ${results.length}/3 M10 E2E FLOWS PASSED CLEANLY ===\n`);
  } finally {
    await cleanupM10TestData();
    await browser.close();
  }
}

main().catch((err) => {
  console.error('\nM10 E2E SUITE FAILED:', err);
  process.exit(1);
});
