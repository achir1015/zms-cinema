extends AppPage
## 環境聲音與光：雨聲（包廂落地窗會下雨）、放映機、空調。


func _ready() -> void:
	title("環境聲音", "播放電影時環境聲會自動變小。")
	_sl("雨聲與窗上的雨滴（城市夜景包廂）", "rain", func(v): App.main.stage.scene.set_rain(clampf(v * 1.6, 0.0, 1.0)))
	_sl("場景聲音（海浪、柴火、太空艙低鳴、夜晚蟲鳴）", "scene_sound", func(_v): pass)
	_sl("老式放映機的機械聲", "projector", func(_v): pass)
	_sl("空調低鳴", "aircon", func(_v): pass)
	_sl("電影音量", "movie_volume", func(_v): pass)
	var h := Ui.hbox(body, 12)
	Ui.button(h, "全部關閉", func(): _set_all(0.0, 0.0, 0.0), 28)
	Ui.button(h, "雨夜", func(): _set_all(0.6, 0.0, 0.2), 28, Ui.BLUE)
	Ui.button(h, "老戲院", func(): _set_all(0.0, 0.5, 0.25), 28, Ui.WARM)
	if App.main.stage.hall == "vip":
		Ui.button(body, "按呼叫鈴送冰飲", func(): App.main.watch_mode(); App.main.stage.ring_bell(), 30, Ui.OK)


func _set_all(r: float, p: float, a: float) -> void:
	App.settings.rain = r
	App.settings.projector = p
	App.settings.aircon = a
	if r + p + a == 0.0:
		App.settings.scene_sound = 0.0
	App.save()
	App.main.stage.scene.set_rain(clampf(r * 1.6, 0.0, 1.0))
	App.main.reopen_app.call_deferred("ambience")


func _sl(t: String, key: String, cb: Callable) -> void:
	Ui.label(body, t, 28)
	var s := HSlider.new()
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(App.settings[key])
	s.custom_minimum_size = Vector2(0, 54)
	s.value_changed.connect(func(v): App.settings[key] = v; cb.call(v); App.save())
	body.add_child(s)
