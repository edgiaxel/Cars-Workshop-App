// Comprehensive Live 3-Role E2E Verification Suite for PitMate Milestone M9
// Tests Customer -> Admin -> Mechanic 1 -> Admin -> Customer -> Admin -> Mechanic 1/2 -> Admin -> Customer
// including every M9 state-transition guard, Floor Operations Monitor (Assistance, Findings, Usage),
// bounded part issuance/consumption, supplementary estimates, QC finality, Invoice, Handover, and 375px responsiveness.

const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const BASE_URL = process.env.BASE_URL || 'http://127.0.0.1:3000';
const SUPABASE_URL = 'https://kxvoeqwelcmcvdfwxduu.supabase.co';
const SUPABASE_ANON_KEY =
  'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imt4dm9lcXdlbGNtY3ZkZnd4ZHV1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTA5MDkxMjgsImV4cCI6MjEwNjQ4NTEyOH0.GxQTubQ0r9Wh6M8RI82--xaJgLb1qY7X-eG_hztEVrI';
const SCRATCH_DIR =
  '/home/axel/.t3/userdata/providers/antigravity/ac0a3dfd6dddb20962cecff6ee5fe65e19d3923be20e52c5ab52ff877f7e4c32/antigravity-acp/brain/23109b19-b4f0-4f11-88ae-330122dbd980/scratch/m9_e2e';
fs.mkdirSync(SCRATCH_DIR, { recursive: true });

async function cleanupStaleM9TestOrders(onlyPlate = null) {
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

    const ordRes = await fetch(
      `${SUPABASE_URL}/rest/v1/service_orders?select=id,order_number,status,assigned_bay,booking_id,vehicles!inner(license_plate)&status=not.in.(closed,cancelled)&vehicles.license_plate=like.*M9`,
      { headers: hdrs },
    );
    if (ordRes.ok) {
      const orders = await ordRes.json();
      for (const ord of orders) {
        const plate = ord?.vehicles?.license_plate || '';
        if (!plate.endsWith(' M9')) continue;
        if (onlyPlate && plate !== onlyPlate) continue;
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
        console.log(`Cleanup: released bay & cancelled stale M9 order ${ord.order_number} (${plate})`);
      }
    }

    const bkRes = await fetch(
      `${SUPABASE_URL}/rest/v1/bookings?select=id,status,vehicles!inner(license_plate)&status=in.(pending,confirmed,rescheduled,checked_in)&vehicles.license_plate=like.*M9`,
      { headers: hdrs },
    );
    if (bkRes.ok) {
      const bookings = await bkRes.json();
      for (const bk of bookings) {
        const plate = bk?.vehicles?.license_plate || '';
        if (!plate.endsWith(' M9')) continue;
        if (onlyPlate && plate !== onlyPlate) continue;
        await fetch(`${SUPABASE_URL}/rest/v1/bookings?id=eq.${bk.id}`, {
          method: 'PATCH',
          headers: hdrs,
          body: JSON.stringify({ status: 'cancelled' }),
        }).catch(() => {});
      }
    }
  } catch (err) {
    console.warn('Stale M9 cleanup warning:', err?.message || err);
  }
}

const TS = String(Date.now()).slice(-6);
const TEST_PLATE = `B ${TS.slice(-4)} M9`;
const TEST_PART_SKU = `M9-OIL-${TS}`;
const TEST_PART_NAME = `M9 Ester Oil ${TS}`;
const FINDING_TITLE = `Leaking Rear Shock ${TS}`;
const ASSIST_REASON = `Need second tech for mount alignment ${TS}`;

const results = [];
const pageErrors = [];

function recordPass(flow, detail = '') {
  console.log(`PASS [${flow}] ${detail}`);
  results.push({ flow, status: 'PASS', detail });
}

async function failStep(page, step, err) {
  const safeName = step.replace(/[^a-zA-Z0-9_-]/g, '_');
  const shotPath = path.join(SCRATCH_DIR, `fail_${safeName}.png`);
  try {
    await page.screenshot({ path: shotPath, fullPage: true });
    console.error(`Screenshot captured: ${shotPath}`);
  } catch (_) {}
  try {
    const txt = await bodyText(page);
    console.error(`Screen dump at [${step}]:\n${txt.slice(0, 3500)}\n---`);
  } catch (_) {}
  throw new Error(`${step}: ${err?.message || err}`);
}

async function waitSettle(page, ms = 700) {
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
    await page.waitForTimeout(250);
  }
  await page.mouse.click(20, 20);
  await page.waitForTimeout(400);
}

