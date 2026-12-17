// Sky Island hub judge (hub.ts): last-accepted tick, newest packet per tick, recovery, cheats.
// Mirrors tests/test_hub_presence.gd _check_timing on the real runtime build.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const context = {};
vm.createContext(context);
vm.runInContext(fs.readFileSync(path.resolve(__dirname, '../../../build/names-runtime/index.js'), 'utf8'), context);
const C = context;
const RUN = 3.8 * 1.75;

const actorAt = tick => ({presence: {sessionId: 's'}, id: 'u', name: 'U', look: {},
  x: 0, z: 0, fx: 0, fz: 1, moving: 0, running: 0, tick, spare: C.HUB_MAX_DT, refused: -1000, lookTick: -1000, spawned: false});
const sample = (x, z = 0) => ({x, z, fx: 1, fz: 0, moving: 1, running: 1});

// 1. A 30 fps runner (one send per 0.1333 s), packets land in the next tick plus 0..1 tick of jitter,
//    and a 600 ms frame hitch where physics catches up at most 8 steps of 1/60 s.
{
  const nk = {binaryToString: s => s};
  const sent = [];
  const dispatcher = {broadcastMessage(op, data) { sent.push(JSON.parse(data)); }, matchKick() {}};
  const state = {players: {u: actorAt(0)}, empty: 0};
  const arrivals = new Map();
  let t = 0, x = -10, dir = 1, n = 0, nextSend = 0;
  const frame = 1 / 30;
  while (t < 12) {
    const dt = (t >= 3 && t < 3 + frame) ? 0.6 : frame;
    x += dir * Math.min(dt, 8 / 60) * RUN;
    if (Math.abs(x) > 12) dir = -dir;
    t += dt;
    if (t >= nextSend) {
      nextSend = t + 0.1;
      const tick = Math.ceil(t * 10) + (n % 3 === 1 ? 1 : 0);
      if (!arrivals.has(tick)) arrivals.set(tick, []);
      arrivals.get(tick).push({sender: {userId: 'u', sessionId: 's'}, opCode: 1,
        data: JSON.stringify({x, z: 0, fx: dir, fz: 0, moving: 1, running: 1})});
      n++;
    }
  }
  // binaryToString is identity, so data is the JSON string; byteLength is checked, so give it one.
  let refused = 0, doubles = 0;
  const last = Math.max(...arrivals.keys());
  for (let tick = 1; tick <= last; tick++) {
    const msgs = (arrivals.get(tick) || []).map(m => ({...m, data: Object.assign(new String(m.data), {byteLength: m.data.length})}));
    if (msgs.length > 1) doubles++;
    const before = state.players.u.tick;
    C.hubLoop({}, {}, nk, dispatcher, tick, state, msgs);
    if (msgs.length && state.players.u.tick === before && state.players.u.spawned) refused++;
  }
  assert.ok(doubles > 0, 'the run had ticks with two packets');
  assert.equal(refused, 0, `30 fps runner with jitter and a hitch refused ${refused} times`);
  const me = sent[sent.length - 1].actors[0];
  assert.ok(Math.abs(me.x - x) < 1e-6, 'the runner ends where the client is');
}

// 2. Two packets from one sender in one tick: the NEWEST place is kept.
{
  const nk = {binaryToString: s => String(s)};
  const dispatcher = {broadcastMessage() {}, matchKick() {}};
  const state = {players: {u: actorAt(0)}, empty: 0};
  const msg = s => { const d = new String(JSON.stringify(s)); d.byteLength = d.length; return {sender: {userId: 'u', sessionId: 's'}, opCode: 1, data: d}; };
  C.hubLoop({}, {}, nk, dispatcher, 1, state, [msg(sample(0))]);
  C.hubLoop({}, {}, nk, dispatcher, 2, state, [msg(sample(0.6)), msg(sample(1.3))]);
  assert.equal(state.players.u.x, 1.3, 'newest packet in a tick wins');
  assert.equal(state.players.u.tick, 2);
}

// 3. Recovery: a 0.9 s network stall is refused once, then the next tick is accepted.
{
  const a = actorAt(0);
  assert.equal(C.hubApply(a, sample(0), 100), true);
  assert.equal(C.hubApply(a, sample(0.9 * RUN), 109), false, 'stalled sample refused (speed)');
  assert.equal(a.tick, 100, 'a refusal does not move the accepted tick');
  assert.equal(C.hubApply(a, sample(1.0 * RUN), 110), true, 'recovers on the next tick');
  assert.equal(a.x, RUN);
}

// 4. A long silent pause still does not buy a longer step.
{
  const a = actorAt(0);
  C.hubApply(a, sample(1.5), 0);
  assert.equal(C.hubJudge(a, 8, 0, 1000), 'speed');
}

// 5. Real cheats: a teleport is refused (also right after a refusal); a 2x speed hack is held to the cap.
{
  const a = actorAt(0);
  C.hubApply(a, sample(0), 0);
  assert.equal(C.hubJudge(a, 9.5, 0, 1), 'teleport');
  assert.equal(C.hubApply(a, sample(9.5), 1), false);
  assert.equal(C.hubApply(a, sample(9.5), 2), false, 'teleport still refused after a refusal');
  assert.equal(a.x, 0);
  let claim = 0, refused = 0, tick = 2;
  for (let i = 0; i < 40 && claim < 24; i++) {
    tick++;
    claim = Math.min(claim + RUN * 2 * 0.1, 24);
    if (!C.hubApply(a, sample(claim), tick)) refused++;
  }
  const seconds = tick / 10;
  assert.ok(refused > 0, 'a 2x hack is refused');
  assert.ok(a.x <= RUN * C.HUB_SLACK * (seconds + C.HUB_MAX_DT) + 0.05, `hack gained ${a.x} m in ${seconds} s`);
}

// 6. Bounds still refused.
{
  const a = actorAt(0);
  assert.equal(C.hubJudge(a, 30, 0, 1), 'bounds');
}
console.log('hub judge tests passed');

// 7. Resync: a 1.3 s stall (past the 8 m cap) recovers within ~1.5 s; teleport spam is refused for
//    HUB_RESYNC ticks of unbroken refusals, then accepted once.
{
  assert.equal(C.HUB_RESYNC, 15);
  const a = actorAt(0);
  C.hubApply(a, sample(-12), 0);
  let x = -12 + RUN * 1.3, tick = 13, back = -1;
  for (; tick < 40; tick++, x += RUN * 0.1) {
    if (C.hubApply(a, sample(x), tick)) { back = tick; break; }
  }
  assert.ok(back > 13 && back - 13 <= 16, `stall recovered at tick ${back}`);
  assert.equal(a.x, x);
  const b = actorAt(0);
  C.hubApply(b, sample(0), 100);
  const oks = [];
  for (let i = 0; i < 20; i++) {
    const target = b.x + (b.x < 0 ? 9 : -9);
    oks.push(C.hubApply(b, sample(target), 101 + i));
  }
  assert.equal(oks.indexOf(true), C.HUB_RESYNC, 'first accept after a 15-tick refused streak');
  assert.equal(oks.filter(Boolean).length, 1, 'exactly one resync in 20 ticks of spam');
}
console.log('hub resync tests passed');
