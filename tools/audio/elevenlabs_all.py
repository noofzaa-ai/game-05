"""Replace the remaining synthesized zorx sounds with ElevenLabs versions via the team proxy (11router).
Usage: python tools/audio/elevenlabs_all.py gen OUT_DIR [names...]   (needs ELEVENLABS_ROUTER_TOKEN; skips existing candidates)
       python tools/audio/elevenlabs_all.py pick OUT_DIR [names...]  (best of a/b -> audio/<dir>/<name>.ogg, loudness matched to the old file)
Style: dark-fantasy ink-brush auto-battler; meaty not clangy; UI soft paper/brush/wood; footsteps on dirt/grass."""
import json, os, sys, time, subprocess, urllib.request, urllib.error, concurrent.futures as cf
import numpy as np, soundfile as sf
BASE = "http://192.168.1.96:11011"
SR = 44100
S = "dark fantasy game sound effect, punchy, dry, short tail, no music, no voice"
M = "dark fantasy monster game sound effect, organic, no music"
U = "soft clean UI sound for an ink brush painted fantasy game, paper and wood tones, very short, dry, no music, no metal"
# name: (folder, generation seconds, prompt, kind)   kind: sfx | loop (ambience) | music (try /v1/music, fallback none) | sting (music sting via SFX)
P = {
 "skill_cast_blade": ("sfx", 0.8, f"Sword skill charge, blade drawn with a rising swirling ink energy whoosh, magical brush swish, {S}", "sfx"),
 "skill_cast_dagger": ("sfx", 0.7, f"Quick assassin skill activation, sharp double air swish with dark shadowy hiss, {S}", "sfx"),
 "skill_cast_fists": ("sfx", 0.7, f"Martial arts power-up, fists clenched, cloth snap and deep chi energy thump, {S}", "sfx"),
 "skill_cast_hammer": ("sfx", 0.9, f"War hammer skill wind-up, heavy rising low rumble and big air whoosh, {S}", "sfx"),
 "skill_cast_spear": ("sfx", 0.8, f"Spear skill charge, wooden shaft spin whoosh with rising wind energy, {S}", "sfx"),
 "skill_impact_blade": ("sfx", 0.8, f"Magical sword skill slash impact, wet deep cut through flesh with ink energy burst, meaty, no metal clang, {S}", "sfx"),
 "skill_impact_dagger": ("sfx", 0.6, f"Rapid flurry of dagger stabs into flesh, quick wet punctures ending in a sharp thunk, no metal clang, {S}", "sfx"),
 "skill_impact_fists": ("sfx", 0.8, f"Powerful chi punch impact into body, deep meaty thump with energy shockwave burst, {S}", "sfx"),
 "skill_impact_hammer": ("sfx", 1.7, f"Huge hammer skill smash into the ground, massive earth thud, rocks and dirt crumbling, bass boom, no metal, {S}", "sfx"),
 "skill_impact_spear": ("sfx", 1.3, f"Spear skill piercing thrust impact, deep wet puncture through body with wind blast, no metal clang, {S}", "sfx"),
 "ultimate_blade": ("sfx", 1.8, f"Ultimate sword technique, giant sweeping ink-brush energy slash with deep whoosh and heavy meaty impact boom, epic, {S}", "sfx"),
 "ultimate_dagger": ("sfx", 2.2, f"Ultimate assassin technique, many lightning fast blade slashes and shadow whooshes ending in a heavy finishing stab, {S}", "sfx"),
 "ultimate_fists": ("sfx", 2.2, f"Ultimate martial arts barrage, rapid flurry of heavy punches into body ending with a huge thunderous chi blast, {S}", "sfx"),
 "ultimate_hammer": ("sfx", 2.6, f"Ultimate hammer strike, colossal ground smash earthquake, deep boom, rocks cracking and debris falling, no metal, {S}", "sfx"),
 "ultimate_spear": ("sfx", 2.3, f"Ultimate spear technique, spinning wind vortex whoosh then a massive piercing thrust with energy explosion, {S}", "sfx"),
 "ultimate_boom": ("sfx", 2.7, f"Epic magical ink explosion, deep cinematic boom with rumbling tail and swirling energy, {S}", "sfx"),
 "ultimate_cast": ("sfx", 1.1, f"Ultimate ability activation, deep rising magical power-up swell with ink brush whoosh, {S}", "sfx"),
 "bite_monster": ("sfx", 0.5, f"Beast bite attack, snapping jaws crunch with wet chomp, {M}, short", "sfx"),
 "swing_monster": ("sfx", 0.5, f"Monster claw swipe, heavy air whoosh with a low growl breath, no impact, {M}, short", "sfx"),
 "monster_roar": ("sfx", 2.0, f"Fierce monster roar, deep guttural beast growl, {M}", "sfx"),
 "enemy_hurt_1": ("sfx", 0.9, f"Goblin creature pained grunt when hit, short guttural cry, {M}", "sfx"),
 "enemy_hurt_2": ("sfx", 0.9, f"Orc monster hurt groan, short pained snarl, {M}", "sfx"),
 "enemy_hurt_3": ("sfx", 0.9, f"Small beast yelp of pain when struck, short gruff grunt, {M}", "sfx"),
 "enemy_death_1": ("sfx", 1.0, f"Monster death cry, dying guttural groan fading out, {M}", "sfx"),
 "enemy_death_2": ("sfx", 1.0, f"Creature death, final pained gasp and rattle collapse, {M}", "sfx"),
 "enemy_windup": ("sfx", 0.5, f"Monster preparing to attack, quick rising snarl and cloth rustle, warning cue, {M}, short", "sfx"),
 "body_fall": ("sfx", 1.3, f"Body collapsing onto dirt ground, heavy thud with armor leather rustle and dust, {S}", "sfx"),
 "guard_block": ("sfx", 0.6, f"Blocking a blow with a wooden shield, solid thick wood thunk, no metal ring, {S}", "sfx"),
 "guard_block_2": ("sfx", 0.6, f"Parrying an attack with a leather bracer and shield, dull heavy block thud, no metal ring, {S}", "sfx"),
 "guard_break": ("sfx", 1.5, f"Shield guard broken, wooden shield cracking and splintering with heavy impact and stagger, {S}", "sfx"),
 "dodge": ("sfx", 0.5, f"Quick dodge roll, fast cloth whoosh and light dirt scuff, {S}", "sfx"),
 "resist": ("sfx", 0.5, f"Magic effect resisted, soft ink energy fizzle and dull shimmer deflect, {S}", "sfx"),
 "buff_up": ("sfx", 1.3, f"Character power buff, warm rising magical ink shimmer with soft chime swell, positive, {S}", "sfx"),
 "debuff": ("sfx", 0.7, f"Curse debuff applied, dark descending magical hiss and murky ink drip, negative, {S}", "sfx"),
 "dot_tick": ("sfx", 0.5, f"Tiny poison damage tick, short wet sizzle blip, {S}, extremely short", "sfx"),
 "stamina_empty": ("sfx", 0.5, f"Out of stamina, tired exhausted breath puff with dull low thump, {S}", "sfx"),
 "launch": ("sfx", 0.5, f"Body knocked up into the air by an uppercut, upward whoosh with cloth flap, {S}", "sfx"),
 "land": ("sfx", 1.0, f"Character landing on dirt ground after a jump, solid boot thud and dust scuff, {S}", "sfx"),
 "jump": ("sfx", 0.5, f"Character jump, quick boots push off dirt with light cloth whoosh, {S}", "sfx"),
 "get_up": ("sfx", 0.5, f"Character getting up from the ground, leather and cloth rustle with boot scuff, {S}", "sfx"),
 "player_down": ("sfx", 1.6, f"Hero knocked out, heavy body fall to the ground with a sombre low ink drone fade, {S}", "sfx"),
 "rest": ("sfx", 2.4, "Resting at a campfire, soft warm healing shimmer with gentle crackling fire and a calm breath, fantasy game sound, no music, no voice", "sfx"),
 "ui_hover": ("sfx", 0.5, f"Tiny soft paper brush tick for button hover, {U}", "sfx"),
 "ui_click": ("sfx", 0.5, f"Soft wooden button click with a paper tap, {U}", "sfx"),
 "ui_select": ("sfx", 0.5, f"Gentle select tap, soft wooden bead tick, {U}", "sfx"),
 "ui_tab": ("sfx", 0.5, f"Page turn tab switch, short paper flick, {U}", "sfx"),
 "ui_equip": ("sfx", 0.5, f"Equip item, soft leather strap and cloth snug, {U}", "sfx"),
 "ui_unequip": ("sfx", 0.5, f"Unequip item, soft cloth slide off and leather loosen, {U}", "sfx"),
 "ui_error": ("sfx", 0.5, f"Error denied, dull low double wooden knock, {U}", "sfx"),
 "ui_open": ("sfx", 0.6, f"Open menu, paper scroll unrolling with a soft brush swish, {U}", "sfx"),
 "ui_close": ("sfx", 0.5, f"Close menu, paper scroll rolling shut with a soft thump, {U}", "sfx"),
 "ui_discard": ("sfx", 0.5, f"Discard item, paper crumple toss, {U}", "sfx"),
 "ui_repair": ("sfx", 0.6, f"Repair item, soft wooden mallet taps and cloth wrap, {U}", "sfx"),
 "ui_upgrade": ("sfx", 1.4, "Item upgrade success, warm magical ink shimmer swell with a soft bright chime, rewarding, fantasy UI sound, no music, no voice", "sfx"),
 "gold_1": ("sfx", 0.6, f"Few gold coins clinking into a leather pouch, soft, {S}", "sfx"),
 "gold_2": ("sfx", 0.6, f"Handful of gold coins pickup jingle, soft and warm, {S}", "sfx"),
 "item_drop": ("sfx", 0.5, f"Loot item dropping onto dirt ground, soft thud with a small sparkle, {S}", "sfx"),
 "item_pickup": ("sfx", 0.5, f"Pick up item, quick leather bag grab with soft cloth rustle, {S}", "sfx"),
 "material_pickup": ("sfx", 0.5, f"Pick up crafting material, wood and herb bundle rustle, {S}", "sfx"),
 **{f"footstep_{i}": ("sfx", 0.5, f"Single soft footstep on dirt and grass, leather boot, subtle, {S}, one step only", "sfx") for i in range(1, 5)},
 **{f"footstep_run_{i}": ("sfx", 0.5, f"Single running footstep on dirt and grass, leather boot, slightly heavier scuff, subtle, {S}, one step only", "sfx") for i in range(1, 5)},
 "ambience_campfire": ("ambience", 22.0, "Seamless loop ambience, night campfire crackling and popping, soft wind, distant crickets, no music, no voice", "loop"),
 "ambience_ink_garden": ("ambience", 22.0, "Seamless loop ambience, calm eastern garden, gentle breeze in bamboo leaves, soft birds, distant water stream, no music, no voice", "loop"),
 "ambience_shrine": ("ambience", 22.0, "Seamless loop ambience, quiet ancient mountain shrine, soft wind, faint distant wind chimes, low hollow air tone, no music, no voice", "loop"),
 "stage_ink_trail": ("music", 58.0, "Seamless loop, adventurous dark fantasy east asian music, guzheng, shakuhachi flute, taiko, strings, steady 100 bpm, no vocals", "music"),
 "hub_ember_waltz": ("music", 57.6, "Seamless loop, warm cozy fantasy town waltz, 3/4 time, acoustic strings, flute, soft harp, calm, no vocals", "music"),
 "boss_war_drums": ("music", 27.4, "Seamless loop, tense tribal orc war drums, dark fantasy boss battle, heavy taiko and frame drums, low horn drones, driving 120 bpm, no vocals", "music"),
 "stinger_stage_clear": ("music", 5.0, "Short triumphant victory music stinger, east asian fantasy, bright flute and guzheng flourish with taiko hit and warm string chord ending, no vocals", "sting"),
 "stinger_defeat": ("music", 7.0, "Short sombre defeat music stinger, dark fantasy, low descending strings and a soft taiko, fading shakuhachi, no vocals", "sting"),
}
def post(path, body, out, tries=6):
    for t in range(tries):
        req = urllib.request.Request(BASE + path, json.dumps(body).encode(), {"xi-api-key": os.environ["ELEVENLABS_ROUTER_TOKEN"], "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=300) as r:
                data = r.read()
            open(out, "wb").write(data); return out, r.status
        except urllib.error.HTTPError as e:
            msg = f"{e.code} {e.read()[:200]!r}"
            if e.code in (429, 500, 502, 503) and "exhausted" not in msg and t < tries - 1:
                time.sleep(4 * 2 ** t); continue
            return out, msg
        except Exception as e:  # network hiccup
            if t < tries - 1: time.sleep(4 * 2 ** t); continue
            return out, repr(e)
def load(p, ch=1):
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-ac", str(ch), "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True)
    return np.frombuffer(r.stdout, np.float32).copy().reshape(-1, ch)
def rms(x): return float(np.sqrt(np.mean(x ** 2)) + 1e-9)
def trim(x, length):
    a = np.abs(x).max(1); th = a.max() * 0.06; i = max(0, int(np.argmax(a > th)) - 44)
    x = x[i:i + length].copy(); f = min(len(x) // 3, 2205)
    x[-f:] *= (np.linspace(1, 0, f) ** 2)[:, None]; return x
def score(x):
    m = x.mean(1); n = len(m); a = np.abs(m); pk = int(np.argmax(a))
    return a.max() / rms(m) * (1.0 - pk / n) + 2 * rms(m[: n // 3]) / rms(m)
def loopify(x, xf):  # crossfade the tail into the head so the file loops seamlessly
    n = len(x) - xf; out = x[:n].copy(); w = np.linspace(0, 1, xf)[:, None]
    out[:xf] = x[n:] * np.sqrt(1 - w) + out[:xf] * np.sqrt(w); return out
def steadiness(x):  # ambience: prefer even loudness (no big events) and no near-silence
    m = x.mean(1); b = m[: len(m) // 4410 * 4410].reshape(-1, 4410); r = np.sqrt((b ** 2).mean(1)) + 1e-9
    return -np.std(20 * np.log10(r))
def limit(x, peak=0.891):
    up = np.abs(np.stack([np.interp(np.arange(len(x) * 4) / 4, np.arange(len(x)), x[:, c]) for c in range(x.shape[1])])).max()
    return x * (peak / up) if up > peak else x
def select(argv): return [n for n in P if not argv or n in argv]
if __name__ == "__main__":
    mode, o, want = sys.argv[1], sys.argv[2], select(sys.argv[3:])
    os.makedirs(o, exist_ok=True)
    if mode == "gen":
        jobs = []
        with cf.ThreadPoolExecutor(4) as ex:
            for n in want:
                d_, sec, text, kind = P[n]
                for c in "ab":
                    out = f"{o}/{n}_{c}.mp3"
                    if os.path.exists(out) and os.path.getsize(out) > 1000: continue
                    if kind == "music":
                        if c == "b": continue  # music API is paid-plan only on this proxy: one try per track
                        jobs.append(ex.submit(post, "/v1/music", {"prompt": text, "music_length_ms": int(sec * 1000)}, out, 1))
                    else:
                        body = {"text": text, "duration_seconds": max(0.5, min(sec, 22.0)), "prompt_influence": 0.6}
                        if kind == "loop": body["loop"] = True
                        jobs.append(ex.submit(post, "/v1/sound-generation", body, out))
            for j in jobs:
                out, st = j.result(); print(out, st, flush=True)
                if st != 200 and os.path.exists(out) and os.path.getsize(out) < 1000: os.remove(out)
    else:
        for n in want:
            d_, sec, text, kind = P[n]
            cands = [f"{o}/{n}_{c}.mp3" for c in "ab" if os.path.exists(f"{o}/{n}_{c}.mp3")]
            if not cands: print(n, "KEPT-OLD (no candidate)"); continue
            dst = f"audio/{d_}/{n}.ogg"; ch = 1 if d_ == "sfx" else 2
            old = load(dst, ch)
            if kind == "loop":
                xs = [load(c, ch) for c in cands]; best = max(xs, key=steadiness)
                best = loopify(best, int(1.5 * SR))
            elif kind == "music":
                best = loopify(load(cands[0], ch), int(1.0 * SR))
            else:
                length = int(len(old) * 1.15) + 2205 if kind == "sfx" else int(len(old) * 1.2)
                if kind == "sting": length = len(old) + SR
                best = max((trim(load(c, ch), length) for c in cands), key=score)
            best = limit(best * (rms(old) / rms(best)))
            tmp = f"{o}/{n}.wav"; sf.write(tmp, best, SR)
            q = {"sfx": "4", "ambience": "1", "music": "1"}[d_]
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-ac", str(ch), "-c:a", "libvorbis", "-q:a", q, dst], check=True)
            print(n, f"{len(old)/SR:.2f}s -> {len(best)/SR:.2f}s", os.path.getsize(dst))
