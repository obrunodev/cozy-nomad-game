# Cozy Nomad — Plano Enxuto de Issues do MVP v1

Sequência de **8 issues fechadas e verificáveis** para sair do repositório vazio até a vertical slice jogável completa (da bicicleta + barraca até comprar e dirigir o 1º Carro Velho).

> **Etiquetas sugeridas no GitHub:** `core`, `mapa`, `fisica`, `gameplay`, `audio`, `arte`, `ui`, `mvp`.

---

## Issue 1 — Bootstrap Godot 4.7, Camadas Jolt, Save Atômico e Harness `Testar.ps1`
- **Labels:** `core`, `mvp`
- **Depende de:** nenhuma
- **Escopo:**
  - Criar `project.godot` (Godot 4.7+, Forward Plus, Jolt Physics, `physics_interpolation = true`, `enable_ray_cast_face_index = true`, warnings de GDScript como erro e nomes das 7 camadas 3D).
  - Criar estrutura de pastas da arquitetura, autoloads `Events`, `GameSettings` e `SaveSystem` (escrita atômica `.tmp` → `.bak` → troca, schema `"version": 1`).
  - Copiar e adaptar `Testar.ps1`, `scripts/tools/test_runner.gd`, `scenes/main.tscn` (com roteamento `--check-tools`, `--smoke-test`, `--save-test`) e `default_bus_layout.tres` (`Master`, `SFX`, `Ambience` com `AudioEffectLowPassFilter`, `Music`, `UI`).
- **Pronto quando:**
  - `.\Testar.ps1 smoke,save` passa com `0` erros de script/parse e `0` falhas.
  - Teste de save valida gravação atômica, recuperação de arquivo corrompido via `.bak` e isolamento por PID (sem tocar em save real).
  - Cache de classes e arquivos `.uid` sincronizados via `--import`.

---

## Issue 2 — Mapa Vale 1 km × 1 km com `SurfaceMask`, Rio, Ponte e Floresta
- **Labels:** `mapa`, `arte`, `mvp`
- **Depende de:** Issue 1
- **Escopo:**
  - Implementar `SurfaceMask` (`RefCounted`, `PackedByteArray` em RAM) e pipeline determinístico de terreno (`1000 × 1000 m`): relevo base → rio + margens `SAND_BANK` → estrada principal em loop + ramais de terra via SDF (rampa `<= 12%`) → platô do vilarejo e cabeceiras da ponte.
  - Construir 1 ponte sólida (módulo único visual + colisão) e 4–6 pontos cênicos demarcados (`ScenicSpot` com tags de nome/bioma).
  - Popular floresta/pedras/grama estilizadas via `MultiMeshInstance3D` validando centro + 4 pontos cardeais na `SurfaceMask`.
  - Criar `--map-test` e `--gallery` inicial (grade `1 m` para validar escala, pivô `y = 0` e frente `-Z`).
- **Pronto quando:**
  - `.\Testar.ps1 map,gallery -Fotos C:\temp\cozy_nomad_fotos` passa com `0` falhas.
  - Invariantes confirmados: `0` vegetação em células proibidas (`WATER`, `ASPHALT`, `DIRT_ROAD`, `CAMP_PAD_OR_BUILDING`), `|y_visual - y_colisao| <= 0.05 m` na estrada/ponte e inclinação viária `<= 12%`.
  - Screenshots inspecionados (curva de estrada, beira de rio, ponte, platô do vilarejo e galeria).

---

## Issue 3 — Jogador a Pé, Câmera Híbrida, Bicicleta (Fase 0) e HUD de Necessidades
- **Labels:** `fisica`, `gameplay`, `ui`, `mvp`
- **Depende de:** Issue 2
- **Escopo:**
  - Implementar `PlayerController` (`CharacterBody3D`, máquina de estados `PlayerState`), avatar estilizado em `%VisualRoot` com mochila visível nas costas (`%BackpackSlot`, já estruturado para futura customização de roupas/aparência) e `InteractionComponent` (distância + `|dy|` + raycast em `world_solid`).
  - Implementar câmera híbrida suave: alternância livre **1ª ↔ 3ª pessoa** tanto a pé (com `SpringArm3D` exibindo personagem e mochila) quanto na bicicleta (3ª pessoa padrão com toggle para guidão), chamando `reset_physics_interpolation()` nas transições instantâneas.
  - Criar wrapper `Bicycle.tscn` + `BicycleController` (`VehicleData` Tier 0, movimento suave com inércia leve e inclinação visual nas curvas) e inventário/mochila inicial.
  - Implementar `NeedsSimulator` (`RefCounted`: fome, energia, conforto, dinheiro) e HUD enxuta exibindo os indicadores sem poluir a tela.
