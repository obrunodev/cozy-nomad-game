class_name TimeConfig
extends Resource
## Configuração de duração do ciclo dia/noite (facilmente ajustável sem mexer em código).

@export var day_duration_seconds: float = 1200.0
@export var start_hour: float = 8.0
@export var wake_hour: float = 6.5
@export var night_start_hour: float = 20.0
@export var night_end_hour: float = 5.5


static func create_default() -> TimeConfig:
	var cfg := TimeConfig.new()
	cfg.day_duration_seconds = GameSettings.day_duration_seconds
	return cfg
