// Sky Island town presence (Boss 2026-12-16).
// One authoritative match per hub instance. Clients send a place, a facing and a move/run flag.
// Look and name are copied from the stored profile, never from the packet.
// The island is ~50 m, so the instance (cap 40) is the interest set; a full one opens the next.
// Numbers stay in lockstep with logic/hub_presence.gd.
var HUB_LABEL = "zorx-hub-v1";
var HUB_REGISTRY = "zorx_hub_v1";
var HUB_CAP = 40;
var HUB_TICK = 10;
var HUB_RUN = 3.8 * 1.75;
var HUB_SLACK = 1.25;
var HUB_MAX_DT = 0.45;
var HUB_LIVE = 3;
var HUB_RESYNC = 15;
var HUB_TELEPORT = 8;
var HUB_RADIUS = 26;

function hubText(value: any): string {
    return typeof value === "string" ? value.slice(0, 32) : "";
}

function hubLookOf(profile: any): {hair: string; hair_color: string; iris: string; skin: string; outfit: string} {
    var appearance = profile && profile.appearance ? profile.appearance : {};
    return {
        hair: hubText(appearance.summoner_hair),
        hair_color: hubText(appearance.summoner_hair_color),
        iris: hubText(appearance.summoner_iris),
        skin: hubText(appearance.summoner_skin),
        outfit: hubText(appearance.summoner_outfit),
    };
}

// Seconds of running a sample may spend. actor.tick is the last ACCEPTED tick, so a refusal never
// shrinks the next window. Unspent time is banked (actor.spare, capped at HUB_MAX_DT) so a 30 fps
// sender (one packet per 0.133 s) or two packets that land in one tick still pass.
// A long silence is capped at HUB_MAX_DT. A refusal within HUB_LIVE ticks proves the sender kept
// talking, so the next sample may cover the whole time since the last accepted place (still under
// HUB_TELEPORT): a runner after a network stall catches up instead of freezing for everyone.
function hubReach(actor: any, tick: number): number {
    var reach = Math.max(0, actor.spare) + Math.max(0, tick - actor.tick) / HUB_TICK;
    var live = actor.refused >= actor.tick && tick - actor.refused <= HUB_LIVE;
    return live ? reach : Math.min(reach, HUB_MAX_DT);
}

// "" accepts. "bounds" / "speed" / "teleport" leave the last place unchanged.
function hubJudge(actor: any, x: number, z: number, tick: number): string {
    if (x * x + z * z > HUB_RADIUS * HUB_RADIUS) { return "bounds"; }
    if (!actor.spawned) { return ""; }
    var dist = Math.sqrt(Math.pow(x - actor.x, 2) + Math.pow(z - actor.z, 2));
    if (dist > HUB_TELEPORT) { return "teleport"; }
    if (dist > HUB_RUN * hubReach(actor, tick) * HUB_SLACK + 0.05) { return "speed"; }
    return "";
}

function hubOpen(nk: nkruntime.Nakama, id: string): nkruntime.Match | null {
    try {
        var found = nk.matchGet(id);
        if (found && found.label === HUB_LABEL && found.size < HUB_CAP) { return found; }
    } catch (_) { /* ended */ }
    return null;
}

var hubDiscover: nkruntime.RpcFunction = function(ctx, _logger, nk, payload) {
    if (payload !== '{"v":1}') { return nameResult("invalid_payload"); }
    var player = roomProfile(nk, nameUser(ctx));
    if (!player) { return nameResult("character_required"); }
    if (player.state.active_room) { return nameResult("in_match"); }
    for (var attempt = 0; attempt < 3; attempt++) {
        var registry = nameObject(nk, HUB_REGISTRY, "current", SYSTEM_OWNER);
        var current = registry && typeof registry.value.match_id === "string" ? hubOpen(nk, registry.value.match_id) : null;
        if (!current) {
            var matches = nk.matchList(100, true, HUB_LABEL, 0, HUB_CAP - 1);
            matches.sort(function(a, b) { return a.size - b.size; });
            current = matches.length ? matches[0] : null;
        }
        var selected = current ? current.matchId : nk.matchCreate("zorx_hub", {});
        try {
            nk.storageWrite([roomPut(HUB_REGISTRY, "current", SYSTEM_OWNER, {match_id: selected}, registry ? registry.version : "*")]);
            return JSON.stringify({v: 1, ok: true, match: selected, capacity: HUB_CAP});
        } catch (_) { /* a concurrent discover won the registry; reread it */ }
    }
    return nameResult("rate_limited");
};

var hubDiscoverGateway: nkruntime.RpcFunction = function(ctx, logger, nk, payload) {
    return rpcDispatch("zorx_hub_v1", hubDiscover, ctx, logger, nk, payload);
};

var hubInit: nkruntime.MatchInitFunction<any> = function() {
    return {state: {players: {}, empty: 0}, tickRate: HUB_TICK, label: HUB_LABEL};
};

var hubJoinAttempt: nkruntime.MatchJoinAttemptFunction<any> = function(ctx, _logger, nk, _dispatcher, _tick, state, presence) {
    var player = roomProfile(nk, presence.userId);
    var seats = Object.keys(state.players).length;
    var actorContext: any = {userId: presence.userId, env: ctx.env};
    var accept = seats < HUB_CAP && !state.players[presence.userId] && !!player && !player.state.active_room && googleAccountAllowed(actorContext, nk);
    return {state: state, accept: accept, rejectMessage: "hub_unavailable"};
};

