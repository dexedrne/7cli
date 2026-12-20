import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { homedir } from 'node:os';

export const MODES = ['hide', 'soft', 'milady', 'coal', 'bible'];

const VERSES = [
  ['Proverbs 17:28', 'Even a fool who keeps silent is considered wise.'],
  ['Ecclesiastes 3:7', 'A time to keep silence, and a time to speak.'],
  ['Proverbs 10:19', 'When words are many, transgression is not lacking.'],
  ['Proverbs 15:1', 'A soft answer turns away wrath, but a harsh word stirs up anger.'],
  ['Psalms 46:10', 'Be still, and know that I am God.'],
  ['James 1:19', 'Let every person be quick to hear, slow to speak, slow to anger.'],
  ['Proverbs 21:23', 'Whoever keeps his mouth and his tongue keeps himself out of trouble.'],
  ['Matthew 5:9', 'Blessed are the peacemakers, for they shall be called sons of God.'],
];

export function prefsPath(env = process.env) {
  if (env.SEVENCLI_PREFS) return env.SEVENCLI_PREFS;
  const base = env.XDG_CONFIG_HOME || join(homedir(), '.config');
  return join(base, '7cli', 'prefs.json');
}

function emptyPrefs() {
  return {
    mode: 'soft',
    paused: false,
    hideFiles: false,
    bell: true,
    notify: false,
    log: false,
    logPath: null,
    lastUpdateCheck: 0,
    muted: {},      // handle -> { mode?: string, files?: boolean }
    keywords: [],   // { word: string, whole: boolean }[]
    alerts: [],     // string[]
    avoided: { total: 0, stamps: [] }, // timestamps of last 7d + all-time total
  };
}

export function loadPrefs(file = prefsPath()) {
  try {
    if (!existsSync(file)) return emptyPrefs();
    const raw = JSON.parse(readFileSync(file, 'utf8'));
    const p = emptyPrefs();
    if (MODES.includes(raw.mode)) p.mode = raw.mode;
    p.paused = !!raw.paused;
    p.hideFiles = !!raw.hideFiles;
    p.bell = raw.bell !== false;
    p.notify = !!raw.notify;
    p.log = !!raw.log;
    p.logPath = typeof raw.logPath === 'string' && raw.logPath.trim() ? raw.logPath.trim() : null;
    p.lastUpdateCheck = Number(raw.lastUpdateCheck) || 0;
    if (raw.muted && typeof raw.muted === 'object') {
      for (const [k, v] of Object.entries(raw.muted)) {
        const h = String(k).toLowerCase().replace(/^[@~]/, '');
        if (!h) continue;
        p.muted[h] = {
          ...(v && MODES.includes(v.mode) ? { mode: v.mode } : {}),
          ...(v && v.files ? { files: true } : {}),
        };
      }
    }
    if (Array.isArray(raw.keywords)) {
      for (const k of raw.keywords) {
        const w = typeof k === 'string' ? k.trim() : typeof k?.word === 'string' ? k.word.trim() : '';
        if (w) p.keywords.push({ word: w.toLowerCase(), whole: !!k?.whole });
      }
    }
    if (Array.isArray(raw.alerts)) {
      p.alerts = raw.alerts.map((w) => String(w).trim().toLowerCase()).filter(Boolean);
    }
    if (raw.avoided && typeof raw.avoided === 'object') {
      p.avoided.total = Math.max(0, Number(raw.avoided.total) || 0);
      const cut = Date.now() - 7 * 86400_000;
      p.avoided.stamps = Array.isArray(raw.avoided.stamps)
        ? raw.avoided.stamps.filter((t) => typeof t === 'number' && t >= cut).slice(-5000)
        : [];
    }
    return p;
  } catch {
    return emptyPrefs();
  }
}

export function savePrefs(p, file = prefsPath()) {
  mkdirSync(dirname(file), { recursive: true, mode: 0o700 });
  writeFileSync(file, JSON.stringify(p, null, 2) + '\n', { mode: 0o600 });
}

const escRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

