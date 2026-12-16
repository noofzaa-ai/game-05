extends SceneTree
## Estimates the web download per pack and per loading stage from the local import cache, without exporting
## (tech-artist 2026-12-15). Same grouping as pck_split.gd: client/pack_layout.gd picks the pack, an imported file
## goes with its source, GPU texture variants (path.s3tc / path.etc2) go to "<pack>.<format>" (core keeps them all).
##   godot --headless --path . --script res://tools/web/pack_estimate.gd -- <layout.json> [<other layout.json>]
## Prints, per layout: bytes per pack and the boot download for a desktop (s3tc) and a phone (etc2) device = core +
## every boot pack + its one texture format. Raw bytes before the gzip wrapper. Approximate: the export also converts
## text scenes to binary and drops files the export filter removes (the filter's exclude list is applied here).

const PackLayout := preload("res://client/pack_layout.gd")
const SKIP_ROOTS := ["build/", "server/", "pipeline/", "tools/", "tests/", "docs/", "ex/", "art_source/", "addons/gut/"]

var _excludes: PackedStringArray = []
var _sizes := {}  # source path -> {"base": bytes, "s3tc": bytes, "etc2": bytes}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("usage: -- <layout.json> [<layout.json> ...]")
		quit(1)
		return
	_read_excludes()
	_walk("res://")
	for path in args:
		_report(path)
	quit(0)


func _read_excludes() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("res://export_presets.cfg") != OK:
		return
	for section in cfg.get_sections():
		if str(cfg.get_value(section, "platform", "")) == "Web":
			for item in str(cfg.get_value(section, "exclude_filter", "")).split(","):
				if not item.strip_edges().is_empty():
					_excludes.append(item.strip_edges())


func _excluded(relative: String) -> bool:
	for root in SKIP_ROOTS:
		if relative.begins_with(root):
			return true
	for pattern in _excludes:
		if relative.matchn(pattern):
			return true
	return false


func _walk(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null or FileAccess.file_exists(dir_path.path_join(".gdignore")):
		return
	for sub in dir.get_directories():
		if not sub.begins_with("."):
			_walk(dir_path.path_join(sub))
	for file in dir.get_files():
		var path := dir_path.path_join(file)
		var relative := path.trim_prefix("res://")
		if file.begins_with(".") or file.ends_with(".import") or file.ends_with(".uid") or _excluded(relative):
			continue
		var sizes := {"base": 0, "s3tc": 0, "etc2": 0}
		if FileAccess.file_exists(path + ".import"):
			var text := FileAccess.get_file_as_string(path + ".import")
			if text.contains("importer=\"keep\"") or text.contains("importer=\"skip\""):
				sizes.base = _bytes(path)
			var by_format := PackLayout.format_paths(text)
			for target in PackLayout.linked_paths(text):
				var fmt := "base"
				for f in by_format:
					if by_format[f] == target:
						fmt = f
				if sizes.has(fmt):
					sizes[fmt] += _bytes(target)
		else:
			sizes.base = _bytes(path)
		_sizes[path] = sizes


func _bytes(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return 0 if f == null else int(f.get_length())


func _report(layout_path: String) -> void:
	var layout := PackLayout.read_layout(layout_path)
	if layout.is_empty():
		printerr("cannot read " + layout_path)
		return
	var packs := {}
	for path in _sizes:
		var pack := PackLayout.pack_for_path(layout, path + ".import")
		if not packs.has(pack):
			packs[pack] = {"base": 0, "s3tc": 0, "etc2": 0}
		for k in _sizes[path]:
			packs[pack][k] += _sizes[path][k]
	print("== ", layout_path)
	var boot := {"s3tc": 0, "etc2": 0}
	for pack in PackLayout.pack_names(layout):
		var b: Dictionary = packs.get(pack, {"base": 0, "s3tc": 0, "etc2": 0})
		var stage := PackLayout.stage_of(layout, pack)
		print("  %-12s %-6s base %8.2f MB  +s3tc %7.2f MB  +etc2 %7.2f MB" % [pack, stage, b.base / 1048576.0, b.s3tc / 1048576.0, b.etc2 / 1048576.0])
		if stage == PackLayout.BOOT:
			for fmt in boot:
				# core holds every format; a content pack sends one
				boot[fmt] += b.base + (b.s3tc + b.etc2 if pack == PackLayout.CORE else b[fmt])
	print("  BOOT download (core + boot packs): desktop s3tc %.2f MB, phone etc2 %.2f MB" % [boot.s3tc / 1048576.0, boot.etc2 / 1048576.0])
