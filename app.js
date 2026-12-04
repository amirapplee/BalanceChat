'use strict';
/* BalanceChat — کلاینت چت با چند پروایدر و کلید API و بالانس مصرف توکن */

const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => [...el.querySelectorAll(s)];
const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
const esc = s => String(s).replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const fmtN = n => n == null ? '—' : (n >= 1000000 ? (n/1e6).toFixed(1)+'M' : n >= 1000 ? (n/1000).toFixed(1)+'K' : String(Math.round(n)));
const fmtCost = c => !c ? '۰' : '$' + (c < 0.01 ? c.toFixed(4) : c.toFixed(2));
const norm = u => String(u || '').replace(/\/+$/, '');

const DEFAULT_PRICING = {
  'gpt-4o': {p:2.5, c:10}, 'gpt-4o-mini': {p:0.15, c:0.6},
  'gpt-4.1': {p:2, c:8}, 'gpt-4.1-mini': {p:0.4, c:1.6},
  'o3': {p:2, c:8}, 'o4-mini': {p:1.1, c:4.4},
  'claude-sonnet-4': {p:3, c:15}, 'claude-opus-4': {p:15, c:75},
  'gemini-2.5-pro': {p:1.25, c:10}, 'gemini-2.5-flash': {p:0.3, c:2.5},
  'deepseek-chat': {p:0.27, c:1.1}
};

function defaultState() {
  return {
    providers: [], conversations: [], activeId: null,
    settings: { strategy: 'least_used', failover: true, lastModel: null, pricing: JSON.parse(JSON.stringify(DEFAULT_PRICING)) }
  };
}

let state;
try { state = JSON.parse(localStorage.getItem('bc_state_v1')) || defaultState(); }
catch { state = defaultState(); }
if (!state.settings) state = defaultState();

const save = () => localStorage.setItem('bc_state_v1', JSON.stringify(state));
const getProv = id => state.providers.find(p => p.id === id);
const getConv = id => state.conversations.find(c => c.id === id);
const activeConv = () => getConv(state.activeId);

function ensureActive() {
  if (!getConv(state.activeId)) {
    const c = { id: uid(), title: 'گفتگوی جدید', createdAt: Date.now(), modelId: state.settings.lastModel || null, system: '', temperature: null, maxTokens: null, messages: [] };
    state.conversations.unshift(c);
    state.activeId = c.id;
    save();
  }
}
function newConversation() {
  const c = { id: uid(), title: 'گفتگوی جدید', createdAt: Date.now(), modelId: state.settings.lastModel || null, system: '', temperature: null, maxTokens: null, messages: [] };
  state.conversations.unshift(c);
  state.activeId = c.id;
  save(); renderAll();
  $('#messages').scrollTo(0, 0);
}
function deleteConversation(id) {
  state.conversations = state.conversations.filter(c => c.id !== id);
  if (state.activeId === id) state.activeId = state.conversations[0]?.id || null;
  ensureActive(); save(); renderAll();
}

/* ---------- Toast ---------- */
let toastTimer;
function toast(msg, ms = 2600) {
  const t = $('#toast'); t.textContent = msg; t.hidden = false;
  clearTimeout(toastTimer); toastTimer = setTimeout(() => t.hidden = true, ms);
}

/* ---------- Markdown (minimal) ---------- */
function inlineMd(s) {
  s = esc(s);
  s = s.replace(/`([^`\n]+)`/g, '<code>$1</code>');
  s = s.replace(/\*\*([^*\n]+)\*\*/g, '<b>$1</b>');
  s = s.replace(/(^|\W)\*([^*\n]+)\*(?=\W|$)/g, '$1<i>$2</i>');
  s = s.replace(/\[([^\]]+)\]\((https?:[^)\s]+)\)/g, '<a href="$2" target="_blank" rel="noopener">$1</a>');
  return s;
}
function md(text) {
  const parts = String(text).split(/```/);
  let html = '';
  for (let i = 0; i < parts.length; i++) {
    if (i % 2 === 1) { // code block
      let body = parts[i].replace(/^[a-zA-Z0-9_+-]*\n/, '');
      html += '<pre dir="ltr"><button class="copybtn">کپی</button><code>' + esc(body) + '</code></pre>';
    } else {
      const lines = parts[i].split('\n');
      let para = [], list = null;
      const flush = () => {
        if (list) { html += '<' + list + '>' + para.join('') + '</' + list + '>'; list = null; }
        else if (para.length) html += '<p>' + para.join('<br>') + '</p>';
        para = [];
      };
      for (const raw of lines) {
        const l = raw.trimEnd();
        const h = l.match(/^(#{1,4})\s+(.*)/);
        const li = l.match(/^\s*[-*]\s+(.*)/);
        const ol = l.match(/^\s*\d+[.)]\s+(.*)/);
        if (h) { flush(); html += '<h' + h[1].length + '>' + inlineMd(h[2]) + '</h' + h[1].length + '>'; }
        else if (li) { if (list !== 'ul') { flush(); list = 'ul'; } para.push('<li>' + inlineMd(li[1]) + '</li>'); }
        else if (ol) { if (list !== 'ol') { flush(); list = 'ol'; } para.push('<li>' + inlineMd(ol[1]) + '</li>'); }
        else if (!l.trim()) { flush(); }
        else { if (list) { flush(); } para.push(inlineMd(l)); }
      }
      flush();
    }
  }
  html = html.replace(/<p><\/p>/g, '');
  return html;
}

