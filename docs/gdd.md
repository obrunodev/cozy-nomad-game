# Cozy Nomad *(codinome provisório)* — GDD Enxuto

> **Engine:** Godot 4.7+ (3D, Forward Plus, Jolt Physics) · **Estética:** Cartunesca / estilizada (pegada Roblox / low-poly acolhedora) · **Plataforma alvo:** PC (Windows).

---

## 1. Visão Geral e Fantasia Central

Um jogo 3D *cozy* de vida nômade, estrada e acampamento em que você começa do zero como um(a) criador(a) de conteúdo de viagens no **VibeTube**.

Você parte de forma humilde — com uma **bicicleta**, uma **mochila com barraca simples** e **utensílios básicos para cozinhar** —, fazendo pequenos bicos no vilarejo para bancar comida e equipamentos enquanto grava sua rotina na estrada e na mata. Com o tempo e progresso lento, seu canal no VibeTube cresce, libera recursos para comprar seu **primeiro carro velho**, depois **van/kombi adaptada**, **trailer** e, lá na frente, **motorhomes luxuosos** — podendo até automatizar a edição e viver de patrocínios.

**Pilares da experiência:**
1. **Ritmo acolhedor sem punição cruel:** *cozy-survival* leve (sem morte nem *game over*). Recursos criam propósito para abastecer, cozinhar e dormir bem, nunca estresse punitivo.
2. **Estrada → Acampamento → Criação:** explorar paisagens, cozinhar sob chuva e ouvir a floresta à noite alimentam diretamente o conteúdo do seu canal.
3. **Imersão noturna tátil:** áudio ambiental em camadas (vento, rio, chuva abafada na lona/teto, grilos) com raríssimos sons sutis da mata à noite — zero terror/jumpscares, apenas o arrepio natural e realista de dormir no meio da floresta.

---

## 2. Loop Principal

```text
[Vilarejo: Bicos + Compras + Posto + Wi-Fi]
                     │
                     ▼
   [Viagem pela Estrada / Trilhas de Terra]
     (pedalar/dirigir + gravar clipes no caminho)
                     │
                     ▼
 [Escolha Livre de Spot na Mata / Beira de Rio]
   (montar barraca/fogareiro + cozinhar + gravar)
                     │
                     ▼
    [Entardecer & Noite no Abrigo (Barraca/Veículo)]
  (ficar ouvindo a chuva/sons raros OU dormir até 06:30)
                     │
                     ▼
  [Editar Vídeo (2–4 clipes) → Publicar no VibeTube]
     (views/inscritos probabilísticos → dinheiro lento
      → melhores equipamentos, bicos maiores e veículos)
```

---

## 3. Necessidades e Recursos (*Cozy-Survival* Leve)

Sem morte ou falha irreversível. Valores baixos reduzem disposição/velocidade ou impedem bônus de edição/viagem; cuidar bem de si gera bônus de conforto e qualidade de vídeo.

| Recurso | Como cai | Como recupera / usa | Efeito quando baixo |
|---|---|---|---|
| **Fome** (`0–100`) | Cai lentamente ao longo do dia e ao pedalar | Comer lanches prontos (pouco conforto) ou **cozinhar refeições quentes** (alto ganho + conforto) | Menor recuperação de energia e leve perda de velocidade a pé/bike |
| **Energia** (`0–100`) | Cai com o tempo acordado, pedalando, cozinhando e editando vídeos | **Dormir** na barraca ou no veículo | Bocejos/vinheta leve; impede iniciar edição até descansar |
| **Conforto** (`0–100`) | Cai sob chuva sem abrigo, dormindo mal ou comendo só lanche frio | Comida quente, fogueira acesa, abrigo seco na chuva, veículos melhores | Reduz bônus de apresentação/carisma na pontuação dos vídeos |
| **Combustível** *(a partir do carro)* | Gasto ao dirigir (proporcional a aceleração/subida) | Abastecer na bomba do posto no vilarejo (ou galão reserva) | Se zerar na estrada, opção de chamar ajuda paga barata até o posto (sem travar o save) |
| **Dinheiro (`$`)** | Mantimentos, combustível, equipamentos e veículos | Bicos no mural do vilarejo + monetização do VibeTube (e patrocínios pós-MVP) | Limita compras até concluir novos bicos ou vídeos |

