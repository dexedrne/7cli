import { existsSync, mkdirSync, readFileSync, unlinkSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { homedir } from 'node:os';

export function sessionPath(env = process.env) {
  if (env.SEVENCLI_SESSION) return env.SEVENCLI_SESSION;
  const base = env.XDG_CONFIG_HOME || join(homedir(), '.config');
  return join(base, '7cli', 'session.json');
}

export function loadSession(file = sessionPath()) {
  try {
    const raw = JSON.parse(readFileSync(file, 'utf8'));
    if (raw && typeof raw.cliToken === 'string' && typeof raw.handle === 'string') return raw;
  } catch {}
  return null;
}

export function saveSession(data, file = sessionPath()) {
  mkdirSync(dirname(file), { recursive: true, mode: 0o700 });
  writeFileSync(file, JSON.stringify({ cliToken: data.cliToken, handle: data.handle, name: data.name || data.handle }, null, 2) + '\n', { mode: 0o600 });
}

export function clearSession(file = sessionPath()) {
  try { if (existsSync(file)) unlinkSync(file); } catch {}
}