/* ---------- Balancing ---------- */
function candidatesFor(modelId) {
  const out = [];
  for (const p of state.providers) {
    if (p.enabled === false) continue;
    if (!p.serveAll && Array.isArray(p.models) && !p.models.includes(modelId)) continue;
    for (const k of p.keys || []) {
      if (k.disabled || !k.key) continue;
      out.push({ p, k });
    }
  }
  if (state.settings.strategy === 'round_robin') {
    out.sort((a, b) => (a.k.lastUsed || 0) - (b.k.lastUsed || 0));
  } else { // least_used: کم‌مصرف‌ترین کلید اول
    out.sort((a, b) => (a.k.tokens || 0) - (b.k.tokens || 0));
  }
  return out;
}
function keyLabel(cand) { return (cand.p.name || 'پروایدر') + ' / ' + (cand.k.label || 'کلید'); }

function recordUsage(cand, promptT, compT, estimate) {
  cand.k.tokens = (cand.k.tokens || 0) + promptT + compT;
  cand.k.requests = (cand.k.requests || 0) + 1;
  cand.k.lastUsed = Date.now();
  save();
}
function costOf(model, pt, ct) {
  const pr = state.settings.pricing || {};
  const key = Object.keys(pr).find(k => k === model) || Object.keys(pr).find(k => model.endsWith(k) || model.endsWith('/' + k));
  if (!key) return 0;
  return (pt * pr[key].p + ct * pr[key].c) / 1e6;
}
const estTok = s => Math.max(1, Math.ceil(String(s || '').length / 4));

/* ---------- Streaming request ---------- */
async function streamOnce(cand, messages, opts, onDelta, signal, withStreamOptions) {
  const body = {
    model: opts.model, messages, stream: true,
    temperature: opts.temperature ?? undefined,
    max_tokens: opts.maxTokens ?? undefined
  };
  if (withStreamOptions) body.stream_options = { include_usage: true };
  const res = await fetch(norm(cand.p.baseUrl) + '/chat/completions', {
    method: 'POST', signal,
    headers: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + cand.k.key },
    body: JSON.stringify(body)
  });
  if (!res.ok) {
    const txt = await res.text().catch(() => '');
    const e = new Error('HTTP ' + res.status + ' — ' + txt.slice(0, 300));
    e.status = res.status;
    if (res.status === 400 && /stream_options/i.test(txt)) e.retryWithoutStreamOptions = true;
    throw e;
  }
  const reader = res.body.getReader();
  const dec = new TextDecoder();
  let buf = '', text = '', usage = null, usageSeen = false;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    buf += dec.decode(value, { stream: true });
    let i;
    while ((i = buf.indexOf('\n')) >= 0) {
      const line = buf.slice(0, i).trim(); buf = buf.slice(i + 1);
      if (!line.startsWith('data:')) continue;
      const data = line.slice(5).trim();
      if (data === '[DONE]') continue;
      let j; try { j = JSON.parse(data); } catch { continue; }
      if (j.error) { const e = new Error(j.error.message || 'خطای سرور'); e.fatal = true; throw e; }
      if (j.usage) { usage = j.usage; usageSeen = true; }
      const d = j.choices && j.choices[0] && j.choices[0].delta;
      if (d && d.content) { text += d.content; onDelta(text); }
    }
  }
  let pt = usage ? usage.prompt_tokens : estTok(messages.map(m => m.content).join(' '));
  let ct = usage ? usage.completion_tokens : estTok(text);
  return { text, promptTokens: pt, completionTokens: ct, estimate: !usage };
}

async function sendToBalancedPool(messages, opts, onDelta, signal) {
  const cands = candidatesFor(opts.model);
  if (!cands.length) throw new Error('هیچ کلید فعالی برای مدل «' + opts.model + '» پیدا نشد. در تنظیمات، پروایدر و کلید اضافه کنید یا گزینه «سرو همه مدل‌ها» را فعال کنید.');
  let lastErr = null;
  const order = state.settings.failover ? cands : cands.slice(0, 1);
  for (const cand of order) {
    for (let attempt = 0; attempt < 2; attempt++) {
      try {
        const r = await streamOnce(cand, messages, opts, onDelta, signal, attempt === 0);
        recordUsage(cand, r.promptTokens, r.completionTokens, r.estimate);
        return { ...r, cand };
      } catch (err) {
        if (signal && signal.aborted) throw new Error('متوقف شد');
        if (err.name === 'AbortError') throw new Error('متوقف شد');
        if (err.fatal || attempt === 1) { lastErr = err; break; }
        if (err.retryWithoutStreamOptions) continue; // همان کلید، بدون stream_options
        lastErr = err; break;
      }
    }
    if (!state.settings.failover) break;
  }
  throw lastErr || new Error('درخواست ناموفق بود');
}

