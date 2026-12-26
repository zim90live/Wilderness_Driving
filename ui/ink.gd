extends Control
const INK := Color("101a1bfd")
const GLASS := Color("10191bdc")
const PAPER := Color("f4f2e9")
const GRAY := Color("b6c2bd")
const LIME := Color("bedf8a")
const GOLD := Color("ffb74e")
const RED := Color("ff6849")
const LINE := Color("e5f2e335")
var face := SystemFont.new()
var num := SystemFont.new()
var mono := SystemFont.new()

func setup_type() -> void:
	face.font_names=PackedStringArray(["PingFang SC","Microsoft YaHei","Noto Sans CJK SC","Arial"])
	face.font_weight=600
	num.font_names=PackedStringArray(["Avenir Next Condensed","DIN Condensed","Arial"])
	num.font_weight=750
	mono.font_names=PackedStringArray(["Menlo","Consolas","DejaVu Sans Mono"])
	mono.font_weight=600

func write(at: Vector2,value: String,px := 18,ink := PAPER,font: Font=null,align := 0.0,shadow := true) -> void:
	if font==null: font=face
	if align!=0:
		at.x-=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*align
	at=at.round()
	if shadow:
		draw_string_outline(font,at+Vector2(0,1),value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,Color(.023,.032,.032,.42*ink.a))
	draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

func line(a: Vector2,b: Vector2,col := LINE,thick := 1.0) -> void:
	draw_line(a,b,col,thick,true)