---

## 4. Progressão: Bicos Nômades + Canal VibeTube

A progressão é intencionalmente **lenta e cadenciada**: no início você depende dos bicos para comer e juntar dinheiro; conforme o canal cresce, o VibeTube passa a complementar e, no estágio avançado (pós-MVP), superar os bicos.

### 4.1 Bicos no Mural do Vilarejo
- **Tier 0 (a pé / bicicleta):** entregas leves próximas ao vilarejo, coleta simples (lenha, cogumelos, ervas na mata) e registros fotográficos de pontos próximos.
- **Tier 1 (exige 1º carro velho):** entregas mais distantes ou pesadas (porta-malas maior) e rotas em estradas de terra afastadas — pagam significativamente melhor.
- **Tiers futuros (pós-MVP):** cargas pesadas, entregas em serra/lama (exige van/caminhonete/tração).

### 4.2 Plataforma **VibeTube** (Captura, Edição e Modelo Probabilístico)
1. **Captura ativa leve:** o jogador saca o celular/câmera (viewfinder limpo em 1ª pessoa) para gravar clipes ou fotos de momentos específicos. Cada captura gera um `ClipData` com tags detectadas automaticamente pelo jogo:
   - *Tema:* paisagem/ponto cênico, culinária no acampamento, estrada/viagem, fogueira, vida na barraca/carro.
   - *Atmosfera:* amanhecer/pôr do sol, chuva, neblina, noite.
   - *Raridade:* ponto cênico inédito ou **evento noturno raro da mata** (boost forte).
   - *Enquadramento/Composição:* bônus por enquadrar claramente o ponto de interesse ou ação.
2. **Edição rápida:** no celular/acampamento, o jogador combina **2 a 4 clipes** em um vídeo, escolhe título/estilo e edita (consome um pouco de tempo e energia). Mais clipes específicos, sinergia de tema e momentos raros elevam o **Video Score**.
3. **Publicação com sinal:** requer cobertura de sinal (vilarejo/área de Wi-Fi ou mirante alto no MVP; antena móvel no motorhome no pós-MVP).
4. **Simulação realista com variância (sempre probabilística):**
   - **Chance de viralizar:** cresce com o `Video Score` (e qualidade/novidade dos clipes), mas nunca é 100% garantida — um vídeo ótimo tem alta chance de estourar; um vídeo simples raramente pode surpreender.
   - **Conversão variável (`views → inscritos`):** sorteada em distribuição realista por nicho/afinidade + ruído. Assim, um vídeo viral genérico de `100k` views pode converter apenas `~100` inscritos (`0,1%`), enquanto um vídeo nichado/íntimo de `20k` views pode converter `~1.000` inscritos (`5%`).
   - **Renda por RPM:** paga gradualmente ao longo dos dias seguintes à publicação, evitando "dinheiro mágico instantâneo".
   - **Visão Pós-MVP:** gerenciamento de patrocínios, contratação/automação de edição e equipamentos de gravação melhores (tripé, microfone, drone).

---

## 5. Escada de Veículos e Acampamento

