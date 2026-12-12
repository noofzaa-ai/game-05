extends RefCounted
## Diagnostics only (app ping, Lag Reports): where a pong may wait on the server side.
## - kernel TCP queues of one peer's socket, read from /proc/net/tcp{,6} on Linux (the room image);
##   tx_queue = bytes written by Godot but not yet acknowledged by the next hop (unsent + in flight).
## - -1 when the platform has no /proc (Windows/macOS dev runs) or the socket row was not found.
## Read once per ping (1/s per peer), never on the tick path.
## The row is matched by both ports AND the peer's address (QA 2026-12-12: two clients behind different NATs can share a
## source port). /proc prints addresses as the kernel stores them: IPv4 as one 32-bit word, IPv6 as four, each in host
## byte order (little-endian on the room image's x86_64 / arm64). An IPv4 peer on a dual-stack socket shows up in tcp6
## as ::ffff:a.b.c.d. An empty remote_host matches on ports only (old callers).
const PATHS := ["/proc/net/tcp", "/proc/net/tcp6"]

static func queues(local_port: int, remote_port: int, remote_host: String = "") -> Dictionary:
	for path in PATHS:
		if not FileAccess.file_exists(path): continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null: continue
		var lines := PackedStringArray()
		# /proc files report length 0, so read line by line instead of get_as_text().
		while not file.eof_reached():
			lines.append(file.get_line())
		file.close()
		var row := parse("\n".join(lines), local_port, remote_port, remote_host)
		if not row.is_empty(): return row
	return {"tx_queue": -1, "rx_queue": -1}

## Pure: finds the ESTABLISHED row local_port -> remote_host:remote_port in /proc/net/tcp{,6} text.
static func parse(text: String, local_port: int, remote_port: int, remote_host: String = "") -> Dictionary:
	var hosts := address_hex(remote_host)
	if not remote_host.is_empty() and hosts.is_empty():
		return {}  # (an address we cannot read: never guess a row by ports alone)
	for line in text.split("\n"):
		var cols := line.strip_edges().split(" ", false)
		if cols.size() < 5 or not cols[1].contains(":") or not cols[2].contains(":"): continue
		if cols[3] != "01": continue # 01 = TCP_ESTABLISHED
		if cols[1].get_slice(":", 1).hex_to_int() != local_port: continue
		if cols[2].get_slice(":", 1).hex_to_int() != remote_port: continue
		if not hosts.is_empty() and not hosts.has(cols[2].get_slice(":", 0).to_upper()): continue
		var q := cols[4].split(":")
		if q.size() != 2: continue
		return {"tx_queue": q[0].hex_to_int(), "rx_queue": q[1].hex_to_int()}
	return {}

## Pure: the /proc spellings of an address (upper-case hex): IPv4 -> its tcp form and its ::ffff: tcp6 form, IPv6 ->
## its tcp6 form (and the tcp form too when it is ::ffff:a.b.c.d). [] when the text is not an address.
static func address_hex(host: String) -> Array:
	host = host.strip_edges()
	if host.begins_with("[") and host.ends_with("]"):
		host = host.substr(1, host.length() - 2)
	var zone := host.find("%")
	if zone >= 0:
		host = host.substr(0, zone)
	if host.is_empty():
		return []
	if not host.contains(":"):
		var v4 := _ipv4_bytes(host)
		if v4.is_empty(): return []
		var mapped := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff])
		mapped.append_array(v4)
		return [_proc_words(v4), _proc_words(mapped)]
	var v6 := _ipv6_bytes(host)
	if v6.is_empty(): return []
	var out := [_proc_words(v6)]
	if v6.slice(0, 12) == PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff]):
		out.append(_proc_words(v6.slice(12)))
	return out


## Network-order bytes -> /proc text: each 32-bit word printed as the little-endian host stores it.
static func _proc_words(bytes: PackedByteArray) -> String:
	var text := ""
	for w in bytes.size() / 4:
		for b in range(3, -1, -1):
			text += "%02X" % bytes[w * 4 + b]
	return text


static func _ipv4_bytes(host: String) -> PackedByteArray:
	var parts := host.split(".")
	if parts.size() != 4: return PackedByteArray()
	var out := PackedByteArray()
	for part in parts:
		if not part.is_valid_int() or int(part) < 0 or int(part) > 255: return PackedByteArray()
		out.append(int(part))
	return out


static func _ipv6_bytes(host: String) -> PackedByteArray:
	var tail_v4 := PackedByteArray()
	var last_colon := host.rfind(":")
	if host.substr(last_colon + 1).contains("."):  # (::ffff:1.2.3.4)
		tail_v4 = _ipv4_bytes(host.substr(last_colon + 1))
		if tail_v4.is_empty(): return PackedByteArray()
		host = host.substr(0, last_colon + 1) + "0:0"
	var halves := host.split("::")
	if halves.size() > 2: return PackedByteArray()
	var head := halves[0].split(":", false)
	var rest := halves[1].split(":", false) if halves.size() == 2 else PackedStringArray()
	var missing := 8 - head.size() - rest.size()
	if (halves.size() == 1 and missing != 0) or missing < 0: return PackedByteArray()
	var groups := PackedStringArray(head)
	for i in missing: groups.append("0")
	groups.append_array(rest)
	var out := PackedByteArray()
	for g in groups:
		if g.length() > 4 or not g.is_valid_hex_number(): return PackedByteArray()
		var v := g.hex_to_int()
		out.append(v >> 8)
		out.append(v & 0xff)
	if not tail_v4.is_empty():
		for i in 4: out[12 + i] = tail_v4[i]
	return out
