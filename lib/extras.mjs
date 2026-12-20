import { appendFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { homedir } from 'node:os';
import { spawn } from 'node:child_process';

export function defaultLogPath(env = process.env) {
  if (env.SEVENCLI_LOG) return env.SEVENCLI_LOG;
  const base = env.XDG_DATA_HOME || join(homedir(), '.local', 'share');
  return join(base, '7cli', 'chat.log');
}

export function appendLog(file, line) {
  try {
    mkdirSync(dirname(file), { recursive: true, mode: 0o700 });
    appendFileSync(file, line + '\n', { mode: 0o600 });
  } catch {}
}

export function sendNotify(title, body) {
  const t = String(title || '7CLI').slice(0, 80);
  const b = String(body || '').slice(0, 200);
  try {
    if (process.platform === 'darwin') {
      const esc = (s) => s.replace(/\\/g, '\\\\').replace(/"/g, '\\"');
      const child = spawn('osascript', ['-e', `display notification "${esc(b)}" with title "${esc(t)}"`], { detached: true, stdio: 'ignore' });
      child.on('error', () => {});
      child.unref();
    } else if (process.platform === 'linux') {
      const child = spawn('notify-send', ['--app-name=7CLI', '--', t, b], { detached: true, stdio: 'ignore' });
      child.on('error', () => {});
      child.unref();
    }
  } catch {}
}

export function cmpSemver(a, b) {
  const pa = String(a).replace(/^v/i, '').split('.').map((n) => parseInt(n, 10) || 0);
  const pb = String(b).replace(/^v/i, '').split('.').map((n) => parseInt(n, 10) || 0);
  for (let i = 0; i < 3; i++) {
    const d = (pa[i] || 0) - (pb[i] || 0);
    if (d) return d;
  }
  return 0;
}

export async function checkUpdate(currentVersion, { fetch: fetcher = globalThis.fetch } = {}) {
  try {
    const r = await fetcher('https://api.github.com/repos/sneedragon/7cli/releases/latest', {
      headers: { Accept: 'application/vnd.github+json', 'User-Agent': `7cli/${currentVersion}` },
      signal: AbortSignal.timeout(5000),
    });
    if (!r.ok) return { ok: false };
    const d = await r.json().catch(() => null);
    const tag = typeof d?.tag_name === 'string' ? d.tag_name : null;
    if (!tag) return { ok: false };
    return { ok: true, tag, url: d.html_url || `https://github.com/sneedragon/7cli/releases/tag/${tag}`, newer: cmpSemver(tag, currentVersion) > 0 };
  } catch {
    return { ok: false };
  }
}