async function bodyText(page) {
  await ensureSemantics(page);
  return await page.evaluate(() => {
    const out = [];
    const seen = new Set();
    const walk = (root) => {
      const nodes = root.querySelectorAll('flt-semantics, input, textarea');
      for (const el of nodes) {
        const lbl = (el.getAttribute('aria-label') || el.value || el.textContent || '').trim();
        if (lbl && !seen.has(lbl)) {
          seen.add(lbl);
          out.push(lbl);
        }
      }
    };
    walk(document);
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
    await page.waitForTimeout(350);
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
  for (let attempt = 0; attempt < 6; attempt++) {
    const matches = await findButtons(page, textOrRegex, exact);
    if (matches.length === 0) {
      await page.mouse.move(640, 400);
      await page.mouse.wheel(0, attempt < 3 ? 450 : -550);
      await waitSettle(page, 350);
      continue;
    }
    const chosen = index < 0 ? matches[matches.length + index] || matches[matches.length - 1] : matches[Math.min(index, matches.length - 1)];
    if (!chosen.visible) {
      await page.evaluate(
        ({ pat, idx }) => {
          const selectors =
            'flt-semantics[role="button"], flt-semantics[role="checkbox"], flt-semantics[role="switch"], flt-semantics[role="menuitem"], flt-semantics[role="option"], flt-semantics[role="tab"], button';
          const els = Array.from(document.querySelectorAll(selectors));
          const el = els[idx];
          if (el) el.scrollIntoView({ block: 'center', inline: 'center' });
        },
        { pat: null, idx: chosen.domIndex },
      );
      await waitSettle(page, 300);
      const after = await findButtons(page, textOrRegex, exact);
      const updated = after.find((m) => m.domIndex === chosen.domIndex) || after[after.length - 1] || chosen;
      if (updated.y > 4 && updated.y < 796) {
        await page.mouse.click(updated.x, updated.y);
      } else {
        await page.evaluate((idx) => {
          const selectors =
            'flt-semantics[role="button"], flt-semantics[role="checkbox"], flt-semantics[role="switch"], flt-semantics[role="menuitem"], flt-semantics[role="option"], flt-semantics[role="tab"], button';
          const el = document.querySelectorAll(selectors)[idx];
          if (el) el.click();
        }, updated.domIndex);
      }
      await waitSettle(page, 500);
      return;
    }
    await page.mouse.click(chosen.x, chosen.y);
    await waitSettle(page, 500);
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
    await page.waitForTimeout(300);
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

  for (let pass = 0; pass < 10; pass++) {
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
          if (r.width <= 1 || r.height <= 1 || r.height > 420) return false;
          const lbl = (n.getAttribute('aria-label') || n.textContent || '').trim();
          if (!lbl || !cRe.test(lbl)) return false;
          // Exclude parent wrappers that have a smaller matching descendant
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
          // Tier 0: Button inside the matched card semantics container itself
          let bestBtn = null;
          let bestScore = Infinity;
          for (const b of Array.from(leaf.querySelectorAll('flt-semantics[role="button"], button'))) {
            const blbl = (b.getAttribute('aria-label') || b.textContent || '').trim();
            const br = b.getBoundingClientRect();
            const ok = blbl && br.width > 1 && br.height > 1 &&
              (bPat.str ? blbl.toLowerCase().includes(bPat.str.toLowerCase()) : bRe.test(blbl));
            if (ok) {
              bestBtn = b;
              break;
            }
          }
          // Tier 1: Compact vertical or grid card neighborhood
          if (!bestBtn) {
            for (const b of allButtons) {
              const br = b.getBoundingClientRect();
              const inVertCard =
                br.top >= ar.top - 70 &&
                br.top <= ar.bottom + 300 &&
                br.left >= ar.left - 120 &&
                br.left <= ar.right + 420;
              if (inVertCard) {
                const score = Math.abs(br.top - ar.top) * 2 + Math.abs(br.left - ar.left) * 0.25;
                if (score < bestScore) {
                  bestScore = score;
                  bestBtn = b;
                }
              }
            }
          }
          if (!bestBtn) {
            for (const b of allButtons) {
              const br = b.getBoundingClientRect();
              const inWideRow =
                br.top >= ar.top - 45 &&
                br.top <= ar.bottom + 180 &&
                br.left >= 180;
              if (inWideRow) {
                const score = Math.abs(br.top - ar.top);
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
      await waitSettle(page, 500);
      return;
    }

    const deltaY = res.dy ?? (pass < 5 ? 450 : -650);
    await page.mouse.move(640, 420);
    await page.mouse.wheel(0, deltaY);
    await waitSettle(page, 350);
  }
  throw new Error(`Button "${btnTextRegex}" near card "${cardTextRegex}" not found`);
}

async function getCardTextContaining(page, cardTextRegex) {
  await ensureSemantics(page);
  const pat = { src: cardTextRegex.source, flags: cardTextRegex.flags.replace('g', '') };
  return await page.evaluate((p) => {
    const re = new RegExp(p.src, p.flags);
    const nodes = Array.from(document.querySelectorAll('flt-semantics'));
    const leaves = nodes.filter((n) => {
      if (
        n.querySelector('input, textarea') ||
        n.getAttribute('role') === 'textbox' ||
        n.getAttribute('role') === 'button'
      ) {
        return false;
      }
      const r = n.getBoundingClientRect();
      if (r.width <= 1 || r.height <= 1 || r.height > 420) return false;
      const lbl = (n.getAttribute('aria-label') || n.textContent || '').trim();
      if (!lbl || !re.test(lbl)) return false;
      return !Array.from(n.querySelectorAll('flt-semantics')).some((d) => {
        if (d === n || d.querySelector('input, textarea') || d.getAttribute('role') === 'textbox') {
          return false;
        }
        const dr = d.getBoundingClientRect();
        if (dr.width <= 1 || dr.height <= 1) return false;
        const dlbl = (d.getAttribute('aria-label') || d.textContent || '').trim();
        return dlbl && re.test(dlbl);
      });
    });
    if (leaves.length === 0) return '';
    leaves.sort((a, b) => b.getBoundingClientRect().left - a.getBoundingClientRect().left);
    const ar = leaves[0].getBoundingClientRect();
    const collected = [];
    const seen = new Set();
    const own = (leaves[0].getAttribute('aria-label') || leaves[0].textContent || '').trim();
    if (own) {
      seen.add(own);
      collected.push(own);
    }
    for (const n of nodes) {
      if (n.querySelector('input, textarea') || n.getAttribute('role') === 'textbox') continue;
      const r = n.getBoundingClientRect();
      if (r.width <= 1 || r.height <= 1 || r.height > 420) continue;
      if (
        r.top >= ar.top - 100 &&
        r.top <= ar.bottom + 200 &&
        r.left >= ar.left - 80 &&
        r.left <= ar.left + 900
      ) {
        const lbl = (n.getAttribute('aria-label') || n.textContent || '').trim();
        if (lbl && !seen.has(lbl)) {
          seen.add(lbl);
          collected.push(lbl);
        }
      }
    }
    return collected.join('\n');
  }, pat);
}

async function focusAndTypeInput(page, targetLocatorOrCoords, value) {
  if (typeof targetLocatorOrCoords.click === 'function') {
    await targetLocatorOrCoords.scrollIntoViewIfNeeded().catch(() => {});
    await targetLocatorOrCoords.click({ force: true });
  } else {
    await page.mouse.click(targetLocatorOrCoords.x, targetLocatorOrCoords.y);
  }
  await page.waitForTimeout(150);
  await page.keyboard.press('Control+a');
  await page.keyboard.press('Backspace');
  await page.keyboard.type(String(value), { delay: 12 });
  await page.waitForTimeout(200);
}

async function fillInput(page, labelRegex, value, index = -1) {
  await ensureSemantics(page);
  const pat = { src: labelRegex.source, flags: labelRegex.flags.replace('g', '') };
  for (let pass = 0; pass < 10; pass++) {
    const found = await page.evaluate((p) => {
      const re = new RegExp(p.src, p.flags);
      const inputs = Array.from(document.querySelectorAll('input, textarea'));
      const matched = [];
      for (let i = 0; i < inputs.length; i++) {
        const el = inputs[i];
        const r = el.getBoundingClientRect();
        if (r.width <= 1 || r.height <= 1) continue;
        let labelText =
          (el.getAttribute('aria-label') ||
            el.getAttribute('placeholder') ||
            el.value ||
            el.closest('flt-semantics')?.getAttribute('aria-label') ||
            '').trim();
        if (!labelText) {
          let parent = el.parentElement;
          for (let k = 0; k < 4 && parent; k++) {
            const sibs = Array.from(parent.querySelectorAll('flt-semantics'))
              .map((s) => (s.getAttribute('aria-label') || s.textContent || '').trim())
              .filter(Boolean)
              .join(' ');
            if (sibs) {
              labelText = sibs;
              break;
            }
            parent = parent.parentElement;
          }
        }
        if (re.test(labelText)) {
          matched.push({ domIndex: i, x: r.left + r.width / 2, y: r.top + r.height / 2, labelText });
        }
      }
      if (matched.length > 0) return { kind: 'input', matched };

      const textboxes = Array.from(document.querySelectorAll('flt-semantics[role="textbox"]'));
      const semMatched = [];
      for (let i = 0; i < textboxes.length; i++) {
        const el = textboxes[i];
        const r = el.getBoundingClientRect();
        if (r.width <= 1 || r.height <= 1) continue;
        const lbl = (el.getAttribute('aria-label') || el.textContent || '').trim();
        if (lbl && re.test(lbl)) {
          semMatched.push({ domIndex: i, x: r.left + r.width / 2, y: r.top + r.height / 2, labelText: lbl });
        }
      }
      return { kind: 'textbox', matched: semMatched };
    }, pat);

    if (found.matched.length > 0) {
      const list = found.matched;
      const chosen = index < 0 ? list[list.length + index] || list[list.length - 1] : list[Math.min(index, list.length - 1)];
      if (found.kind === 'input') {
        await page.evaluate((idx) => {
          const el = document.querySelectorAll('input, textarea')[idx];
          if (el) el.scrollIntoView({ block: 'center' });
        }, chosen.domIndex);
        await waitSettle(page, 200);
        const box = await page.evaluate((idx) => {
          const r = document.querySelectorAll('input, textarea')[idx].getBoundingClientRect();
          return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
        }, chosen.domIndex);
        await focusAndTypeInput(page, box, value);
        return;
      }
      // Click lazy-mounted Flutter Web textbox semantics node first so DOM input mounts
      await page.mouse.click(chosen.x, chosen.y);
      await waitSettle(page, 250);
      await page.keyboard.press('Control+a');
      await page.keyboard.press('Backspace');
      await page.keyboard.type(String(value), { delay: 12 });
      await waitSettle(page, 200);
      return;
    }

    await page.mouse.move(640, 420);
    await page.mouse.wheel(0, pass < 7 ? 500 : -750);
    await waitSettle(page, 300);
  }
  throw new Error(`Input matching ${labelRegex} not found`);
}

async function pickOpenDropdownOption(page, optionRegex) {
  await waitSettle(page, 400);
  const pat = { src: optionRegex.source, flags: optionRegex.flags.replace('g', '') };

  for (let attempt = 0; attempt < 35; attempt++) {
    const res = await page.evaluate((p) => {
      const re = new RegExp(p.src, p.flags);
      const roleItems = Array.from(
        document.querySelectorAll('flt-semantics[role="menuitem"], flt-semantics[role="option"]'),
      );
      const candidates = roleItems.length > 0 ? roleItems : Array.from(document.querySelectorAll('flt-semantics'));
      const vh = window.innerHeight;
      for (let i = candidates.length - 1; i >= 0; i--) {
        const el = candidates[i];
        const lbl = (el.getAttribute('aria-label') || el.textContent || el.innerText || '').trim();
        if (lbl && re.test(lbl)) {
          const r = el.getBoundingClientRect();
          if (r.width > 0 && r.height > 0 && r.height < 140) {
            if (r.top >= 8 && r.bottom <= vh - 8) {
              return { status: 'found', x: r.left + r.width / 2, y: r.top + r.height / 2 };
            }
            return { status: 'offscreen', top: r.top, x: r.left + r.width / 2, y: Math.min(vh - 40, Math.max(40, vh / 2)) };
          }
        }
      }
      return { status: 'missing', x: window.innerWidth / 2, y: vh / 2 };
    }, pat);

    if (res.status === 'found') {
      await page.mouse.click(res.x, res.y);
      await waitSettle(page, 450);
      return;
    }
    const deltaY = res.status === 'offscreen' ? (res.top < 8 ? -350 : 350) : attempt < 20 ? 350 : -450;
    await page.mouse.move(res.x, res.y);
    await page.mouse.wheel(0, deltaY);
    await waitSettle(page, 220);
  }
  throw new Error(`Dropdown option not found: ${optionRegex}`);
}

async function openCenteredDropdownByOrder(page, idx, optionRegex) {
  await ensureSemantics(page);
  const trigger = await page.evaluate((targetIdx) => {
    const els = Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
      .map((el) => ({ el, r: el.getBoundingClientRect() }))
      .filter(({ r }) => r.left >= 340 && r.right <= 940 && r.width >= 200 && r.height >= 36 && r.height <= 90)
      .sort((a, b) => a.r.y - b.r.y);
    const chosen = targetIdx < 0 ? els[els.length + targetIdx] : els[targetIdx];
    if (!chosen) return null;
    chosen.el.scrollIntoView({ block: 'center' });
    const r = chosen.el.getBoundingClientRect();
    return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
  }, idx);
  if (!trigger) throw new Error(`Dropdown button index ${idx} not found`);
  await waitSettle(page, 250);
  await page.mouse.click(trigger.x, trigger.y);
  await pickOpenDropdownOption(page, optionRegex);
}

async function openDropdownByLabelOrValue(page, triggerRegex, optionRegex, index = -1) {
  await clickSemButton(page, triggerRegex, index);
  await pickOpenDropdownOption(page, optionRegex);
}

async function scrollButtonIntoView(page, exactLabel, index = -1) {
  await ensureSemantics(page);
  let lastY = null;
  let stuckCount = 0;
  for (let pass = 0; pass < 16; pass++) {
    const matches = await findButtons(page, exactLabel, true);
    if (matches.length > 0) {
      const chosen =
        index < 0
          ? matches[matches.length + index] || matches[matches.length - 1]
          : matches[Math.min(index, matches.length - 1)];
      if (chosen.y >= 60 && chosen.y <= 680) {
        return chosen;
      }
      if (lastY !== null && Math.abs(chosen.y - lastY) < 4) {
        stuckCount++;
        if (stuckCount >= 2) {
          if (chosen.y > 680) {
            await waitSettle(page, 4200);
          }
          return chosen;
        }
      } else {
        stuckCount = 0;
      }
      lastY = chosen.y;
      const deltaY = chosen.y < 60 ? -420 : 420;
      await page.mouse.move(640, 420);
      await page.mouse.wheel(0, deltaY);
      await waitSettle(page, 300);
      continue;
    }
    await page.mouse.move(640, 420);
    await page.mouse.wheel(0, pass < 10 ? 500 : -650);
    await waitSettle(page, 300);
  }
  throw new Error(`Button "${exactLabel}" not scrolled into view [60, 680]`);
}

async function scrollPage(page, deltaY = 500) {
  await page.mouse.move(640, 420);
  await page.mouse.wheel(0, deltaY);
  await waitSettle(page, 350);
}

async function navSidebar(page, label) {
  await ensureSemantics(page);
  await clickSemButton(page, label, 0);
  await waitSettle(page, 1000);
  if (await hasSemButton(page, /^Refresh/i)) {
    await clickSemButton(page, /^Refresh/i, 0).catch(() => {});
    await waitSettle(page, 1200);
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

async function assertNoOverflow(page, label) {
  const m = await page.evaluate(() => ({
    sw: document.documentElement.scrollWidth,
    cw: document.documentElement.clientWidth,
  }));
  if (m.sw > m.cw + 2) {
    throw new Error(`Horizontal overflow on ${label}: scrollWidth=${m.sw} > clientWidth=${m.cw}`);
  }
}

async function completeAllActiveTasksOnWorkspace(mechPage, plate) {
  for (let loop = 0; loop < 6; loop++) {
    await navSidebar(mechPage, 'My Work');
    await waitForText(mechPage, /ACTIVE OPERATIONS|MY ASSIGNED WORK|COMPLETED OPERATIONS|OPERATIONS/i, 15000);
    if (!(await hasSemButton(mechPage, 'OPEN WORKSPACE'))) {
      return loop;
    }
    try {
      await clickButtonInCardContaining(mechPage, new RegExp(plate), /OPEN WORKSPACE/i);
    } catch (_) {
      return loop;
    }
    await waitForText(mechPage, /CHECKLIST|START OPERATION|PAUSE|RESUME|COMPLETE WORK/i, 15000);

    if (await hasSemButton(mechPage, 'START OPERATION', true)) {
      await clickExactButton(mechPage, 'START OPERATION');
      await waitSettle(mechPage, 1000);
    } else if (await hasSemButton(mechPage, 'RESUME', true)) {
      await clickExactButton(mechPage, 'RESUME');
      await waitSettle(mechPage, 1000);
    }

    // Tick every unchecked checkbox inside checklist deterministically (no double-click race)
    for (let chkPass = 0; chkPass < 20; chkPass++) {
      const target = await mechPage.evaluate(() => {
        const boxes = Array.from(document.querySelectorAll('flt-semantics[role="checkbox"]'));
        const checkedCount = boxes.filter((b) => b.getAttribute('aria-checked') === 'true').length;
        for (let i = 0; i < boxes.length; i++) {
          const box = boxes[i];
          if (box.getAttribute('aria-checked') !== 'true') {
            box.scrollIntoView({ block: 'center' });
            const r = box.getBoundingClientRect();
            if (r.width > 0 && r.height > 0) {
              return { idx: i, checkedCount, x: r.left + r.width / 2, y: r.top + r.height / 2 };
            }
          }
        }
        return null;
      });
      if (!target) break;
      await waitSettle(mechPage, 150);
      const refreshed = await mechPage.evaluate((idx) => {
        const boxes = Array.from(document.querySelectorAll('flt-semantics[role="checkbox"]'));
        const box = boxes[idx];
        if (!box || box.getAttribute('aria-checked') === 'true') return null;
        const r = box.getBoundingClientRect();
        return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
      }, target.idx);
      if (!refreshed) continue;
      await mechPage.mouse.click(refreshed.x, refreshed.y);
      const deadline = Date.now() + 6000;
      while (Date.now() < deadline) {
        const nowChecked = await mechPage.evaluate(() => {
          return Array.from(document.querySelectorAll('flt-semantics[role="checkbox"]')).filter(
            (b) => b.getAttribute('aria-checked') === 'true',
          ).length;
        });
        if (nowChecked > target.checkedCount) break;
        await mechPage.waitForTimeout(200);
      }
      await waitSettle(mechPage, 250);
    }

    await scrollButtonIntoView(mechPage, 'COMPLETE WORK').catch(() => scrollPage(mechPage, 400));
    await waitForSemButton(mechPage, 'COMPLETE WORK', 15000, true);
    await clickExactButton(mechPage, 'COMPLETE WORK');
    await waitForText(mechPage, /BACK TO MY QUEUE/i, 15000);

    // GUARD CHECK: Completed task hides ALL operational controls immediately
    if (
      (await hasSemButton(mechPage, 'COMPLETE WORK', true)) ||
      (await hasSemButton(mechPage, 'REQUEST PART', true)) ||
      (await hasSemButton(mechPage, 'RECORD USAGE', true)) ||
      (await hasSemButton(mechPage, 'REPORT ADDITIONAL FINDING', true)) ||
      (await hasSemButton(mechPage, 'REQUEST ASSISTANCE', true)) ||
      (await hasSemButton(mechPage, 'START OPERATION', true))
    ) {
      throw new Error('GUARD VIOLATION: Operation controls remained visible on completed task!');
    }
  }
  return 6;
}

async function main() {
  console.log(`\nStarting PitMate M9 Comprehensive 3-Role E2E Verification (${TEST_PLATE}, ${TEST_PART_SKU})...\n`);
  await cleanupStaleM9TestOrders();

  const browser = await chromium.launch({
    headless: true,
    executablePath: fs.existsSync('/usr/bin/google-chrome') ? '/usr/bin/google-chrome' : undefined,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--disable-dev-shm-usage'],
  });

  const makePage = async (roleTag) => {
    const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 }, acceptDownloads: true });
    const page = await ctx.newPage();
    page.on('pageerror', (err) => {
      console.error(`[${roleTag} PAGEERROR]`, err.message);
      pageErrors.push(`${roleTag}: ${err.message}`);
    });
    return { ctx, page };
  };

  const admin = await makePage('ADMIN');
  const mech1 = await makePage('MECH1');
  const mech2 = await makePage('MECH2');
  const cust = await makePage('CUST');

  try {
    // -------------------------------------------------------------------------
    // FLOW 1: 4 Concurrent Logins + Unique Vehicle + Unique Part + Floor Bays
    // -------------------------------------------------------------------------
    try {
      await Promise.all([
        signIn(admin.page, 'admin@pitmate.co', '000000'),
        signIn(mech1.page, 'verstappen@pitmate.co', '000000'),
        signIn(mech2.page, 'perez@pitmate.co', '000000'),
        signIn(cust.page, 'lexazeed@gmail.com', '000000'),
      ]);

      await waitForText(admin.page, /Workshop Overview|CUSTOMERS/i, 20000);
      await waitForText(mech1.page, /ACTIVE OPERATIONS|MY WORK|INSPECTION/i, 20000);
      await waitForText(cust.page, /GARAGE|VEHICLES/i, 20000);

      // Customer adds a fresh unique vehicle
      await clickSemButton(cust.page, /ADD VEHICLE|REGISTER FIRST VEHICLE/i, 0);
      await waitForText(cust.page, /ADD VEHICLE TO GARAGE/i, 10000);
      await fillInput(cust.page, /License Plate/i, TEST_PLATE);
      await fillInput(cust.page, /^Make/i, 'Porsche');
      await fillInput(cust.page, /^Model/i, '911 GT3');
      await fillInput(cust.page, /^Year/i, '2024');
      await fillInput(cust.page, /Mileage/i, '4500');
      await clickExactButton(cust.page, 'REGISTER VEHICLE TO GARAGE');
      await waitForText(cust.page, new RegExp(TEST_PLATE), 15000);

      // Admin adds fresh sparepart SKU + receives 5 units
      await navSidebar(admin.page, 'Inventory & Stock');
      await waitForText(admin.page, /INVENTORY/i, 15000);
      await clickSemButton(admin.page, /NEW PART/i, 0);
      await waitForText(admin.page, /SKU \/ Part Code/i, 8000);
      await fillInput(admin.page, /SKU \/ Part Code/i, TEST_PART_SKU);
      await fillInput(admin.page, /Part Name/i, TEST_PART_NAME);
      await fillInput(admin.page, /Category/i, 'lubricants');
      await fillInput(admin.page, /Unit of Measure/i, 'liter');
      await fillInput(admin.page, /Purchase Cost/i, '110000');
      await fillInput(admin.page, /Selling Price/i, '175000');
      await fillInput(admin.page, /Minimum Safety Stock/i, '2');
      await clickExactButton(admin.page, 'SAVE PART');
      await waitForText(admin.page, new RegExp(TEST_PART_SKU), 15000);

      await fillInput(admin.page, /Search SKU|Search/i, TEST_PART_SKU);
      await waitSettle(admin.page, 1200);
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PART_SKU), /Receive Stock|RECEIVE/i);
      await waitForText(admin.page, /Quantity/i, 8000);
      await fillInput(admin.page, /Quantity/i, '5');
      await fillInput(admin.page, /Unit Cost/i, '110000');
      await fillInput(admin.page, /Supplier PO Reference/i, `PO-M9-${TS}`);
      await clickExactButton(admin.page, 'RECEIVE STOCK');
      await waitForText(admin.page, /5 liter/i, 12000);

      // Admin checks Workshop Floor bays initialized & records first available bay
      await navSidebar(admin.page, 'Workshop Floor');
      await waitForText(admin.page, /WORKSHOP FLOOR/i, 15000);
      if (await hasSemButton(admin.page, /Initialize 5 Workshop Bays/i)) {
        await clickSemButton(admin.page, /Initialize 5 Workshop Bays/i);
        await waitForText(admin.page, /Bay 01/i, 10000);
      }

      const floorTxt = await bodyText(admin.page);
      let freeBay = 'Bay 02';
      for (const candidate of ['Bay 02', 'Bay 03', 'Bay 04', 'Bay 05', 'Bay 01']) {
        const bayRegex = new RegExp(`${candidate.toUpperCase()}[^\\n]*\\nAVAILABLE`, 'i');
        if (bayRegex.test(floorTxt)) {
          freeBay = candidate;
          break;
        }
      }
      global.__freeBay = freeBay;

      recordPass('Flow 1: Concurrent Auth, Unique Vehicle & Stock Setup', `Vehicle ${TEST_PLATE} + Part ${TEST_PART_SKU} (5L) ready; free bay=${freeBay}`);
    } catch (e) {
      await failStep(cust.page, 'Flow_1_Setup', e);
    }

    // -------------------------------------------------------------------------
    // FLOW 2: Booking Verification Gate + Intake + Duplicate Booking Guard
    // -------------------------------------------------------------------------
    let activeFlow2Page = cust.page;
    try {
      await navSidebar(cust.page, 'Book Service');
      await waitForText(cust.page, /VEHICLE|DATE & ARRIVAL WINDOW/i, 15000);
      await openDropdownByLabelOrValue(cust.page, /Select Vehicle|Porsche|Toyota|Honda|B /i, new RegExp(TEST_PLATE), 0);
      await clickSemButton(cust.page, '10:00 - 12:00', 0);
      await scrollPage(cust.page, 350);
      await fillInput(cust.page, /Detail symptoms|warning lights|maintenance goals/i, `M9 Full Brake & Suspension Inspection ${TS}`);
      await clickSemButton(cust.page, /CONFIRM SERVICE APPOINTMENT/i, -1);
      await waitForText(cust.page, /Booking.*Submitted|OK|Scheduled/i, 15000);
      if (await hasSemButton(cust.page, /^OK$/i)) {
        await clickSemButton(cust.page, /^OK$/i, -1);
      }

      // Customer Appointments verifies pending helper text
      await navSidebar(cust.page, 'Appointments');
      await waitForText(cust.page, /Awaiting workshop verification/i, 15000);

      // Admin Bookings: GUARD CHECK -> pending cannot intake; must Verify/Confirm first
      activeFlow2Page = admin.page;
      await navSidebar(admin.page, 'Bay Schedule & Bookings');
      await waitForText(admin.page, /LIVE DISPATCH SCHEDULER/i, 15000);
      await fillInput(admin.page, /Search/i, TEST_PLATE);
      await waitSettle(admin.page, 1000);
      await waitForText(admin.page, new RegExp(TEST_PLATE), 15000);

      const pendingTxt = await bodyText(admin.page);
      if (!/Verify booking before check-in/i.test(pendingTxt)) {
        throw new Error(`Expected pending verification hint on screen, got:\n${pendingTxt}`);
      }
      if (await hasSemButton(admin.page, 'INTAKE CHECK-IN', true)) {
        throw new Error(`GUARD VIOLATION: INTAKE CHECK-IN shown on unverified pending booking!`);
      }

      // Click VERIFY / CONFIRM -> transitions to confirmed -> INTAKE CHECK-IN appears
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PLATE), /VERIFY \/ CONFIRM/i);
      await waitForSemButton(admin.page, 'INTAKE CHECK-IN', 15000, true);
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PLATE), /INTAKE CHECK-IN/i);

      // Intake modal: select available Bay + Max Verstappen in ASSIGN INSPECTION MECHANIC
      await waitForText(admin.page, /ASSIGN INSPECTION MECHANIC/i, 10000);
      await openDropdownByLabelOrValue(admin.page, /Assigned Shop Bay|Bay 0/i, new RegExp(global.__freeBay || 'Bay 02', 'i'), -1);
      await openDropdownByLabelOrValue(admin.page, /Unassigned|Mechanic Queue/i, /Max Verstappen/i, -1);
      await fillInput(admin.page, /Odometer/i, '4520');
      await clickSemButton(admin.page, /CONFIRM CHECK-IN & SPAWN INSPECTION/i, -1);
      await waitForText(admin.page, /SO-\d{6}-\d+/i, 15000);
      if (await hasSemButton(admin.page, /PROCEED TO DISPATCH/i)) {
        await clickSemButton(admin.page, /PROCEED TO DISPATCH/i, -1);
      }
      await waitForSemButton(admin.page, 'VIEW FLOOR', 15000, true);

      // Verify checked_in booking hides Confirm/Cancel/Intake and shows VIEW FLOOR
      if (await hasSemButton(admin.page, 'INTAKE CHECK-IN', true) || await hasSemButton(admin.page, 'VERIFY / CONFIRM', true)) {
        throw new Error(`Expected VIEW FLOOR and no INTAKE CHECK-IN / VERIFY after check-in!`);
      }

      // Customer Appointments hides Cancel & shows VIEW REPAIR TRACKER
      activeFlow2Page = cust.page;
      await navSidebar(cust.page, 'Appointments');
      await clickSemButton(cust.page, 'Checked In', 0).catch(() => {});
      await waitForText(cust.page, /VIEW REPAIR TRACKER/i, 15000);
      if (await hasSemButton(cust.page, /CANCEL APPOINTMENT/i)) {
        throw new Error(`GUARD VIOLATION: Cancel button still visible on Checked In appointments!`);
      }

      // Customer Book Service: GUARD CHECK -> Duplicate booking blocked with TRACK ACTIVE SERVICE
      await navSidebar(cust.page, 'Book Service');
      await openDropdownByLabelOrValue(cust.page, /Select Vehicle|Porsche|Toyota|B /i, new RegExp(TEST_PLATE), 0);
      await waitForText(cust.page, /TRACK ACTIVE SERVICE/i, 10000);

      recordPass('Flow 2: Booking Verification Gate, Mechanic Intake & Duplicate Block', `${TEST_PLATE} verified -> checked-in (${global.__freeBay}) -> duplicate booking blocked`);
    } catch (e) {
      await failStep(activeFlow2Page, 'Flow_2_Booking_Verification_Intake', e);
    }

    // -------------------------------------------------------------------------
    // FLOW 3: Mechanic 1 Inspection & Submitted Lock Guard
    // -------------------------------------------------------------------------
    try {
      await navSidebar(mech1.page, 'My Work');
      await waitForText(mech1.page, new RegExp(TEST_PLATE), 15000);
      await clickButtonInCardContaining(mech1.page, new RegExp(TEST_PLATE), /CONTINUE INSPECTION|OPEN INSPECTION|START INSPECTION|INSPECT/i);
      await waitForText(mech1.page, /MARK ALL 5 CATEGORIES GOOD|CLAIM & START INSPECTION/i, 15000);

      if (await hasSemButton(mech1.page, /CLAIM & START INSPECTION/i)) {
        await clickSemButton(mech1.page, /CLAIM & START INSPECTION/i, -1);
        await waitSettle(mech1.page, 1200);
      }

      await clickExactButton(mech1.page, 'MARK ALL 5 CATEGORIES GOOD');
      await waitSettle(mech1.page, 600);
      await clickExactButton(mech1.page, 'CRITICAL', 0);
      await fillInput(mech1.page, /Pad thickness/i, 'Rear brake pads near wear limit', 0);
      await fillInput(mech1.page, /Replace front brake pad set/i, 'Replace rear brake pad set', 0);
      await scrollPage(mech1.page, 600);
      await fillInput(mech1.page, /Powertrain and battery/i, `Multi-point M9 inspection completed for ${TEST_PLATE}`);
      await clickExactButton(mech1.page, 'FINISH & SUBMIT INSPECTION');

      // GUARD CHECK: After submission, submitted lock banner appears & Submit button is gone
      await waitForText(mech1.page, /BACK TO MY QUEUE/i, 15000);
      if (await hasSemButton(mech1.page, 'FINISH & SUBMIT INSPECTION', true)) {
        throw new Error(`GUARD VIOLATION: FINISH & SUBMIT INSPECTION remained active after submission!`);
      }

      recordPass('Flow 3: Mechanic Inspection & Submitted Lock', '5-category inspection submitted and workspace locked read-only');
    } catch (e) {
      await failStep(mech1.page, 'Flow_3_Inspection', e);
    }

    // -------------------------------------------------------------------------
    // FLOW 4: Admin Estimate Builder Lock + Review Duplicate Lock + Customer Approval Lock
    // -------------------------------------------------------------------------
    let activeFlow4Page = admin.page;
    try {
      await navSidebar(admin.page, 'Inspection Review');
      await waitForText(admin.page, /SO-\d{6}-\d+/i, 15000);
      if (!(await hasText(admin.page, new RegExp(TEST_PLATE)))) {
        await openDropdownByLabelOrValue(admin.page, /SO-\d{6}-\d+/i, new RegExp(TEST_PLATE), 0);
      }
      await waitForText(admin.page, new RegExp(TEST_PLATE), 15000);
      await waitForSemButton(admin.page, 'CREATE ESTIMATE FROM FINDINGS', 15000, true);
      await clickExactButton(admin.page, 'CREATE ESTIMATE FROM FINDINGS');
      await waitForSemButton(admin.page, 'PROCEED TO ESTIMATE', 10000, true);
      await clickExactButton(admin.page, 'PROCEED TO ESTIMATE');

      await waitForText(admin.page, /Publish to Customer/i, 15000);
      await clickSemButton(admin.page, '+ Labor', 0);
      await waitSettle(admin.page, 500);
      await scrollButtonIntoView(admin.page, 'Delete Line', -1);

      const descPoint = await admin.page.evaluate(() => {
        const selectors = 'flt-semantics[role="button"], button';
        const all = Array.from(document.querySelectorAll(selectors)).map((el) => ({
          lbl: (el.getAttribute('aria-label') || el.textContent || el.innerText || '').trim(),
          r: el.getBoundingClientRect(),
        }));
        const deletes = all.filter((x) => x.lbl === 'Delete Line' && x.r.width > 1 && x.r.height > 1);
        const labors = all.filter((x) => x.lbl === 'LABOR' && x.r.width > 1 && x.r.height > 1);
        if (deletes.length === 0 || labors.length === 0) return null;
        const delRect = deletes[deletes.length - 1].r;
        let laborRect = labors[labors.length - 1].r;
        let bestDy = Infinity;
        for (const l of labors) {
          if (l.r.right < delRect.left) {
            const dy = Math.abs((l.r.top + l.r.height / 2) - (delRect.top + delRect.height / 2));
            if (dy < bestDy) {
              bestDy = dy;
              laborRect = l.r;
            }
          }
        }
        return {
          x: (laborRect.right + delRect.left) / 2,
          y: (laborRect.top + laborRect.height / 2 + delRect.top + delRect.height / 2) / 2,
        };
      });
      if (!descPoint) throw new Error('Could not locate midpoint between LABOR and Delete Line');
      await admin.page.mouse.click(descPoint.x, descPoint.y);
      await waitSettle(admin.page, 250);
      await admin.page.keyboard.press('Control+a');
      await admin.page.keyboard.press('Backspace');
      await admin.page.keyboard.type(`Rear Brake Overhaul ${TS}`, { delay: 12 });
      await waitSettle(admin.page, 250);

      await scrollButtonIntoView(admin.page, 'Increase Quantity', -1).catch(() => {});
      try {
        await fillInput(admin.page, /Unit Price/i, '250000', -1);
      } catch (_) {
        await scrollButtonIntoView(admin.page, 'Increase Quantity', -1);
        const incRect = await admin.page.evaluate(() => {
          const selectors = 'flt-semantics[role="button"], button';
          const matches = Array.from(document.querySelectorAll(selectors))
            .map((el) => ({
              lbl: (el.getAttribute('aria-label') || el.textContent || el.innerText || '').trim(),
              r: el.getBoundingClientRect(),
            }))
            .filter((x) => x.lbl === 'Increase Quantity' && x.r.width > 1 && x.r.height > 1);
          if (matches.length === 0) return null;
          const r = matches[matches.length - 1].r;
          return { right: r.right, top: r.top, height: r.height };
        });
        if (!incRect) throw new Error('Could not locate Increase Quantity fallback for Unit Price');
        await focusAndTypeInput(
          admin.page,
          { x: incRect.right + 70, y: incRect.top + incRect.height / 2 },
          '250000',
        );
      }

      await clickExactButton(admin.page, 'Save Draft');
      await waitForText(admin.page, /saved/i, 12000);
      await clickExactButton(admin.page, 'Publish to Customer');

      // GUARD CHECK: Estimate Builder locks read-only while keeping success message
      await waitForText(admin.page, /Estimate published to customer/i, 15000);
      await waitSettle(admin.page, 700);
      if (await hasSemButton(admin.page, 'Publish to Customer', true) || await hasSemButton(admin.page, 'Save Draft', true)) {
        throw new Error(`GUARD VIOLATION: Save Draft / Publish buttons remained visible after publishing!`);
      }

      // GUARD CHECK: Return to Inspection Review -> CREATE ESTIMATE FROM FINDINGS must be hidden
      await navSidebar(admin.page, 'Inspection Review');
      await waitForText(admin.page, /SO-\d{6}-\d+/i, 15000);
      if (!(await hasText(admin.page, new RegExp(TEST_PLATE)))) {
        await openDropdownByLabelOrValue(admin.page, /SO-\d{6}-\d+/i, new RegExp(TEST_PLATE), 0);
      }
      await waitForText(admin.page, new RegExp(TEST_PLATE), 15000);
      if (await hasSemButton(admin.page, 'CREATE ESTIMATE FROM FINDINGS', true)) {
        throw new Error(`GUARD VIOLATION: CREATE ESTIMATE FROM FINDINGS shown even though active estimate is sent!`);
      }

      // Customer approves estimate + GUARD CHECK on Estimate Approval screen
      activeFlow4Page = cust.page;
      await navSidebar(cust.page, 'Live Tracking');
      if (await hasSemButton(cust.page, new RegExp(TEST_PLATE))) {
        await clickSemButton(cust.page, new RegExp(TEST_PLATE), 0).catch(() => {});
        await waitSettle(cust.page, 1000);
      }
      await waitForText(cust.page, /Review & Approve Estimate/i, 15000);
      await clickExactButton(cust.page, 'Review & Approve Estimate');
      await waitForSemButton(cust.page, 'Authorize & Approve Estimate', 15000, true);
      await clickExactButton(cust.page, 'Authorize & Approve Estimate');
      await waitForSemButton(cust.page, 'Confirm Authorization', 10000, true);
      await clickExactButton(cust.page, 'Confirm Authorization');

      await waitForText(cust.page, /BACK TO REPAIR TRACKER/i, 15000);
      if (await hasSemButton(cust.page, 'Authorize & Approve Estimate', true)) {
        throw new Error(`GUARD VIOLATION: Estimate approval buttons remained active after approval!`);
      }
      await clickExactButton(cust.page, 'BACK TO REPAIR TRACKER');
      await waitForText(cust.page, /Waiting for Workshop Dispatch/i, 15000);

      recordPass('Flow 4: Estimate Builder/Review/Customer Approval Guards', 'Published, reviewed lock verified, and customer approved cleanly');
    } catch (e) {
      await failStep(activeFlow4Page, 'Flow_4_Estimate_Guards', e);
    }

    // -------------------------------------------------------------------------
    // FLOW 5: Admin Floor Dispatch & `in_progress` Duplicate Dispatch Guard
    // -------------------------------------------------------------------------
    try {
      await navSidebar(admin.page, 'Workshop Floor');
      await waitForText(admin.page, new RegExp(TEST_PLATE), 15000);
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PLATE), /DISPATCH OPERATIONS/i);
      await waitForSemButton(admin.page, 'CONFIRM & DISPATCH WORK', 15000, true);
      for (let mIdx = 0; mIdx < 5; mIdx++) {
        if (!(await hasSemButton(admin.page, /Select Lead|Unassigned/i))) break;
        await openDropdownByLabelOrValue(admin.page, /Select Lead|Unassigned/i, /Max Verstappen/i, 0);
      }
      await clickExactButton(admin.page, 'CONFIRM & DISPATCH WORK');
      await waitSettle(admin.page, 1800);

      // GUARD CHECK: `in_progress` bay now shows REPAIR ACTIVE and hides DISPATCH OPERATIONS
      const bayText = await getCardTextContaining(admin.page, new RegExp(TEST_PLATE));
      if (!/REPAIR ACTIVE/i.test(bayText) || /DISPATCH OPERATIONS/i.test(bayText)) {
        throw new Error(`GUARD VIOLATION on in_progress bay card:\n${bayText}`);
      }

      recordPass('Flow 5: Workshop Floor Dispatch & in_progress Guard', 'Dispatched task -> bay transitioned to REPAIR ACTIVE without duplicate dispatch CTA');
    } catch (e) {
      await failStep(admin.page, 'Flow_5_Dispatch', e);
    }

    // -------------------------------------------------------------------------
    // FLOW 6: Mechanic Operation Start/Pause/Resume + Part Req + Finding + Assistance
    // -------------------------------------------------------------------------
    try {
      await navSidebar(mech1.page, 'My Work');
      await waitForText(mech1.page, new RegExp(TEST_PLATE), 15000);
      await clickButtonInCardContaining(mech1.page, new RegExp(TEST_PLATE), /OPEN WORKSPACE/i);
      await waitForSemButton(mech1.page, 'START OPERATION', 15000, true);

      await clickExactButton(mech1.page, 'START OPERATION');
      await waitForSemButton(mech1.page, 'PAUSE', 15000, true);

      await clickExactButton(mech1.page, 'PAUSE');
      await fillInput(mech1.page, /Reason/i, 'Waiting for oil seal check', -1);
      await clickExactButton(mech1.page, 'CONFIRM PAUSE');
      await waitForSemButton(mech1.page, 'RESUME', 12000, true);

      await clickExactButton(mech1.page, 'RESUME');
      await waitForSemButton(mech1.page, 'PAUSE', 12000, true);

      // Request Part (3L of TEST_PART_SKU)
      await clickExactButton(mech1.page, 'REQUEST PART');
      await waitForText(mech1.page, /SUBMIT REQUEST/i, 10000);
      await openCenteredDropdownByOrder(mech1.page, 0, new RegExp(TEST_PART_SKU));
      await fillInput(mech1.page, /Quantity/i, '3', -1);
      await clickExactButton(mech1.page, 'SUBMIT REQUEST');
      await waitForText(mech1.page, new RegExp(TEST_PART_NAME), 12000);

      // Report Additional Finding
      await scrollButtonIntoView(mech1.page, 'REPORT ADDITIONAL FINDING');
      await clickExactButton(mech1.page, 'REPORT ADDITIONAL FINDING');
      await waitForText(mech1.page, /SUBMIT FINDING/i, 10000);
      await fillInput(mech1.page, /Finding Title/i, FINDING_TITLE, -1);
      await fillInput(mech1.page, /Observations & Safety Impact|Description/i, 'Seal seepage observed on left rear strut', -1);
      await clickExactButton(mech1.page, 'SUBMIT FINDING');
      await waitForText(mech1.page, new RegExp(FINDING_TITLE), 12000);

      // Request Assistance & verify live card renders PENDING
      await scrollButtonIntoView(mech1.page, 'REQUEST ASSISTANCE');
      await clickExactButton(mech1.page, 'REQUEST ASSISTANCE');
      await waitForText(mech1.page, /DISPATCH REQUEST/i, 10000);
      await fillInput(mech1.page, /Assistance Details|Reason/i, ASSIST_REASON, -1);
      await clickExactButton(mech1.page, 'DISPATCH REQUEST');
      await waitForText(mech1.page, new RegExp(ASSIST_REASON), 12000);

      recordPass('Flow 6: Mechanic Operations + Requests + Assistance Card', 'Start/Pause/Resume + Part Request + Finding + Assistance verified');
    } catch (e) {
      await failStep(mech1.page, 'Flow_6_Mechanic_Execution', e);
    }

    // -------------------------------------------------------------------------
    // FLOW 7: Admin Floor Coordination (Assistance Helper + Findings -> Supp Estimate) + Part Issue
    // -------------------------------------------------------------------------
    let activeFlow7Page = admin.page;
    try {
      await navSidebar(admin.page, 'Workshop Floor');
      await waitForText(admin.page, /FLOOR ASSISTANCE|ASSISTANCE REQUESTS/i, 15000);
      await scrollPage(admin.page, 700);
      await waitForText(admin.page, new RegExp(ASSIST_REASON), 15000);

      // Assign Helper (Sergio Perez)
      await clickButtonInCardContaining(admin.page, new RegExp(ASSIST_REASON), /ASSIGN HELPER/i);
      await waitForText(admin.page, /SELECT HELPER|MECHANIC/i, 10000);
      await openCenteredDropdownByOrder(admin.page, -1, /Sergio Perez/i);
      await clickExactButton(admin.page, 'ASSIGN HELPER');
      await waitForText(admin.page, /ACCEPTED|Sergio Perez/i, 15000);

      // Verify Helper (Mech 2) sees task in My Work
      activeFlow7Page = mech2.page;
      await navSidebar(mech2.page, 'My Work');
      await waitForText(mech2.page, new RegExp(TEST_PLATE), 15000);
      activeFlow7Page = admin.page;

      // Admin marks assistance resolved
      await clickButtonInCardContaining(admin.page, new RegExp(ASSIST_REASON), /MARK RESOLVED/i);
      await waitSettle(admin.page, 1200);

      // Additional Findings section on Floor -> Mark Reviewed -> Open Review / Estimate -> Publish Supplementary Estimate
      await scrollPage(admin.page, 400);
      await waitForText(admin.page, new RegExp(FINDING_TITLE), 15000);
      await clickButtonInCardContaining(admin.page, new RegExp(FINDING_TITLE), /MARK REVIEWED/i);
      await waitSettle(admin.page, 1000);
      await clickButtonInCardContaining(admin.page, new RegExp(FINDING_TITLE), /OPEN REVIEW \/ ESTIMATE/i);
      await waitForSemButton(admin.page, 'CREATE SUPPLEMENTARY ESTIMATE', 15000, true);
      await clickExactButton(admin.page, 'CREATE SUPPLEMENTARY ESTIMATE');
      await waitForText(admin.page, /PUBLISH TO CUSTOMER/i, 10000);
      await fillInput(admin.page, /Description/i, `Rear Shock Replacement ${TS}`, -1);
      await fillInput(admin.page, /Unit Price/i, '450000', -1);
      await clickExactButton(admin.page, 'PUBLISH TO CUSTOMER');
      await waitSettle(admin.page, 1500);

      // Admin Part Requests: verify metadata + issue 3L
      await navSidebar(admin.page, 'Part Requests');
      await waitForText(admin.page, new RegExp(TEST_PART_NAME), 15000);
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PART_NAME), /ISSUE 3/i);
      await waitSettle(admin.page, 1500);

      recordPass('Flow 7: Admin Floor Assistance, Additional Findings & Part Issuance', 'Helper Sergio Perez notified, supplementary estimate published, 3L issued');
    } catch (e) {
      await failStep(activeFlow7Page, 'Flow_7_Floor_Coordination', e);
    }

    // -------------------------------------------------------------------------
    // FLOW 8: Supplementary Estimate Approval (in_progress) + Dispatch + Bounded Usage + Complete Work
    // -------------------------------------------------------------------------
    let activeFlow8Page = cust.page;
    try {
      // Customer sees Supplementary Estimate CTA while order is in_progress
      await navSidebar(cust.page, 'Live Tracking');
      if (await hasSemButton(cust.page, new RegExp(TEST_PLATE))) {
        await clickSemButton(cust.page, new RegExp(TEST_PLATE), 0).catch(() => {});
        await waitSettle(cust.page, 1000);
      }
      await waitForText(cust.page, /Supplementary Estimate/i, 15000);
      await clickExactButton(cust.page, 'Review & Approve Estimate');
      await waitForSemButton(cust.page, 'Authorize & Approve Estimate', 15000, true);
      await clickExactButton(cust.page, 'Authorize & Approve Estimate');
      await waitForSemButton(cust.page, 'Confirm Authorization', 10000, true);
      await clickExactButton(cust.page, 'Confirm Authorization');
      await waitForText(cust.page, /BACK TO REPAIR TRACKER/i, 15000);

      // Admin Floor now shows DISPATCH SUPPLEMENTARY -> dispatches -> hides again
      activeFlow8Page = admin.page;
      await navSidebar(admin.page, 'Workshop Floor');
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PLATE), /DISPATCH SUPPLEMENTARY/i);
      await waitForSemButton(admin.page, 'CONFIRM & DISPATCH WORK', 12000, true);
      for (let mIdx = 0; mIdx < 5; mIdx++) {
        if (!(await hasSemButton(admin.page, /Select Lead|Unassigned/i))) break;
        await openDropdownByLabelOrValue(admin.page, /Select Lead|Unassigned/i, /Max Verstappen/i, 0);
      }
      await clickExactButton(admin.page, 'CONFIRM & DISPATCH WORK');
      await waitSettle(admin.page, 1500);

      // Mechanic 1: Open RECORD USAGE -> strictly shows TEST_PART_NAME (Remaining issued: 3)
      activeFlow8Page = mech1.page;
      await navSidebar(mech1.page, 'My Work');
      await clickButtonInCardContaining(mech1.page, new RegExp(TEST_PLATE), /OPEN WORKSPACE/i);
      await waitForSemButton(mech1.page, 'RECORD USAGE', 15000, true);
      await clickExactButton(mech1.page, 'RECORD USAGE');
      await waitForText(mech1.page, /Remaining issued: 3/i, 10000);
      await fillInput(mech1.page, /Consumed/i, '2', -1);
      await fillInput(mech1.page, /Returned/i, '1', -1);
      await clickExactButton(mech1.page, 'CONFIRM USAGE');
      await waitForText(mech1.page, /Recorded 2 consumed, 1 returned/i, 12000);

      // GUARD CHECK: Re-opening RECORD USAGE now shows no remaining unrecorded issued parts
      await clickExactButton(mech1.page, 'RECORD USAGE');
      await waitForText(mech1.page, /No unrecorded issued parts/i, 8000);
      await clickSemButton(mech1.page, /CANCEL|CLOSE/i, -1).catch(() => mech1.page.keyboard.press('Escape'));
      await waitSettle(mech1.page, 400);

      // Complete all open tasks for TEST_PLATE (guard checked inside helper on completion)
      const doneCount = await completeAllActiveTasksOnWorkspace(mech1.page, TEST_PLATE);
      if (doneCount === 0) throw new Error('Expected at least 1 task completed');

      recordPass('Flow 8: Supplementary Approval, Bounded Usage & Complete Task Lock', `Consumed 2, returned 1; completed ${doneCount} tasks; workspace locked`);
    } catch (e) {
      await failStep(activeFlow8Page, 'Flow_8_Usage_Completion', e);
    }

    // -------------------------------------------------------------------------
    // FLOW 9: Admin Recorded Usage Ledger + QC Finality + Invoice + Payment + Handover + History + Viewports
    // -------------------------------------------------------------------------
    let activeFlow9Page = admin.page;
    try {
      // Admin Part Requests -> verify Recorded Part Usage & Returns ledger
      await navSidebar(admin.page, 'Part Requests');
      await scrollPage(admin.page, 700);
      await waitForText(admin.page, /RECORDED PART USAGE & RETURNS/i, 15000);
      await waitForText(admin.page, new RegExp(TEST_PART_NAME), 15000);

      // Admin Quality Control -> Pass All 5 -> Pass QC -> Verify QC Finalized Lock
      await navSidebar(admin.page, 'Quality Control');
      await waitForText(admin.page, new RegExp(TEST_PLATE), 15000);
      await clickSemButton(admin.page, new RegExp(TEST_PLATE), 0).catch(() => {});
      await waitSettle(admin.page, 800);
      if (await hasSemButton(admin.page, 'INITIALIZE QC INSPECTION', true)) {
        await clickExactButton(admin.page, 'INITIALIZE QC INSPECTION');
        await waitSettle(admin.page, 1200);
      }
      await scrollButtonIntoView(admin.page, 'PASS ALL 5 CHECKS').catch(() => {});
      await clickExactButton(admin.page, 'PASS ALL 5 CHECKS');
      await waitSettle(admin.page, 500);
      await scrollButtonIntoView(admin.page, 'PASS QUALITY CONTROL').catch(() => {});
      await clickExactButton(admin.page, 'PASS QUALITY CONTROL');
      await waitForText(admin.page, /OPEN INVOICES|GO TO INVOICES|QC PASSED|No Orders Awaiting Quality Control/i, 15000);
      if (await hasSemButton(admin.page, 'PASS QUALITY CONTROL', true)) {
        throw new Error(`GUARD VIOLATION: QC Pass button still visible after QC finalized!`);
      }

      // Admin Invoices -> Create Invoice
      await navSidebar(admin.page, 'Invoices & Billing');
      await waitForSemButton(admin.page, 'GENERATE INVOICE', 15000, false);
      await clickSemButton(admin.page, 'GENERATE INVOICE', 0);
      await openCenteredDropdownByOrder(admin.page, 0, new RegExp(TEST_PLATE));
      await clickExactButton(admin.page, 'CREATE INVOICE');
      await waitForText(admin.page, new RegExp(TEST_PLATE), 15000);

      // Customer Invoices & Payments -> Pay full online QRIS
      activeFlow9Page = cust.page;
      await navSidebar(cust.page, 'Invoices & Payments');
      await waitForText(cust.page, new RegExp(TEST_PLATE), 20000);
      await clickButtonInCardContaining(cust.page, new RegExp(TEST_PLATE), /PAY ONLINE/i);
      await waitForSemButton(cust.page, /CONFIRM PAYMENT|PAY NOW|COMPLETE PAYMENT/i, 12000);
      await scrollPage(cust.page, 350);
      await clickSemButton(cust.page, /CONFIRM PAYMENT|PAY NOW|COMPLETE PAYMENT/i, -1);
      await waitForText(cust.page, /No\. Invoice:|Payment completed/i, 20000);
      await waitSettle(cust.page, 800);
      if (await hasSemButton(cust.page, 'CLOSE', true)) {
        await clickExactButton(cust.page, 'CLOSE');
      } else if (await hasSemButton(cust.page, 'Close Preview', true)) {
        await clickExactButton(cust.page, 'Close Preview');
      }

      // Admin Vehicle Handover -> Verify All -> Complete Handover
      activeFlow9Page = admin.page;
      await navSidebar(admin.page, 'Vehicle Handover');
      await fillInput(admin.page, /Search/i, TEST_PLATE, 0).catch(() => {});
      await waitForText(admin.page, new RegExp(TEST_PLATE), 20000);
      await clickButtonInCardContaining(admin.page, new RegExp(TEST_PLATE), /Process Handover/i);
      await waitForSemButton(admin.page, 'Verify All', 15000, true);
      await clickExactButton(admin.page, 'Verify All');
      await scrollButtonIntoView(admin.page, 'COMPLETE HANDOVER & FINISH SERVICE').catch(() => scrollPage(admin.page, 700));
      await clickExactButton(admin.page, 'COMPLETE HANDOVER & FINISH SERVICE');
      await waitSettle(admin.page, 2000);

      // Customer Live Tracking -> Completed Service History
      activeFlow9Page = cust.page;
      await navSidebar(cust.page, 'Live Tracking');
      await scrollPage(cust.page, 600);
      await waitForText(cust.page, new RegExp(TEST_PLATE), 15000);

      // Responsive 375px + 1280px check & zero JS pageerrors
      for (const [tag, p] of [
        ['Admin 375px', admin.page],
        ['Mech1 375px', mech1.page],
        ['Cust 375px', cust.page],
      ]) {
        activeFlow9Page = p;
        await p.setViewportSize({ width: 375, height: 812 });
        await waitSettle(p, 600);
        await assertNoOverflow(p, tag);
      }

      if (pageErrors.length > 0) {
        throw new Error(`Uncaught browser page errors: ${pageErrors.join(' | ')}`);
      }

      recordPass('Flow 9: Usage Ledger, QC Finality, Invoice, Payment, Handover & 375px Audit', 'End-to-end M9 lifecycle closed with 0 errors and 0 overflow');
    } catch (e) {
      await failStep(activeFlow9Page, 'Flow_9_Final_Closure', e);
    }

    console.log(`\n=== ALL ${results.length} M9 E2E FLOWS PASSED CLEANLY ===\n`);
  } catch (err) {
    await cleanupStaleM9TestOrders(TEST_PLATE);
    throw err;
  } finally {
    await browser.close();
  }
}

main().catch((err) => {
  console.error('\nM9 E2E SUITE FAILED:', err);
  process.exit(1);
});