/* ---------- Send flow ---------- */
let abortCtrl = null, generating = false;

async function send(userText) {
  if (generating) return;
  ensureActive();
  const conv = activeConv();
  if (!conv.modelId) { toast('اول یک مدل انتخاب کنید'); openChatSettings(); return; }
  if (userText != null && !userText.trim()) return;

  const m = { id: uid(), role: 'user', content: userText.trim(), createdAt: Date.now() };
  conv.messages.push(m);
  if (conv.title === 'گفتگوی جدید') conv.title = userText.trim().slice(0, 32);
  save(); renderMessages(); renderSidebar();

  const payload = [];
  if (conv.system && conv.system.trim()) payload.push({ role: 'system', content: conv.system.trim() });
  for (const mm of conv.messages) if (mm.role === 'user' || mm.role === 'assistant') payload.push({ role: mm.role, content: mm.content });

  const a = { id: uid(), role: 'assistant', content: '', createdAt: Date.now(), meta: { model: conv.modelId } };
  conv.messages.push(a);
  abortCtrl = new AbortController();
  generating = true; setSendButton();
  let raf = null;
  const onDelta = text => { a.content = text; if (raf) return; raf = requestAnimationFrame(() => { raf = null; const el = $('#m-' + a.id + ' .bubble'); if (el) el.innerHTML = md(a.content); scrollBottom(); }); };

  try {
    const r = await sendToBalancedPool(payload, {
      model: conv.modelId,
      temperature: conv.temperature ?? undefined,
      maxTokens: conv.maxTokens ?? undefined
    }, onDelta, abortCtrl.signal);
    a.content = r.text;
    a.meta = {
      model: conv.modelId, provider: r.cand.p.name, keyLabel: r.cand.k.label || 'کلید',
      promptTokens: r.promptTokens, completionTokens: r.completionTokens,
      cost: costOf(conv.modelId, r.promptTokens, r.completionTokens),
      estimate: r.estimate
    };
  } catch (err) {
    const aborted = !!(abortCtrl && abortCtrl.signal.aborted) || err.name === 'AbortError' || /متوقف/.test(err.message || '');
    conv.messages.pop(); // حذف حباب دستیار
    if (aborted) {
      if (a.content) conv.messages.push(a); // متن نیمه‌کاره بماند
    } else {
      conv.messages.push({ id: uid(), role: 'error', content: '⛔ ' + (err.message || err), createdAt: Date.now() });
    }
  } finally {
    generating = false; abortCtrl = null; setSendButton();
    save(); renderMessages(); renderSidebar(); renderModelSelect(); scrollBottom();
  }
}
function setSendButton() {
  const b = $('#btnSend');
  b.classList.toggle('stop', generating);
  b.textContent = generating ? 'توقف' : 'ارسال';
}
function scrollBottom() { const c = $('#chat'); c.scrollTop = c.scrollHeight; }

/* ---------- Rendering ---------- */
function renderAll() { ensureActive(); renderSidebar(); renderModelSelect(); renderMessages(); }

function renderSidebar() {
  const list = $('#convList');
  list.innerHTML = state.conversations.map(c =>
    '<div class="conv-item ' + (c.id === state.activeId ? 'active' : '') + '" data-id="' + c.id + '">' +
    '<span class="t">' + esc(c.title) + '</span><button class="del" data-del="' + c.id + '">✕</button></div>'
  ).join('') || '<div class="muted" style="padding:10px">گفتگویی نیست</div>';
  const tot = state.providers.reduce((s, p) => s + (p.keys || []).reduce((x, k) => x + (k.tokens || 0), 0), 0);
  const req = state.providers.reduce((s, p) => s + (p.keys || []).reduce((x, k) => x + (k.requests || 0), 0), 0);
  $('#usageSummary').innerHTML = 'مصرف کل: ' + fmtN(tot) + ' توکن در ' + req + ' درخواست<br>' +
    (state.settings.strategy === 'round_robin' ? 'استراتژی: نوبتی' : 'استراتژی: کم‌مصرف‌ترین کلید') +
    (state.settings.failover ? ' + جابجایی در خطا' : '');
}

function renderModelSelect() {
  const conv = activeConv();
  const sel = $('#modelSelect');
  const byModel = new Map();
  for (const p of state.providers) {
    if (p.enabled === false) continue;
    for (const mid of p.models || []) {
      if (!byModel.has(mid)) byModel.set(mid, []);
      byModel.get(mid).push(p.name || 'پروایدر');
    }
  }
  const ids = [...byModel.keys()].sort();
  const opts = ids.map(mid => '<option value="' + esc(mid) + '">' + esc(mid) + (byModel.get(mid).length > 1 ? '  («' + byModel.get(mid).length + ' پروایدر»)' : '') + '</option>');
  if (conv.modelId && !ids.includes(conv.modelId)) opts.unshift('<option value="' + esc(conv.modelId) + '">' + esc(conv.modelId) + ' (دستی)</option>');
  sel.innerHTML = opts.length
    ? opts.join('')
    : '<option value="" disabled selected>مدلی نیست — تنظیمات</option>';
  if (conv.modelId && (ids.includes(conv.modelId) || opts.length !== ids.length)) sel.value = conv.modelId;
  else if (ids.length && !conv.modelId) { conv.modelId = ids[0]; state.settings.lastModel = conv.modelId; save(); sel.value = conv.modelId; }
  else if (!ids.length) sel.value = '';
}

