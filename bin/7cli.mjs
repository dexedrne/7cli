#!/usr/bin/env node
import { createInterface } from 'node:readline';
import { spawn } from 'node:child_process';
import { RChat, EMOJI } from '../lib/rchat.mjs';
import { HubClient } from '../lib/hub.mjs';
import { clearSession, loadSession, saveSession, sessionPath } from '../lib/session.mjs';

const HUB_URL = process.env.HUB_URL || 'https://sevensevenseven.net';
const API_URL = process.env.REMILIA_API || 'https://www.remilia.net/api/v1';
const NO_COLOR = !!process.env.NO_COLOR || !process.stdout.isTTY;

const ansi = (code, text) => (NO_COLOR ? text : `\x1b[${code}m${text}\x1b[0m`);
const dim = (t) => ansi('2', t);
const bold = (t) => ansi('1', t);
const cyan = (t) => ansi('36', t);
const green = (t) => ansi('32', t);
const yellow = (t) => ansi('33', t);
const red = (t) => ansi('31', t);

function sanitize(s) {
  // Strip ANSI escape sequences and C0/C1 control characters (keep \n and \t) so chat messages cannot inject terminal codes
  return String(s ?? '')
    .replace(/\x1b\[[0-?]*[ -/]*[@-~]/g, '')
    .replace(/\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)/g, '')
    .replace(/\x1b[@-Z\\-_]/g, '')
    .replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]/g, '');
}

