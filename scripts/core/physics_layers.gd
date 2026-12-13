class_name PhysicsLayers
extends RefCounted
## Constantes centralizadas das camadas de física e renderização 3D (sincronizadas com project.godot).

const WORLD_SOLID: int = 1 << 0
const TERRAIN: int = 1 << 1
const ACTORS: int = 1 << 2
const VEHICLES: int = 1 << 3
const CAMERA_ONLY: int = 1 << 4
const PROPS_LOW: int = 1 << 5
const INTERACTABLES: int = 1 << 6

const SOLID_WORLD: int = WORLD_SOLID | TERRAIN
const CAMERA_COLLISION: int = WORLD_SOLID | TERRAIN | CAMERA_ONLY
const PLACEMENT_BLOCKERS: int = WORLD_SOLID | VEHICLES | PROPS_LOW

const RENDER_WORLD: int = 1 << 0
const RENDER_PLAYER_FIRST_PERSON_HIDDEN: int = 1 << 1


## Retorna o mapa esperado de índice de camada (1..7) para nome oficial em project.godot.
static func expected_physics_layer_names() -> Dictionary[int, String]:
	var names: Dictionary[int, String] = {
		1: "world_solid",
		2: "terrain",
		3: "actors",
		4: "vehicles",
		5: "camera_only",
		6: "props_low",
		7: "interactables",
	}
	return names
