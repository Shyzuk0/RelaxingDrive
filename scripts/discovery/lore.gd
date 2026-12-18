extends RefCounted
## Texty a data pro objevování: suvenýry u míst, příběh kraje (zápisky starého
## mapaře) a souhvězdí pro dalekohled. Všechno vymyšlené pro tuhle hru.

## Suvenýr u prvního místa každého druhu: id druhu → {name, desc, color, shape}.
## shape: "box", "sphere", "flat", "jar"
const SOUVENIRS := {
	"windmill": {name = "Kousek mlýnského kamene", desc = "Hrubý a teplý od slunce. Voní moukou, nebo si to jen představuješ.", color = Color("bdb3a0"), shape = "box"},
	"chapel": {name = "Malý zvoneček", desc = "Cinkne, jen když se nikdo nedívá.", color = Color("e0b64a"), shape = "jar"},
	"wayside_cross": {name = "Sušená kytička", desc = "Svázaná modrou nití. Někdo ji tu nechal pro štěstí na cestu.", color = Color("b9a4f0"), shape = "flat"},
	"lookout": {name = "Vstupenka na rozhlednu", desc = "Cena: jeden úsměv. Platí navždy.", color = Color("f2c14e"), shape = "flat"},
	"oak": {name = "Žalud z památného dubu", desc = "Možná z něj jednou vyroste další strom, starší než silnice.", color = Color("8a6a35"), shape = "sphere"},
	"stones": {name = "Hladký kámen s vrypem", desc = "Vryp vypadá jako malá hvězda.", color = Color("9ea3a8"), shape = "sphere"},
	"ruin": {name = "Rezavý klíč", desc = "Neodemyká už žádné dveře. Jen vzpomínky.", color = Color("a0603a"), shape = "flat"},
	"barn": {name = "Podkova pro štěstí", desc = "Pověs ji nad dveře, rameny nahoru, ať štěstí nevyteče.", color = Color("7a7f8a"), shape = "flat"},
	"beehives": {name = "Sklenička medu", desc = "Lipový. Na víčku je napsáno: Děkujeme, že jsi zastavil.", color = Color("f2a93a"), shape = "jar"},
	"well": {name = "Plecháček", desc = "Smaltovaný, s otlučeným okrajem. Voda z něj chutná nejlíp.", color = Color("dfe6ee"), shape = "jar"},
	"scarecrow": {name = "Knoflík ze strašáka", desc = "Velký, dřevěný. Strašák ho prý ani nepostrádá.", color = Color("9a6b45"), shape = "flat"},
	"bus_stop": {name = "Stará jízdenka", desc = "Na lince číslo 0. Směr: kamkoli.", color = Color("f4efe4"), shape = "flat"},
	"caravan": {name = "Žárovička ze šňůry", desc = "Pořád trochu svítí. Nikdo neví proč.", color = Color("ffd59a"), shape = "sphere"},
	"swing": {name = "Kousek lana", desc = "Ohlazený tisíci houpáním.", color = Color("d9cdb4"), shape = "box"},
	"cairns": {name = "Plochý kamínek", desc = "Měl jsi ho přidat na mužíka. Tak příště.", color = Color("c9c2b4"), shape = "flat"},
	"old_car": {name = "Smaltovaný znak auta", desc = "Značka, kterou už nikdo nepamatuje.", color = Color("4f7fc2"), shape = "flat"},
	"bench": {name = "Mosazná cedulka", desc = "Stojí na ní: Zastav se. Tak ses zastavil.", color = Color("d9a94a"), shape = "flat"},
	"bear": {name = "Šiška z misky", desc = "Medvěd by ji stejně nesnědl.", color = Color("7a5235"), shape = "sphere"},
	"pumpkins": {name = "Dýňové semínko", desc = "Na jaře ho zasaď. Nebo ho nos v kapse pro štěstí.", color = Color("f4e4c0"), shape = "flat"},
	"phone_booth": {name = "Telefonní žeton", desc = "Na jedno zavolání krajině.", color = Color("c9a050"), shape = "flat"},
	"fairy_house": {name = "Maličký klobouček", desc = "Velký jako náprstek. Snad ho skřítek nebude hledat.", color = Color("c75c5c"), shape = "jar"},
	"picnic": {name = "Ubrousek s kostičkami", desc = "Složený do trojúhelníku. Voní koláčem.", color = Color("e46a6a"), shape = "flat"},
	"pier": {name = "Dřevěný splávek", desc = "Červenobílý. Na vodě by tancoval.", color = Color("e46a6a"), shape = "sphere"},
}

