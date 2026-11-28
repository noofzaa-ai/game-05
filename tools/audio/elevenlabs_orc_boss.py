"""Generate orc boss SFX/music candidates via the team ElevenLabs proxy (11router).
Usage: python tools/audio/elevenlabs_orc_boss.py OUT_DIR   (needs ELEVENLABS_ROUTER_TOKEN)"""
import json, os, sys, urllib.request, concurrent.futures as cf
BASE = "http://192.168.1.96:11011"
S = "dark fantasy orc war, heavy, punchy, game-ready, short tail, no music"
SFX = {
 "orc_axe_hit_1": (0.6, f"Heavy orc battle axe hitting armored flesh, crunchy metal impact, {S}"),
 "orc_axe_hit_2": (0.6, f"Brutal orc axe chop impact on shield and body, thick thud, {S}"),
 "orc_axe_hit_3": (0.6, f"Savage orc axe strike, sharp metallic clang with meaty thump, {S}"),
 "boss_slam": (1.5, f"Giant orc boss ground slam, massive earth-shaking boom, rocks cracking, {S}"),
 "boss_windup": (1.0, f"Orc boss charging a heavy attack, rising growl and whoosh build-up, {S}"),
 "boss_shield": (1.2, f"Dark magic shield barrier activating, deep energy hum and crackle, {S}"),
 "warlock_roar": (1.8, f"Orc warlock furious roar, deep guttural monster scream with dark magic echo, {S}"),
 "combo_sting": (1.0, "Bright magical ink-brush chime with a punchy impact, rewarding combo sting, game-ready, short tail"),
}
MUSIC = "Seamless loop, tense tribal orc war drums, dark fantasy boss battle, heavy taiko and frame drums, low horn drones, driving 120 bpm, no vocals"
def post(path, body, out):
    req = urllib.request.Request(BASE + path, json.dumps(body).encode(), {"xi-api-key": os.environ["ELEVENLABS_ROUTER_TOKEN"], "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=300) as r: open(out, "wb").write(r.read()); return out, r.status
    except urllib.error.HTTPError as e: return out, f"{e.code} {e.read()[:300]!r}"
if __name__ == "__main__":
    o = sys.argv[1]; jobs = []
    with cf.ThreadPoolExecutor(8) as ex:
        for n, (d, t) in SFX.items():
            for c in "ab": jobs.append(ex.submit(post, "/v1/sound-generation", {"text": t, "duration_seconds": d, "prompt_influence": 0.6}, f"{o}/{n}_{c}.mp3"))
        if "--music" in sys.argv:
            for c in "ab": jobs.append(ex.submit(post, "/v1/music", {"prompt": MUSIC, "music_length_ms": 30000}, f"{o}/boss_war_drums_{c}.mp3"))
        for j in jobs: print(*j.result())
