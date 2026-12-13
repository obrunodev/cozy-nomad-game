# Cozy Nomad — Arquitetura Inicial (Godot 4.7+)

Referência técnica alinhada aos guias de `gamedev-docs` (`core/`, `3d/`). Todo código segue tipagem estática estrita em GDScript (`Array[T]`, `Dictionary[K, V]`), warnings como erro e scripts enxutos (`150–500` linhas, teto amarelo `700`).

---

## 1. Stack e Configurações de Engine (`project.godot`)

- **Engine:** Godot `4.7+`
- **Renderizador:** `Forward Plus` (otimizado para estilo low-poly/estilizado: `DirectionalLight3D` + `ProceduralSkyMaterial` + `Fog` + `Decal` + pool curto de `OmniLight3D`/`SpotLight3D` e `AreaLight3D` pontual em pontos focais).
- **Física 3D:** `Jolt Physics` (padrão 4.6/4.7) com:
  - `physics/common/physics_interpolation = true`
  - `physics/jolt_physics_3d/queries/enable_ray_cast_face_index = true`
  - `areas_detect_static_bodies` mantido **desligado** (usar `direct_space_state.intersect_shape()` para validar colocação de barraca/fogueira/estacionamento).
- **Warnings de GDScript como erro:** `untyped_declaration=2`, `unsafe_property_access=2`, `unsafe_method_access=2`, `shadowed_variable=2`, `unused_variable=1`.
- **Idioma:** identificadores/classes/sinais/chaves em **inglês**; textos de UI, comentários `##` e documentação em **português simples**.

---

## 2. Camadas de Física 3D (`PhysicsLayers`)

Centralizadas em `scripts/core/physics_layers.gd` e espelhadas nos nomes de camadas do `project.godot`:

| Layer | Bitmask | Nome | Uso |
|---|---|---|---|
| 1 | `1` | `world_solid` | Paredes, construções, rochas, troncos, guarda-corpos de ponte |
| 2 | `2` | `terrain` | Relevo (`HeightMapShape3D`), estradas, tabuleiro de ponte, pisos internos |
| 3 | `4` | `actors` | Jogador (`CharacterBody3D`), futuros NPCs/fauna |
| 4 | `8` | `vehicles` | Bicicleta, 1º Carro Velho, futuras Vans/Trailers/Motorhomes |
| 5 | `16` | `camera_only` | Copas densas ou barreiras exclusivas de câmera |
| 6 | `32` | `props_low` | Barraca, fogareiro/fogueira, bancos, caixas, cercas baixas |
| 7 | `64` | `interactables` | `Area3D` de interação (`monitorable = true`, sem bloqueio sólido) |

---

## 3. Organização de Pastas

```text
cozy-nomad-game/
├── GEMINI.md                     # Regras locais enxutas do projeto
├── project.godot
├── Testar.ps1                    # Runner único de validação CLI
├── assets/
│   ├── audio/                    # Ambience stems, SFX, eventos noturnos raros
│   ├── materials/                # Materiais compartilhados (WorldMaterials)
│   ├── models/                   # Futuros .glb importados (nunca instanciados crus)
│   └── ui/                       # Fontes, ícones, tema cozy
├── data/
│   ├── config/                   # TimeConfig.tres, WorldConfig.tres, EconomyConfig.tres
│   ├── items/                    # ItemData.tres (ingredientes, equipamentos, receitas)
│   ├── jobs/                     # JobData.tres (bicos Tier 0 e Tier 1)
│   ├── vehicles/                 # VehicleData.tres (bike, old_car; pronto p/ van/motorhome)
│   └── vibetube/                 # VideoTagRules.tres, ChannelConfig.tres
├── docs/
│   ├── gdd.md
│   ├── arquitetura.md
│   └── mvp-issues.md
├── scenes/
│   ├── main.tscn                 # Raiz fina (roteamento CLI + bootstrap de cena)
│   ├── world/                    # Vale, vilarejo, ponte, pontos cênicos
│   ├── player/                   # Player.tscn + rig de câmera híbrida
│   ├── vehicles/                 # Wrappers .tscn (Bicycle.tscn, OldCar.tscn)
│   ├── camp/                     # Wrappers .tscn (Tent.tscn, CampStove.tscn, Campfire.tscn)
│   ├── props/                    # Wrappers .tscn (árvores, pedras, balcões do vilarejo)
│   └── ui/                       # HUD, celular/VibeTube, menu de receitas, loja, mural
└── scripts/
    ├── core/                     # Events, GameSettings, SaveSystem, PhysicsLayers
    ├── data/                     # Definições Resource (VehicleData, ItemData, ClipData...)
    ├── systems/
    │   ├── world/                # SurfaceMask, TerrainGenerator, RoadCarver, PropScatter
    │   ├── atmosphere/           # WorldLighting, WeatherSystem, AmbienceDirector
    │   ├── camp/                 # PlacementValidator, CampManager, CookingSystem
    │   ├── economy/              # Inventory, NeedsSystem, JobBoard, ShopSystem
    │   └── vibetube/             # ClipCapture, VibeTubeSimulator (RefCounted puro)
    ├── components/               # InteractionComponent, ShelterComponent, FuelComponent
    ├── entities/                 # PlayerController, BicycleController, VehicleController
    ├── ui/                       # Scripts finos de apresentação (sem regra de negócio)
    └── tools/                    # TestRunner e suítes automatizadas (--*-test)
```