function msgEl(m, conv) {
  const div = document.createElement('div');
  div.className = 'msg ' + m.role;
  div.id = 'm-' + m.id;
  let inner = '';
  if (m.role === 'user') inner = '<div class="bubble">' + inlineMd(m.content).replace(/\n/g, '<br>') + '</div>';
  else if (m.role === 'error') inner = '<div class="bubble">' + esc(m.content) + '</div>';
  else {
    inner = '<div class="bubble">' + (m.content ? md(m.content) : '<span class="muted">…</span>') + '</div>';
    let meta = '';
    if (m.meta && m.meta.model) {
      meta = esc(m.meta.model) + (m.meta.provider ? ' · ' + esc(m.meta.provider) + (m.meta.keyLabel ? '/' + esc(m.meta.keyLabel) : '') : '');
      if (m.meta.promptTokens != null) meta += ' · ↑' + fmtN(m.meta.promptTokens) + ' ↓' + fmtN(m.meta.completionTokens) + (m.meta.estimate ? '(تخمین)' : '') + ' · ' + fmtCost(m.meta.cost);
    }
    inner += '<div class="meta"><span>' + meta + '</span>' + (m.content ? '<button class="copy" data-copy="' + m.id + '">کپی متن</button>' : '') + '</div>';
  }
  div.innerHTML = inner;
  if (m.role === 'assistant' && m.content) {
    const last = conv.messages[conv.messages.length - 1];
    if (last && last.id === m.id && !generating) {
      const act = document.createElement('div');
      act.className = 'actions';
      act.innerHTML = '<button data-regen="1">⟳ تولید مجدد</button>';
      div.appendChild(act);
    }
  }
  return div;
}

function renderMessages() {
  const conv = activeConv();
  const box = $('#messages');
  box.innerHTML = '';
  if (!conv.messages.length) {
    box.innerHTML = '<div class="empty"><b>BalanceChat</b><span>چند پروایدر و چند کلید API اضافه کنید؛<br>مصرف توکن خودکار بین‌شان بالانس می‌شود.</span><button class="btn" id="emptySettings">افزودن پروایدر</button></div>';
  } else {
    for (const m of conv.messages) box.appendChild(msgEl(m, conv));
  }
}

/* ---------- Models fetch ---------- */
async function fetchModels(pid) {
  const p = getProv(pid); if (!p) return;
  toast('در حال دریافت مدل‌ها…', 8000);
  try {
    const res = await fetch(norm(p.baseUrl) + '/models', { headers: { 'Authorization': 'Bearer ' + ((p.keys || []).find(k => k.key) || {}).key || '' } });
    if (!res.ok) throw new Error('HTTP ' + res.status);
    const j = await res.json();
    const arr = j.data || j.models || [];
    const ids = arr.map(m => m.id || m.name).filter(Boolean);
    if (!ids.length) throw new Error('لیست خالی بود');
    p.models = [...new Set([...(p.models || []), ...ids])].sort();
    save(); renderSettingsTab(); renderModelSelect();
    toast(ids.length + ' مدل دریافت شد');
  } catch (e) {
    toast('دریافت مدل‌ها ناموفق: ' + e.message + ' (احتمالا CORS یا آدرس اشتباه — می‌توانید دستی اضافه کنید)', 5000);
  }
}

/* ---------- Settings modal ---------- */
let settingsTab = 'providers';

function openModal(html) {
  const root = $('#modalRoot');
  root.hidden = false;
  root.innerHTML = '<div class="modal">' + html + '</div>';
}
function closeModal() { $('#modalRoot').hidden = true; $('#modalRoot').innerHTML = ''; }

function openSettings() {
  openModal(
    '<div class="modal-head"><span>تنظیمات</span><button class="icon-btn" data-close="1">✕</button></div>' +
    '<div class="tabs" id="setTabs">' +
    ['providers|پروایدرها و کلیدها', 'balance|بالانس', 'costs|هزینه‌ها', 'about|درباره']
      .map(t => { const [id, label] = t.split('|'); return '<button data-tab="' + id + '" class="' + (settingsTab === id ? 'on' : '') + '">' + label + '</button>'; }).join('') +
    '</div><div class="modal-body" id="setBody"></div>'
  );
  renderSettingsTab();
}

function renderSettingsTab() {
  const body = $('#setBody'); if (!body) return;
  $$('#setTabs button').forEach(b => b.classList.toggle('on', b.dataset.tab === settingsTab));
  if (settingsTab === 'providers') body.innerHTML = provTab();
  else if (settingsTab === 'balance') body.innerHTML = balanceTab();
  else if (settingsTab === 'costs') body.innerHTML = costsTab();
  else body.innerHTML = aboutTab();
}

