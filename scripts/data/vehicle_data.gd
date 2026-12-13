class_name VehicleData
extends Resource
## Definição de dados de um veículo (pronta para Bike, Carro Velho, Van e Motorhome).

enum VehicleKind {
	BICYCLE = 0,
	CAR = 1,
	VAN = 2,
	MOTORHOME = 3,
}

@export var vehicle_id: StringName = &"bicycle"
@export var display_name: String = "Bicicleta Nômade"
@export var tier: int = 0
@export var vehicle_kind: VehicleKind = VehicleKind.BICYCLE
@export var price: int = 0
@export var max_speed_mps: float = 9.5
@export var acceleration: float = 11.0
@export var brake_deceleration: float = 18.0
@export var steer_speed_rad: float = 2.4
@export var fuel_capacity: float = 0.0
@export var fuel_consumption_per_km: float = 0.0
@export var cargo_slots: int = 12
@export var supports_sleep: bool = false
@export var has_walkable_interior: bool = false
@export var scene_path: String = "res://scenes/vehicles/bicycle.tscn"


static func create_bicycle_default() -> VehicleData:
	var d := VehicleData.new()
	d.vehicle_id = &"bicycle"
	d.display_name = "Bicicleta Nômade"
	d.tier = 0
	d.vehicle_kind = VehicleKind.BICYCLE
	d.price = 0
	d.max_speed_mps = 9.5
	d.acceleration = 11.5
	d.brake_deceleration = 18.0
	d.steer_speed_rad = 2.5
	d.fuel_capacity = 0.0
	d.fuel_consumption_per_km = 0.0
	d.cargo_slots = 12
	d.supports_sleep = false
	d.has_walkable_interior = false
	d.scene_path = "res://scenes/vehicles/bicycle.tscn"
	return d


static func create_old_car_default() -> VehicleData:
	var d := VehicleData.new()
	d.vehicle_id = &"old_car"
	d.display_name = "Carro Velho Compacto"
	d.tier = 1
	d.vehicle_kind = VehicleKind.CAR
	d.price = 450
	d.max_speed_mps = 19.0
	d.acceleration = 9.0
	d.brake_deceleration = 20.0
	d.steer_speed_rad = 1.9
	d.fuel_capacity = 42.0
	d.fuel_consumption_per_km = 7.5
	d.cargo_slots = 24
	d.supports_sleep = true
	d.has_walkable_interior = false
	d.scene_path = "res://scenes/vehicles/old_car.tscn"
	return d
