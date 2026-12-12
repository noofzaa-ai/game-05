extends RefCounted
## Diagnostics only (app ping, Lag Reports): where a pong may wait on the server side.
## - kernel TCP queues of one peer's socket, read from /proc/net/tcp{,6} on Linux (the room image);
##   tx_queue = bytes written by Godot but not yet acknowledged by the next hop (unsent + in flight).
## - -1 when the platform has no /proc (Windows/macOS dev runs) or the socket row was not found.
## Read once per ping (1/s per peer), never on the tick path.
const PATHS := ["/proc/net/tcp", "/proc/net/tcp6"]

static func queues(local_port: int, remote_port: int) -> Dictionary:
	for path in PATHS:
		if not FileAccess.file_exists(path): continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null: continue
		var lines := PackedStringArray()
		# /proc files report length 0, so read line by line instead of get_as_text().
		while not file.eof_reached():
			lines.append(file.get_line())
		file.close()
		var row := parse("\n".join(lines), local_port, remote_port)
		if not row.is_empty(): return row
	return {"tx_queue": -1, "rx_queue": -1}

## Pure: finds the ESTABLISHED row local_port -> remote_port in /proc/net/tcp text.
static func parse(text: String, local_port: int, remote_port: int) -> Dictionary:
	for line in text.split("\n"):
		var cols := line.strip_edges().split(" ", false)
		if cols.size() < 5 or not cols[1].contains(":") or not cols[2].contains(":"): continue
		if cols[3] != "01": continue # 01 = TCP_ESTABLISHED
		if cols[1].get_slice(":", 1).hex_to_int() != local_port: continue
		if cols[2].get_slice(":", 1).hex_to_int() != remote_port: continue
		var q := cols[4].split(":")
		if q.size() != 2: continue
		return {"tx_queue": q[0].hex_to_int(), "rx_queue": q[1].hex_to_int()}
	return {}