### 5.1 Progressão Oficial de Veículos
1. **Tier 0 — Bicicleta + Mochila (Início do MVP):** barraca simples (só para dormir/ouvir a noite) + fogareiro/utensílios básicos. Capacidade de carga baixa; exposição total à chuva fora da barraca.
2. **Tier 1 — 1º Carro Velho Compacto (Grande Marco Comprável do MVP):** porta-malas maior, velocidade/alcance para bicos de Tier 1, consumo de combustível, permite dormir no banco de trás ouvindo a chuva bater na lataria/teto (ou ainda armar a barraca fora).
3. **Tier 2 *(Pós-MVP)* — Van / Kombi Adaptada:** primeiro **interior caminhável** (~`2.2 × 5.0 m`, cama, fogão interno, armário) seguindo o padrão *Dirigir ↔ Estacionado*.
4. **Tier 3 *(Pós-MVP)* — Caminhonete + Trailer Acoplável e Motorhomes Luxuosos:** reboque real (`Generic6DOFJoint3D`), conforto máximo, energia solar, antena de internet e decoração interna.

### 5.2 Ritual Tátil de Acampamento (MVP)
- **Acampamento livre:** o jogador pode montar a barraca e o fogareiro/fogueira em qualquer terreno plano válido fora de estradas/água/construções (prévia visual verde/vermelha validada em tempo real pela `SurfaceMask` + inclinação `<= 10%` + espaço livre via `intersect_shape`).
- **Pontos cênicos:** 4 a 6 locais marcantes no vale (beira de rio, clareira de pinheiros, ponte velha, mirante) funcionam como acampamento livre normal, mas concedem tag de bônus nos clipes gravados ali.
- **Cozinhar:** menu rápido de receitas simples no fogareiro/fogueira (ingredientes comprados na mercearia → refeição quente com partículas de fumaça e som de preparo).
- **Abrigo (Barraca ou Carro):** ao entrar, o jogador escolhe:
  - **"Ficar ouvindo a noite":** mantém o tempo rodando, abafa o som externo (`AudioEffectLowPassFilter`), deixa curtir a chuva/vento/grilos e sacar o celular para capturar momentos raros;
  - **"Dormir até amanhecer":** avança o relógio até `06:30`, restaurando energia e aplicando o ganho de conforto do abrigo.

---

## 6. Mundo e Escopo do Mapa (MVP)

- **Tamanho:** Vale único aberto de **`1 km × 1 km`** (ideal para levar ~2–3 min de bicicleta até a mata/rio e ~1 min de carro nas rotas maiores).
- **Geografia:**
  - **1 Vilarejo aberto** (sem interiores obrigatórios no MVP): bomba de combustível interativa, mercearia de estrada com toldo/balcão, mural de madeira para bicos, área sinalizada com Wi-Fi/sinal e pátio da oficina exibindo o **1º Carro Velho** à venda.
  - **Malha viária:** 1 estrada principal em loop suave (`rampa <= 10–12%`) + ramais de estrada de terra entrando na floresta e levando à margem do rio e ao mirante.
  - **Hidrografia:** rio contínuo atravessando o vale com **1 ponte sólida** (módulo único visual + colisão) e margens de areia/cascalho próprias para acampar.
  - **Floresta:** mata estilizada populada por `MultiMeshInstance3D` com garantia matemática de `0` vegetação em estradas, água ou platôs.

---

## 7. Câmera, Estética e Atmosfera

### 7.1 Câmera Híbrida Suave
- **A pé, pedalando e dirigindo:** alternância livre entre **1ª pessoa** e **3ª pessoa** pelo mesmo botão — assim o jogador pode tanto mergulhar na visão em 1ª pessoa quanto curtir o personagem, a roupa e a mochila nas costas caminhando pela estrada/mata.
- **Dentro da barraca/interiores compactos e gravando no celular:** **1ª pessoa** (máxima imersão noturna e zero colisão de câmera com paredes apertadas).

