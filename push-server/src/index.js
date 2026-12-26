// Delivers pushes between friends. Who may send what is decided by the Firestore
// rules: this server reads the event with the sender's own token, so an event they
// could not have created or cannot see is never delivered.
import { wording } from './wording.js';

const DAY = 86_400_000;
const DAILY_LIMIT = 100;
const MAX_DEVICES = 10;
let jwks = { keys: [], until: 0 };
let access = { token: '', until: 0 };

export default {
  async fetch(request, env) {
    try {
      const uid = await signedInUser(request, env);
      if (!uid) return reply(401, 'unauthenticated');
      const { pathname } = new URL(request.url);
      const body = await request.json().catch(() => null);
      if (!body || typeof body !== 'object') return reply(400, 'bad-request');

      if (request.method === 'POST' && pathname === '/devices') return await addDevice(env, uid, body);
      if (request.method === 'POST' && pathname === '/devices/remove') return await removeDevice(env, uid, body);
      if (request.method === 'POST' && pathname === '/notify') return await notify(request, env, uid, body);
      return reply(404, 'not-found');
    } catch (error) {
      console.error(error?.message);
      return reply(500, 'internal');
    }
  },
};

const reply = (status, result, extra) => Response.json({ result, ...extra }, { status });

// MARK: Devices

async function addDevice(env, uid, { token, lang }) {
  if (typeof token !== 'string' || token.length < 20 || token.length > 500) return reply(400, 'bad-token');
  await env.DB.batch([
    env.DB.prepare(`INSERT INTO devices (token, uid, lang, updated) VALUES (?1, ?2, ?3, ?4)
      ON CONFLICT(token) DO UPDATE SET uid = ?2, lang = ?3, updated = ?4`)
      .bind(token, uid, lang === 'en' ? 'en' : 'tr', Date.now()),
    env.DB.prepare(`DELETE FROM devices WHERE uid = ?1 AND token NOT IN
      (SELECT token FROM devices WHERE uid = ?1 ORDER BY updated DESC LIMIT ${MAX_DEVICES})`).bind(uid),
  ]);
  return reply(200, 'ok');
}

/** Signing out removes one device, deleting the account all of them. */
async function removeDevice(env, uid, { token, all }) {
  if (all === true) {
    await env.DB.batch([
      env.DB.prepare('DELETE FROM devices WHERE uid = ?').bind(uid),
      env.DB.prepare('DELETE FROM sent WHERE uid = ?').bind(uid),
    ]);
  } else if (typeof token === 'string') {
    await env.DB.prepare('DELETE FROM devices WHERE uid = ? AND token = ?').bind(uid, token).run();
  }
  return reply(200, 'ok');
}

// MARK: Notify

async function notify(request, env, uid, { type, id }) {
  if (typeof id !== 'string' || !/^[\w-]{1,300}$/.test(id)) return reply(400, 'bad-request');
  const token = request.headers.get('Authorization').slice(7);
  const event = await readEvent(env, token, uid, type, id);
  if (!event) return reply(403, 'not-allowed');

  const now = Date.now();
  await env.DB.prepare('DELETE FROM sent WHERE at < ?').bind(now - 2 * DAY).run();
  const { n } = await env.DB.prepare('SELECT COUNT(*) AS n FROM sent WHERE uid = ? AND at > ?').bind(uid, now - DAY).first();
  if (n >= DAILY_LIMIT) return reply(429, 'daily-limit');
  const added = await env.DB.prepare('INSERT OR IGNORE INTO sent (key, uid, at) VALUES (?, ?, ?)').bind(event.key, uid, now).run();
  if (!added.meta.changes) return reply(200, 'already-sent');

  const [{ results: devices }, card] = await Promise.all([
    env.DB.prepare('SELECT token, lang FROM devices WHERE uid = ?').bind(event.to).all(),
    readDocument(env, token, `social/${uid}`),
  ]);
  const name = card?.name || 'AuraTune';
  const outcomes = await Promise.all(devices.map((device) => push(env, device, event, uid, name)));
  const delivered = outcomes.filter(Boolean).length;
  // Nothing went out although there was a device: let the app try again.
  if (devices.length && !delivered) {
    await env.DB.prepare('DELETE FROM sent WHERE key = ?').bind(event.key).run();
    return reply(502, 'push-failed');
  }
  return reply(200, 'ok', { delivered });
}

/** What happened, read as the sender. Null when it did not, or is not theirs to announce. */
export async function readEvent(env, token, uid, type, id) {
  if (type === 'nudge') {
    const nudge = await readDocument(env, token, `nudges/${id}`);
    if (nudge?.from !== uid || Date.now() - Date.parse(nudge.createdAt) > 10 * 60_000) return null;
    return { key: `nudge:${id}`, to: nudge.to, kind: nudge.kind, title: nudge.title, artist: nudge.artist };
  }
  const friendship = await readDocument(env, token, `friendships/${id}`);
  const other = friendship?.members?.find((member) => member !== uid);
  if (!other || !friendship.members.includes(uid)) return null;
  if (type === 'request' && friendship.status === 'pending' && friendship.requestedBy === uid) {
    // Withdrawing and asking again on the same day stays silent.
    return { key: `request:${id}:${Math.floor(Date.now() / DAY)}`, to: other, kind: 'request' };
  }
  if (type === 'accept' && friendship.status === 'accepted' && friendship.requestedBy !== uid) {
    return { key: `accept:${id}:${friendship.acceptedAt}`, to: other, kind: 'accept' };
  }
  return null;
}

