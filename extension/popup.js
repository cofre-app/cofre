import { onPage } from './page.js';

const HOST = 'dev.cofre.bridge';
const t = (key, ...args) => chrome.i18n.getMessage(key, args);
const main = document.getElementById('main');

function el(tag, className, text) {
  const e = document.createElement(tag);
  if (className) e.className = className;
  if (text) e.textContent = text; // never HTML: titles come from the vault
  return e;
}

function show(...nodes) {
  main.replaceChildren(...nodes.map((n) => (typeof n === 'string' ? el('p', '', n) : n)));
}

function openButton() {
  const b = el('button', 'primary', t('open'));
  b.addEventListener('click', async () => {
    await ask({ type: 'open' });
    window.close();
  });
  return b;
}

async function ask(message) {
  try {
    return await chrome.runtime.sendNativeMessage(HOST, message);
  } catch (e) {
    return { status: /not found|forbidden/i.test(String(e?.message)) ? 'notInstalled' : 'error' };
  }
}

// A secret this browser made up; Cofre remembers it once the user allows it.
async function token() {
  await chrome.storage.local.setAccessLevel({ accessLevel: 'TRUSTED_CONTEXTS' });
  const saved = await chrome.storage.local.get('token');
  if (saved.token) return saved.token;
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  const made = [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('');
  await chrome.storage.local.set({ token: made });
  return made;
}

const isLocal = (host) => /^(localhost|127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|\[::1\])/.test(host) ||
  !host.includes('.') || host.endsWith('.local');

/** The page in |tab| (or a frame of the same site) with the login boxes. */
async function findBoxes(tab, origin) {
  const results = await chrome.scripting.executeScript({
    target: { tabId: tab.id, allFrames: true }, func: onPage, args: [origin, null],
  });
  const found = results.filter((r) => r.result && (r.result.user || r.result.password || r.result.typed));
  return found.find((r) => r.result.focused) || found.find((r) => r.result.typed) || found.find((r) => r.result.password && r.frameId === 0) ||
    found.find((r) => r.result.password) || found[0] || null;
}

async function fill(tab, page, request, entry) {
  show(t('working'));
  const boxes = await findBoxes(tab, page.origin);
  if (!boxes) return show(t('noFields'));
  const login = await ask({ ...request, type: 'login', entry: entry.id });
  if (login?.status !== 'ok') return showStatus(login?.status);
  let done = null;
  try {
    // By document id: if the page was replaced meanwhile, nothing is filled.
    const [result] = await chrome.scripting.executeScript({
      target: { tabId: tab.id, documentIds: [boxes.documentId] },
      func: onPage,
      args: [page.origin, { user: login.user, password: boxes.result.password ? login.password : '' }],
    });
    done = result?.result;
  } catch { /* handled below */ }
  if (!done || (!done.user && !done.password)) return show(t('pageChanged'));
  if (done.password) {
    show(t(done.user ? 'filled' : 'filledPassword'));
    setTimeout(() => window.close(), 900);
  } else {
    show(t('filledUser'));
  }
}

function button(className, text, action) {
  const b = el('button', className, text);
  b.addEventListener('click', () => action().catch(() => show(t('error'))));
  return b;
}

async function save(request, typed, entry) {
  show(t('working'));
  const message = { ...request, type: 'save', user: typed.user, password: typed.password };
  if (entry) message.entry = entry.id;
  const reply = await ask(message);
  if (reply?.status === 'ok') return show(t('finishInCofre'));
  if (reply?.status === 'busy') return show(t('busy'));
  showStatus(reply?.status);
}

/** Offers to save the login typed on the page. Nothing is saved from here: Cofre shows it first. */
function saveOffer(page, request, typed, entries) {
  const sameUser = entries.filter((e) => typed.user && e.user.trim().toLowerCase() === typed.user.toLowerCase());
  const update = sameUser.length ? sameUser : entries;
  const updateFirst = sameUser.length > 0 || (!typed.user && entries.length === 1);
  const buttons = update.map((e) => [t('saveUpdate', e.title || t('noTitle')), e]);
  buttons.splice(updateFirst ? 1 : 0, 0, [t('saveNew'), null]);
  const box = el('div', 'buttons');
  buttons.forEach(([text, entry], i) =>
    box.append(button(i === 0 ? 'primary' : 'secondary', text, () => save(request, typed, entry))));
  return [el('p', '', t('saveQuestion')), el('p', 'muted', [page.host, typed.user].filter(Boolean).join(' · ')), box];
}

function showStatus(status) {
  if (status === 'locked' || status === 'notRunning') return show(t(status), openButton());
  if (['approvalNeeded', 'declined', 'notInstalled'].includes(status)) return show(t(status));
  show(t('error'));
}

async function run() {
  show(t('working'));
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  let page;
  try { page = new URL(tab.url); } catch { return show(t('notAPage')); }
  if (page.protocol !== 'https:' && page.protocol !== 'http:') return show(t('notAPage'));

  const isEdge = navigator.userAgentData?.brands.some((b) => b.brand === 'Microsoft Edge');
  // Only the site, not the full address: the rest can hold private details.
  const request = { token: await token(), browser: isEdge ? 'Edge' : 'Chrome', url: page.origin };
  const found = await ask({ ...request, type: 'find' });
  if (found?.status !== 'ok') return showStatus(found?.status);

  const openHttp = page.protocol === 'http:' && !isLocal(page.hostname);
  const { entries } = found;
  const warning = openHttp ? [el('p', 'warning', t('notSecure'))] : [];

  // A password already typed on the page: offer to save it, unless Cofre has it.
  const typed = (await findBoxes(tab, page.origin).catch(() => null))?.result.typed;
  const top = [];
  if (typed?.differ) {
    top.push(el('p', '', t('passwordsDiffer')));
  } else if (typed) {
    const check = await ask({ ...request, type: 'check', user: typed.user, password: typed.password });
    if (check?.status !== 'ok') return showStatus(check?.status);
    top.push(...(check.saved ? [el('p', '', t('alreadySaved'))] : saveOffer(page, request, typed, entries)));
  }

  if (entries.length === 0) {
    if (typed) return show(...warning, ...top);
    return show(t('noMatch', page.host), el('p', 'muted', t(openHttp ? 'noMatchHttp' : 'noMatchHint')),
      el('p', 'muted', t('howToSave')));
  }
  if (entries.length === 1 && !openHttp && !typed) return fill(tab, page, request, entries[0]);

  const list = el('ul');
  for (const entry of entries) {
    const b = el('button');
    b.append(el('span', 'title', entry.title || t('noTitle')),
      el('span', 'muted', [entry.user, entry.folder].filter(Boolean).join(' · ')));
    b.addEventListener('click', () => fill(tab, page, request, entry).catch(() => show(t('error'))));
    const li = el('li');
    li.append(b);
    list.append(li);
  }
  show(...warning, ...top, el('p', typed ? 'muted or' : 'muted', typed ? t('orFill') : t('choose', page.host)), list);
  main.querySelector('button').focus();
}

run().catch(() => show(t('noFields'))); // pages extensions may not touch, like the web store