---

## 4. Princípios de Modelagem (`Node` vs `Resource` vs `RefCounted`)

### 4.1 Autoloads Mínimos
Apenas 3 autoloads verdadeiramente transversais:
- `Events` (`scripts/core/events.gd`): barramento tipado de sinais de domínio (`time_changed`, `weather_changed`, `shelter_entered`, `clip_captured`, `video_published`, `rare_night_event_triggered`, `vehicle_purchased`).
- `GameSettings` (`scripts/core/game_settings.gd`): volume por barramento, sensibilidade, opção de ritmo do dia (`day_duration_seconds` override), vídeo.
- `SaveSystem` (`scripts/core/save_system.gd`): serialização JSON versionada (`"version": 1`) com escrita atômica (`.tmp` → `.bak` → troca) e isolamento por PID em testes.

### 4.2 Classes `RefCounted` (Lógica Pura 100% Testável Headless)
- `SurfaceMask`: grade 2D em RAM (`PackedByteArray`) alinhada ao mapa `1000 × 1000 m`. Fonte única de verdade para terreno, estradas, rio, vilarejo, vegetação, física de pneu/passo e validação de acampamento. **Zero GPU→CPU readback.**
- `VibeTubeSimulator`: motor probabilístico determinístico (usa `RandomNumberGenerator` injetável com seed) para calcular `VideoScore`, probabilidade de viralização, views ao longo dos dias, taxa variável de conversão `views → inscritos` e receita RPM.
- `NeedsSimulator` & `EconomyLedger`: regras puras de decaimento/recuperação de fome, energia, conforto, dinheiro e bicos — testáveis com `50–100` execuções headless sem `SceneTree`.
- `AmbienceScheduler`: lógica pura de elegibilidade, cooldowns (`min_cooldown_sec..max_cooldown_sec`) e trava global de eventos noturnos raros, separada dos `AudioStreamPlayer3D`.

### 4.3 `Resource` de Dados (`.tres`)
- `TimeConfig`: `day_duration_seconds` (padrão `1200.0` no MVP, facilmente alterável para `2400.0+`), horas de amanhecer/entardecer/noite, hora de acordar (`6.5`).
- `VehicleData`: tipo (`BICYCLE`, `CAR`, `VAN`, `MOTORHOME`), preço, velocidade/torque, suspensão, consumo de combustível, capacidade de carga, suporta dormir (`bool`), tem interior caminhável (`bool`), caminho da cena wrapper `.tscn`.
- `ItemData` / `RecipeData` / `JobData`: ingredientes, equipamentos, receitas de fogareiro, bicos do mural com requisito de `min_vehicle_tier`.
- `ClipData` / `VideoData`: tags de tema/clima/raridade, ponto cênico, bônus de composição, métricas simuladas.

---

## 5. Contratos dos Subsistemas Principais

