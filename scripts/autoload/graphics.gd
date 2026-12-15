extends Node
## Nastavení grafiky (autoload "Graphics").
## Na slabém nebo softwarovém GPU (llvmpipe = kreslí procesor) zapne nízkou
## kvalitu: nižší rozlišení 3D, méně stromů, bez stínů a bez glow.
## Ručně: spusť hru s argumentem `-- --low` nebo `-- --high`.

## Podíl rozlišení, ve kterém se kreslí 3D při nízké kvalitě (HUD zůstane ostrý).
const LOW_RENDER_SCALE := 0.6

var low_quality := false


func _enter_tree() -> void:
	var args := OS.get_cmdline_user_args()
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	var software := adapter.contains("llvmpipe") or adapter.contains("software") \
			or adapter.contains("swiftshader")
	low_quality = software
	if "--low" in args:
		low_quality = true
	elif "--high" in args:
		low_quality = false
	print("Grafika: %s (%s)" % ["nízká" if low_quality else "normální", adapter])


func _ready() -> void:
	if low_quality:
		var vp := get_viewport()
		vp.scaling_3d_scale = LOW_RENDER_SCALE
		vp.msaa_3d = Viewport.MSAA_DISABLED