### 7.2 Estilo Visual e Assets
- Estética **cartunesca / estilizada** (pegada Roblox / low-poly acolhedora): silhuetas limpas, paleta natural/quente, `roughness` alto (`0.8–0.95`) em madeira, terra, grama e lona; brilho (`0.15–0.35`) reservado a água, vidro e lataria.
- **Estratégia de produção:** terreno/estradas/rio/floresta procedurais (`SurfaceMask` + `MultiMesh`); veículos, barraca, props e vilarejo construídos em **wrappers `.tscn` modulares** (`1 u = 1 m`, pivô `y = 0`, frente `-Z`) inicialmente com blocos estilizados limpos e preparados para substituição direta por modelos `.glb` (Kenney/KayKit/Quaternius ou Blender) sem tocar em lógica ou colisores.

### 7.3 Ciclo Dia/Noite, Clima e Áudio Noturno
- **Ciclo de tempo configurável:** padrão inicial de **`~20 min` reais por dia** (~13 min dia / ~7 min entardecer e noite) para agilizar playtests no MVP — armazenado em `Resource` (`TimeConfig.day_duration_seconds`) e ajustável depois (ex.: `35–45 min`) sem refatoração.
- **3 Climas no MVP:** Céu limpo, Nublado com neblina suave e Chuva (partículas + som sincronizado na lona/teto + bônus de atmosfera nos clipes).
- **Imersão noturna realista (`AmbienceDirector`):**
  - Camadas sincronizadas (`AudioStreamSynchronized`): vento, rio, chuva, grilos/noite, moduladas por bioma, clima e hora.
  - **Efeito abrigo:** filtro passa-baixa suave no barramento `Ambience` ao entrar na barraca ou carro.
  - **Eventos noturnos raros (zero terror/jumpscare):** sons posicionais com cooldown longo (`180–420 s`), ativos entre `22:00` e `04:30`, em bioma floresta e com motor desligado (coruja distante, animal na mata, galho estalando e, bem raramente, passos sutis fora do campo de visão). Registrar um desses momentos gravando gera tag rara no VibeTube.

---

## 8. Recorte Oficial: MVP v1 vs. Pós-MVP

### Entra no MVP v1 (Vertical Slice Completa)
- Mapa `1 km × 1 km` (`SurfaceMask`, rio + ponte, estradas, vilarejo aberto, 4–6 pontos cênicos).
- Fase 0 completa: jogador a pé + bicicleta + mochila (barraca, fogareiro, receitas simples).
- Necessidades leves (fome, energia, conforto, combustível, dinheiro) + Save atômico.
- Vilarejo aberto: mercearia, posto, mural de bicos (Tier 0 e Tier 1), área com Wi-Fi e pátio com o 1º Carro Velho à venda.
- Celular/câmera + plataforma **VibeTube** (captura de clipes com tags, edição rápida, upload com sinal, viralização e conversão `views → inscritos` probabilísticas).
- Ciclo dia/noite configurável + 3 climas + áudio em camadas + `AmbienceDirector` noturno.
- **Grande marco final do MVP:** comprar, abastecer e dirigir o **1º Carro Velho** (física 4 rodas `Custom Raycast Vehicle`, dormir no banco ouvindo chuva no teto e fazer bicos Tier 1).

### Fica para Marcos Pós-MVP
- **Marco 2 (Vida no Interior & Identidade):** criação/personalização de personagem + compra de roupas, chapéus e mochilas no vilarejo; Van/Kombi adaptada com interior caminhável (*Dirigir ↔ Acampado*), fogão/cama internos, personalização simples, interiores de café/mercadinho no vilarejo e bicos adicionais.
- **Marco 3 (Criador Profissional & Expedições):** patrocínios, contratação/automação de edição no VibeTube, novos equipamentos (tripé/microfone/antena móvel), caminhonete + trailer (`Generic6DOFJoint3D`), motorhome luxuoso e expansão para novos biomas (serra, lago, costa).
- **Marco 4 (Polimento de Arte):** troca gradual dos blocos estilizados nos wrappers `.tscn` por `.glb` finais (ou refinamento artístico completo), pesca/coleta aprofundada e trilha musical adaptativa (`AudioStreamInteractive`).