### 5.1 Terreno, `SurfaceMask` e Vilarejo
- **Tipos da `SurfaceMask`:** `0=NATURAL_GRASS`, `1=FOREST_FLOOR`, `2=DIRT_ROAD`, `3=ASPHALT`, `4=SAND_BANK`, `5=WATER`, `6=CAMP_PAD_OR_BUILDING`.
- **Pipeline determinístico em ordem fixa:**
  1. Relevo base (`FastNoiseLite` com seed fixa) → `heights[]`.
  2. Rio com calha controlada (`bed_y <= water_y - 0.6 m`) e margens `SAND_BANK` sem rebaixar estradas vizinhas.
  3. Estradas via SDF (Catmull-Rom centrípeta, rampa longitudinal `<= 10–12%`) pintadas no splatmap + `Decal` para detalhes (zero z-fighting).
  4. Platôs nivelados do vilarejo e cabeceiras da ponte (`dy <= 0.02 m`), com ponte em módulo sólido único (tabuleiro em `terrain`, guarda-corpos em `world_solid`).
  5. Vegetação e pedras via `MultiMeshInstance3D` validando **centro + 4 pontos cardeais (`r + margem`)** na `SurfaceMask` → `0` vegetação sobre estradas, água ou platôs.

### 5.2 Máquina de Estados do Jogador, Avatar e Câmera Híbrida
Substituir booleans espalhados por uma máquina de estados explícita (`PlayerState`):
- `ON_FOOT` → alternável entre **1ª pessoa** e **3ª pessoa** (`CharacterBody3D`, cápsula `r = 0.34 m`, `h = 1.75 m`, `floor_max_angle = 46°`); exibe personagem, roupa e mochila nas costas em 3ª pessoa.
- `CAMERA_MODE` → 1ª pessoa com overlay/viewfinder do celular, raycast/frustum de detecção de tags (ponto cênico, fogueira, comida, chuva, evento noturno ativo).
- `RIDING_BIKE` → 3ª pessoa (toggle opcional 1ª pessoa no guidão); bike com `CharacterBody3D` estilizado (inércia suave, marchas leves, inclinação visual procedural nas curvas).
- `DRIVING_VEHICLE` → 3ª pessoa (toggle opcional 1ª pessoa na cabine); `VehicleController` baseado em **Custom Raycast Vehicle** (`RigidBody3D` + 4 `RayCast3D` aplicando suspensão $F = kx - cv$ via `apply_force_at_position()`, centro de massa baixo, aderência lida da `SurfaceMask`, `freeze = true` quando estacionado em ladeira).
- `CAMP_SHELTER` → 1ª pessoa dentro da barraca ou banco do carro; ativa `AudioEffectLowPassFilter` no barramento `Ambience`; permite alternar para `CAMERA_MODE` (gravar som/clima noturno) ou acionar "Dormir até 06:30".
- `UI_MENU` → pausa controles de câmera/movimento sem travar áudio ambiente (mercearia, mural, edição VibeTube).

- **Avatar modular (`Player.tscn`):** mantém malha estilizada completa em `%VisualRoot` com encaixe de mochila (`%BackpackSlot`) e slots modulares de roupa/acessórios preparados para um futuro `AvatarAppearanceData` (`Resource`, pós-MVP). Em 1ª pessoa, oculta apenas o visual local da cabeça/tronco via camada de renderização (preservando sombras reais); em 3ª pessoa, exibe personagem + roupa + mochila completos (com `SpringArm3D` colidindo em `world_solid | terrain | camera_only`).

> **Regra de Interpolação:** toda transição instantânea de posição/câmera (montar/desmontar, entrar/sair da barraca ou carro, acordar) chama `reset_physics_interpolation()`.

### 5.3 Contrato de Assets 3D e Preparação para Futuros Interiores
- **Escala:** `1 u = 1 m` · **Pivô:** base no chão (`y = 0`) · **Frente:** `-Z` (`Vector3.FORWARD`).
- **Wrapper `.tscn` obrigatório:** toda entidade (bike, carro, barraca, fogareiro, prédio, árvore) possui um wrapper `.tscn` com colisores primitivos na camada correta, nós `Marker3D` de âncora (`SeatAnchor`, `ExitAnchor`, `CameraAnchor`, `InteractAnchor`, `TrunkAnchor`) e um nó filho `%VisualRoot` onde blocos estilizados iniciais podem ser trocados por `.glb` futuros sem alterar física nem código.
- **Padrão pronto para Van/Motorhome (Pós-MVP):** `VehicleController` já prevê os estados `DRIVING` (collider externo simplificado, sem `RigidBody3D` soltos dentro) e `PARKED_CAMP` (`freeze = true`, libera collider interno oco e interações internas com corredor `>= 1.0 m` e pé-direito `>= 2.2 m`).