const PROVIDER_TEMPLATES = [
  ['OpenAI', 'https://api.openai.com/v1'], ['OpenRouter', 'https://openrouter.ai/api/v1'],
  ['Groq', 'https://api.groq.com/openai/v1'], ['DeepSeek', 'https://api.deepseek.com/v1'],
  ['LiteLLM', 'http://localhost:4000/v1'], ['Ollama', 'http://localhost:11434/v1'],
  ['کاستوم', '']
];

function maxTok() {
  let mx = 1;
  for (const p of state.providers) for (const k of p.keys || []) mx = Math.max(mx, k.tokens || 0);
  return mx;
}

function provTab() {
  const mx = maxTok();
  let h = '<div class="muted">هر پروایدر (سازگار با OpenAI) می‌تواند چند کلید داشته باشد. درخواست‌ها بین کلیدهای فعال «' + (state.settings.strategy === 'round_robin' ? 'نوبتی' : 'کم‌مصرف‌ترین') + '» بالانس می‌شوند. کلیدها فقط در همین مرورگر ذخیره می‌شوند.</div>';
  h += '<div class="row">' + PROVIDER_TEMPLATES.map((t, i) => '<button class="mini" data-tpl="' + i + '">+ ' + t[0] + '</button>').join('') + '</div>';
  for (const p of state.providers) {
    h += '<div class="card" data-pid="' + p.id + '">' +
      '<div class="card-head"><label class="switch"><input type="checkbox" data-act="penabled" ' + (p.enabled !== false ? 'checked' : '') + '>فعال</label>' +
      '<span class="name">' + esc(p.name || 'پروایدر') + '</span><button class="mini danger" data-act="pdel">حذف</button></div>' +
      '<div class="row"><label>نام</label><input data-act="pname" value="' + esc(p.name) + '"></div>' +
      '<div class="row"><label>Base URL</label><input data-act="purl" dir="ltr" value="' + esc(p.baseUrl) + '"></div>' +
      '<div class="row"><button class="mini primary" data-act="pmodels">دریافت مدل‌ها</button>' +
      '<label class="switch"><input type="checkbox" data-act="pserveall" ' + (p.serveAll ? 'checked' : '') + '>سرو همه مدل‌ها</label></div>' +
      (p.models && p.models.length ? '<div class="muted" dir="ltr">' + esc(p.models.slice(0, 6).join(', ')) + (p.models.length > 6 ? ' +' + (p.models.length - 6) : '') + '</div>' : '') +
      '<div class="row"><input data-act="paddmodels" dir="ltr" placeholder="افزودن دستی مدل‌ها (با کاما)"><button class="mini" data-act="paddmodelsbtn">+</button></div>' +
      '<hr>' +
      (p.keys || []).map(k =>
        '<div class="keyrow" data-kid="' + k.id + '">' +
        '<input data-kact="klabel" placeholder="برچسب" value="' + esc(k.label || '') + '" style="max-width:90px">' +
        '<input data-kact="kkey" type="password" dir="ltr" placeholder="sk-…" value="' + esc(k.key || '') + '">' +
        '<button class="mini" data-kact="kshow">👁</button>' +
        '<label class="switch"><input type="checkbox" data-kact="ktoggle" ' + (!k.disabled ? 'checked' : '') + '></label>' +
        '<button class="mini danger" data-kact="kdel">✕</button>' +
        '<div class="row grow"><span class="badge">' + fmtN(k.tokens || 0) + ' توکن · ' + (k.requests || 0) + ' req</span>' +
        '<div class="usagebar"><i style="width:' + Math.round(100 * (k.tokens || 0) / mx) + '%"></i></div>' +
        '<button class="mini" data-kact="kreset">صفر</button></div></div>'
      ).join('') +
      '<div class="row"><button class="mini primary" data-act="kadd">+ کلید جدید</button></div>' +
      '</div>';
  }
  if (!state.providers.length) h += '<div class="muted center">هنوز پروایدری نیست. از دکمه‌های بالا اضافه کنید.</div>';
  return h;
}

function balanceTab() {
  const s = state.settings;
  return '<div class="card"><b>استراتژی بالانس</b>' +
    '<label class="switch"><input type="radio" name="strat" value="least_used" ' + (s.strategy !== 'round_robin' ? 'checked' : '') + '> کم‌مصرف‌ترین کلید (مصرف توکن بین همه کلیدها و پروایدرها متعادل می‌شود)</label>' +
    '<label class="switch"><input type="radio" name="strat" value="round_robin" ' + (s.strategy === 'round_robin' ? 'checked' : '') + '> نوبتی (Round-Robin بر اساس آخرین استفاده)</label>' +
    '<hr><label class="switch"><input type="checkbox" id="failoverChk" ' + (s.failover ? 'checked' : '') + '> در خطا، کلید/پروایدر بعدی امتحان شود (Failover)</label>' +
    '<div class="muted">ترتیب نامزدها هر بار بر اساس استراتژی چیده می‌شود؛ اگر اولی خطا داد (کلید تمام‌شده، سهمیه، خطای شبکه) به بعدی می‌رود.</div></div>';
}