## Zápisky starého mapaře: každá stránka leží u prvního místa daného druhu.
## Další stránka se objeví, až najdeš předchozí.
const STORY := [
	{kind = "bench", text = "Kdo tohle čte, sedí asi na mé lavičce. Jmenuji se Ondřej a celý život kreslím mapy. Tenhle kraj je ale jiný – silnice se tu točí v kruhu, a přesto pokaždé vede trochu jinam. Rozhodl jsem se ho zmapovat celý.\n\nDalší list jsem schoval u studánky se stříškou."},
	{kind = "well", text = "Voda ze studánky chutná po kamení a po ránu. Místní tvrdí, že kdo se z ní napije, už se sem vždycky vrátí. Napil jsem se třikrát, pro jistotu.\n\nPokračování najdeš u kapličky u cesty."},
	{kind = "chapel", text = "V kapličce visí zvonec bez srdce, a přesto ho za soumraku slyším. Snad je to jen vítr. Do mapy jsem si poznamenal: tady zvoní ticho.\n\nDalší list nechám u starého mlýna."},
	{kind = "windmill", text = "Mlynář mi řekl, že se lopatky točí, protože kraj dýchá. Ráno se nadechne, večer vydechne. Od té doby jezdím pomaleji, abych ho nerušil.\n\nDalší stránka čeká u rozhledny."},
	{kind = "lookout", text = "Z rozhledny je vidět celý kruh silnice a uprostřed jezírko jako oko. Poprvé jsem pochopil, že tenhle kraj se nedá zmapovat čárami. Jen chvílemi.\n\nHledej dál u zříceniny strážní věže."},
	{kind = "ruin", text = "Strážní věž kdysi hlídala, aby sem nikdo nespěchal. Na zdi někdo vyryl: Kdo jede pomalu, dojede dál. Napsal jsem si to na okraj každé mapy.\n\nDalší list leží v kamenném kruhu."},
	{kind = "stones", text = "Za úplňku jsem stál mezi kameny a nad hlavou se mi hvězdy skládaly do obrazců, které neznám z žádné knihy. Zkus je najít dalekohledem u domu.\n\nPoslední list jsem nechal na molu u jezírka."},
	{kind = "pier", text = "Tak jsi došel až sem. Mapa kraje není hotová a nikdy nebude – a to je na ní to nejkrásnější. Nech si ten deník, je teď tvůj. Jezdi pomalu, dívej se kolem a kresli dál.\n\n— O."},
]

## Souhvězdí: střed na obloze (azimut a výška ve stupních), hvězdy jako body
## v rovině oblohy (stupně od středu, x doprava, y nahoru) a čáry mezi nimi.
const CONSTELLATIONS := [
	{id = "konvicka", name = "Konvička", az = 20.0, el = 42.0,
		stars = [Vector2(-4, -3), Vector2(4, -3), Vector2(5, 2), Vector2(-5, 2), Vector2(8, 4), Vector2(-8, 0), Vector2(0, 5)],
		lines = [[0, 1], [1, 2], [2, 3], [3, 0], [2, 4], [3, 5], [6, 2], [6, 3]],
		desc = "Na podzim prý z ní teče čaj do mléčné dráhy."},
	{id = "liska", name = "Liška", az = 80.0, el = 55.0,
		stars = [Vector2(-6, 0), Vector2(-2, 1), Vector2(3, 1), Vector2(6, 4), Vector2(7, 7), Vector2(5, 7), Vector2(-9, -2), Vector2(-3, -3), Vector2(3, -3)],
		lines = [[0, 1], [1, 2], [2, 3], [3, 4], [3, 5], [0, 6], [1, 7], [2, 8]],
		desc = "Utíká po obloze a ocasem zametá stopy po padajících hvězdách."},
	{id = "lucerna", name = "Lucerna", az = 150.0, el = 38.0,
		stars = [Vector2(0, 7), Vector2(-3, 4), Vector2(3, 4), Vector2(-3, -3), Vector2(3, -3), Vector2(0, 0)],
		lines = [[0, 1], [0, 2], [1, 2], [1, 3], [2, 4], [3, 4]],
		desc = "Svítí poutníkům, kteří jedou domů pozdě v noci."},
	{id = "rybka", name = "Rybka", az = 215.0, el = 50.0,
		stars = [Vector2(-6, 0), Vector2(-2, 3), Vector2(3, 2), Vector2(5, 0), Vector2(3, -2), Vector2(-2, -3), Vector2(8, 3), Vector2(8, -3)],
		lines = [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 0], [3, 6], [3, 7], [6, 7]],
		desc = "Pluje proti proudu mléčné dráhy. Za jasných nocí jako by se třpytila."},
	{id = "autko", name = "Malé auto", az = 280.0, el = 35.0,
		stars = [Vector2(-8, -2), Vector2(8, -2), Vector2(8, 1), Vector2(4, 2), Vector2(2, 5), Vector2(-3, 5), Vector2(-5, 2), Vector2(-8, 1), Vector2(-5, -4), Vector2(5, -4)],
		lines = [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 6], [6, 7], [7, 0], [0, 8], [1, 9]],
		desc = "Tohle souhvězdí v žádné knize nenajdeš. Asi ho tam někdo nakreslil jen pro tebe."},
	{id = "sova", name = "Sova", az = 330.0, el = 62.0,
		stars = [Vector2(-3, 4), Vector2(3, 4), Vector2(-2, 2), Vector2(2, 2), Vector2(0, 0), Vector2(-3, -4), Vector2(3, -4), Vector2(0, -6)],
		lines = [[0, 2], [1, 3], [2, 4], [3, 4], [2, 5], [3, 6], [5, 7], [6, 7]],
		desc = "Hlídá kraj, když všichni spí. Mrká jednou za sto let."},
]


static func constellation(id: String) -> Dictionary:
	for c: Dictionary in CONSTELLATIONS:
		if c.id == id:
			return c
	return {}