### 5.4 Validação de Acampamento (`PlacementValidator`)
Para posicionar barraca ou fogareiro/fogueira (prévia verde/vermelha):
1. Consulta `SurfaceMask` nos 4 cantos + centro (aceita `NATURAL_GRASS`, `FOREST_FLOOR`, `SAND_BANK`; rejeita `WATER`, `ASPHALT`, `DIRT_ROAD`, `CAMP_PAD_OR_BUILDING`).
2. Valida inclinação nos 4 cantos (`slope <= 0.10`, ~10%).
3. Valida volume livre via `get_world_3d().direct_space_state.intersect_shape()` com `BoxShape3D` orientado contra `world_solid | vehicles | props_low` (nunca `Area3D` contra `StaticBody3D` no Jolt!).

### 5.5 Áudio, Clima e `AmbienceDirector`
- **Barramentos (`default_bus_layout.tres`):** `Master` (`AudioEffectLimiter`) → `SFX` (`AudioEffectLimiter`), `Ambience` (`AudioEffectLowPassFilter` modulado por estado de abrigo), `Music`, `UI`.
- **Camadas contínuas:** `AudioStreamSynchronized` (vento + rio + chuva aberta + chuva em lona/teto + grilos noturnos) com volumes interpolados suavemente conforme distância do rio, clima, hora e se o jogador está abrigado.
- **Anti-fadiga:** `AudioStreamRandomizer` (`RANDOM_NO_REPEATS` + pitch/volume sutis) para passos por superfície, utensílios de cozinha e variações de eventos noturnos.
- **Eventos raros (`AmbienceDirector`):** consulta `AmbienceScheduler` (apenas `22:00–04:30`, floresta, motor desligado, cooldown `180–420 s`, trava global de 1 evento por vez) e toca som posicional entre `14 m` e `45 m` fora do cone frontal de visão — disparando `Events.rare_night_event_triggered` para a câmera poder taguear o clipe.

---

## 6. Estratégia de Testes e Validação Fechada (`Testar.ps1`)

Todos os testes vivem em `scripts/tools/`, herdam de `TestRunner` e rodam via `.\Testar.ps1` (sem jamais tocar no save real do jogador):

| Modo (`Testar.ps1`) | Flag CLI | O que valida |
|---|---|---|
| *(padrão)* | `--quit-after 30` + `--check-tools` | Compilação limpa, `0` erros de script/parse e todas as suítes válidas |
| `smoke` | `--smoke-test` | Boot de `main.tscn`, carregamento de cena, `0` órfãos ao descarregar |
| `save` | `--save-test` | Escrita atômica `.tmp`/`.bak`, corrupção/recuperação, isolamento por PID |
| `vibetube` | `--vibetube-test` | 100 simulações com seed fixa: determinismo, sem `NaN`, variância de viralização e conversão `views → inscritos` |
| `map` | `--map-test --shots=...` | `0` vegetação em células proibidas da `SurfaceMask`, `|dy| <= 0.05 m` em estradas/ponte, rampa `<= 12%` + fotos de estrada, rio, ponte e vilarejo |
| `camp` | `--camp-test --shots=...` | `PlacementValidator` (`intersect_shape` em árvore/estrada/declive vs clareira), receitas, entrar/sair da barraca + fotos |
| `lighting` | `--lighting-test --shots=...` | Snapshots de `06:30`, `12:00`, `18:00`, `23:00` (sol, neblina, chuva e fogueira/lanterna) |
| `sound` | `--sound-test` | Cooldowns e filtros do `AmbienceScheduler` (headless) + pico real no `AudioServer` sem clipping (`<= 0 dB`) |
| `drive` | `--drive-test --shots=...` | Bike + 1º Carro Velho: reta, subida `10%`, curva, freio de mão em ladeira (`< 0.05 m` em `3 s`), colisão sem capotar |
| `gallery` | `--gallery=...` | Cena isolada com grade `1 m` exibindo jogador, bike, carro, barraca, fogareiro e árvores (escala, `y = 0`, `-Z`) |
| `bench` | `--bench` | Trajeto determinístico medindo FPS médio, 1% piores quadros, draw calls e tempo de física |
