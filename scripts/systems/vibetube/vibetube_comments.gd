class_name VibeTubeComments
extends RefCounted
## Banco de comentários simulados reativos às tags, raridade, estilo, viralização e conforto do jogador.

const MIN_COMMENTS: int = 3
const MAX_COMMENTS: int = 5

const USERNAMES: Array[String] = [
	"@CamilaDaEstrada",
	"@JaoDoCamping",
	"@LariTrilhas",
	"@BielMochila",
	"@TiaDoCafe",
	"@ViniKombi",
	"@NandaPinhal",
	"@DuduFogareiro",
	"@GabiSemSinal",
	"@RafaPedal",
	"@MatheusASMR",
	"@KekaNaLona",
]

const TAG_TEMPLATES: Dictionary[StringName, Array] = {
	&"rare_night_moment": [
		"MANO 02:14 EU OUVI UM GALHO ESTALANDO, QUE ARREPIO",
		"Zero coragem de dormir sozinho na mata ouvindo esse som, respeito!",
		"Alguém mais voltou o vídeo três vezes pra ouvir o barulho na floresta?",
		"Essa gravação noturna captou a essência real de acampar no mato.",
	],
	&"cozy_shelter_rain": [
		"som de chuva na lona me deu sono na hora 10/10",
		"Barraca seca + barulhinho de chuva lá fora = terapia gratuita.",
		"Coloquei no fone enquanto chove aqui também, paz absurda!",
	],
	&"rain": [
		"Pegar chuva na estrada faz parte da aventura nômade!",
		"O som da chuva nesse microfone ficou gostoso demais de ouvir.",
	],
	&"campfire_cooking": [
		"Assistindo isso com fome foi um erro grave, deu vontade de comer lámen!",
		"Comida quente no fogareiro depois da trilha tem outro sabor.",
	],
	&"perfect_cooking": [
		"Esse prato Caprichado deu água na boca daqui!! Chef do acampamento!",
		"Olha o ponto desse tempero na brasa, culinária perfeita mesmo!",
	],
	&"communal_firepit": [
		"Que clima acolhedor dessa fogueira coletiva com as luzinhas!",
		"Saudade de sentar num banco de tronco conversando em volta do fogo.",
	],
	&"golden_hour": [
		"Que luz dourada absurda nessa gravação, parece cena de filme!",
		"O pôr do sol nesse vale nunca decepciona.",
	],
	&"night_vibe": [
		"A calma dessa noite no camping não tem preço.",
		"Grava mais vlogs noturnos sob as estrelas por favor!",
	],
	&"lake": [
		"Esse Poço da Nascente é lindo demais, água cristalina!",
		"Ficaria horas só olhando esse lago no meio dos pinheiros.",
	],
	&"river": [
		"O barulho do riacho acalma a alma na hora.",
		"Beira de rio sempre rende os melhores takes do canal!",
	],
	&"overlook": [
		"Subir até o mirante valeu cada pedalada!",
		"Que vista panorâmica linda do vale inteiro lá de cima.",
	],
	&"vista": [
		"Enquadramento de cartão-postal nesse mirante!",
	],
	&"road_trip": [
		"Adoro esses trechos de estrada de terra entrando na mata.",
		"Pé na estrada de bike já dá uma sensação boa de liberdade.",
	],
	&"camp_tent": [
		"Setup da barraca tá ficando cada vez mais aconchegante!",
	],
	&"fireflies": [
		"Os vagalumes piscando perto da água deixaram esse vídeo mágico!",
		"Parece cena de filme com esses vagalumes iluminando a mata!",
		"Luzinhas naturais dos vagalumes + som de grilo = perfeição.",
	],
	&"shooting_star": [
		"ESPERA!! EU VI UMA ESTRELA CADENTE NO CÉU?! LENDÁRIO!!",
		"Que sorte absurda pegar uma estrela cadente gravando ao vivo!",
		"Voltei o vídeo três vezes só pra admirar essa estrela cadente!",
	],
	&"fishing_vlog": [
		"Que paz assistir você pescando na beira dessa água cristalina!",
		"O barulhinho da boia na água deu vontade de acampar hoje mesmo.",
		"Vlog de pesca no camping é o melhor conteúdo desse canal!",
	],
	&"rare_catch": [
		"NÃO ACREDITO QUE PUXOU UMA DESSAS!! Peixe lindo demais!!",
		"Que fisgada absurda! O brilho dessa pesca rara na câmera ficou incrível!",
		"Pescador raiz do Recanto do Pinhal, essa vai pro Diário com destaque!",
	],
	&"camping_community": [
		"Que galera alto astral reunida no Recanto do Pinhal!!",
		"Esse clima de camping cheio de amigos conversando na fogueira aquece o coração!",
		"Adorei ver os outros campistas interagindo no seu vlog!",
	],
	&"camp_pet": [
		"PIPOCAAAA!! O doguinho caramelo roubou a cena do vídeo inteiro!!",
		"Eu só vim assistir por causa desse vira-lata caramelo fofo demais!",
		"Mais takes do Pipoca acompanhando a trilha por favor!! 10/10",
	],
	&"cozy_camp_lights": [
		"Esse varal de luzinhas na barraca deixou o acampamento de cinema!!",
		"A vibe acolhedora dessas luzinhas à noite é tudo o que eu precisava!",
	],
	&"tripod_vlog": [
		"O enquadramento no tripé deu outra cara pro canal, ficou super profissional!",
		"Adorei o take em 3ª pessoa gravando a rotina real no acampamento!",
	],
	&"timelapse_shot": [
		"Esse time-lapse da luz mudando no vale foi arrepiante!!",
		"Céu passando em time-lapse no acampamento merece replay mil vezes!",
	],
}