function hexBadge(tag, hex) {
  const cleanTag = sanitize(tag).replace(/[^A-Za-z0-9_-]/g, '').slice(0, 8);
  const label = `[${cleanTag}]`;
  if (NO_COLOR || !hex || !/^#[0-9a-fA-F]{6}$/.test(hex)) return bold(label);
  const r = parseInt(hex.slice(1, 3), 16);
  const g = parseInt(hex.slice(3, 5), 16);
  const b = parseInt(hex.slice(5, 7), 16);
  return `\x1b[1;38;2;${r};${g};${b}m${label}\x1b[0m`;
}

function openBrowser(url) {
  const cmd = process.platform === 'darwin' ? ['open', [url]]
    : process.platform === 'win32' ? ['cmd', ['/c', 'start', '', url]]
    : ['xdg-open', [url]];
  try {
    const child = spawn(cmd[0], cmd[1], { detached: true, stdio: 'ignore' });
    child.on('error', () => {});
    child.unref();
  } catch {}
}

function fmtTime(ts) {
  const d = new Date(typeof ts === 'number' ? (ts < 1e12 ? ts * 1000 : ts) : ts);
  if (Number.isNaN(d.getTime())) return '??:??';
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
}

function authorOf(m) {
  const a = m.author || {};
  const handle = sanitize(a.handle || a.username || 'unknown').replace(/[^A-Za-z0-9_.-]/g, '').toLowerCase() || 'unknown';
  const name = sanitize(a.display_name || a.displayName || a.name || handle).replace(/\s+/g, ' ').trim() || handle;
  return { handle, name };
}

async function loginFlow(hub, file) {
  const start = await hub.startLogin();
  if (!start.ok || !start.data?.code) {
    console.error(red(`Could not start sign-in at ${HUB_URL} (${start.status || 'no connection'}).`));
    process.exit(1);
  }
  const { code, secret, url } = start.data;
  console.log('');
  console.log(bold('Sign in to 7CLI'));
  console.log(`Code: ${bold(green(code))}`);
  console.log(`Open: ${cyan(url)}`);
  console.log(dim('Waiting for browser confirmation...'));
  openBrowser(url);

  const deadline = Date.now() + (start.data.expiresIn || 300) * 1000;
  while (Date.now() < deadline) {
    await new Promise((r) => setTimeout(r, 2000));
    const p = await hub.pollLogin(code, secret);
    if (p.status === 404 || p.data?.status === 'expired') {
      console.error(red('Sign-in code expired. Run 7cli again.'));
      process.exit(1);
    }
    if (p.ok && p.data?.status === 'ok' && p.data.cliToken) {
      const sess = { cliToken: p.data.cliToken, handle: p.data.handle, name: p.data.name };
      saveSession(sess, file);
      return sess;
    }
  }
  console.error(red('Sign-in timed out. Run 7cli again.'));
  process.exit(1);
}

async function main() {
  const args = process.argv.slice(2);
  const file = sessionPath();
  const hub = new HubClient({ url: HUB_URL });

  if (args.includes('-h') || args.includes('--help')) {
    console.log([
      '7cli — terminal client for remilia.net global chat (777.network)',
      '',
      'Usage: 7cli [--no-presence] [--logout] [--help]',
      '',
      'Options:',
      '  --no-presence     Hide your 7CLI tag and do not report live presence',
      '  --logout          Sign out and remove saved session',
      '',
      'Environment:',
      '  HUB_URL               Hub origin (default: https://sevensevenseven.net)',
      '  REMILIA_API           Chat API base (default: https://www.remilia.net/api/v1)',
      '  SEVENCLI_SESSION      Path to session file',
      '  SEVENCLI_NO_PRESENCE  Set to 1 to disable presence by default',
      '  NO_COLOR              Disable ANSI colors',
    ].join('\n'));
    return;
  }

  let presenceOn = !args.includes('--no-presence') && !args.includes('--silent') && process.env.SEVENCLI_NO_PRESENCE !== '1';

  if (args.includes('--logout')) {
    const s = loadSession(file);
    if (s) await hub.logout(s.cliToken);
    clearSession(file);
    console.log('Signed out.');
    return;
  }

  let session = loadSession(file);
  if (!session) session = await loginFlow(hub, file);

  let cachedToken = null;
  let tokenUntil = 0;

  async function getAccessToken(fresh) {
    if (!fresh && cachedToken && tokenUntil - Date.now() > 60_000) return cachedToken;
    const r = await hub.getToken(session.cliToken, { silent: !presenceOn });
    if (r.status === 401) {
      clearSession(file);
      return null;
    }
    if (!r.ok || !r.data?.token) return null;
    cachedToken = r.data.token;
    tokenUntil = r.data.until || Date.now() + 240_000;
    if (r.data.cliToken && r.data.cliToken !== session.cliToken) {
      session = { ...session, cliToken: r.data.cliToken };
      saveSession(session, file);
    }
    return cachedToken;
  }

  // Verify session before entering chat UI
  const initial = await getAccessToken(true);
  if (!initial) {
    console.log(yellow('Saved sign-in expired. Signing in again...'));
    session = await loginFlow(hub, file);
    if (!(await getAccessToken(true))) {
      console.error(red('Could not get a chat token. Try again later.'));
      process.exit(1);
    }
  }

  const rl = createInterface({ input: process.stdin, output: process.stdout, prompt: `${green(`~${session.handle}`)}> ` });
  const numById = new Map();
  const idByNum = new Map();
  let seq = 0;
  const tagsByHandle = new Map();
  const seenHandles = new Set([session.handle]);

  function writeLine(text) {
    if (process.stdout.isTTY) {
      process.stdout.write('\r\x1b[2K');
      console.log(text);
      rl.prompt(true);
    } else {
      console.log(text);
    }
  }

  function numberOf(id) {
    let n = numById.get(id);
    if (!n) {
      n = ++seq;
      numById.set(id, n);
      idByNum.set(n, id);
    }
    return n;
  }

  function formatLine(m) {
    const n = numberOf(m.id);
    const { handle } = authorOf(m);
    seenHandles.add(handle);
    const badges = (tagsByHandle.get(handle) || [])
      .filter((p) => p.tag)
      .map((p) => hexBadge(p.tag, p.colour))
      .join(' ');
    const who = handle === session.handle ? green(`~${handle}`) : cyan(`~${handle}`);
    const prefix = `${dim(`#${n}`)} ${dim(fmtTime(m.created_at))} ${badges ? badges + ' ' : ''}${who}:`;
    let reply = '';
    if (m.reply_to_id) {
      const parent = chat.get(String(m.reply_to_id));
      if (parent) {
        const ph = authorOf(parent).handle;
        const rawParent = sanitize(parent.text || '').replace(/\s+/g, ' ');
        const snip = rawParent.slice(0, 40);
        reply = dim(` [↩ ~${ph}: ${snip}${rawParent.length > 40 ? '…' : ''}]`);
      } else {
        reply = dim(' [↩ reply]');
      }
    }
    const reacts = (m.reactions || []).length
      ? ' ' + m.reactions.map((r) => `${r.emoji}${r.count}`).join(' ')
      : '';
    const edited = m.edited_at ? dim(' (edited)') : '';
    const body = sanitize(m.text || '').replace(/\r?\n/g, '\n    ');
    return `${prefix}${reply} ${body}${edited}${reacts}`;
  }

  async function refreshTags() {
    const handles = [...seenHandles].slice(-100);
    if (!handles.length) return;
    const r = await hub.where(handles);
    if (!r.ok || !r.data?.where) return;
    for (const h of handles) {
      const list = r.data.where[h];
      if (Array.isArray(list) && list.length) tagsByHandle.set(h, list);
      else tagsByHandle.delete(h);
    }
  }

  const chat = RChat.create({
    api: API_URL,
    userAgent: '7cli/0.1',
    token: getAccessToken,
  });

  let lastStatus = '';
  chat.on('status', (s) => {
    if (s === lastStatus) return;
    lastStatus = s;
    if (s === 'signin') writeLine(yellow('Session expired. Restart 7cli to sign in again.'));
    else if (s) writeLine(yellow(s));
  });

  chat.on('add', async (lines, older) => {
    for (const m of lines) seenHandles.add(authorOf(m).handle);
    if (tagsByHandle.size === 0) await refreshTags();
    if (older) writeLine(dim('--- older messages ---'));
    for (const m of lines) writeLine(formatLine(m));
    if (older) writeLine(dim('--- end older ---'));
  });

  chat.on('change', (m) => {
    const n = numById.get(m.id);
    if (n) writeLine(dim(`[updated #${n}] `) + formatLine(m));
  });

  chat.on('remove', (id) => {
    const n = numById.get(id);
    if (n) writeLine(dim(`[deleted #${n}]`));
  });

  console.log('');
  console.log(`${bold('7CLI')} ${presenceOn ? hexBadge('7CLI', '#3f9c4b') : dim('[presence off]')} — remilia.net global chat`);
  console.log(dim(`Signed in as ~${session.handle}. Type /help for commands, /quit to leave.`));
  console.log('');

  await refreshTags();
  chat.start();
  rl.prompt();

  const pingTimer = setInterval(() => { if (presenceOn) void hub.ping(session.cliToken); }, 60_000);
  const tagTimer = setInterval(() => { void refreshTags(); }, 45_000);

  let exiting = false;
  async function shutdown(code = 0) {
    if (exiting) return;
    exiting = true;
    clearInterval(pingTimer);
    clearInterval(tagTimer);
    chat.stop();
    rl.close();
    if (presenceOn) await hub.leave(session.cliToken).catch(() => {});
    process.exit(code);
  }

  process.on('SIGINT', () => { console.log(''); void shutdown(0); });
  process.on('SIGTERM', () => { void shutdown(0); });
  rl.on('close', () => { void shutdown(0); });

  rl.on('line', async (raw) => {
    const text = raw.trim();
    if (!text) { rl.prompt(); return; }

    if (text === '/quit' || text === '/q' || text === '/exit') {
      await shutdown(0);
      return;
    }
    if (text === '/help' || text === '/h') {
      writeLine([
        bold('Commands:'),
        '  /reply <n> <text>     Reply to message #n (alias: /r)',
        `  /react <n> <1-5|emoji> Toggle reaction (${EMOJI.map((e, i) => `${i + 1}=${e}`).join(' ')})`,
        '  /older                Load older messages',
        '  /who                  Show live game tags for recent chatters',
        '  /presence [on|off]    Toggle live 7CLI tag and user count',
        '  /roll [max]           Roll 1..max (default 100)',
        '  /flip                 Flip a coin',
        '  /shrug [text]         Append ¯\\_(ツ)_/¯',
        '  /logout               Sign out and remove saved session',
        '  /quit                 Leave chat and clear 7CLI tag',
      ].join('\n'));
      return;
    }
    if (text === '/older') {
      const n = await chat.older();
      if (!n) writeLine(dim('No older messages.'));
      return;
    }
    if (text === '/who') {
      await refreshTags();
      const active = [...tagsByHandle.entries()].filter(([, list]) => list.length);
      if (!active.length) writeLine(dim('No live tags for recent chatters right now.'));
      else writeLine(active.map(([h, list]) => `  ~${h} ${list.map((p) => hexBadge(p.tag, p.colour)).join(' ')}`).join('\n'));
      return;
    }
    if (text === '/presence' || text === '/presence on' || text === '/presence off') {
      const next = text === '/presence on' ? true : text === '/presence off' ? false : !presenceOn;
      presenceOn = next;
      if (presenceOn) {
        await hub.ping(session.cliToken);
        writeLine(green('Presence on (7CLI tag and live count active).'));
      } else {
        await hub.leave(session.cliToken);
        writeLine(dim('Presence off (7CLI tag hidden, not counted).'));
      }
      return;
    }
    if (text === '/logout') {
      await hub.logout(session.cliToken);
      clearSession(file);
      writeLine('Signed out.');
      await shutdown(0);
      return;
    }

    const rep = /^\/r(?:eply)?\s+#?(\d+)\s+(.+)$/s.exec(text);
    if (rep) {
      const targetId = idByNum.get(parseInt(rep[1], 10));
      if (!targetId) { writeLine(yellow(`No message #${rep[1]}.`)); return; }
      const res = await chat.send(rep[2], targetId, { handle: session.handle, display_name: session.name });
      if (!res.ok) writeLine(red(`Send failed (${res.status || 'network'}).`));
      return;
    }

    const rx = /^\/react\s+#?(\d+)\s+(\S+)$/.exec(text);
    if (rx) {
      const targetId = idByNum.get(parseInt(rx[1], 10));
      if (!targetId) { writeLine(yellow(`No message #${rx[1]}.`)); return; }
      const idx = parseInt(rx[2], 10);
      const emoji = idx >= 1 && idx <= EMOJI.length ? EMOJI[idx - 1] : rx[2];
      if (!EMOJI.includes(emoji)) { writeLine(yellow(`Use 1-5 or one of: ${EMOJI.join(' ')}`)); return; }
      const msg = chat.get(targetId);
      const already = !!(msg?.reactions || []).find((r) => r.emoji === emoji && r.mine);
      const res = await chat.react(targetId, emoji, !already);
      if (!res.ok) writeLine(red(`Reaction failed (${res.status || 'network'}).`));
      else if (presenceOn) void hub.react(session.cliToken, targetId, emoji, !already);
      return;
    }

    const res = await chat.send(text, null, { handle: session.handle, display_name: session.name });
    if (!res.ok) writeLine(red(`Send failed (${res.status || 'network'}).`));
    rl.prompt();
  });
}

void main();
