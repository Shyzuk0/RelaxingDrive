extends RefCounted
## Motor, spojka a manuální převodovka (bez fyziky kol – tu řeší VehicleBody3D).
## Auto každý fyzikální snímek zavolá `update()` s pedály a rychlostí
## a dostane zpátky sílu na kola. Převod: -1 = zpátečka, 0 = neutrál, 1..6.
##
## Model je schválně jednoduchý a shovívavý (relaxační hra):
## - spojka se pouští plynule, i když je klávesa jen zap/vyp,
## - volnoběh si sám přidá plyn, takže se dá rozjet i bez plynu,
## - motor chcípne jen při opravdu hrubé chybě (zastavení se zařazenou
##   rychlostí bez spojky, rozjezd na trojku...) a sám znovu naskočí
##   po sešlápnutí spojky.

signal stalled
signal started
signal gear_changed(gear: int)
## Pokus zařadit bez spojky (skřípání).
signal grind
## Pokus podřadit na převod, na který se jede moc rychle.
signal over_rev

## Převodové poměry. Index 0 = zpátečka (záporná), 1..6 = rychlosti.
## Při 6000 ot/min to dělá zhruba: 1 = 45, 2 = 75, 3 = 105, 4 = 135,
## 5 = 165, 6 = 190 km/h (zpátečka asi 45 km/h).
const RATIOS := [-3.5, 3.5, 2.1, 1.5, 1.16, 0.95, 0.82]
const FINAL_DRIVE := 5.45
const EFFICIENCY := 0.85
## Setrvačnost motoru (kg·m²).
const ENGINE_INERTIA := 0.22

var gear_count := 5
var idle_rpm := 850.0
var redline_rpm := 6000.0
var stall_rpm := 350.0
## Kolik Nm spojka přenese, než začne prokluzovat.
var clutch_capacity := 200.0
## Maximální točivý moment motoru v Nm (malé klidné auto).
var peak_torque := 120.0
var wheel_radius := 0.38

## Stav – čte ho auto, HUD a zvuk.
var gear := 0
var rpm := 0.0
var engine_on := false
var clutch := 0.0      ## 0 = puštěná, 1 = sešlápnutá (už vyhlazená)
var throttle := 0.0    ## 0..1 (vyhlazený)

var _stall_timer := 0.0
var _restart_timer := 0.0
var _starting := 0.0
var _last_speed := 0.0


func start_engine() -> void:
	if engine_on or _starting > 0.0:
		return
	_starting = 0.6


func stop_engine() -> void:
	engine_on = false
	_starting = 0.0


func is_starting() -> bool:
	return _starting > 0.0


## Jak moc spojka spojuje motor s koly (0 = vůbec, 1 = úplně).
func engagement() -> float:
	if gear == 0:
		return 0.0
	# Záběr spojky je v dolní části zdvihu pedálu.
	return clampf((0.85 - clutch) / 0.6, 0.0, 1.0)


## Zkusí zařadit `g`. Bez sešlápnuté spojky to skřípe a nejde to
## (vyřazení do neutrálu jde vždycky).
## `force` = bez kontroly spojky (automat řadí sám).
func try_shift(g: int, force := false) -> bool:
	if g == gear:
		return true
	if g != 0 and clutch < 0.7 and not force:
		grind.emit()
		return false
	if g > gear_count or g < -1:
		return false
	# Pojistka: na moc nízký převod (nebo zpátečku za jízdy) to nepustí.
	if g != 0:
		var old := gear
		gear = g
		var target := wheel_rpm(_last_speed)
		gear = old
		if target > redline_rpm * 1.15 or target < -300.0:
			over_rev.emit()
			return false
	gear = g
	gear_changed.emit(gear)
	return true


func ratio() -> float:
	if gear == 0:
		return 0.0
	return RATIOS[0 if gear < 0 else gear] * FINAL_DRIVE