function costsTab() {
  const pr = state.settings.pricing;
  const used = new Set(state.conversations.flatMap(c => c.messages).map(m => m.meta && m.meta.model).filter(Boolean));
  let h = '<div class="muted">قیمت به دلار به‌ازای هر ۱ میلیون توکن. اگر مدل تعریف نشده باشد هزینه ۰ نمایش داده می‌شود.</div><div class="card">';
  const keys = [...new Set([...Object.keys(pr), ...used])];
  h += keys.map(k => '<div class="keyrow" data-pk="' + esc(k) + '"><input data-cact="cname" dir="ltr" value="' + esc(k) + '" style="flex:2">' +
    '<input data-cact="cp" type="number" step="any" dir="ltr" value="' + (pr[k] ? pr[k].p : '') + '" placeholder="ورودی"><input data-cact="cc" type="number" step="any" dir="ltr" value="' + (pr[k] ? pr[k].c : '') + '" placeholder="خروجی">' +
    '<button class="mini danger" data-cact="cdel">✕</button></div>').join('');
  h += '</div><div class="row"><button class="mini primary" data-cact="cadd">+ ردیف قیمت</button></div>';
  return h;
}

function aboutTab() {
  const tot = state.providers.reduce((s, p) => s + (p.keys || []).reduce((x, k) => x + (k.tokens || 0), 0), 0);
  return '<div class="card"><b>BalanceChat</b>' +
    '<div class="muted">کلاینت چت برای سرورهای سازگار با OpenAI (OpenAI، OpenRouter، Groq، DeepSeek، LiteLLM، Ollama و…). چند پروایدر و چند کلید با بالانس خودکار مصرف توکن و جابجایی در خطا.<br>' +
    'هیچ درخواستی به سرور دیگری جز پروایدرهایی که خودتان تعریف کرده‌اید فرستاده نمی‌شود. همه داده‌ها (گفتگوها، کلیدها) فقط در localStorage همین مرورگر است.<br>مصرف کل ثبت‌شده: ' + fmtN(tot) + ' توکن.</div>' +
    '<div class="row"><button class="mini" id="exportBtn">دانلود گفتگوها (JSON)</button>' +
    '<button class="mini danger" id="resetBtn">پاک کردن همه داده‌ها</button></div></div>';
}

/* ---------- Chat settings modal ---------- */
function openChatSettings() {
  const conv = activeConv();
  openModal(
    '<div class="modal-head"><span>تنظیمات گفتگو</span><button class="icon-btn" data-close="1">✕</button></div>' +
    '<div class="modal-body">' +
    '<div class="row"><label>عنوان</label><input id="csTitle" value="' + esc(conv.title) + '"></div>' +
    '<div class="row"><label>مدل (دستی)</label><input id="csModel" dir="ltr" value="' + esc(conv.modelId || '') + '" placeholder="مثلا gpt-4o-mini"></div>' +
    '<div class="muted">اگر همین شناسه مدل را چند پروایدر سرو کند، مصرف بین همه‌شان بالانس می‌شود.</div>' +
    '<div class="card"><b>System Prompt</b><textarea id="csSystem" rows="4" placeholder="مثلا: پاسخ‌ها را خلاصه و فارسی بده">' + esc(conv.system || '') + '</textarea></div>' +
    '<div class="row"><label>دما</label><input id="csTemp" type="number" step="0.1" min="0" max="2" value="' + (conv.temperature ?? '') + '" placeholder="پیش‌فرض"></div>' +
    '<div class="row"><label>حداکثر توکن</label><input id="csMax" type="number" min="1" value="' + (conv.maxTokens ?? '') + '" placeholder="پیش‌فرض"></div>' +
    '<div class="muted">توکن‌های این گفتگو: ' + fmtN(conv.messages.reduce((s, m) => s + ((m.meta?.promptTokens || 0) + (m.meta?.completionTokens || 0)), 0)) +
    ' · هزینه: ' + fmtCost(conv.messages.reduce((s, m) => s + (m.meta?.cost || 0), 0)) + '</div>' +
    '<div class="row"><button class="mini primary" id="csSave">ذخیره</button><button class="mini danger" id="csDelete">حذف گفتگو</button></div>' +
    '</div>'
  );
}

/* ---------- Events ---------- */
$('#btnMenu').onclick = () => { $('#sidebar').classList.add('open'); $('#sidebarOverlay').hidden = false; };
$('#btnCloseSide').onclick = closeSide; $('#sidebarOverlay').onclick = closeSide;
function closeSide() { $('#sidebar').classList.remove('open'); $('#sidebarOverlay').hidden = true; }
$('#btnNewChat').onclick = () => { newConversation(); closeSide(); };
$('#btnSettings').onclick = () => { closeSide(); openSettings(); };
$('#btnChatSettings').onclick = openChatSettings;
$('#modelSelect').onchange = e => {
  const conv = activeConv();
  if (e.target.value) { conv.modelId = e.target.value; state.settings.lastModel = conv.modelId; save(); }
};
$('#btnSend').onclick = () => {
  if (generating) { abortCtrl && abortCtrl.abort(); return; }
  const v = $('#input').value; $('#input').value = ''; autosize();
  send(v);
};
$('#input').addEventListener('keydown', e => { if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) { e.preventDefault(); $('#btnSend').onclick(); } });
function autosize() { const i = $('#input'); i.style.height = 'auto'; i.style.height = Math.min(i.scrollHeight, 140) + 'px'; }
$('#input').addEventListener('input', autosize);