async function push(env, device, event, from, name) {
  const { title, body, category } = wording(event, name, device.lang);
  // Not in `data`: Firebase refuses the whole message for a key named "from".
  const custom = { social: event.kind, from };
  if (event.kind === 'song') Object.assign(custom, { songTitle: event.title, songArtist: event.artist });
  const response = await fetch(`https://fcm.googleapis.com/v1/projects/${env.PROJECT_ID}/messages:send`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${await accessToken(env)}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      message: {
        token: device.token,
        notification: { title, body },
        apns: {
          headers: { 'apns-priority': '10' },
          payload: { ...custom, aps: { category, sound: 'default', 'thread-id': `friend-${from}` } },
        },
      },
    }),
  });
  if (response.ok) return true;
  const text = await response.text();
  console.error('FCM', response.status, text.slice(0, 300));
  if (response.status === 404 || text.includes('UNREGISTERED')) {
    await env.DB.prepare('DELETE FROM devices WHERE token = ?').bind(device.token).run();
  }
  return false;
}

// MARK: Firestore, with the caller's own rights

async function readDocument(env, token, path) {
  const base = env.FIRESTORE_URL || 'https://firestore.googleapis.com';
  const response = await fetch(`${base}/v1/projects/${env.PROJECT_ID}/databases/(default)/documents/${path}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!response.ok) return null;
  const { fields = {} } = await response.json();
  return Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, plain(value)]));
}

function plain(value) {
  if ('arrayValue' in value) return (value.arrayValue.values || []).map(plain);
  return value.stringValue ?? value.timestampValue ?? value.booleanValue ?? null;
}

// MARK: Tokens

const decode = (text) => Uint8Array.from(atob(text.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
const json = (text) => JSON.parse(new TextDecoder().decode(decode(text)));
const encode = (bytes) => btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const RSA = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };

export async function signedInUser(request, env) {
  const header = request.headers.get('Authorization') || '';
  const parts = header.startsWith('Bearer ') ? header.slice(7).split('.') : [];
  if (parts.length !== 3) return null;
  try {
    const [head, claims] = [json(parts[0]), json(parts[1])];
    const now = Date.now() / 1000;
    if (head.alg !== 'RS256' || claims.aud !== env.PROJECT_ID
      || claims.iss !== `https://securetoken.google.com/${env.PROJECT_ID}`
      || !(claims.exp > now) || !(claims.iat <= now + 300)
      || typeof claims.sub !== 'string' || !claims.sub
      || claims.firebase?.sign_in_provider === 'anonymous') return null;
    const jwk = (await googleKeys()).find((key) => key.kid === head.kid);
    if (!jwk) return null;
    const key = await crypto.subtle.importKey('jwk', jwk, RSA, false, ['verify']);
    const valid = await crypto.subtle.verify(RSA.name, key, decode(parts[2]), new TextEncoder().encode(`${parts[0]}.${parts[1]}`));
    return valid ? claims.sub : null;
  } catch {
    return null;
  }
}

async function googleKeys() {
  if (jwks.until > Date.now()) return jwks.keys;
  const response = await fetch('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com');
  if (!response.ok) throw new Error('jwks');
  const age = Number(/max-age=(\d+)/.exec(response.headers.get('Cache-Control') || '')?.[1] || 600);
  jwks = { keys: (await response.json()).keys, until: Date.now() + age * 1000 };
  return jwks.keys;
}

async function accessToken(env) {
  if (access.until > Date.now()) return access.token;
  const account = JSON.parse(env.FCM_SERVICE_ACCOUNT);
  const now = Math.floor(Date.now() / 1000);
  const text = (value) => encode(new TextEncoder().encode(JSON.stringify(value)));
  const unsigned = `${text({ alg: 'RS256', typ: 'JWT' })}.${text({
    iss: account.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
  })}`;
  const pem = account.private_key.replace(/-----[^-]+-----|\s/g, '');
  const key = await crypto.subtle.importKey('pkcs8', decode(pem), RSA, false, ['sign']);
  const signature = new Uint8Array(await crypto.subtle.sign(RSA.name, key, new TextEncoder().encode(unsigned)));
  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${unsigned}.${encode(signature)}`,
    }),
  });
  if (!response.ok) throw new Error(`oauth ${response.status}`);
  const result = await response.json();
  access = { token: result.access_token, until: Date.now() + (result.expires_in - 120) * 1000 };
  return access.token;
}