export function matchKeyword(text, keywords) {
  const hay = String(text || '').toLowerCase();
  if (!hay || !keywords.length) return null;
  for (const k of keywords) {
    if (!k.word) continue;
    if (k.whole) {
      if (new RegExp(`(^|\\W)${escRe(k.word)}(\\W|$)`, 'i').test(hay)) return k.word;
    } else if (hay.includes(k.word)) {
      return k.word;
    }
  }
  return null;
}

export function evaluate(prefs, { handle, text, id }) {
  const h = String(handle || '').toLowerCase();
  const user = prefs.muted[h] || null;
  const permHideFiles = !!(user && user.files);

  if (prefs.paused) {
    return { filtered: false, mode: null, hideFiles: permHideFiles, reason: null };
  }

  let reason = null;
  let mode = prefs.mode;
  if (user) {
    reason = 'user';
    if (user.mode && MODES.includes(user.mode)) mode = user.mode;
  } else {
    const kw = matchKeyword(text, prefs.keywords);
    if (kw) reason = `keyword:${kw}`;
  }

  if (!reason) {
    return { filtered: false, mode: null, hideFiles: permHideFiles, reason: null };
  }

  const hideFiles = permHideFiles || prefs.hideFiles || mode === 'milady' || mode === 'coal' || mode === 'bible';
  let verse = null;
  if (mode === 'bible') {
    let hash = 0;
    const seed = String(id || text || h);
    for (let i = 0; i < seed.length; i++) hash = (hash * 31 + seed.charCodeAt(i)) >>> 0;
    verse = VERSES[hash % VERSES.length];
  }
  return { filtered: true, mode, hideFiles, reason, verse };
}

export function noteAvoided(prefs, now = Date.now()) {
  const cut = now - 7 * 86400_000;
  prefs.avoided.total = (prefs.avoided.total || 0) + 1;
  prefs.avoided.stamps = (prefs.avoided.stamps || []).filter((t) => t >= cut);
  prefs.avoided.stamps.push(now);
  if (prefs.avoided.stamps.length > 5000) prefs.avoided.stamps.shift();
}

export function avoidedStats(prefs, now = Date.now()) {
  const stamps = prefs.avoided?.stamps || [];
  const d1 = stamps.filter((t) => t >= now - 86400_000).length;
  const d7 = stamps.filter((t) => t >= now - 7 * 86400_000).length;
  return { day: d1, week: d7, total: prefs.avoided?.total || 0 };
}

export function exportFilters(prefs) {
  return {
    version: 1,
    mode: prefs.mode,
    hideFiles: prefs.hideFiles,
    muted: prefs.muted,
    keywords: prefs.keywords,
    alerts: prefs.alerts,
  };
}

export function importFilters(prefs, raw) {
  if (!raw || typeof raw !== 'object') return { users: 0, keywords: 0 };
  let users = 0, keywords = 0;
  // Support both 7cli format and reminet-mute export arrays/objects
  if (Array.isArray(raw.users || raw.handles)) {
    for (const u of raw.users || raw.handles) {
      const h = String(u).toLowerCase().replace(/^[@~]/, '').trim();
      if (h && !prefs.muted[h]) { prefs.muted[h] = {}; users++; }
    }
  }
  if (raw.muted && typeof raw.muted === 'object') {
    for (const [k, v] of Object.entries(raw.muted)) {
      const h = String(k).toLowerCase().replace(/^[@~]/, '').trim();
      if (!h) continue;
      if (!prefs.muted[h]) users++;
      prefs.muted[h] = {
        ...(v && MODES.includes(v.mode) ? { mode: v.mode } : {}),
        ...(v && v.files ? { files: true } : {}),
      };
    }
  }
  if (Array.isArray(raw.keywords)) {
    for (const k of raw.keywords) {
      const w = (typeof k === 'string' ? k : k?.word || '').trim().toLowerCase();
      if (!w) continue;
      const whole = !!(typeof k === 'object' && (k.whole || k.mode === 'whole'));
      const existing = prefs.keywords.find((x) => x.word === w);
      if (existing) existing.whole = whole;
      else { prefs.keywords.push({ word: w, whole }); keywords++; }
    }
  }
  if (Array.isArray(raw.alerts)) {
    for (const a of raw.alerts) {
      const w = String(a).trim().toLowerCase();
      if (w && !prefs.alerts.includes(w)) prefs.alerts.push(w);
    }
  }
  return { users, keywords };
}