/* Delegated: conversations */
$('#convList').addEventListener('click', e => {
  const del = e.target.closest('[data-del]');
  if (del) { deleteConversation(del.dataset.del); return; }
  const item = e.target.closest('.conv-item');
  if (item) { state.activeId = item.dataset.id; save(); renderAll(); closeSide(); }
});

/* Delegated: messages */
$('#messages').addEventListener('click', e => {
  const cb = e.target.closest('.copybtn');
  if (cb) { const code = cb.closest('pre').querySelector('code').textContent; navigator.clipboard?.writeText(code).then(() => toast('کپی شد', 900)); return; }
  const cp = e.target.closest('[data-copy]');
  if (cp) { const conv = activeConv(); const m = conv.messages.find(x => x.id === cp.dataset.copy); if (m) navigator.clipboard?.writeText(m.content).then(() => toast('کپی شد', 900)); return; }
  if (e.target.closest('[data-regen]')) {
    if (generating) return;
    const conv = activeConv();
    const last = conv.messages[conv.messages.length - 1];
    if (last && last.role === 'assistant') { conv.messages.pop(); save(); renderMessages(); send(null); }
    return;
  }
  const es = e.target.closest('#emptySettings');
  if (es) openSettings();
});

/* Delegated: modal */
$('#modalRoot').addEventListener('click', async e => {
  if (e.target.id === 'modalRoot' || e.target.closest('[data-close]')) { closeModal(); return; }
  const t = e.target.closest('[data-tab]');
  if (t) { settingsTab = t.dataset.tab; renderSettingsTab(); return; }

  // --- providers tab ---
  const card = e.target.closest('.card[data-pid]');
  if (card) {
    const p = getProv(card.dataset.pid); if (!p) return;
    const act = e.target.closest('[data-act]');
    if (act && !['INPUT', 'TEXTAREA', 'SELECT'].includes(act.tagName)) {
      const a = act.dataset.act;
      if (a === 'pdel') { state.providers = state.providers.filter(x => x.id !== p.id); }
      else if (a === 'pmodels') { fetchModels(p.id); return; }
      else if (a === 'kadd') { p.keys = p.keys || []; p.keys.push({ id: uid(), label: 'کلید ' + (p.keys.length + 1), key: '', tokens: 0, requests: 0 }); }
      else if (a === 'paddmodelsbtn') {
        const inp = card.querySelector('[data-act="paddmodels"]');
        if (inp && inp.value.trim()) { const ids = inp.value.split(',').map(s => s.trim()).filter(Boolean); p.models = [...new Set([...(p.models || []), ...ids])]; inp.value = ''; renderModelSelect(); }
      }
      save(); renderSettingsTab(); renderModelSelect(); renderSidebar(); return;
    }
    const krow = e.target.closest('.keyrow[data-kid]');
    if (krow) {
      const k = (p.keys || []).find(x => x.id === krow.dataset.kid); if (!k) return;
      const ka = e.target.closest('[data-kact]');
      if (ka) {
        const a = ka.dataset.kact;
        if (a === 'kdel') p.keys = p.keys.filter(x => x.id !== k.id);
        else if (a === 'ktoggle') k.disabled = !ka.checked;
        else if (a === 'kreset') { k.tokens = 0; k.requests = 0; }
        else if (a === 'kshow') { const f = krow.querySelector('[data-kact="kkey"]'); f.type = f.type === 'password' ? 'text' : 'password'; return; }
        save(); renderSettingsTab(); renderSidebar(); return;
      }
    }
  }
  const tpl = e.target.closest('[data-tpl]');
  if (tpl) {
    const [name, url] = PROVIDER_TEMPLATES[+tpl.dataset.tpl];
    state.providers.push({ id: uid(), name: url ? name : 'پروایدر دلخواه', baseUrl: url, enabled: true, serveAll: true, models: [], keys: [{ id: uid(), label: 'کلید ۱', key: '', tokens: 0, requests: 0 }] });
    save(); renderSettingsTab(); renderSidebar();
    if (!url) toast('نام و Base URL پروایدر کاستوم را وارد کنید', 4000);
    return;
  }

  // --- balance tab ---
  const strat = e.target.closest('input[name="strat"]');
  if (strat) { state.settings.strategy = strat.value; save(); renderSettingsTab(); renderSidebar(); return; }
  const fo = e.target.closest('#failoverChk');
  if (fo) { state.settings.failover = fo.checked; save(); renderSettingsTab(); return; }

  // --- costs tab ---
  const prow = e.target.closest('.keyrow[data-pk]');
  if (prow) {
    const old = prow.dataset.pk; const pr = state.settings.pricing;
    const ca = e.target.closest('[data-cact]');
    if (ca) {
      const a = ca.dataset.cact;
      if (a === 'cdel') { delete pr[old]; save(); renderSettingsTab(); return; }
      if (a === 'cadd') { return; }
    }
  }
  if (e.target.closest('[data-cact="cadd"]')) {
    state.settings.pricing['new-model'] = state.settings.pricing['new-model'] || { p: 0, c: 0 };
    save(); renderSettingsTab(); return;
  }

  // --- about tab ---
  if (e.target.closest('#exportBtn')) {
    const blob = new Blob([JSON.stringify(state.conversations, null, 2)], { type: 'application/json' });
    const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = 'balancechat-conversations.json'; a.click();
    return;
  }
  if (e.target.closest('#resetBtn')) {
    if (confirm('همه گفتگوها، پروایدرها و کلیدها پاک شوند؟')) { state = defaultState(); save(); closeModal(); renderAll(); }
    return;
  }
});

