extends SceneTree
## App ping probe (tech-artist 2026-12-12): the REAL Room service + REAL netfox session, fixture admission only
## (same FixtureBackend contract as tests/netfox_room_integration.gd), snapshots streaming while the player walks.
## Measures the app ping (netfox_ping -> pong) split into client / network-up / server / network-down legs.
## Not part of run_all (needs two processes). Run via tools/net/ping_probe.py.
##   server: godot --headless --path . --script res://tests/net_ping_probe.gd -- --server [--port N] [--nagle] [--fps N]
##   client: ZORX_TEST_ROOM_URL=ws://host:port godot --headless --path . --script res://tests/net_ping_probe.gd -- [--seconds N] [--out file.json]
class FixtureBackend:
 extends RefCounted
 var maintenance:=false
 var profile:Dictionary
 func backend(request:Dictionary)->Dictionary:
  if request.op=="redeem":return {"ok":true,"room":request.room,"slot":1,"capacity":1,"profile":profile,"fence":"fixturefence","member_fence":"fixturemember","seed":"0000000000000042","farm_map":"goblin_base_gate"}
  return {"ok":true}
var service
var session
var server:=false
var started:=0
var activated:=0
var seconds:=40
var rows:Array=[]
var _last_nonce:=-1
var _turn:=0
func _arg(name:String,fallback:String)->String:
 var args:=OS.get_cmdline_user_args()
 var i:=args.find(name)
 return args[i+1] if i>=0 and i+1<args.size() else fallback
func _initialize()->void:call_deferred("_run")
func _run()->void:
 started=Time.get_ticks_msec();server="--server" in OS.get_cmdline_user_args();seconds=int(_arg("--seconds","40"))
 Engine.max_fps=int(_arg("--fps","60")) # 60 = the room worker (server/shared/private_http.gd) and a 60 Hz browser
 var manager=preload("res://server/rooms/manager.gd").new()
 if server:
  var fixture:=FixtureBackend.new()
  fixture.profile=preload("res://logic/profile.gd").new_player(manager.rules,manager.camp,RandomNumberGenerator.new()).to_dict()
  service=load("res://server/rooms/netfox/service.gd").new();service.name="NetRuntime";root.add_child(service);service.configure(self,manager,fixture)
  service.endpoint.no_delay=not ("--nagle" in OS.get_cmdline_user_args())
  var listening:int=service.start(int(_arg("--port","8061")),_arg("--bind","127.0.0.1"))
  print("PROBE listening ",listening," no_delay=",service.endpoint.no_delay," fps=",Engine.max_fps)
 else:
  session=load("res://client/session/netfox_session.gd").new(null,manager.rules,manager.camp,manager.loot)
  session.state_ready.connect(func():session.scene_presented(session.scene_epoch()))
  session.stage_changed.connect(func():session.scene_presented(session.scene_epoch()))
  var url:=OS.get_environment("ZORX_TEST_ROOM_URL") if not OS.get_environment("ZORX_TEST_ROOM_URL").is_empty() else "ws://127.0.0.1:8061/room-v2"
  if not url.ends_with("/room-v2"):url+="/room-v2"
  assert(session.connect_room(null,{"room":"0123456789abcdef0123456789abcdef","ticket":"a".repeat(64),"player_id":1,"url":url}))
func _process(dt:float)->bool:
 if started==0:return false
 var age:=Time.get_ticks_msec()-started
 if server:
  if age>(seconds+60)*1000:quit()
  return false
 if age>(seconds+40)*1000:printerr("PROBE TIMEOUT");_finish(4);return false
 if session==null:return false
 session.poll(dt)
 if not session.ready or session.server_state.get("meta",{}).get("scene_loading",true):return false
 if activated==0:activated=Time.get_ticks_msec()
 # Walk in a slow square so the snapshot stream carries real movement (and monsters wake up).
 _turn+=1
 var input=preload("res://logic/sim_input.gd").new()
 input.move=[Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP][(_turn/90)%4]
 session.advance_controls(input,dt)
 # Receipt and after_tick pongs can land in one frame: read every app_echo row from the flight recorder.
 for e in session.diagnostics.recorder.events:
  if e.kind=="app_echo" and e.value.get("stage")=="receipt" and int(e.value.nonce)>_last_nonce and int(e.at_ms)-activated>3000:
   _last_nonce=int(e.value.nonce);rows.append(e.value.duplicate())
 if Time.get_ticks_msec()-activated>seconds*1000:_finish(0)
 return false
func _finish(code:int)->void:
 var out:=_arg("--out","")
 var summary:Dictionary=summarize(rows)
 summary["netfox_rtt_ms"]=snappedf(root.get_node("/root/NetworkTimeSynchronizer").rtt*1000.0,0.1)
 summary["snapshot_bytes"]=session._metadata_bytes if session!=null else 0
 print("PROBE RESULT ",JSON.stringify(summary))
 if not out.is_empty():
  var f:=FileAccess.open(out,FileAccess.WRITE);f.store_string(JSON.stringify({"summary":summary,"rows":rows}));f.close()
 if session!=null:session.enter_camp()
 quit(code)
## Pure: p50/p95/max of each numeric field over the receipt rows.
static func summarize(list:Array)->Dictionary:
 var out:={"n":list.size()}
 for key in ["rtt_ms","net_rtt_ms","frame_stall_ms","up_ms","server_ms","down_ms","read_wait_ms","ws_queued_bytes","tcp_tx_queue","tcp_rx_queue"]:
  var values:Array=[]
  for row in list:
   if row.get(key) is int or row.get(key) is float:values.append(float(row[key]))
  if values.is_empty():continue
  values.sort()
  out[key]={"p50":values[int(values.size()*0.5)],"p95":values[mini(values.size()-1,int(values.size()*0.95))],"max":values[-1]}
 return out
