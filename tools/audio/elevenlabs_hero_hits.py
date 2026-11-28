"""Hero (player squad) hit/swing SFX via team ElevenLabs proxy (11router): meaty, low-metal.
Usage: python tools/audio/elevenlabs_hero_hits.py gen OUT_DIR   (needs ELEVENLABS_ROUTER_TOKEN)
       python tools/audio/elevenlabs_hero_hits.py pick OUT_DIR  (picks best of a/b, writes audio/sfx/*.ogg)"""
import json, os, sys, subprocess, urllib.request, concurrent.futures as cf
import numpy as np, soundfile as sf
BASE = "http://192.168.1.96:11011"
S = "fantasy melee game sound, punchy, dry, short tail, no music, no voice"
HIT = "meaty flesh and leather impact, thick thud, cloth slap"
P = {
 "hit_light": (3, 0.5, f"Quick light melee hit, {HIT}, very subtle low metallic tick, {S}"),
 "hit_heavy": (3, 0.8, f"Heavy weapon blow into leather armor and flesh, deep meaty thud with body punch, faint low metallic ring, {S}"),
 "hit_crit": (2, 1.3, f"Critical strike, sword cutting deep into leather and flesh, huge meaty thud with bass boom and gore squelch, low metallic ring accent, {S}"),
 "hit_slice": (1, 0.5, f"Sword slicing through cloth and flesh, wet cut with short swish, faint blade edge on leather, {S}"),
 "hit_pierce": (1, 0.5, f"Spear stab piercing leather and flesh, sharp thrust thunk, wet puncture, no metal clang, {S}"),
 "hit_crush": (1, 0.6, f"Hammer or fist crushing blow into body, bone crunch, deep heavy thump, no metal, {S}"),
 "swing_blade_light": (2, 0.5, f"Fast sword swing whoosh through air, clean swish, no impact, no metal ring, {S}"),
 "swing_blade_heavy": (1, 0.6, f"Big heavy sword swing, deep air whoosh, no impact, no metal ring, {S}"),
 "swing_dagger_light": (2, 0.5, f"Tiny quick dagger swipe, short thin air swish, no impact, {S}"),
 "swing_dagger_heavy": (1, 0.5, f"Fast dagger slash whoosh, sharp air cut, no impact, {S}"),
 "swing_fists_light": (2, 0.5, f"Quick punch swing, short cloth sleeve whoosh, no impact, {S}"),
 "swing_fists_heavy": (1, 0.5, f"Strong punch swing, heavy cloth whoosh, no impact, {S}"),
 "swing_spear_light": (2, 0.5, f"Spear thrust swish through air, short wooden pole whoosh, no impact, {S}"),
 "swing_spear_heavy": (1, 0.5, f"Powerful spear lunge whoosh, wooden shaft air cut, no impact, {S}"),
 "swing_hammer_light": (2, 0.5, f"Hammer swing, deep heavy air whoosh, wooden handle, no impact, {S}"),
 "swing_hammer_heavy": (1, 0.7, f"Huge war hammer swing, massive low whoosh, no impact, {S}"),
}
def names(k, n): return [k] if n == 1 else [f"{k}_{i}" for i in range(1, n + 1)]
def post(body, out):
    req = urllib.request.Request(BASE + "/v1/sound-generation", json.dumps(body).encode(), {"xi-api-key": os.environ["ELEVENLABS_ROUTER_TOKEN"], "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=300) as r: open(out, "wb").write(r.read()); return out, r.status
    except urllib.error.HTTPError as e: return out, f"{e.code} {e.read()[:200]!r}"
def load(p):
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-ac", "1", "-ar", "44100", "-f", "f32le", "-"], capture_output=True, check=True)
    return np.frombuffer(r.stdout, np.float32).copy()
def rms(x): return float(np.sqrt(np.mean(x ** 2)) + 1e-9)
def trim(x, length):
    a = np.abs(x); th = a.max() * 0.06; i = max(0, int(np.argmax(a > th)) - 44)
    x = x[i:i + length]; f = min(len(x) // 3, 2205)
    x[-f:] *= np.linspace(1, 0, f) ** 2; return x
def score(x):  # sharp transient + loud body early
    n = len(x); a = np.abs(x); pk = int(np.argmax(a)); return a.max() / rms(x) * (1.0 - pk / n) + 2 * rms(x[: n // 3]) / rms(x)
if __name__ == "__main__":
    mode, o = sys.argv[1], sys.argv[2]
    if mode == "gen":
        os.makedirs(o, exist_ok=True)
        with cf.ThreadPoolExecutor(4) as ex:
            js = [ex.submit(post, {"text": t, "duration_seconds": d, "prompt_influence": 0.6}, f"{o}/{n}_{c}.mp3")
                  for k, (cnt, d, t) in P.items() for n in names(k, cnt) for c in "ab"]
            for j in js: print(*j.result(), flush=True)
    else:
        for k, (cnt, d, t) in P.items():
            for n in names(k, cnt):
                dst = f"audio/sfx/{n}.ogg"; old = load(dst)
                length = int(len(old) * 1.15) + 2205
                best = max((trim(load(f"{o}/{n}_{c}.mp3"), length) for c in "ab"), key=score)
                best *= rms(old) / rms(best)
                up = np.abs(np.interp(np.arange(len(best) * 4) / 4, np.arange(len(best)), best)).max()
                if up > 0.891: best *= 0.891 / up
                tmp = f"{o}/{n}.wav"; sf.write(tmp, best, 44100)
                subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-ac", "1", "-c:a", "libvorbis", "-q:a", "4", dst], check=True)
                print(n, f"{len(old)/44100:.2f}s -> {len(best)/44100:.2f}s")