const LOW_COMFORT_TEMPLATES: Array[String] = [
	"amigo vai comer algo quente, você tá acabado haha",
	"Dá pra sentir o cansaço daqui, tira uma soneca e cuida desse conforto!",
	"Toma um chá quentinho na barraca antes da próxima gravação haha",
]

const VIRAL_TEMPLATES: Array[String] = [
	"O algoritmo me trouxe aqui às 3 da manhã e já me inscrevi!",
	"Vim pelo recomendado e já maratonei os últimos vídeos do canal!",
	"Merece bater 100k fácil, que vibe gostosa de assistir!",
]

const ASMR_TEMPLATES: Array[String] = [
	"Sem gritaria, só som natural e calma. Melhor canal ASMR de viagem!",
	"Deixei tocando de fundo pra estudar e relaxei muito.",
]

const ADVENTURE_TEMPLATES: Array[String] = [
	"Ritmo dinâmico demais! Esse corte de aventura prendeu do início ao fim!",
	"Miniatura e título chamaram minha atenção na hora, bom vídeo!",
]

const FRAMING_TEMPLATES: Array[String] = [
	"Enquadramento impecável nesse take principal, parece câmera profissional!",
]

const TREND_TEMPLATES: Array[String] = [
	"Todo mundo procurando esse tema em alta hoje e você entregou o melhor!",
]

const GENERAL_FALLBACKS: Array[String] = [
	"Mais um dia acompanhando essa jornada pelo Camping Recanto do Pinhal!",
	"Canal raiz que merece crescer muito ainda!",
	"Esse vale tem uma energia tranquila demais.",
	"Já deixei o like antes mesmo do primeiro clipe terminar!",
	"Continua gravando nessa pegada simples e verdadeira!",
]


