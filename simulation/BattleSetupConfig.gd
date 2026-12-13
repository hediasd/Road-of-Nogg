class_name BattleSetupConfig
extends RefCounted

const MapReferencesScript = preload("res://content/MapReferences.gd")
const MonsterReferencesScript = preload("res://content/MonsterReferences.gd")
const MapFactoryScript = preload("res://content/MapFactory.gd")
const BattleScenarioFactoryScript = preload("res://content/BattleScenarioFactory.gd")

const MODE_CPU_VS_CPU := "cpu_vs_cpu"
const MODE_PLAYER_VS_CPU := "player_vs_cpu"
const TEAM_SIZE := 4

var battleMode: String = MODE_CPU_VS_CPU
var mapName: String = "Meadow"
var seed: int = 42
var team1: Array[String] = []
var team2: Array[String] = []
var scenarioPath: String = ""
var gridKind: String = "hex_flat"


func isHexScenario() -> bool:
	return not scenarioPath.is_empty()


func controllerForTeam(team: int) -> String:
	if battleMode == MODE_PLAYER_VS_CPU and team == 1:
		return "player"
	return "cpu"


func serialize() -> Dictionary:
	if isHexScenario():
		return {
			"formatVersion": 1,
			"battleModel": "hex",
			"scenarioPath": scenarioPath,
			"seed": seed,
			"gridKind": gridKind,
		}
	return {
		"battleMode": battleMode,
		"mapName": mapName,
		"seed": seed,
		"team1": team1.duplicate(),
		"team2": team2.duplicate(),
		"controllers": {
			"1": controllerForTeam(1),
			"2": controllerForTeam(2)
		}
	}


func validate() -> BattleSetupValidationResult:
	if gridKind not in ["hex_flat", "square"]:
		return BattleSetupValidationResult.fromErrors(["Unknown grid kind: %s." % gridKind])
	if isHexScenario():
		var result := BattleScenarioFactoryScript.loadFromPath(scenarioPath)
		if result["success"]:
			return BattleSetupValidationResult.ok()
		return BattleSetupValidationResult.fromErrors([
			"Invalid hex scenario: %s%s" % [
				result["error"],
				" (%s)" % result.get("detail", "") if not str(result.get("detail", "")).is_empty() else "",
			]
		])
	var errors: Array[String] = []
	if battleMode not in [MODE_CPU_VS_CPU, MODE_PLAYER_VS_CPU]:
		errors.append("Unknown battle mode.")
	if not MapReferencesScript.hasReference(mapName):
		errors.append("Unknown map: %s." % mapName)
	if team1.size() != TEAM_SIZE or team2.size() != TEAM_SIZE:
		errors.append("Each team must contain exactly %d monsters." % TEAM_SIZE)

	for monsterName in team1 + team2:
		if not MonsterReferencesScript.hasReference(monsterName):
			errors.append("Unknown monster: %s." % monsterName)

	if MapReferencesScript.hasReference(mapName):
		var mapValidation = MapFactoryScript.validateReference(
			MapReferencesScript.getReference(mapName)
		)
		if not mapValidation["success"]:
			errors.append("%s has invalid map data: %s." % [mapName, mapValidation["reason"]])
		var occupiedSlots: Dictionary = {}
		for team in [1, 2]:
			var slots = MapReferencesScript.getDeploymentSlots(mapName, team)
			if slots.size() < TEAM_SIZE:
				errors.append("%s does not have enough Team %d deployment slots." % [mapName, team])
				continue
			var reference = MapReferencesScript.getReference(mapName)
			var size: Vector2i = reference["SIZE"]
			var layout: Array = reference["LAYOUT"]
			for slot in slots.slice(0, TEAM_SIZE):
				if slot.x < 0 or slot.y < 0 or slot.x >= size.x or slot.y >= size.y:
					errors.append("%s has an out-of-bounds Team %d deployment slot." % [mapName, team])
				elif layout[slot.y][slot.x] != ".":
					errors.append("%s has a blocked Team %d deployment slot at %s." % [mapName, team, slot])
				elif occupiedSlots.has(slot):
					errors.append("%s reuses deployment slot %s." % [mapName, slot])
				else:
					occupiedSlots[slot] = team

	return BattleSetupValidationResult.fromErrors(errors)


## The serialization edge stays a Dictionary on purpose: this reconstructs a
## config from a stored setup snapshot, and the defaults below keep old
## snapshots loadable.
static func fromDictionary(data: Dictionary) -> BattleSetupConfig:
	var config: BattleSetupConfig = load("res://simulation/BattleSetupConfig.gd").new()
	config.battleMode = data.get("battleMode", MODE_CPU_VS_CPU)
	config.mapName = data.get("mapName", "Meadow")
	config.seed = int(data.get("seed", 42))
	config.team1.assign(data.get("team1", []))
	config.team2.assign(data.get("team2", []))
	config.scenarioPath = str(data.get("scenarioPath", ""))
	config.gridKind = str(data.get("gridKind", "hex_flat"))
	return config
