extends SceneTree
## 緩衝下載器測試：godot --headless --path . -s dev/cache.gd -- <網址>
func _init() -> void:
	_go.call_deferred()
func _go() -> void:
	var c = load("res://scripts/stream_cache.gd").new()
	var t := Time.get_ticks_msec()
	var u: String = await c.start(OS.get_cmdline_user_args()[0], root)
	print("LOCAL ", u, " total=", c.total, " ms=", Time.get_ticks_msec() - t)
	if u != "":
		for i in 28:
			await create_timer(1.0).timeout
			if i % 7 == 6:
				print("t=", i + 1, " in=", c.bytes_in / 1048576, "MB ahead=", c.ahead_mb(), " err=", c.err)
	t = Time.get_ticks_msec()
	c.stop()
	print("STOP ms=", Time.get_ticks_msec() - t)
	quit()