- **Pronto quando:**
  - Jogador caminha, alterna câmera 1ª ↔ 3ª pessoa a pé (vendo personagem e mochila sem clipping), monta/desmonta da bicicleta e pedala em retas/curvas/subidas `10%` sem travar ou atravessar terreno/ponte.
  - `.\Testar.ps1 drive -Fotos C:\temp\cozy_nomad_fotos` valida locomoção, estado `PlayerState` e decaimento/recuperação de necessidades sem `NaN`.
  - Screenshots de HUD (`1280×720` e `1920×1080`), jogador a pé em 1ª e 3ª pessoa (com mochila) e galeria com jogador + bicicleta inspecionados.

---

## Issue 4 — Acampamento Tátil: Barraca, Fogareiro, Receitas e Modo Abrigo
- **Labels:** `gameplay`, `fisica`, `ui`, `mvp`
- **Depende de:** Issue 3
- **Escopo:**
  - Implementar `PlacementValidator` usando `SurfaceMask` + inclinação nos 4 cantos (`<= 10%`) + `direct_space_state.intersect_shape()` (nunca `Area3D` contra estáticos no Jolt) com prévia visual verde/vermelha.
  - Criar wrappers `Tent.tscn` e `CampStove.tscn` (com recolhimento de volta para a mochila).
  - Implementar `CookingSystem` com menu rápido de receitas simples (`RecipeData`: ingredientes → refeição quente recuperando fome + conforto, com partículas de fumaça e feedback sonoro).
  - Implementar entrada na barraca (`PlayerState.CAMP_SHELTER`) com 2 opções: **"Ficar ouvindo a noite"** (mantém tempo correndo e libera o celular/gravador) e **"Dormir até 06:30"** (avança dia/hora e restaura energia/conforto).
- **Pronto quando:**
  - `.\Testar.ps1 camp -Fotos C:\temp\cozy_nomad_fotos` confirma rejeição em estrada/água/árvore/declive e aceitação em clareira/margem plana, além de cozinhar e dormir corretamente.
  - Screenshots da prévia verde/vermelha, acampamento montado e vista interna da barraca inspecionados.

---

## Issue 5 — Ciclo Dia/Noite Configurável, 3 Climas, Áudio em Camadas e `AmbienceDirector`
- **Labels:** `audio`, `arte`, `gameplay`, `mvp`
- **Depende de:** Issue 4
- **Escopo:**
  - Implementar `WorldLighting` + `TimeConfig` (`day_duration_seconds = 1200.0` padrão no MVP, ajustável em `Resource`/`GameSettings`) com keyframes suaves (amanhecer, dia, entardecer, noite azulada legível) e desligamento da sombra solar/lunar abaixo do horizonte.
  - Implementar `WeatherSystem` com 3 climas: Céu limpo, Nublado/Neblina e Chuva (partículas acompanhando o jogador + impacto de conforto fora do abrigo).
  - Montar ambiente em camadas com `AudioStreamSynchronized` (vento, rio por proximidade, chuva externa, chuva na lona/teto, grilos) + modulação automática do `AudioEffectLowPassFilter` no barramento `Ambience` ao entrar na barraca/veículo.
  - Implementar `AmbienceScheduler` (`RefCounted`) + `AmbienceDirector`: eventos noturnos raros posicionais (`22:00–04:30`, floresta, motor desligado, cooldown `180–420 s`, fora do cone de visão) emitindo `Events.rare_night_event_triggered`.
- **Pronto quando:**
  - `.\Testar.ps1 lighting,sound -Fotos C:\temp\cozy_nomad_fotos` passa com `0` falhas.
  - Teste de áudio valida cooldowns/regras em headless e confirma pico real `> -60 dB` e `<= 0 dB` (zero clipping) com `AudioListener3D` ativo.
  - Screenshots de `06:30`, `12:00`, `18:00` e `23:00` (com chuva e fogueira/lanterna) inspecionados.

---

