extends AppPage
## 教學：真人語音帶著操作一次；也可以單獨聽每個功能的說明。


func _ready() -> void:
	title("教學", "真人語音帶您操作一次，約 3 分鐘。隨時可以按「跳過」。")
	var b := Ui.button(body, "開始語音動態教學", func(): App.main.start_tutorial(), 40, Ui.BLUE)
	b.custom_minimum_size = Vector2(0, 120)
	var v := Ui.vbox(Ui.scroll(body), 14)
	for t in [["看著銀幕下方的光條 0.8 秒", "叫出控制列：暫停、快轉、音量、3D 格式"],
			["看著按鈕，拇指與食指捏一下", "點選；沒有偵測到手時，注視停留就會點"],
			["食指直接戳", "虛擬鍵盤與桌上的呼叫鈴"],
			["捏住桌上的手機往上甩", "手機的內容放到巨幕"],
			["雙手禁止", "在「設定」按禁止，手怎麼動都不會誤觸"],
			["頭盔按住 Meta 鍵", "回正，自動坐回座位正中央"]]:
		var c := Ui.boxed(v, Ui.CARD, 16)
		Ui.label(c, t[0], 29, Ui.WARM, true)
		Ui.label(c, t[1], 25, Ui.MUTED, true)
