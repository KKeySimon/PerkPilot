/* PerkPilot — Copilot Money UI/UX Client */

const state = {
  data: null,
  activeTab: 'perks',
  optMode: 'effective',
  merchantQuery: '',
  allianceFilter: 'All',
  includeSubs: false,
};

function fmtUSD(n, decimals = 0) {
  const num = Number(n || 0);
  const abs = Math.abs(num).toLocaleString('en-US', {
    minimumFractionDigits: decimals,
    maximumFractionDigits: decimals,
  });
  return (num < 0 ? '-$' : '$') + abs;
}

function fmtInt(n) {
  return Math.round(Number(n || 0)).toLocaleString('en-US');
}

function esc(s) {
  return String(s ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function shortCard(name) {
  return String(name || '')
    .replace('American Express® ', 'Amex ')
    .replace('Capital One ', '')
    .replace('Chase ', '')
    .replace(' Card', '')
    .replace(/®/g, '');
}

function cardDotColor(theme) {
  const map = {
    'amex-gold': '#eab64d',
    'venture-x': '#1773f2',
    'sapphire': '#4585f5',
    'citi-strata': '#0f9e5d',
    'prime-visa': '#59c7fa',
    'discover': '#d97706',
    'wf-red': '#e1384c',
  };
  return map[theme] || '#64748b';
}

function cleanPerkTitle(t) {
  return String(t || '').replace(/\s*\(\$[^)]+\)/g, '');
}

function toast(msg) {
  const el = document.getElementById('toast');
  el.textContent = msg;
  el.classList.remove('hidden');
  clearTimeout(toast._t);
  toast._t = setTimeout(() => el.classList.add('hidden'), 2200);
}

async function apiPost(url, body = {}) {
  const res = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  return res.json();
}

async function loadDashboard() {
  const res = await fetch('/api/dashboard');
  state.data = await res.json();
  renderAll();
}

function renderAll() {
  if (!state.data) return;
  renderPerks();
  renderOptimizer();
  renderPoints();
  renderRoi();
  renderWallet();
}

/* ---------------- 1. PERKS ---------------- */
function renderPerks() {
  const { perks, kpis } = state.data;
  const dueSoon = perks.filter((p) => p.status !== 'used' && !p.is_future_anniv && p.days_left <= 40);
  const multiYear = perks.filter((p) => p.status !== 'used' && (p.days_left > 40 || p.is_future_anniv));
  const claimed = perks.filter((p) => p.status === 'used');

  const claimedUSD = kpis.captured_2026;
  const dueUSD = kpis.expiring_soon_usd;
  const ratio = Math.min(100, Math.round((claimedUSD / Math.max(1, claimedUSD + dueUSD)) * 100));

  const renderRow = (p) => {
    const isUsed = p.status === 'used';
    const pct = Math.min(100, Math.round((p.used_amount / p.max_amount) * 100));
    let tint = '#1773f2';
    let dueTxt = p.expires_label;
    if (isUsed) {
      tint = '#0f9e5d';
      dueTxt = p.auto_detected ? 'Synced' : 'Done';
    } else if (p.is_future_anniv) {
      dueTxt = 'Yr 2';
    } else if (p.days_left === 0) {
      tint = '#e1384c';
      dueTxt = 'Today';
    } else if (p.days_left <= 7) {
      tint = '#e1384c';
      dueTxt = `${p.days_left}d left`;
    } else if (p.days_left <= 40) {
      tint = '#d97706';
      dueTxt = `${p.days_left}d left`;
    }

    return `
      <div class="cp-row" onclick="openPerkSheet(${p.user_card_id}, '${esc(p.perk_key)}')">
        <button class="cp-ring ${isUsed ? 'checked' : ''}" onclick="event.stopPropagation(); togglePerk(${p.user_card_id}, '${esc(p.perk_key)}', '${esc(p.period_key)}', ${p.max_amount}, ${isUsed ? 0 : p.max_amount})">
          ${isUsed ? `<svg viewBox="0 0 12 12" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M2.2 6.2l2.5 2.6 5.1-5.4"/></svg>` : ''}
        </button>
        <div class="cp-row-mid">
          <div class="cp-row-title ${isUsed ? 'muted' : ''}">${esc(cleanPerkTitle(p.title))}</div>
          <div class="cp-row-sub">
            <span class="cp-dot" style="background:${cardDotColor(p.card_theme)};margin:0;"></span>
            <span>${esc(shortCard(p.card_name))}${p.card_last4 && p.card_last4 !== 'APPL' ? ' ··' + esc(p.card_last4) : ''}</span>
            ${p.matched_tx_summary ? `<span class="${p.auto_detected ? 'c-mint' : ''}">· ${esc(p.matched_tx_summary)}</span>` : ''}
          </div>
        </div>
        <div class="cp-row-right">
          <div class="cp-row-val">
            <span class="${isUsed ? 'c-mint' : ''}">${fmtUSD(p.used_amount)}</span>
            <span class="c-muted">/ ${fmtUSD(p.max_amount)}</span>
          </div>
          <div class="cp-row-meta">
            <span class="${!isUsed && p.days_left <= 7 ? 'c-coral' : ''}">${esc(dueTxt)}</span>
            <div class="cp-microbar"><div style="width:${pct}%;background:${tint};"></div></div>
          </div>
        </div>
      </div>
    `;
  };

  document.getElementById('perksContent').innerHTML = `
    <div class="cp-hero">
      <div style="display:flex;justify-content:space-between;align-items:flex-end;">
        <div>
          <div class="cp-eyebrow">Left to Claim</div>
          <div class="cp-hero-num">${fmtUSD(dueUSD)}</div>
        </div>
        <div style="text-align:right;">
          <div class="cp-eyebrow">2026 Claimed</div>
          <div style="font-size:20px;font-weight:700;" class="c-mint">${fmtUSD(claimedUSD)}</div>
        </div>
      </div>
      <div class="cp-meter"><div class="cp-meter-fill" style="width:${Math.max(4, ratio)}%"></div></div>
      <div class="cp-legend">
        <span><i class="cp-dot" style="background:var(--mint)"></i>Auto-matched via Monarch</span>
        <span><i class="cp-dot" style="background:var(--amber)"></i>Due Nov 30 &amp; Dec 31</span>
      </div>
    </div>

    ${
      dueSoon.length
        ? `<div class="cp-section">
            <div class="cp-section-head"><span>Due Before Year-End</span><span>${fmtUSD(dueUSD)} left</span></div>
            <div class="cp-group">${dueSoon.map(renderRow).join('')}</div>
          </div>`
        : ''
    }

    ${
      multiYear.length
        ? `<div class="cp-section">
            <div class="cp-section-head"><span>Anniversary &amp; Multi-Year</span><span>${multiYear.length}</span></div>
            <div class="cp-group">${multiYear.map(renderRow).join('')}</div>
          </div>`
        : ''
    }

    ${
      claimed.length
        ? `<div class="cp-section">
            <div class="cp-section-head"><span>Claimed This Cycle</span><span>${fmtUSD(claimed.reduce((a, b) => a + b.used_amount, 0))}</span></div>
            <div class="cp-group">${claimed.map(renderRow).join('')}</div>
          </div>`
        : ''
    }
  `;
}

window.togglePerk = async (cid, key, period, maxAmt, nextAmt) => {
  await apiPost('/api/perks/toggle', {
    user_card_id: cid,
    perk_key: key,
    period_key: period,
    max_amount: maxAmt,
    used_amount: nextAmt,
  });
  await loadDashboard();
};

window.openPerkSheet = (cid, pkey) => {
  const p = state.data.perks.find((x) => x.user_card_id === cid && x.perk_key === pkey);
  if (!p) return;
  openSheet(`
    <h3>${esc(cleanPerkTitle(p.title))}</h3>
    <p class="sub">${esc(shortCard(p.card_name))} · ${esc(p.description)}</p>
    <div class="cp-field">
      <label>Claimed Amount (${esc(p.period_key)}, max ${fmtUSD(p.max_amount)})</label>
      <input type="number" id="sheetPerkAmt" step="0.01" min="0" max="${p.max_amount}" value="${p.used_amount}" />
    </div>
    <div class="cp-sheet-actions">
      <button class="cp-btn cp-btn-ghost" onclick="closeSheet()">Cancel</button>
      <button class="cp-btn cp-btn-primary" onclick="savePerkSheet(${p.user_card_id}, '${esc(p.perk_key)}', '${esc(p.period_key)}', ${p.max_amount})">Save</button>
    </div>
  `);
};

window.savePerkSheet = async (cid, pkey, period, maxAmt) => {
  const used = parseFloat(document.getElementById('sheetPerkAmt').value || '0');
  await apiPost('/api/perks/toggle', {
    user_card_id: cid,
    perk_key: pkey,
    period_key: period,
    max_amount: maxAmt,
    used_amount: used,
  });
  closeSheet();
  toast('Saved');
  await loadDashboard();
};

/* ---------------- 2. CATEGORIES (WALLET CHEAT SHEET) ---------------- */
function catVisual(key) {
  const map = {
    dining: ['#e1384c', '🍽'],
    groceries: ['#0f9e5d', '🛒'],
    online_grocery: ['#0f9e5d', '🛍'],
    amazon: ['#1773f2', '📦'],
    flights_direct: ['#7c3aed', '✈'],
    hotels_direct: ['#7c3aed', '🏨'],
    portal_travel: ['#7c3aed', '🧭'],
    transit_rideshare: ['#d97706', '🚇'],
    gas_ev: ['#d97706', '⚡'],
    phone_plan: ['#1773f2', '📱'],
    costco_wholesale: ['#1773f2', '🏬'],
    drugstores: ['#e1384c', '💊'],
    streaming: ['#7c3aed', '▶'],
    apple_pay: ['#64748b', ''],
    other: ['#64748b', '•'],
  };
  return map[key] || ['#1773f2', '•'];
}

function rankCardsForCat(catKey) {
  return state.data.cards
    .map((c) => {
      const mult = Number((c.multipliers && c.multipliers[catKey]) ?? 1.0);
      const eff = mult * c.cpp_valuation;
      return { ...c, mult, eff, accepted: mult > 0 };
    })
    .sort((a, b) => {
      if (a.accepted !== b.accepted) return a.accepted ? -1 : 1;
      if (state.optMode === 'raw') return b.mult - a.mult || b.eff - a.eff;
      return b.eff - a.eff || b.mult - a.mult;
    });
}

function renderOptimizer() {
  const { spend_categories, merchant_hints } = state.data;
  const q = state.merchantQuery.trim().toLowerCase();
  let matchedHint = null;
  let visible = spend_categories;

  if (q) {
    matchedHint = merchant_hints.find((h) => h.keywords.some((kw) => q.includes(kw) || kw.includes(q)));
    if (matchedHint) {
      visible = spend_categories.filter((c) => c.key === matchedHint.category);
    } else {
      visible = spend_categories.filter(
        (c) => c.label.toLowerCase().includes(q) || c.desc.toLowerCase().includes(q)
      );
    }
  }

  document.getElementById('optimizerContent').innerHTML = `
    ${
      matchedHint
        ? `<div class="cp-hero" style="padding:14px 16px;margin-bottom:16px;font-size:13px;color:var(--text-2);">
            ${esc(matchedHint.tip)}
          </div>`
        : ''
    }
    <div class="cp-section">
      <div class="cp-section-head">
        <span>Best Card By Category</span>
        <span>${state.optMode === 'effective' ? 'Est. Return' : 'Multiplier'}</span>
      </div>
      <div class="cp-group">
        ${visible
          .map((cat) => {
            const top = rankCardsForCat(cat.key)[0];
            const [color, glyph] = catVisual(cat.key);
            if (!top) return '';
            const multLabel = (top.mult % 1 === 0 ? top.mult.toFixed(0) : top.mult.toFixed(1)) + 'x';
            return `
              <div class="cp-row" onclick="openCatComparison('${esc(cat.key)}')">
                <div class="cp-squircle" style="background:${color}22;color:${color};">${glyph}</div>
                <div class="cp-row-mid">
                  <div class="cp-row-title">${esc(cat.label)}</div>
                  <div class="cp-row-sub">
                    <span class="cp-dot" style="background:${cardDotColor(top.card_theme)};margin:0;"></span>
                    <span>${esc(shortCard(top.nickname))}</span>
                  </div>
                </div>
                <div class="cp-row-right">
                  <div class="cp-row-val c-mint">${state.optMode === 'effective' ? top.eff.toFixed(1) + '%' : multLabel}</div>
                  <div class="cp-row-meta">${state.optMode === 'effective' ? multLabel + ' ' + esc(top.points_short_name) : top.eff.toFixed(1) + '% val'}</div>
                </div>
                <span class="cp-chevron">›</span>
              </div>
            `;
          })
          .join('')}
      </div>
    </div>
  `;
}

window.openCatComparison = (catKey) => {
  const cat = state.data.spend_categories.find((c) => c.key === catKey);
  const ranked = rankCardsForCat(catKey);
  openSheet(`
    <h3>${esc(cat?.label || '')}</h3>
    <p class="sub">${esc(cat?.desc || '')}</p>
    <div class="cp-group" style="background:var(--canvas);">
      ${ranked
        .map((r, i) => {
          const mStr = (r.mult % 1 === 0 ? r.mult.toFixed(0) : r.mult.toFixed(1)) + 'x';
          return `
            <div class="cp-row no-indent" style="cursor:default;${!r.accepted ? 'opacity:0.45;' : ''}">
              <span style="width:18px;font-size:12px;color:var(--text-3);font-weight:700;">${i + 1}</span>
              <div class="cp-row-mid">
                <div class="cp-row-title">${esc(shortCard(r.nickname))}</div>
                <div class="cp-row-sub">${esc(r.network)}</div>
              </div>
              <div class="cp-row-right">
                ${
                  r.accepted
                    ? `<div class="cp-row-val ${i === 0 ? 'c-mint' : ''}">${r.eff.toFixed(1)}%</div>
                       <div class="cp-row-meta">${mStr} ${esc(r.points_short_name)}</div>`
                    : `<div class="cp-row-val c-coral" style="font-size:12px;">Not accepted</div>`
                }
              </div>
            </div>
          `;
        })
        .join('')}
    </div>
    <div class="cp-sheet-actions">
      <button class="cp-btn cp-btn-primary" onclick="closeSheet()">Done</button>
    </div>
  `);
};

/* ---------------- 3. REWARDS & TRANSFERS (EARNED VS PAID) ---------------- */
function renderPoints() {
  const { points_programs, transfer_partners, cards, sub_trackers, kpis } = state.data;
  const walletProgs = new Set(cards.map((c) => c.points_program));

  // Optional completed SUB bonus points per card & program
  const subByCard = {};
  const subByProg = {};
  if (state.includeSubs) {
    for (const s of sub_trackers || []) {
      if (s.completed) {
        subByCard[s.user_card_id] = (subByCard[s.user_card_id] || 0) + s.bonus_amount;
        const cObj = cards.find((x) => x.id === s.user_card_id);
        if (cObj) {
          subByProg[cObj.points_program] = (subByProg[cObj.points_program] || 0) + s.bonus_amount;
        }
      }
    }
  }

  const progWithEarned = points_programs
    .map((p) => {
      const earnedPts = Math.max(0, p.auto_earned_2026 + p.manual_adjustment + (subByProg[p.program_key] || 0));
      const earnedUSD = earnedPts * (p.cpp_valuation / 100.0);
      return { ...p, earnedPts, earnedUSD };
    })
    .filter((p) => walletProgs.has(p.program_key) || p.earnedPts > 0)
    .sort((a, b) => b.earnedUSD - a.earnedUSD);

  const totalPtsUSD = progWithEarned.reduce((s, p) => s + p.earnedUSD, 0);
  const creditsUSD = kpis.captured_2026;
  const totalEarnedUSD = totalPtsUSD + creditsUSD;
  const feesPaidUSD = kpis.total_annual_fees;
  const spendPaidUSD = cards.reduce((s, c) => s + c.spend_2026, 0);
  const netUSD = totalEarnedUSD - feesPaidUSD;
  const earnedBarPct = Math.min(92, Math.max(12, Math.round((totalEarnedUSD / Math.max(1, totalEarnedUSD + feesPaidUSD)) * 100)));
  const avgReturnPct = spendPaidUSD > 0 ? (totalEarnedUSD / spendPaidUSD) * 100.0 : 0.0;

  const progMap = Object.fromEntries(progWithEarned.map((p) => [p.program_key, p]));
  const partners = transfer_partners.filter(
    (tp) => state.allianceFilter === 'All' || tp.alliance.includes(state.allianceFilter)
  );

  const subBtn = document.getElementById('btnToggleSubs');
  if (subBtn) subBtn.textContent = state.includeSubs ? 'SUBs Included' : '+ SUBs';

  document.getElementById('pointsContent').innerHTML = `
    <div class="cp-hero">
      <div style="display:flex;justify-content:space-between;align-items:flex-end;">
        <div>
          <div class="cp-eyebrow">Earned So Far</div>
          <div class="cp-hero-num c-mint">${fmtUSD(totalEarnedUSD)}</div>
          <div style="font-size:11px;color:var(--text-2);margin-top:3px;">
            ${fmtUSD(totalPtsUSD)} pts · ${fmtUSD(creditsUSD)} credits
          </div>
        </div>
        <div style="text-align:right;">
          <div class="cp-eyebrow">Fees Paid So Far</div>
          <div style="font-size:24px;font-weight:700;">${fmtUSD(feesPaidUSD)}</div>
          <div style="font-size:12px;font-weight:600;margin-top:2px;" class="${netUSD >= 0 ? 'c-mint' : 'c-coral'}">
            ${netUSD >= 0 ? '+' : ''}${fmtUSD(netUSD)} net
          </div>
        </div>
      </div>
      <div style="display:flex;gap:4px;height:8px;margin:15px 0 11px;">
        <div style="width:${earnedBarPct}%;background:var(--mint);border-radius:99px;"></div>
        <div style="flex:1;background:rgba(245,102,107,0.65);border-radius:99px;"></div>
      </div>
      <div class="cp-legend">
        <span>Card Spend Paid: ${fmtUSD(spendPaidUSD)}</span>
        <span class="c-mint">${avgReturnPct.toFixed(1)}% avg return</span>
      </div>
    </div>

    <div class="cp-section">
      <div class="cp-section-head"><span>Earned vs. Paid by Card</span><span>Earned / Net</span></div>
      <div class="cp-group">
        ${cards
          .map((c) => {
            const subUsd = ((subByCard[c.id] || 0) * c.cpp_valuation) / 100.0;
            const earned = c.credits_captured_2026 + c.pts_value_2026 + subUsd;
            const net = earned - c.annual_fee;
            return `
              <div class="cp-row" onclick="openRoiSheet(${c.id})">
                <div class="cp-card-swatch swatch-${esc(c.card_theme)}"></div>
                <div class="cp-row-mid">
                  <div class="cp-row-title">${esc(shortCard(c.nickname))}</div>
                  <div class="cp-row-sub">Paid ${fmtUSD(c.annual_fee)} fee · ${fmtUSD(c.spend_2026)} spend</div>
                </div>
                <div class="cp-row-right">
                  <div class="cp-row-val c-mint">+${fmtUSD(earned)}</div>
                  <div class="cp-row-meta ${net < 0 ? 'c-coral' : ''}">${net >= 0 ? '+' : ''}${fmtUSD(net)} net</div>
                </div>
              </div>
            `;
          })
          .join('')}
      </div>
    </div>

    <div class="cp-section">
      <div class="cp-section-head"><span>Points Earned So Far</span><span>Tap for ¢/pt</span></div>
      <div class="cp-group">
        ${progWithEarned
          .map(
            (p) => `
          <div class="cp-row no-indent" onclick="openPointsSheet('${esc(p.program_key)}')">
            <span class="cp-dot" style="background:${p.currency_type === 'transferable' ? 'var(--sky)' : 'var(--mint)'};width:8px;height:8px;margin:0;"></span>
            <div class="cp-row-mid">
              <div class="cp-row-title">${esc(p.name)}</div>
              <div class="cp-row-sub">Valued at ${p.cpp_valuation.toFixed(2)}¢/pt</div>
            </div>
            <div class="cp-row-right">
              <div class="cp-row-val">+${fmtInt(p.earnedPts)}</div>
              <div class="cp-row-meta c-mint">${fmtUSD(p.earnedUSD)}</div>
            </div>
          </div>
        `
          )
          .join('')}
      </div>
    </div>

    <div class="cp-section">
      <div class="cp-section-head">
        <span>Airline &amp; Hotel Transfer Ratios</span>
        <button onclick="syncTransferRatios()" style="background:none;border:none;color:var(--sky);font-size:11px;font-weight:600;cursor:pointer;">
          ↻ Sync Ratios (${esc((state.data.transfer_partner_feed && state.data.transfer_partner_feed.updated_at) || '2026-12-01')})
        </button>
      </div>
      <div style="margin-bottom:10px;">
        <div class="cp-seg">
          ${[
            ['All', `All (${((state.data.transfer_partner_feed && state.data.transfer_partner_feed.partners) || []).length})`],
            ['airline', 'Airlines'],
            ['hotel', 'Hotels'],
          ]
            .map(
              ([val, lbl]) =>
                `<button class="${state.allianceFilter === val ? 'active' : ''}" onclick="setAlliance('${val}')">${lbl}</button>`
            )
            .join('')}
        </div>
      </div>
      <div class="cp-group">
        ${(((state.data.transfer_partner_feed && state.data.transfer_partner_feed.partners) || []).filter(
          (tp) => state.allianceFilter === 'All' || tp.category === state.allianceFilter
        ))
          .map((tp) => {
            const isHotel = tp.category === 'hotel';
            const badgeBg = isHotel ? 'rgba(124,58,237,0.11)' : 'rgba(23,115,242,0.11)';
            const badgeFg = isHotel ? 'var(--lavender)' : 'var(--sky)';
            const pillColor = (prog, inW) => {
              if (!inW) return ['#94a3b8', '#eef2f6'];
              if (prog === 'amex_mr') return ['#d97706', 'rgba(217,119,6,0.11)'];
              if (prog === 'chase_ur') return ['#1773f2', 'rgba(23,115,242,0.11)'];
              if (prog === 'cap1_miles') return ['#0e7490', 'rgba(14,116,144,0.11)'];
              if (prog === 'citi_typ') return ['#0f9e5d', 'rgba(15,158,93,0.11)'];
              if (prog === 'wf_rewards') return ['#e1384c', 'rgba(225,56,76,0.11)'];
              return ['#7c3aed', 'rgba(124,58,237,0.11)'];
            };
            return `
              <div class="cp-row" style="flex-direction:column;align-items:stretch;gap:8px;" onclick="openPartnerSheet('${esc(tp.id)}')">
                <div style="display:flex;align-items:center;gap:11px;">
                  <div class="cp-squircle" style="background:${badgeBg};color:${badgeFg};font-size:10px;width:48px;height:26px;border-radius:7px;">${esc(tp.code)}</div>
                  <div class="cp-row-mid">
                    <div class="cp-row-title">${esc(tp.name)}</div>
                    <div class="cp-row-sub">
                      <span>${esc(tp.alliance)} · ${esc(tp.transfer_time)}</span>
                      ${tp.active_bonus ? `<span class="cp-cat-pill" style="background:rgba(15,158,93,0.12);color:var(--mint);">${esc(tp.active_bonus)}</span>` : ''}
                    </div>
                  </div>
                  <span class="cp-chevron">›</span>
                </div>
                <div style="display:flex;flex-wrap:wrap;gap:6px;padding-left:59px;">
                  ${(tp.ratios || [])
                    .map((r) => {
                      const inW = walletProgs.has(r.program);
                      const [fg, bg] = pillColor(r.program, inW);
                      return `<span style="font-size:11px;font-weight:600;color:${fg};background:${bg};padding:3px 8px;border-radius:7px;">${esc(r.label)} <strong>${esc(r.ratio_text)}</strong></span>`;
                    })
                    .join('')}
                </div>
              </div>
            `;
          })
          .join('')}
      </div>
    </div>
  `;
}

window.syncTransferRatios = async () => {
  toast('Checking live transfer ratios & bonuses...');
  const res = await apiPost('/api/transfer-partners/sync');
  if (res.ok) {
    toast(res.bonuses_found ? `Synced · ${res.bonuses_found} active bonus(es)` : 'Transfer ratios up to date');
    await loadDashboard();
  }
};

window.setAlliance = (a) => {
  state.allianceFilter = a;
  renderPoints();
};

window.openPointsSheet = (pkey) => {
  const p = state.data.points_programs.find((x) => x.program_key === pkey);
  if (!p) return;
  openSheet(`
    <h3>${esc(p.name)}</h3>
    <p class="sub">Synced 2026 spend earned +${fmtInt(p.auto_earned_2026)} points.</p>
    <div class="cp-field">
      <label>Valuation (¢ per point)</label>
      <input type="number" id="ptCppInput" step="0.05" value="${p.cpp_valuation}" />
    </div>
    <div class="cp-field">
      <label>Bonus / Adjustment Points</label>
      <input type="number" id="ptAdjInput" value="${p.manual_adjustment}" />
    </div>
    <div class="cp-sheet-actions">
      <button class="cp-btn cp-btn-ghost" onclick="closeSheet()">Cancel</button>
      <button class="cp-btn cp-btn-primary" onclick="savePointsSheet('${esc(pkey)}', ${p.auto_earned_2026})">Save</button>
    </div>
  `);
};

window.savePointsSheet = async (pkey, auto2026) => {
  const adj = parseInt(document.getElementById('ptAdjInput').value || '0', 10);
  await apiPost('/api/points/update', {
    program_key: pkey,
    target_balance: auto2026 + adj,
    cpp_valuation: parseFloat(document.getElementById('ptCppInput').value || '1.0'),
  });
  closeSheet();
  toast('Saved');
  await loadDashboard();
};

window.openPartnerSheet = (tpId) => {
  const list = (state.data.transfer_partner_feed && state.data.transfer_partner_feed.partners) || [];
  const tp = list.find((x) => x.id === tpId);
  if (!tp) return;
  const walletProgs = new Set(state.data.cards.map((c) => c.points_program));
  openSheet(`
    <h3>${esc(tp.name)}</h3>
    <p class="sub">${esc(tp.alliance)} · Transfer speed: ${esc(tp.transfer_time)}</p>
    <div class="cp-group" style="background:var(--canvas);margin-bottom:12px;">
      ${(tp.ratios || [])
        .map((r) => {
          const inW = walletProgs.has(r.program);
          return `
            <div class="cp-row no-indent" style="cursor:default;">
              <div class="cp-row-mid">
                <div class="cp-row-title">${esc(r.label)}</div>
                <div class="cp-row-sub ${inW ? 'c-mint' : ''}">${inW ? 'In your wallet' : 'Not in wallet'}</div>
              </div>
              <div class="cp-row-right">
                <div class="cp-row-val">${esc(r.ratio_text)}</div>
                <div class="cp-row-meta">1,000 → ${fmtInt(Math.round(1000 * r.multiplier))}</div>
              </div>
            </div>
          `;
        })
        .join('')}
    </div>
    <p class="sub" style="margin-bottom:0;">${esc(tp.sweet_spot)}</p>
    <div class="cp-sheet-actions">
      <button class="cp-btn cp-btn-primary" onclick="closeSheet()">Done</button>
    </div>
  `);
};

/* ---------------- 4. GOALS & EARNED VS FEE PAID ---------------- */
function renderRoi() {
  const { sub_trackers, cards, kpis } = state.data;
  const activeSubs = sub_trackers.filter((s) => !s.completed);
  const doneSubs = sub_trackers.filter((s) => s.completed);
  const net = kpis.portfolio_net_roi;

  document.getElementById('roiContent').innerHTML = `
    ${activeSubs
      .map(
        (s) => `
      <div class="cp-section">
        <div class="cp-section-head"><span>Active Spend Goal</span><span>By ${esc(s.deadline_date)}</span></div>
        <div class="cp-hero" style="margin-bottom:0;">
          <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;">
            <span style="font-size:13px;color:var(--text-2);font-weight:600;">${esc(shortCard(s.nickname))} ··${esc(s.last4)}</span>
            <span style="font-size:13px;font-weight:600;" class="c-amber">${fmtInt(s.bonus_amount)} ${esc(s.bonus_unit)}</span>
          </div>
          <div style="display:flex;align-items:baseline;gap:8px;">
            <span style="font-size:28px;font-weight:700;">${fmtUSD(s.current_spend)}</span>
            <span style="font-size:15px;color:var(--text-2);">paid of ${fmtUSD(s.target_spend)}</span>
          </div>
          <div class="cp-meter" style="background:rgba(15,23,42,0.07);">
            <div class="cp-meter-fill" style="width:${s.progress_pct}%;background:var(--amber);"></div>
          </div>
          <div class="cp-legend">
            <span>${fmtUSD(s.remaining_spend)} remaining (${s.days_left}d left)</span>
            <span>Excludes fees &amp; returns</span>
          </div>
        </div>
      </div>
    `
      )
      .join('')}

    <div class="cp-section">
      <div class="cp-section-head">
        <span>Earned vs. Fee Paid</span>
        <span class="${net >= 0 ? 'c-mint' : 'c-coral'}">${net >= 0 ? '+' : ''}${fmtUSD(net)} net</span>
      </div>
      <div class="cp-group">
        ${cards
          .map(
            (c) => `
          <div class="cp-row no-indent" onclick="openRoiSheet(${c.id})">
            <div class="cp-row-mid">
              <div class="cp-row-title">${esc(shortCard(c.nickname))}</div>
              <div class="cp-row-sub">
                Earned ${fmtUSD(c.earned_2026)} · Paid ${fmtUSD(c.annual_fee)} fee
              </div>
            </div>
            <div class="cp-row-right">
              <div class="cp-row-val ${c.hard_net_roi >= 0 ? 'c-mint' : 'c-coral'}">
                ${c.hard_net_roi >= 0 ? '+' : ''}${fmtUSD(c.hard_net_roi)}
              </div>
              <div class="cp-row-meta">${esc(c.roi_verdict)}</div>
            </div>
            <span class="cp-chevron">›</span>
          </div>
        `
          )
          .join('')}
      </div>
    </div>

    ${
      doneSubs.length
        ? `<div class="cp-section">
            <div class="cp-section-head"><span>Welcome Bonuses Earned in 2026</span><span>${doneSubs.length}</span></div>
            <div class="cp-group">
              ${doneSubs
                .map(
                  (s) => `
                <div class="cp-row no-indent" style="cursor:default;">
                  <div class="cp-row-mid">
                    <div class="cp-row-title">${esc(shortCard(s.nickname))}</div>
                    <div class="cp-row-sub">${fmtUSD(s.current_spend)} paid</div>
                  </div>
                  <div class="cp-row-right"><div class="cp-row-val c-mint">+${fmtInt(s.bonus_amount)} ${esc(s.bonus_unit)}</div></div>
                </div>
              `
                )
                .join('')}
            </div>
          </div>`
        : ''
    }
  `;
}

window.openRoiSheet = (cid) => {
  const c = state.data.cards.find((x) => x.id === cid);
  if (!c) return;
  openSheet(`
    <h3>${esc(shortCard(c.nickname))}</h3>
    <p class="sub">2026 Earned vs. Paid Ledger</p>
    <div class="cp-group" style="background:var(--canvas);">
      <div class="cp-row no-indent" style="cursor:default;"><div class="cp-row-mid">Credits Claimed</div><div class="cp-row-val c-mint">+${fmtUSD(c.credits_captured_2026)}</div></div>
      <div class="cp-row no-indent" style="cursor:default;"><div class="cp-row-mid">Spend Points (${fmtInt(c.pts_earned_2026)})</div><div class="cp-row-val c-sky">+${fmtUSD(c.pts_value_2026)}</div></div>
      <div class="cp-row no-indent" style="cursor:default;"><div class="cp-row-mid">Annual Fee Paid</div><div class="cp-row-val c-coral">-${fmtUSD(c.annual_fee)}</div></div>
      <div class="cp-row no-indent" style="cursor:default;"><div class="cp-row-mid">Card Spend Paid</div><div class="cp-row-val c-muted">${fmtUSD(c.spend_2026)}</div></div>
      <div class="cp-row no-indent" style="cursor:default;"><div class="cp-row-mid" style="font-weight:700;">Net Return vs. Fee</div><div class="cp-row-val ${c.hard_net_roi >= 0 ? 'c-mint' : 'c-coral'}">${c.hard_net_roi >= 0 ? '+' : ''}${fmtUSD(c.hard_net_roi)}</div></div>
    </div>
    <div class="cp-sheet-actions">
      <button class="cp-btn cp-btn-primary" onclick="closeSheet()">Done</button>
    </div>
  `);
};

/* ---------------- 5. ACCOUNTS (COPILOT WALLET & TRANSACTIONS) ---------------- */
function txPillColor(cat) {
  const c = String(cat || '').toLowerCase();
  if (c.includes('restaurant') || c.includes('cafe') || c.includes('alcohol')) return '#e1384c';
  if (c.includes('travel') || c.includes('taxi') || c.includes('car')) return '#7c3aed';
  if (c.includes('shopping')) return '#1773f2';
  if (c.includes('phone') || c.includes('sub') || c.includes('util')) return '#d97706';
  return '#0f9e5d';
}

function renderWallet() {
  const { cards, finicity_excluded, recent_transactions, simplefin } = state.data;
  const isSfin = simplefin && simplefin.connected;
  const totalBal = cards.reduce((s, c) => s + Math.abs(Math.min(0, c.current_balance || 0)), 0);

  document.getElementById('walletContent').innerHTML = `
    <div class="cp-section">
      <div class="cp-section-head"><span>Live Bank Sync</span><span>${isSfin ? 'Connected' : 'Setup'}</span></div>
      <div class="cp-group">
        <div class="cp-row" onclick="openSimpleFinSheet()">
          <div class="cp-squircle" style="background:${isSfin ? 'rgba(48,209,122,0.14)' : 'rgba(82,163,255,0.14)'};color:${isSfin ? 'var(--mint)' : 'var(--sky)'};">⇄</div>
          <div class="cp-row-mid">
            <div class="cp-row-title">SimpleFIN Bridge</div>
            <div class="cp-row-sub">${
              isSfin
                ? `Synced ${esc((simplefin.last_sync || '').slice(5, 16).replace('T', ' ')) || 'live'}`
                : 'Link Chase, Amex, CapOne, Citi, Discover &amp; Wells Fargo'
            }</div>
          </div>
          <div class="cp-row-right">
            <span style="font-size:12px;font-weight:600;" class="c-sky">${isSfin ? 'Manage' : 'Connect'}</span>
          </div>
          <span class="cp-chevron">›</span>
        </div>
      </div>
    </div>

    <div class="cp-section">
      <div class="cp-section-head"><span>Credit Cards</span><span>${fmtUSD(totalBal, 2)}</span></div>
      <div class="cp-group">
        ${cards
          .map((c) => {
            const bal = Math.abs(Math.min(0, c.current_balance || 0));
            return `
              <div class="cp-row" onclick="openEditCardSheet(${c.id})">
                <div class="cp-card-swatch swatch-${esc(c.card_theme)}"></div>
                <div class="cp-row-mid">
                  <div class="cp-row-title">${esc(shortCard(c.nickname))}</div>
                  <div class="cp-row-sub">${esc(c.issuer)}${c.last4 && c.last4 !== 'APPL' ? ' ··' + esc(c.last4) : ''}</div>
                </div>
                <div class="cp-row-right">
                  <div class="cp-row-val ${bal === 0 ? 'c-muted' : ''}">${fmtUSD(bal, 2)}</div>
                  <div class="cp-row-meta">${fmtUSD(c.spend_2026)} in '26</div>
                </div>
              </div>
            `;
          })
          .join('')}
        ${
          !isSfin && finicity_excluded && finicity_excluded.hidden_account_count > 0
            ? `<div class="cp-row" onclick="openSimpleFinSheet()">
                <div class="cp-squircle" style="width:36px;height:24px;border-radius:5px;background:rgba(245,173,46,0.14);color:var(--amber);font-size:12px;">+</div>
                <div class="cp-row-mid">
                  <div class="cp-row-sub">${esc(finicity_excluded.institutions.join(' & '))} hidden in Monarch</div>
                </div>
                <div class="cp-row-right"><span style="font-size:12px;font-weight:600;" class="c-sky">Sync via SimpleFIN</span></div>
              </div>`
            : ''
        }
      </div>
    </div>

    <div class="cp-section">
      <div class="cp-section-head"><span>Recent Transactions</span><span>${isSfin ? 'SimpleFIN' : 'Monarch Seed'}</span></div>
      <div class="cp-group">
        ${recent_transactions
          .slice(0, 25)
          .map((t) => {
            const color = txPillColor(t.category);
            return `
              <div class="cp-row no-indent" style="cursor:default;">
                <div class="cp-row-mid">
                  <div class="cp-row-title" style="font-weight:500;">${esc(t.merchant || 'Card Charge')}</div>
                  <div class="cp-row-sub" style="margin-top:4px;">
                    <span class="cp-cat-pill" style="background:${color}22;color:${color};">${esc(t.category)}</span>
                    <span>${esc(shortCard(t.card_name || ''))}</span>
                  </div>
                </div>
                <div class="cp-row-right">
                  ${
                    t.amount > 0
                      ? `<span class="cp-credit-badge">+${fmtUSD(t.amount, 2)}</span>`
                      : `<div class="cp-row-val">${fmtUSD(Math.abs(t.amount), 2)}</div>`
                  }
                  <div class="cp-row-meta">${esc(t.date.slice(5))}</div>
                </div>
              </div>
            `;
          })
          .join('')}
      </div>
    </div>
  `;
}

/* ---------------- SHEETS: ADD CARD, SUB, AWARDWALLET, SEATS.AERO ---------------- */
window.openSimpleFinSheet = () => {
  const sfin = state.data.simplefin || {};
  if (sfin.connected) {
    const disc = sfin.discovered || [];
    openSheet(`
      <h3>SimpleFIN Bridge</h3>
      <p class="sub">Select the cards that belong to your wallet. Unchecked household accounts are excluded.</p>
      ${
        disc.length
          ? `<div class="cp-group" style="background:var(--canvas);margin-bottom:12px;">
              ${disc
                .map(
                  (a) => `
                <div class="cp-row no-indent" onclick="toggleSfinAcct('${esc(a.id)}', ${!a.selected})">
                  <button class="cp-ring ${a.selected ? 'checked' : ''}">
                    ${a.selected ? `<svg viewBox="0 0 12 12" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M2.2 6.2l2.5 2.6 5.1-5.4"/></svg>` : ''}
                  </button>
                  <div class="cp-row-mid">
                    <div class="cp-row-title">${esc(a.name)}</div>
                    <div class="cp-row-sub">
                      <span>${esc(a.org_name)}${a.last4 ? ' ··' + esc(a.last4) : ''}</span>
                      ${a.owner_hint === 'primary' ? `<span class="c-mint">· Primary</span>` : a.owner_hint === 'household' ? `<span class="c-amber">· Household</span>` : ''}
                    </div>
                  </div>
                  <div class="cp-row-right"><div class="cp-row-val">${fmtUSD(Math.abs(a.balance), 2)}</div></div>
                </div>
              `
                )
                .join('')}
            </div>`
          : ''
      }
      <div class="cp-sheet-actions" style="justify-content:space-between;">
        <button class="cp-btn cp-btn-ghost" style="color:var(--coral);" onclick="disconnectSimpleFin()">Disconnect</button>
        <div style="display:flex;gap:8px;">
          <button class="cp-btn cp-btn-ghost" onclick="closeSheet()">Close</button>
          <button class="cp-btn cp-btn-primary" onclick="runSimpleFinSync()">Refresh</button>
        </div>
      </div>
    `);
  } else {
    openSheet(`
      <h3>Connect SimpleFIN</h3>
      <p class="sub">1. Create a Setup Token at <a href="https://beta-bridge.simplefin.org" target="_blank" rel="noopener" style="color:var(--sky);">beta-bridge.simplefin.org</a>.<br/>2. Paste the Base64 Setup Token below to claim your Access URL and sync live spend.</p>
      <div class="cp-field">
        <label>SimpleFIN Setup Token (or Access URL)</label>
        <textarea id="sfinTokenInput" rows="3" placeholder="aHR0cHM6Ly9iZXRhLWJyaWRnZS5zaW1wbGVmaW4ub3Jn..."></textarea>
      </div>
      <div id="sfinErr" style="font-size:12px;color:var(--coral);margin-bottom:6px;"></div>
      <div class="cp-sheet-actions">
        <button class="cp-btn cp-btn-ghost" onclick="closeSheet()">Cancel</button>
        <button class="cp-btn cp-btn-primary" id="btnClaimSfin" onclick="submitSimpleFinToken()">Claim &amp; Sync</button>
      </div>
    `);
  }
};

window.submitSimpleFinToken = async () => {
  const token = document.getElementById('sfinTokenInput').value.trim();
  if (!token) return;
  const btn = document.getElementById('btnClaimSfin');
  btn.textContent = 'Syncing...';
  btn.disabled = true;
  const res = await apiPost('/api/simplefin/connect', { token });
  if (!res.ok) {
    document.getElementById('sfinErr').textContent = res.error || 'Connection failed';
    btn.textContent = 'Claim & Sync';
    btn.disabled = false;
    return;
  }
  closeSheet();
  toast(`Synced ${res.cards_synced} card(s) via SimpleFIN`);
  await loadDashboard();
};

window.toggleSfinAcct = async (acctId, selected) => {
  await apiPost('/api/simplefin/toggle-account', { account_id: acctId, selected });
  await loadDashboard();
  openSimpleFinSheet();
};

window.runSimpleFinSync = async () => {
  const res = await apiPost('/api/simplefin/sync');
  closeSheet();
  toast(res.ok ? `Synced ${res.cards_synced} card(s)` : res.error || 'Sync error');
  await loadDashboard();
};

window.disconnectSimpleFin = async () => {
  await apiPost('/api/simplefin/disconnect');
  closeSheet();
  toast('Disconnected SimpleFIN');
  await loadDashboard();
};

window.openAddCardSheet = () => {
  openSheet(`
    <h3>Add Card</h3>
    <p class="sub">Select from the catalog to track benefits and multipliers.</p>
    <div class="cp-field">
      <label>Card</label>
      <select id="addCatId">
        ${state.data.catalog_presets
          .map((p) => `<option value="${esc(p.catalog_id)}" ${p.catalog_id === 'discover_it' ? 'selected' : ''}>${esc(p.name)} (${fmtUSD(p.annual_fee)})</option>`)
          .join('')}
      </select>
    </div>
    <div class="cp-field">
      <label>Last 4 Digits</label>
      <input type="text" id="addLast4" maxlength="4" placeholder="Optional" />
    </div>
    <div class="cp-sheet-actions">
      <button class="cp-btn cp-btn-ghost" onclick="closeSheet()">Cancel</button>
      <button class="cp-btn cp-btn-primary" onclick="submitAddCard()">Add</button>
    </div>
  `);
};

window.submitAddCard = async () => {
  await apiPost('/api/cards/add', {
    catalog_id: document.getElementById('addCatId').value,
    last4: document.getElementById('addLast4').value,
  });
  closeSheet();
  toast('Card added');
  await loadDashboard();
};

window.openEditCardSheet = (cid) => {
  const c = state.data.cards.find((x) => x.id === cid);
  if (!c) return;
  openSheet(`
    <h3>${esc(shortCard(c.nickname))}</h3>
    <p class="sub">${esc(c.highlights)}</p>
    <div class="cp-field">
      <label>Annual Fee ($)</label>
      <input type="number" id="edFee" value="${c.annual_fee}" />
    </div>
    <div class="cp-field">
      <label>Renewal Date</label>
      <input type="date" id="edRen" value="${esc(c.renewal_date || '')}" />
    </div>
    <div class="cp-sheet-actions" style="justify-content:space-between;">
      <button class="cp-btn cp-btn-ghost" style="color:var(--coral);" onclick="removeCard(${c.id})">Hide Card</button>
      <div style="display:flex;gap:8px;">
        <button class="cp-btn cp-btn-ghost" onclick="closeSheet()">Cancel</button>
        <button class="cp-btn cp-btn-primary" onclick="saveEditCard(${c.id}, '${esc(c.last4)}')">Save</button>
      </div>
    </div>
  `);
};

window.saveEditCard = async (cid, last4) => {
  await apiPost('/api/cards/update', {
    card_id: cid,
    annual_fee: parseFloat(document.getElementById('edFee').value || '0'),
    renewal_date: document.getElementById('edRen').value,
    last4,
  });
  closeSheet();
  toast('Saved');
  await loadDashboard();
};

window.removeCard = async (cid) => {
  await apiPost('/api/cards/delete', { card_id: cid });
  closeSheet();
  toast('Card hidden');
  await loadDashboard();
};

function openSubSheet() {
  openSheet(`
    <h3>Track Spend Goal</h3>
    <p class="sub">Monitor minimum spend toward a welcome bonus.</p>
    <div class="cp-field">
      <label>Card</label>
      <select id="subCid">
        ${state.data.cards.map((c) => `<option value="${c.id}">${esc(shortCard(c.nickname))}</option>`).join('')}
      </select>
    </div>
    <div class="cp-field"><label>Bonus Amount</label><input type="number" id="subAmt" value="90000" /></div>
    <div class="cp-field"><label>Currency</label><input type="text" id="subUnit" value="Amex MR" /></div>
    <div class="cp-field"><label>Minimum Spend ($)</label><input type="number" id="subTarget" value="6000" /></div>
    <div class="cp-field"><label>Deadline</label><input type="date" id="subDl" value="2027-04-20" /></div>
    <div class="cp-sheet-actions">
      <button class="cp-btn cp-btn-ghost" onclick="closeSheet()">Cancel</button>
      <button class="cp-btn cp-btn-primary" onclick="saveSubSheet()">Save</button>
    </div>
  `);
}

window.saveSubSheet = async () => {
  await apiPost('/api/sub/upsert', {
    user_card_id: parseInt(document.getElementById('subCid').value, 10),
    bonus_amount: parseInt(document.getElementById('subAmt').value || '0', 10),
    bonus_unit: document.getElementById('subUnit').value,
    target_spend: parseFloat(document.getElementById('subTarget').value || '0'),
    deadline_date: document.getElementById('subDl').value,
    manual_spend_adj: 0,
  });
  closeSheet();
  toast('Goal saved');
  await loadDashboard();
};

function openAwSheet() {
  openSheet(`
    <h3>Import AwardWallet</h3>
    <p class="sub">Paste CSV rows (Program,Balance) to update balances.</p>
    <div class="cp-field">
      <textarea id="awCsv" rows="5">Program,Balance\nAmerican Express Membership Rewards,104250\nChase Ultimate Rewards,68400\nCapital One,106500\nCiti ThankYou Rewards,93700</textarea>
    </div>
    <div class="cp-sheet-actions">
      <button class="cp-btn cp-btn-ghost" onclick="closeSheet()">Cancel</button>
      <button class="cp-btn cp-btn-primary" onclick="submitAw()">Import</button>
    </div>
  `);
}

window.submitAw = async () => {
  const res = await apiPost('/api/points/import-awardwallet', { content: document.getElementById('awCsv').value });
  closeSheet();
  toast(`Updated ${res.updated?.length || 0} balances`);
  await loadDashboard();
};

function openSeatsSheet() {
  openSheet(`
    <h3>Seats.aero Award Search</h3>
    <p class="sub">Query partner saver availability using your Seats.aero Pro key.</p>
    <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
      <div class="cp-field"><label>Origin</label><input type="text" id="saOrig" value="JFK" maxlength="3" /></div>
      <div class="cp-field"><label>Destination</label><input type="text" id="saDest" value="HND" maxlength="3" /></div>
    </div>
    <div class="cp-field">
      <label>Seats.aero Pro Key (Optional)</label>
      <input type="password" id="saKey" placeholder="Partner-Authorization key" />
    </div>
    <div id="saOut" style="margin-top:8px;"></div>
    <div class="cp-sheet-actions">
      <button class="cp-btn cp-btn-ghost" onclick="closeSheet()">Close</button>
      <button class="cp-btn cp-btn-primary" onclick="execSeatsSearch()">Search</button>
    </div>
  `);
}

window.execSeatsSearch = async () => {
  const key = document.getElementById('saKey').value.trim();
  if (key) await apiPost('/api/settings/seats-key', { api_key: key });
  const o = document.getElementById('saOrig').value.trim().toUpperCase();
  const d = document.getElementById('saDest').value.trim().toUpperCase();
  const out = document.getElementById('saOut');
  out.innerHTML = `<p class="sub">Searching ${esc(o)} → ${esc(d)}...</p>`;
  const r = await (await fetch(`/api/seats-aero/search?origin=${encodeURIComponent(o)}&dest=${encodeURIComponent(d)}`)).json();
  if (!r.ok) {
    out.innerHTML = `<p class="sub">${esc(r.error)}</p>`;
    return;
  }
  out.innerHTML = `<div class="cp-group" style="background:var(--canvas);">${(r.results || [])
    .slice(0, 8)
    .map(
      (row) => `
      <div class="cp-row no-indent" style="cursor:default;">
        <div class="cp-row-mid"><div class="cp-row-title">${esc(row.Source)}</div><div class="cp-row-sub">${esc(row.Date)}</div></div>
        <div class="cp-row-right"><div class="cp-row-val c-mint">${row.JAvailable ? 'Biz · ' + esc(row.JMileageCost) : row.YAvailable ? 'Econ · ' + esc(row.YMileageCost) : '—'}</div></div>
      </div>`
    )
    .join('')}</div>`;
};

function openSheet(html) {
  document.getElementById('modalContent').innerHTML = html;
  document.getElementById('modalBackdrop').classList.remove('hidden');
}

window.closeSheet = () => document.getElementById('modalBackdrop').classList.add('hidden');

function switchTab(tab) {
  state.activeTab = tab;
  document.querySelectorAll('.cp-view').forEach((v) => v.classList.remove('active'));
  document.getElementById(`view-${tab}`)?.classList.add('active');
  document.querySelectorAll('.cp-nav-btn, .cp-tab').forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
  window.scrollTo({ top: 0 });
}

document.addEventListener('DOMContentLoaded', () => {
  document.querySelectorAll('.cp-nav-btn, .cp-tab').forEach((b) =>
    b.addEventListener('click', () => switchTab(b.dataset.tab))
  );

  document.getElementById('modalBackdrop').addEventListener('click', (e) => {
    if (e.target.id === 'modalBackdrop') closeSheet();
  });

  ['btnSidebarAdd', 'btnPerksAdd', 'btnWalletAdd'].forEach((id) =>
    document.getElementById(id)?.addEventListener('click', openAddCardSheet)
  );

  ['btnSidebarSync', 'btnWalletSync'].forEach((id) =>
    document.getElementById(id)?.addEventListener('click', async () => {
      await apiPost('/api/sync/monarch');
      toast('Synced with Monarch');
      await loadDashboard();
    })
  );

  document.querySelectorAll('#optSeg button').forEach((btn) =>
    btn.addEventListener('click', () => {
      document.querySelectorAll('#optSeg button').forEach((b) => b.classList.remove('active'));
      btn.classList.add('active');
      state.optMode = btn.dataset.mode;
      renderOptimizer();
    })
  );

  const mIn = document.getElementById('merchantInput');
  const mCl = document.getElementById('merchantClear');
  mIn.addEventListener('input', () => {
    state.merchantQuery = mIn.value;
    mCl.classList.toggle('hidden', !mIn.value);
    renderOptimizer();
  });
  mCl.addEventListener('click', () => {
    mIn.value = '';
    state.merchantQuery = '';
    mCl.classList.add('hidden');
    renderOptimizer();
  });

  document.getElementById('btnSubAdd').addEventListener('click', openSubSheet);
  document.getElementById('btnToggleSubs')?.addEventListener('click', () => {
    state.includeSubs = !state.includeSubs;
    renderPoints();
  });
  document.getElementById('btnSeatsModal').addEventListener('click', openSeatsSheet);

  loadDashboard();
});
