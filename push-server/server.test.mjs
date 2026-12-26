// Run from the repository root, next to the real rules:
//   firebase emulators:exec --only firestore --project auratune-99fa4 "node push-server/server.test.mjs"
// Google and the push service are faked, Firestore is the emulator. Nothing leaves this computer.
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import worker from './src/index.js';

const P = 'auratune-99fa4', FS = 'http://127.0.0.1:8791', ROOT = `projects/${P}/databases/(default)/documents`;
const RSA = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]) };
const pair = await crypto.subtle.generateKey(RSA, true, ['sign', 'verify']);
const jwk = { ...(await crypto.subtle.exportKey('jwk', pair.publicKey)), kid: 'k1' };
const pem = `-----BEGIN PRIVATE KEY-----\n${Buffer.from(await crypto.subtle.exportKey('pkcs8', pair.privateKey)).toString('base64')}\n-----END PRIVATE KEY-----`;
const b64 = (v) => Buffer.from(JSON.stringify(v)).toString('base64url');
const token = async (uid, over = {}, key = pair.privateKey) => {
  const now = Math.floor(Date.now() / 1000);
  const text = `${b64({ alg: 'RS256', kid: 'k1' })}.${b64({ sub: uid, user_id: uid, aud: P, iss: `https://securetoken.google.com/${P}`, iat: now, exp: now + 3600, firebase: { sign_in_provider: 'password' }, ...over })}`;
  return `${text}.${Buffer.from(await crypto.subtle.sign(RSA.name, key, Buffer.from(text))).toString('base64url')}`;
};

const pushes = [];
let pushStatus = 200;
const real = globalThis.fetch;
globalThis.fetch = async (url, init) => {
  const { host } = new URL(url);
  if (host === 'www.googleapis.com') return Response.json({ keys: [jwk] });
  if (host === 'oauth2.googleapis.com') return Response.json({ access_token: 'x', expires_in: 3600 });
  if (host === 'fcm.googleapis.com') {
    const { message } = JSON.parse(init.body);
    // The real service refuses these names.
    if (Object.keys(message.data || {}).some((key) => /^(from|message_type|google.*|gcm.*)$/.test(key))) return new Response('{}', { status: 400 });
    pushes.push(message);
    return new Response('{}', { status: pushStatus });
  }
  if (url.toString().startsWith(FS)) return real(url, init);
  throw new Error(`unexpected request to ${host}`);
};

const sqlite = new DatabaseSync(':memory:');
sqlite.exec(readFileSync(new URL('./schema.sql', import.meta.url), 'utf8'));
const statement = (sql, args = []) => {
  const run = (method) => {
    // D1 numbers its parameters (?1), node:sqlite takes those by name.
    const numbered = /\?\d/.test(sql);
    return numbered ? sqlite.prepare(sql)[method](Object.fromEntries(args.map((a, i) => [`?${i + 1}`, a]))) : sqlite.prepare(sql)[method](...args);
  };
  return {
    bind: (...values) => statement(sql, values),
    run: async () => ({ meta: { changes: Number(run('run').changes) } }),
    first: async () => run('get'), all: async () => ({ results: run('all') }),
  };
};
const env = {
  PROJECT_ID: P, FIRESTORE_URL: FS, FCM_SERVICE_ACCOUNT: JSON.stringify({ client_email: 'a@b', private_key: pem }),
  DB: { prepare: (sql) => statement(sql), batch: (list) => Promise.all(list.map((s) => s.run())) },
};
const call = async (auth, path, body) => {
  const response = await worker.fetch(new Request(`https://w${path}`, { method: 'POST', headers: { Authorization: `Bearer ${auth}` }, body: JSON.stringify(body) }), env);
  return `${response.status} ${(await response.json()).result}`;
};

const val = (v) => Array.isArray(v) ? { arrayValue: { values: v.map(val) } } : { stringValue: v };
const write = async (uid, path, data, stamp, mask) => {
  const response = await real(`${FS}/v1/${ROOT}:commit`, { method: 'POST', headers: { Authorization: `Bearer ${await token(uid)}` }, body: JSON.stringify({ writes: [].concat(path).map((p, i) => ({
    update: { name: `${ROOT}/${p}`, fields: Object.fromEntries(Object.entries([].concat(data)[i]).map(([k, v]) => [k, val(v)])) },
    ...(mask && { updateMask: { fieldPaths: mask } }),
    ...(stamp && { updateTransforms: [{ fieldPath: stamp, setToServerValue: 'REQUEST_TIME' }] }) })) }) });
  if (!response.ok) throw new Error(`${path}: ${await response.text()}`);
};
let bad = 0, n = 0;
const check = (name, want, got) => { n++; if (JSON.stringify(got) !== JSON.stringify(want)) { bad++; console.log('FAIL', name, got); } };