## Issue 6 — Vilarejo Aberto (Mercearia, Posto, Wi-Fi, Oficina) e Mural de Bicos
- **Labels:** `mapa`, `gameplay`, `ui`, `mvp`
- **Depende de:** Issue 4
- **Escopo:**
  - Montar o vilarejo aberto no platô (wrappers `.tscn` estilizados com balcões externos e `Label3D` afastados `>= 0.08 m`): Mercearia de Estrada, Posto de Combustível, Mural de Bicos, Área de Wi-Fi/Sinal e Pátio da Oficina exibindo o 1º Carro Velho à venda com placa de preço.
  - Implementar `ShopSystem` (compra de ingredientes/lanches e equipamentos básicos) e `JobBoard` (`JobData`: entregas curtas, coleta simples na mata e registros fotográficos, filtrando Tier 0 vs Tier 1).
  - Sinalizar visualmente a cobertura de internet (indicador discreto de sinal na HUD: disponível no vilarejo e no mirante alto).
- **Pronto quando:**
  - Jogador aceita um bico Tier 0, conclui no mapa, recebe dinheiro, compra mantimentos na mercearia e visualiza o 1º Carro Velho bloqueado até atingir o preço.
  - `.\Testar.ps1 map,smoke -Fotos C:\temp\cozy_nomad_fotos` passa e screenshots do vilarejo (dia e noite com luzes quentes) são inspecionados.

---

## Issue 7 — Celular/Câmera e Plataforma **VibeTube** (Simulação Probabilística)
- **Labels:** `gameplay`, `ui`, `mvp`
- **Depende de:** Issue 5, Issue 6
- **Escopo:**
  - Implementar `ClipCapture` (`PlayerState.CAMERA_MODE`): viewfinder limpo em 1ª pessoa que grava clipes/fotos detectando automaticamente tags de tema (ponto cênico, fogueira, cozinha, estrada, barraca/carro), clima/horário (pôr do sol, chuva, noite) e **evento noturno raro ativo**.
  - Implementar `VibeTubeSimulator` (`RefCounted` puro com `RandomNumberGenerator` por seed): cálculo de `VideoScore` baseado em especificidade/raridade/variedade dos 2–4 clipes, probabilidade realista de viralizar, conversão variável `views → inscritos` (ex.: `100k` views podendo converter `~100` inscritos vs `20k` convertendo `~1k`) e repasse gradual de receita RPM nos dias seguintes.
  - Criar UI do celular/VibeTube: galeria de clipes, montagem rápida de vídeo (consome energia/tempo), botão "Publicar" (exige sinal de internet) e painel do canal (inscritos, histórico de vídeos, receita diária).
- **Pronto quando:**
  - `.\Testar.ps1 vibetube` roda `100` simulações com seed fixa comprovando determinismo, ausência de `NaN`, maior probabilidade de viralizar com scores maiores e variância realista na taxa `views → inscritos`.
  - Fluxo completo testado: gravar 2–4 clipes → montar vídeo → publicar com sinal → avançar dias dormindo → receber views, inscritos e dinheiro.
  - Screenshots do viewfinder e da interface do VibeTube inspecionados.

---

## Issue 8 — 1º Carro Velho (Grande Marco do MVP) e Fechamento Ponta a Ponta
- **Labels:** `fisica`, `gameplay`, `arte`, `mvp`
- **Depende de:** Issue 6, Issue 7
- **Escopo:**
  - Implementar `VehicleController` baseado em **Custom Raycast Vehicle** (`RigidBody3D` + 4 `RayCast3D` com mola/amortecedor, centro de massa baixo, aderência lida da `SurfaceMask`, freio de mão com `freeze = true` em ladeira e suporte estrutural a `DRIVING` ↔ `PARKED_CAMP`).
  - Criar wrapper `OldCar.tscn` (`VehicleData` Tier 1): compra na oficina do vilarejo, faróis noturnos, porta-malas maior, consumo de combustível, abastecimento na bomba do posto e opção de **dormir/ouvir a chuva no banco de trás** (com áudio de chuva na lataria + `LowPassFilter`).
  - Ativar bicos **Tier 1** no mural após adquirir o carro + integrar persistência completa (`SaveSystem` salva posição/estado do jogador, bike, carro, acampamento, inventário, dia/clima, bicos e canal VibeTube) + suíte `--bench`.
- **Pronto quando:**
  - `.\Testar.ps1 todos -Fotos C:\temp\cozy_nomad_fotos` passa integralmente (`smoke`, `save`, `vibetube`, `map`, `camp`, `lighting`, `sound`, `drive`, `gallery`, `bench`).
  - `--drive-test` valida reta, subida `10%`, curva fechada, freio de mão em ladeira (`deslocamento < 0.05 m` em `3 s`) e colisão sem capotamento.
  - Playtest ponta a ponta fechado: começar de bicicleta + barraca → fazer bicos e vídeos no VibeTube → comprar, abastecer e dirigir o 1º Carro Velho → acampar na chuva e salvar/recarregar sem perda de estado.