/* Save-on-blur for text inputs in settings */
$('#modalRoot').addEventListener('change', e => {  const el = e.target;
  const card = el.closest('.card[data-pid]');
  if (card) {
    const p = getProv(card.dataset.pid); if (!p) return;
    const act = el.dataset.act;
    if (act === 'pname') p.name = el.value;
    else if (act === 'purl') p.baseUrl = el.value.trim();
    else if (act === 'penabled') p.enabled = el.checked;
    else if (act === 'pserveall') p.serveAll = el.checked;
    const krow = el.closest('.keyrow[data-kid]');
    if (krow) {
      const k = (p.keys || []).find(x => x.id === krow.dataset.kid);
      if (k) { if (el.dataset.kact === 'klabel') k.label = el.value; if (el.dataset.kact === 'kkey') k.key = el.value.trim(); }
    }
    save(); renderSidebar(); return;
  }
  const prow = el.closest('.keyrow[data-pk]');
  if (prow && settingsTab === 'costs') {
    const old = prow.dataset.pk, pr = state.settings.pricing;
    if (el.dataset.cact === 'cname') {
      const v = el.value.trim();
      if (v && v !== old) { pr[v] = pr[old] || { p: 0, c: 0 }; delete pr[old]; prow.dataset.pk = v; save(); renderMessages(); }
    } else if (el.dataset.cact === 'cp') { (pr[old] = pr[old] || {}).p = parseFloat(el.value) || 0; save(); }
    else if (el.dataset.cact === 'cc') { (pr[old] = pr[old] || {}).c = parseFloat(el.value) || 0; save(); }
    return;
  }
});

/* Live-save while typing (بدون re-render تا فوکوس نپرد) */
$('#modalRoot').addEventListener('input', e => {
  const el = e.target;
  if (!['INPUT', 'TEXTAREA'].includes(el.tagName)) return;
  const card = el.closest('.card[data-pid]');
  if (card) {
    const p = getProv(card.dataset.pid); if (!p) return;
    if (el.dataset.act === 'pname') p.name = el.value;
    else if (el.dataset.act === 'purl') p.baseUrl = el.value.trim();
    const krow = el.closest('.keyrow[data-kid]');
    if (krow) {
      const k = (p.keys || []).find(x => x.id === krow.dataset.kid);
      if (k) { if (el.dataset.kact === 'klabel') k.label = el.value; else if (el.dataset.kact === 'kkey') k.key = el.value.trim(); }
    }
    save();
  }
});

/* Chat settings modal save */
$('#modalRoot').addEventListener('click', e => {
  if (e.target.id !== 'csSave' && !e.target.closest('#csSave')) return;
  const conv = activeConv();
  conv.title = $('#csTitle').value.trim() || conv.title;
  conv.modelId = $('#csModel').value.trim() || conv.modelId;
  conv.system = $('#csSystem').value;
  const t = $('#csTemp').value; conv.temperature = t === '' ? null : parseFloat(t);
  const mx = $('#csMax').value; conv.maxTokens = mx === '' ? null : parseInt(mx, 10);
  state.settings.lastModel = conv.modelId;
  save(); closeModal(); renderAll(); toast('ذخیره شد', 900);
});
$('#modalRoot').addEventListener('click', e => {
  if (e.target.id === 'csDelete' || e.target.closest('#csDelete')) { closeModal(); deleteConversation(activeConv().id); }
});

/* اولین ضربه روی دکمه‌های مودال با کیبورد باز هم کار کند (iOS) */
let touchStart = null;
$('#modalRoot').addEventListener('touchstart', e => { touchStart = { x: e.touches[0].clientX, y: e.touches[0].clientY }; }, { passive: true });
$('#modalRoot').addEventListener('touchend', e => {
  if (!touchStart) return;
  const dx = e.changedTouches[0].clientX - touchStart.x, dy = e.changedTouches[0].clientY - touchStart.y;
  if (Math.hypot(dx, dy) > 10) return; // اسکرول بود، کاری نکن
  const b = e.target.closest('button');
  if (!b) return;
  e.preventDefault();
  const guard = ev => { if (ev.isTrusted) { ev.stopPropagation(); ev.preventDefault(); } };
  $('#modalRoot').addEventListener('click', guard, true);
  setTimeout(() => $('#modalRoot').removeEventListener('click', guard, true), 400);
  b.click();
});

/* ---------- Init ---------- */
ensureActive();
renderAll();
setSendButton();
