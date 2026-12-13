# Cozy Nomad — Regras do Projeto (Antigravity)

> **Base compartilhada:** ative a skill global `godot-gamedev` (`~/Dev/jogos/gamedev-docs`) e leia apenas os 1–2 guias relevantes para a issue atual antes de planejar ou editar código.

## Comandos Rápidos (Execute Sempre)

```powershell
# Checagem rápida obrigatória (compilação + todas as ferramentas de teste)
.\Testar.ps1

# Validação com inspeção visual (--shots)
.\Testar.ps1 map,lighting -Fotos C:\temp\cozy_nomad_fotos

# Sincronizar UIDs e cache de classes (após criar class_name ou editar .tscn)
godot --headless --editor --import --quit --path .
```

## Contexto do Projeto

- **Tipo:** 3D *cozy-survival* leve de vida nômade, acampamento e criação de conteúdo no **VibeTube** (começa de bicicleta + barraca e evolui até carro/van/motorhome).
- **Engine:** Godot 4.7+ (`Forward Plus`, `Jolt Physics`, `physics_interpolation = true`, `enable_ray_cast_face_index = true`).
- **Idioma:** identificadores no código em inglês; textos do jogo, comentários `##`, docs e commits em português simples.
- **Docs locais:** `docs/gdd.md` (design e mecânicas) · `docs/arquitetura.md` (pastas, cenas e contratos) · `docs/mvp-issues.md` (plano do MVP).
- **Autoloads:** `Events` (`scripts/core/events.gd`) · `GameSettings` (`scripts/core/game_settings.gd`) · `SaveSystem` (`scripts/core/save_system.gd`).
- **Camadas de Física (3D):** `1` `world_solid` · `2` `terrain` · `3` `actors` · `4` `vehicles` · `5` `camera_only` · `6` `props_low` · `7` `interactables` *(sincronize com `project.godot` e `PhysicsLayers`)*.
- **Contrato de Assets (3D):** `1 u = 1 m`, pivô na base (`y = 0`), frente `-Z`, wrapper `.tscn` obrigatório com `%VisualRoot` (blocos estilizados trocáveis por `.glb` sem alterar colisores/scripts).

## Fronteiras (Sempre / Pergunte Antes / Nunca)

### Sempre faça
- Use tipagem estática estrita em GDScript (`Array[T]`, `Dictionary[K, V]`, parâmetros e retornos tipados; warnings como erro).
- Prefira composição (`%UniqueNames`, sinais para cima, `setup(...)`/métodos para baixo), `RefCounted` para lógica pura e scripts enxutos (`< 600` linhas).
- Use `SurfaceMask` em RAM como fonte única de verdade para terreno/estrada/rio/vegetação/pneus (zero GPU→CPU readback).
- Use `direct_space_state.intersect_shape()` para checar espaço livre no Jolt (nunca `Area3D` contra `StaticBody3D`).
- Chame `reset_physics_interpolation()` ao teleportar/trocar câmera/montar veículo ou tirar nós de pool.
- Escreva testes em `scripts/tools/` herdando de `TestRunner`, usando arquivos temporários por PID (`temp_user_path()`).
- Abra e inspecione visualmente os PNGs de `-Fotos` em qualquer mudança visual, espacial, de câmera, iluminação, shader ou UI.

### Pergunte antes
- Antes de alterar `project.godot`, mudar camadas de física ou adicionar plugins/addons externos.
- Antes de fazer `git commit`, merge na `main` ou `git push`.
- Quando encontrar bug lateral ou ideia fora da issue atual (sugira abrir nova issue).

### Nunca faça
- Nunca invente strings `uid://...` manualmente em `.tscn`/`.tres` nem ignore arquivos `.uid` no Git.
- Nunca use `--check-only --script` com autoloads nem rode duas instâncias do Godot ao mesmo tempo.
- Nunca encerre processos Godot que você não iniciou nem escreva no arquivo de save real do jogador durante testes.
- Nunca monte lógica de gameplay/testes dentro de `main.gd` ou código de UI, nem deixe `RigidBody3D` soltos dentro de veículos em movimento.

## Matriz de Validação e Fluxo de Issues

| Área alterada | Comando mínimo |
|---|---|
| Qualquer `.gd` | `.\Testar.ps1` |
| Save / Configurações / Core | `.\Testar.ps1 smoke,save` |
| VibeTube / Economia / Bicos | `.\Testar.ps1 vibetube` |
| Mapa / Terreno / Vegetação / Vilarejo | `.\Testar.ps1 map -Fotos C:\temp\cozy_nomad_fotos` |
| Acampamento / Barraca / Cozinha | `.\Testar.ps1 camp -Fotos C:\temp\cozy_nomad_fotos` |
| Ciclo Dia/Noite / Clima / Áudio | `.\Testar.ps1 lighting,sound -Fotos C:\temp\cozy_nomad_fotos` |
| Bike / 1º Carro / Câmera / Assets | `.\Testar.ps1 drive,gallery -Fotos C:\temp\cozy_nomad_fotos` |
| Fechamento de issue | `.\Testar.ps1 todos -Fotos C:\temp\cozy_nomad_fotos` |

- Leia `gh issue view N` antes de iniciar; o **"Pronto quando"** define o escopo.
- Trabalhe em branch dedicada (`etapa/<nome>`, `feat/<nome>`, `fix/<nome>`) a partir da `main`.
- Commit final leva `Closes #N` (em inglês).