await real(`${FS}/emulator/v1/${ROOT}`, { method: 'DELETE' });
const [ann, bob, eve] = await Promise.all(['ann', 'bob', 'eve'].map((u) => token(u)));
const stranger = await crypto.subtle.generateKey(RSA, true, ['sign', 'verify']);
check('forged signature', '401 unauthenticated', await call(await token('ann', {}, stranger.privateKey), '/notify', {}));
check('expired', '401 unauthenticated', await call(await token('ann', { exp: 1 }), '/notify', {}));
check('other project', '401 unauthenticated', await call(await token('ann', { aud: 'x' }), '/notify', {}));
check('anonymous', '401 unauthenticated', await call(await token('ann', { firebase: { sign_in_provider: 'anonymous' } }), '/notify', {}));

for (const uid of ['ann', 'bob', 'eve']) await write(uid, [`usernames/${uid}`, `social/${uid}`], [{ uid }, { username: uid, name: uid.toUpperCase() }]);
const bobDevice = 'b'.repeat(40), annDevice = 'a'.repeat(40);
check('register', '200 ok', await call(bob, '/devices', { token: bobDevice, lang: 'en' }));
check('register', '200 ok', await call(ann, '/devices', { token: annDevice, lang: 'tr' }));
check('bad token', '400 bad-token', await call(ann, '/devices', { token: 'x' }));

await write('ann', 'friendships/ann_bob', { members: ['ann', 'bob'], requestedBy: 'ann', status: 'pending' }, 'createdAt');
check('stranger announces', '403 not-allowed', await call(eve, '/notify', { type: 'request', id: 'ann_bob' }));
check('asked one announces', '403 not-allowed', await call(bob, '/notify', { type: 'request', id: 'ann_bob' }));
check('early accept', '403 not-allowed', await call(bob, '/notify', { type: 'accept', id: 'ann_bob' }));
check('request', '200 ok', await call(ann, '/notify', { type: 'request', id: 'ann_bob' }));
check('request reaches bob in English', [bobDevice, 'ANN wants to follow each other.', 'FRIEND_REQUEST'], [pushes[0]?.token, pushes[0]?.notification.body, pushes[0]?.apns.payload.aps.category]);
check('request again', '200 already-sent', await call(ann, '/notify', { type: 'request', id: 'ann_bob' }));
await write('bob', 'friendships/ann_bob', { status: 'accepted' }, 'acceptedAt', ['status']);
check('accept', '200 ok', await call(bob, '/notify', { type: 'accept', id: 'ann_bob' }));
check('accept reaches ann', annDevice, pushes[1]?.token);

const slot = Math.floor(Date.now() / 900000), song = `bob_ann_song_${slot}`, water = `ann_bob_water_${slot}`;
await write('bob', `nudges/${song}`, { from: 'bob', to: 'ann', kind: 'song', title: 'Clocks', artist: 'Coldplay' }, 'createdAt');
check('recipient announces', '403 not-allowed', await call(ann, '/notify', { type: 'nudge', id: song }));
check('song', '200 ok', await call(bob, '/notify', { type: 'nudge', id: song }));
check('song text in Turkish', ['🎵 BOB sana bir şarkı gönderdi', 'Clocks · Coldplay', 'Clocks'], [pushes[2]?.notification.title, pushes[2]?.notification.body, pushes[2]?.apns.payload.songTitle]);
check('the app learns who sent it', ['song', 'bob'], [pushes[2]?.apns.payload.social, pushes[2]?.apns.payload.from]);
check('unknown event', '403 not-allowed', await call(ann, '/notify', { type: 'nudge', id: 'nothing' }));
check('path tricks', '400 bad-request', await call(ann, '/notify', { type: 'nudge', id: '../social/bob' }));

await write('ann', `nudges/${water}`, { from: 'ann', to: 'bob', kind: 'water' }, 'createdAt');
pushStatus = 500;
check('push service down', '502 push-failed', await call(ann, '/notify', { type: 'nudge', id: water }));
pushStatus = 200;
check('works again', '200 ok', await call(ann, '/notify', { type: 'nudge', id: water }));
check('sign out', '200 ok', await call(bob, '/devices/remove', { token: bobDevice }));
check('device is gone', 0, sqlite.prepare('SELECT COUNT(*) AS n FROM devices WHERE uid = ?').get('bob').n);
check('forget account', '200 ok', await call(ann, '/devices/remove', { all: true }));
check('nothing kept', 0, sqlite.prepare("SELECT (SELECT COUNT(*) FROM devices) + (SELECT COUNT(*) FROM sent WHERE uid = 'ann') AS n").get().n);
console.log(bad ? `${bad} of ${n} failed` : `${n} checks passed`);
process.exit(bad ? 1 : 0);
