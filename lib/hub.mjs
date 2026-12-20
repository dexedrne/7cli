// Client for 777.network's CLI endpoints (/cli/*) and live game tags (/api/where).
export class HubClient {
  constructor({ url = 'https://sevensevenseven.net', userAgent = '7cli/0.1', fetch: fetcher = globalThis.fetch } = {}) {
    this.url = url.replace(/\/$/, '');
    this.ua = userAgent;
    this.fetch = fetcher;
  }

  async post(path, body, token) {
    try {
      const r = await this.fetch(this.url + path, {
        method: 'POST',
        headers: {
          Accept: 'application/json',
          'Content-Type': 'application/json',
          'User-Agent': this.ua,
          ...(token ? { Authorization: `Bearer ${token}` } : {}),
        },
        body: JSON.stringify(body ?? {}),
        signal: AbortSignal.timeout(10_000),
      });
      const data = await r.json().catch(() => null);
      return { ok: r.ok, status: r.status, data };
    } catch {
      return { ok: false, status: 0, data: null };
    }
  }

  startLogin() { return this.post('/cli/start', {}); }
  pollLogin(code, secret) { return this.post('/cli/poll', { code, secret }); }
  getToken(cliToken, opts = {}) { return this.post('/cli/token', opts.silent ? { silent: true } : {}, cliToken); }
  ping(cliToken) { return this.post('/cli/ping', {}, cliToken); }
  leave(cliToken) { return this.post('/cli/leave', {}, cliToken); }
  logout(cliToken) { return this.post('/cli/logout', {}, cliToken); }
  react(cliToken, id, emoji, on) { return this.post('/cli/react', { id: String(id), emoji, on: !!on }, cliToken); }
  where(handles) { return this.post('/api/where', { handles }); }
}