## Otáčky, které by měl motor podle rychlosti kol při daném převodu.
func wheel_rpm(forward_speed: float) -> float:
	return forward_speed / wheel_radius * ratio() * 60.0 / TAU


func torque_curve(r: float) -> float:
	var x := r / 3800.0
	return peak_torque * clampf(1.0 - 0.4 * (x - 1.0) * (x - 1.0), 0.35, 1.0)


## Jeden krok simulace. Vrací sílu na kola v N (kladná = dopředu, celkem pro auto).
func update(delta: float, throttle_in: float, clutch_in: float, forward_speed: float) -> float:
	_last_speed = forward_speed
	# Pedály: spojka jde dolů rychle, nahoru plynule (jako noha).
	var clutch_rate := 7.0 if clutch_in > clutch else 1.25
	clutch = move_toward(clutch, clutch_in, clutch_rate * delta)
	throttle = move_toward(throttle, throttle_in, 4.0 * delta)

	# Startování a automatické znovunastartování po chcípnutí.
	if _starting > 0.0:
		_starting -= delta
		if _starting <= 0.0:
			engine_on = true
			rpm = idle_rpm * 1.3
			started.emit()
	elif not engine_on and (clutch > 0.9 or gear == 0):
		_restart_timer += delta
		if _restart_timer > 0.8:
			_restart_timer = 0.0
			start_engine()
	else:
		_restart_timer = 0.0

	var engage := engagement()
	var wrpm := wheel_rpm(forward_speed)

	# Volnoběh si přidá plyn, když otáčky klesají (shovívavý "anti-stall").
	var eff_throttle := throttle
	if engine_on:
		var governor := clampf((idle_rpm - rpm) / 300.0, 0.0, 1.0)
		eff_throttle = maxf(throttle, governor)

	# Moment motoru: plyn mínus vnitřní tření / brzdění motorem.
	var te := 0.0
	if engine_on:
		te = torque_curve(rpm) * eff_throttle
		if rpm > redline_rpm:
			te = 0.0  # omezovač
		te -= (6.0 + rpm / redline_rpm * 30.0) * (1.0 - eff_throttle)

	# Spojka: buď prokluzuje (přenese nejvýš svou kapacitu), nebo drží.
	var we := rpm * TAU / 60.0
	var ww := wrpm * TAU / 60.0
	var tc := 0.0
	if not engine_on and _starting <= 0.0:
		# Vypnutý motor se zařazenou rychlostí jen brzdí (kompresí) proti pohybu.
		if engage > 0.0:
			tc = -clampf(ww * 4.0, -60.0, 60.0) * engage
			we = lerpf(we, maxf(ww, 0.0), engage)
		we = maxf(we - 600.0 * delta, 0.0) if engage <= 0.0 else we
	elif engage > 0.0:
		var cap := clutch_capacity * engage
		var slip := we - ww
		if absf(slip) < 12.0 and absf(te) <= cap:
			we = ww
			tc = te
		else:
			tc = cap * signf(slip)
			we += (te - tc) / ENGINE_INERTIA * delta
			if signf(we - ww) != signf(slip):
				we = ww
	else:
		we += te / ENGINE_INERTIA * delta
	if _starting > 0.0:
		we = lerpf(we, 300.0 * TAU / 60.0, 1.0 - exp(-6.0 * delta))
	rpm = maxf(we * 60.0 / TAU, 0.0)

	# Chcípnutí: spojka (skoro) puštěná a otáčky pod minimem.
	if engine_on and engage > 0.5 and rpm < stall_rpm:
		_stall_timer += delta
		if _stall_timer > 0.3:
			engine_on = false
			_stall_timer = 0.0
			stalled.emit()
	else:
		_stall_timer = 0.0

	if gear == 0 or engage <= 0.0:
		return 0.0
	var torque := tc
	# Při prokluzu spojka přenese jen část momentu.
	return torque * ratio() * EFFICIENCY / wheel_radius