var hubJoin: nkruntime.MatchJoinFunction<any> = function(_ctx, _logger, nk, dispatcher, tick, state, presences) {
    presences.forEach(function(p) {
        if (Object.keys(state.players).length >= HUB_CAP || state.players[p.userId]) { dispatcher.matchKick([p]); return; }
        var player = roomProfile(nk, p.userId);
        if (!player) { return; }
        state.players[p.userId] = {
            presence: p, id: p.userId, name: player.name, look: hubLookOf(player.state.profile),
            x: 0, z: 0, fx: 0, fz: 1, moving: 0, running: 0, tick: tick, spare: HUB_MAX_DT, refused: -1000, streak: -1000, lookTick: -1000, spawned: false,
        };
    });
    return {state: state};
};

var hubLeave: nkruntime.MatchLeaveFunction<any> = function(_c, _l, _n, _d, _t, state, presences) {
    presences.forEach(function(p) {
        var old = state.players[p.userId];
        if (old && old.presence.sessionId === p.sessionId) { delete state.players[p.userId]; }
    });
    return {state: state};
};

// The hub is cosmetic: nobody may stay frozen for others. A sender refused without a break
// (each refusal within HUB_LIVE ticks of the last) for HUB_RESYNC ticks is accepted once as a resync
// at its newest on-island place; others see one snap. Teleports inside that window stay refused.
function hubResync(actor: any, reason: string, tick: number): boolean {
    if (reason === "" || reason === "bounds" || !actor.spawned) { return false; }
    var streaking = actor.refused >= actor.tick && tick - actor.refused <= HUB_LIVE;
    if (!streaking) { actor.streak = tick; }
    return tick - actor.streak >= HUB_RESYNC;
}

function hubApply(actor: any, sample: any, tick: number): boolean {
    var reason = hubJudge(actor, sample.x, sample.z, tick);
    if (hubResync(actor, reason, tick)) {
        reason = "";
        actor.spawned = false;
    }
    if (reason) { actor.refused = tick; return false; }
    if (actor.spawned) {
        var used = Math.sqrt(Math.pow(sample.x - actor.x, 2) + Math.pow(sample.z - actor.z, 2)) / (HUB_RUN * HUB_SLACK);
        actor.spare = Math.min(HUB_MAX_DT, Math.max(0, hubReach(actor, tick) - used));
    } else {
        actor.spare = HUB_MAX_DT;
    }
    actor.tick = tick;
    actor.x = sample.x; actor.z = sample.z;
    actor.fx = Math.max(-1, Math.min(1, sample.fx));
    actor.fz = Math.max(-1, Math.min(1, sample.fz));
    actor.moving = sample.moving === 1 ? 1 : 0;
    actor.running = sample.running === 1 ? 1 : 0;
    actor.spawned = true;
    return true;
}

var hubLoop: nkruntime.MatchLoopFunction<any> = function(_ctx, _logger, nk, dispatcher, tick, state, messages) {
    // Several packets from one sender can land in one tick (jitter, a 30 fps sender). Only the
    // NEWEST place counts: messages arrive in order, so a later valid sample replaces an earlier one.
    var newest: {[id: string]: any} = {};
    var looked: {[id: string]: boolean} = {};
    messages.forEach(function(m) {
        var actor = state.players[m.sender.userId];
        if (!actor || actor.presence.sessionId !== m.sender.sessionId) { return; }
        if (!m.data || m.data.byteLength > 256) { return; }
        if (m.opCode === 4 && looked[actor.id]) { return; }
        try {
            var body = JSON.parse(nk.binaryToString(m.data));
            if (!body || Array.isArray(body)) { return; }
            if (m.opCode === 4) {
                looked[actor.id] = true;
                if (Object.keys(body).length !== 1 || body.v !== 1 || tick - actor.lookTick < HUB_TICK) { return; }
                var fresh = roomProfile(nk, actor.id);
                if (!fresh) { return; }
                actor.look = hubLookOf(fresh.state.profile);
                actor.name = fresh.name;
                actor.lookTick = tick;
                return;
            }
            if (m.opCode !== 1 || Object.keys(body).length !== 6) { return; }
            var keys = ["x", "z", "fx", "fz", "moving", "running"];
            for (var i = 0; i < keys.length; i++) {
                if (typeof body[keys[i]] !== "number" || !isFinite(body[keys[i]])) { return; }
            }
            newest[actor.id] = body;
        } catch (_) { /* a bad packet changes nothing */ }
    });
    Object.keys(newest).forEach(function(id) {
        var actor = state.players[id];
        if (actor) { hubApply(actor, newest[id], tick); }
    });
    var ids = Object.keys(state.players);
    if (!ids.length) {
        state.empty++;
        if (state.empty > HUB_TICK * 10) { return null; }
    } else { state.empty = 0; }
    var actors = ids.filter(function(id) { return state.players[id].spawned; }).map(function(id) {
        var a = state.players[id];
        var row: any = {id: a.id, name: a.name, x: a.x, z: a.z, fx: a.fx, fz: a.fz, moving: a.moving, running: a.running};
        var look = a.look;
        row.hair = look.hair; row.hair_color = look.hair_color; row.iris = look.iris; row.skin = look.skin; row.outfit = look.outfit;
        return row;
    });
    if (actors.length) { dispatcher.broadcastMessage(2, JSON.stringify({v: 1, actors: actors}), null, null, false); }
    return {state: state};
};

var hubTerminate: nkruntime.MatchTerminateFunction<any> = function(_c, _l, _n, _d, _t, state) { return {state: state}; };
var hubSignal: nkruntime.MatchSignalFunction<any> = function(_c, _l, _n, _d, _t, state, _data) { return {state: state, data: ""}; };