## Gera de 3 a 5 comentários determinísticos sem textos nem autores repetidos no mesmo vídeo.
func generate_comments(
	video: VideoData,
	rng: RandomNumberGenerator,
	comfort_ratio: float = 0.8,
	request_data: Dictionary = {}
) -> Array[Dictionary]:
	var active_rng: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	var target_count: int = active_rng.randi_range(MIN_COMMENTS, MAX_COMMENTS)
	if video.went_viral or video.fulfilled_request:
		target_count = clampi(maxi(target_count, 4), MIN_COMMENTS, MAX_COMMENTS)

	var used_texts: Array[String] = []
	var used_authors: Array[String] = []
	var results: Array[Dictionary] = []

	# 1) Pedido de inscrito cumprido entra garantido como comentário agradecido no topo
	if video.fulfilled_request and not request_data.is_empty():
		var req_author: String = String(request_data.get("author", "@InscritoFiel"))
		var req_txt: String = String(request_data.get("thanks_comment", "Obrigado por gravar o meu pedido!!"))
		used_authors.append(req_author)
		used_texts.append(req_txt)
		results.append(_make_comment(req_author, req_txt, _roll_likes(active_rng, video.target_views, true), "request"))

	# 2) Pool prioritário contextual (conforto baixo, raridade, viral, tags, estilo, enquadramento, trend)
	var priority_candidates: Array[Dictionary] = []
	if comfort_ratio < 0.40:
		for txt: String in LOW_COMFORT_TEMPLATES:
			priority_candidates.append({"text": txt, "tag": "low_comfort"})
	if video.tags.has(&"shooting_star"):
		for txt: String in TAG_TEMPLATES[&"shooting_star"]:
			priority_candidates.append({"text": txt, "tag": "shooting_star"})
	if video.tags.has(&"rare_night_moment"):
		for txt: String in TAG_TEMPLATES[&"rare_night_moment"]:
			priority_candidates.append({"text": txt, "tag": "rare_night_moment"})
	if video.tags.has(&"rare_catch"):
		for txt: String in TAG_TEMPLATES[&"rare_catch"]:
			priority_candidates.append({"text": txt, "tag": "rare_catch"})
	if video.went_viral:
		for txt: String in VIRAL_TEMPLATES:
			priority_candidates.append({"text": txt, "tag": "viral"})

	var secondary_candidates: Array[Dictionary] = []
	for t: StringName in video.tags:
		if t == &"rare_night_moment" or t == &"shooting_star" or t == &"rare_catch":
			continue
		if TAG_TEMPLATES.has(t):
			for txt: String in (TAG_TEMPLATES[t] as Array):
				secondary_candidates.append({"text": txt, "tag": String(t)})
	if video.style == &"asmr":
		for txt: String in ASMR_TEMPLATES:
			secondary_candidates.append({"text": txt, "tag": "asmr"})
	elif video.style == &"adventure":
		for txt: String in ADVENTURE_TEMPLATES:
			secondary_candidates.append({"text": txt, "tag": "adventure"})
	if video.framing_perfect:
		for txt: String in FRAMING_TEMPLATES:
			secondary_candidates.append({"text": txt, "tag": "framing"})
	if video.matched_trend:
		for txt: String in TREND_TEMPLATES:
			secondary_candidates.append({"text": txt, "tag": "trend"})

	_shuffle_with_rng(priority_candidates, active_rng)
	_shuffle_with_rng(secondary_candidates, active_rng)

	# Intercala prioritários e tags reais até atingir target_count
	var combined: Array[Dictionary] = []
	for item: Dictionary in priority_candidates:
		combined.append(item)
	for item: Dictionary in secondary_candidates:
		combined.append(item)
	var fallbacks: Array[Dictionary] = []
	for txt: String in GENERAL_FALLBACKS:
		fallbacks.append({"text": txt, "tag": "general"})
	_shuffle_with_rng(fallbacks, active_rng)
	for item: Dictionary in fallbacks:
		combined.append(item)

	for cand: Dictionary in combined:
		if results.size() >= target_count:
			break
		var txt: String = String(cand["text"])
		if used_texts.has(txt):
			continue
		var author: String = _pick_unique_author(used_authors, active_rng)
		used_texts.append(txt)
		used_authors.append(author)
		var is_top: bool = results.is_empty()
		results.append(_make_comment(author, txt, _roll_likes(active_rng, video.target_views, is_top), String(cand["tag"])))

	return results


func _pick_unique_author(used: Array[String], rng: RandomNumberGenerator) -> String:
	var start: int = rng.randi_range(0, USERNAMES.size() - 1)
	for offset: int in USERNAMES.size():
		var name_str: String = USERNAMES[(start + offset) % USERNAMES.size()]
		if not used.has(name_str):
			return name_str
	return "@Nomade_%d" % rng.randi_range(10, 99)


func _roll_likes(rng: RandomNumberGenerator, target_views: int, highlight: bool) -> int:
	var scale: float = clampf(float(target_views) / 250.0, 1.0, 220.0)
	var base: float = rng.randf_range(2.0, 12.0) * (1.8 if highlight else 1.0)
	return maxi(1, int(roundf(base * sqrt(scale))))


func _make_comment(author: String, text: String, likes: int, tag: String) -> Dictionary:
	return {
		"author": author,
		"text": text,
		"likes": likes,
		"tag": tag,
	}


func _shuffle_with_rng(arr: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Dictionary = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
