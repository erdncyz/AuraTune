// Run from the repository root:
//   firebase emulators:exec --only firestore --project demo-auratune "node firebase/rules.test.mjs"
const HOST = 'http://127.0.0.1:8791', P = 'demo-auratune';
const ROOT = `projects/${P}/databases/(default)/documents`;
const b64 = (v) => Buffer.from(JSON.stringify(v)).toString('base64url');
const token = (uid, provider = 'password') => `${b64({ alg: 'none' })}.${b64({
  sub: uid, user_id: uid, aud: P, iss: `https://securetoken.google.com/${P}`,
  iat: 1, exp: 9999999999, firebase: { sign_in_provider: provider } })}.`;
const val = (v) => typeof v === 'string' ? { stringValue: v } : typeof v === 'boolean' ? { booleanValue: v }
  : typeof v === 'number' ? { integerValue: String(v) } : Array.isArray(v) ? { arrayValue: { values: v.map(val) } }
  : { mapValue: { fields: fields(v) } };
const fields = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, val(v)]));
const call = async (uid, method, url, body) => (await fetch(`${HOST}/v1/${url}`, {
  method, headers: { Authorization: `Bearer ${uid === 'owner' ? 'owner' : token(uid)}`, 'Content-Type': 'application/json' },
  body: body && JSON.stringify(body) }));
const set = (path, data, { stamp, mask } = {}) => ({
  update: { name: `${ROOT}/${path}`, fields: fields(data) },
  ...(mask && { updateMask: { fieldPaths: mask } }),
  ...(stamp && { updateTransforms: [{ fieldPath: stamp, setToServerValue: 'REQUEST_TIME' }] }) });
const del = (path) => ({ delete: `${ROOT}/${path}` });
const commit = async (uid, ...writes) => (await call(uid, 'POST', `${ROOT}:commit`, { writes })).ok;
const get = async (uid, path) => (await call(uid, 'GET', `${ROOT}/${path}`)).ok;
const list = async (uid, col, field, op, v) => (await call(uid, 'POST', `${ROOT}:runQuery`, { structuredQuery: {
  from: [{ collectionId: col }], where: { fieldFilter: { field: { fieldPath: field }, op, value: val(v) } } } })).ok;
let bad = 0, n = 0;
const check = async (name, want, got) => { n++; if (await got !== want) { bad++; console.log('FAIL', name); } };

await fetch(`${HOST}/emulator/v1/${ROOT}`, { method: 'DELETE' });
const card = (uid, username, name = uid) => [set(`usernames/${username}`, { uid }), set(`social/${uid}`, { username, name })];
const ask = (from, a, b) => set(`friendships/${a}_${b}`, { members: [a, b], requestedBy: from, status: 'pending' }, { stamp: 'createdAt' });
const accept = (a, b) => set(`friendships/${a}_${b}`, { status: 'accepted' }, { stamp: 'acceptedAt', mask: ['status'] });
const slot = () => Math.floor(Date.now() / 900000);
const nudge = (from, to, kind, extra = {}, s = slot()) => set(`nudges/${from}_${to}_${kind}_${s}`, { from, to, kind, ...extra }, { stamp: 'createdAt' });

await check('claim name', true, commit('ann', ...card('ann', 'ann1')));
await check('claim second', true, commit('bob', ...card('bob', 'bob1')));
await check('claim third', true, commit('eve', ...card('eve', 'eve1')));
await check('taken name', false, commit('eve', set('usernames/ann1', { uid: 'eve' }), set('social/eve', { username: 'ann1', name: 'x' })));
await check('card without name doc', false, commit('eve', set('social/eve', { username: 'free1', name: 'x' })));
await check('bad characters', false, commit('eve', ...card('eve', 'Eve!!')));
await check('hoarding a name', false, commit('eve', set('usernames/spare1', { uid: 'eve' })));
await check('rename', true, commit('eve', ...card('eve', 'eve2'), del('usernames/eve1')));
await check('picture', true, commit('eve', set('social/eve', { username: 'eve2', name: 'eve', emoji: '🦊' })));
await check('text as picture', false, commit('eve', set('social/eve', { username: 'eve2', name: 'eve', emoji: 'x'.repeat(17) })));
await check('anonymous lookup', false, fetch(`${HOST}/v1/${ROOT}/usernames/ann1`, { headers: { Authorization: `Bearer ${token('zed', 'anonymous')}` } }).then((r) => r.ok));
await check('lookup', true, get('bob', 'usernames/ann1'));
await check('listing names', false, list('bob', 'usernames', 'uid', 'EQUAL', 'ann'));
await check('private profile', false, get('bob', 'profiles/ann'));
await check('medicine stays private', false, get('bob', 'user_states/ann'));
await check('own state', true, commit('ann', set('user_states/ann', { a: 'b' })));

await commit('ann', set('shared/ann', { showsWater: true, showsLikes: true, glasses: 3, goal: 8, likes: [] }));
await check('stranger reads water', false, get('bob', 'shared/ann'));
await check('request as someone else', false, commit('eve', ask('ann', 'ann', 'bob')));
await check('wrong order', false, commit('ann', ask('ann', 'bob', 'ann')));
await check('born accepted', false, commit('ann', set('friendships/ann_bob', { members: ['ann', 'bob'], requestedBy: 'ann', status: 'accepted' }, { stamp: 'createdAt' })));
await check('request', true, commit('ann', ask('ann', 'ann', 'bob')));
await check('accept own request', false, commit('ann', accept('ann', 'bob')));
await check('stranger accepts', false, commit('eve', accept('ann', 'bob')));
await check('pending reads water', false, get('bob', 'shared/ann'));
await check('pending sends', false, commit('ann', nudge('ann', 'bob', 'water')));
await check('accept', true, commit('bob', accept('ann', 'bob')));
await check('friend reads water', true, get('bob', 'shared/ann'));
await check('friend writes water', false, commit('bob', set('shared/ann', { glasses: 1 })));
await check('list own friends', true, list('ann', 'friendships', 'members', 'ARRAY_CONTAINS', 'ann'));
await check('list others friends', false, list('eve', 'friendships', 'members', 'ARRAY_CONTAINS', 'ann'));

await check('water', true, commit('ann', nudge('ann', 'bob', 'water')));
await check('water again', false, commit('ann', nudge('ann', 'bob', 'water')));
await check('water in another slot', false, commit('ann', nudge('ann', 'bob', 'water', {}, slot() + 1)));
await check('song', true, commit('bob', nudge('bob', 'ann', 'song', { title: 'T', artist: 'A' })));
await check('song without title', false, commit('ann', nudge('ann', 'bob', 'song')));
await check('forged sender', false, commit('eve', nudge('ann', 'bob', 'song', { title: 'T', artist: 'A' })));
await check('stranger sends', false, commit('eve', nudge('eve', 'bob', 'water')));
await check('inbox', true, list('bob', 'nudges', 'to', 'EQUAL', 'bob'));
await check('others inbox', false, list('eve', 'nudges', 'to', 'EQUAL', 'bob'));

await check('block and unfriend', true, commit('bob', set('blocks/bob_ann', { blocker: 'bob', blocked: 'ann', name: 'ann' }), del('friendships/ann_bob')));
await check('blocked sees card', false, get('ann', 'social/bob'));
await check('blocked reads water', false, get('ann', 'shared/bob'));
await check('blocked asks again', false, commit('ann', ask('ann', 'ann', 'bob')));
await check('blocked sees the block', false, get('ann', 'blocks/bob_ann'));
await check('own blocks', true, list('bob', 'blocks', 'blocker', 'EQUAL', 'bob'));
await check('unblock', true, commit('bob', del('blocks/bob_ann')));
await check('ask after unblock', true, commit('ann', ask('ann', 'ann', 'bob')));
await check('decline', true, commit('bob', del('friendships/ann_bob')));
await check('report', true, commit('ann', set('reports/r1', { reporter: 'ann', reported: 'bob', reason: 'spam' }, { stamp: 'createdAt' })));
await check('read reports', false, get('ann', 'reports/r1'));
await check('leave', true, commit('eve', del('usernames/eve2'), del('social/eve'), del('shared/eve')));
console.log(bad ? `${bad} of ${n} failed` : `${n} checks passed`);
process.exit(bad ? 1 : 0);
