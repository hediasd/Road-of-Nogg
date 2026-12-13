## A whole AI-vs-AI battle on the square lattice: every move is orthogonal, the
## battle finishes, and the grid kind survives serialization, replay and restore.
## Hex stays the default when no grid kind is set.
extends SceneTree

const BattleReplayRunnerScript = preload("res://simulation/BattleReplayRunner.gd")
const BattleSetupConfigScript = preload("res://simulation/BattleSetupConfig.gd")
const BattleSetupFactoryScript = preload("res://simulation/BattleSetupFactory.gd")
const BattleSimulatorScript = preload("res://simulation/BattleSimulator.gd")
const BattleStateSerializerScript = preload("res://simulation/BattleStateSerializer.gd")

const SCENARIO_PATH := "res://data/scenarios/hexmap_cpu_cpu.json"
const ROUND_CAP := 30

var failures: Array[String] = []
var _badSteps: Array[String] = []
var _pathCount := 0


func _init() -> void:
	_checkSquareBattle()
	_checkHexDefault()
	if not failures.is_empty():
		for failure: String in failures:
			printerr("SQUARE_BATTLE_FAILURE: %s" % failure)
		quit(1)
		return
	print("SQUARE_BATTLE_OK")
	quit(0)


func _require(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _simulator(gridKind: String) -> BattleSimulator:
	var config = BattleSetupConfigScript.new()
	config.scenarioPath = SCENARIO_PATH
	config.seed = 42
	if not gridKind.is_empty():
		config.gridKind = gridKind
	_require(config.validate().success, "setup config did not validate for '%s'" % gridKind)
	var stateResult := BattleSetupFactoryScript.createHexState(config)
	_require(stateResult["success"], "setup failed: %s" % stateResult.get("error", ""))
	if not stateResult["success"]:
		return null
	var simulator: BattleSimulator = BattleSimulatorScript.new(config.seed)
	simulator.configureHexState(stateResult["state"], stateResult["scenario"], config.serialize())
	return simulator


func _onMoved(_monsterID: int, path: Array) -> void:
	for index in range(1, path.size()):
		var a: Vector2i = path[index - 1]
		var b: Vector2i = path[index]
		var dx := absi(a.x - b.x)
		var dy := absi(a.y - b.y)
		_pathCount += 1
		if not ((dx == 1 and dy == 0) or (dx == 0 and dy == 1)):
			_badSteps.append("%s -> %s" % [a, b])


func _checkSquareBattle() -> void:
	var simulator := _simulator("square")
	if simulator == null:
		return
	_require(simulator.state.gridKind == "square", "state did not take the square grid")
	_require(simulator.state.coordinateConvention == "square_xy", "square convention not set")
	simulator.events.monster_moved.connect(_onMoved)
	var outcome := simulator.runFullBattle(ROUND_CAP)
	_require(outcome != -1, "the square battle did not finish within %d rounds" % ROUND_CAP)
	_require(_pathCount > 0, "the square battle recorded no movement steps")
	_require(_badSteps.is_empty(), "non-orthogonal steps: %s" % str(_badSteps.slice(0, 5)))

	var state: BattleState = simulator.state
	var roundTrip := BattleStateSerializerScript.deserialize(BattleStateSerializerScript.serialize(state))
	_require(roundTrip.gridKind == "square" and roundTrip.coordinateConvention == "square_xy",
		"serializer round trip lost the square grid")

	var snapshot := simulator.createReplaySnapshot()
	_require(bool(snapshot.get("success", false)), "no replay snapshot")
	if not bool(snapshot.get("success", false)):
		return
	_require(snapshot["gridKind"] == "square" and snapshot["coordinateConvention"] == "square_xy",
		"snapshot did not record the square grid")
	var replayed := BattleReplayRunnerScript.replay(snapshot)
	_require(bool(replayed.get("success", false)),
		"square replay failed: %s %s" % [replayed.get("reason", ""), replayed.get("detail", "")])
	if bool(replayed.get("success", false)):
		var replaySim: BattleSimulator = replayed["simulator"]
		_require(replaySim.state.gridKind == "square", "replayed state is not square")
		_require(replaySim.state.lattice().kind() == "square", "replayed lattice is not square")
		_require(replaySim.checkWinCondition() == outcome or replayed.get("winner", outcome) == outcome,
			"replay did not reproduce the outcome")

	var restored := BattleSimulatorScript.new()
	var restoreResult := restored.restoreReplaySnapshot(snapshot)
	_require(bool(restoreResult.get("success", false)),
		"square restore failed: %s" % restoreResult.get("reason", ""))
	if bool(restoreResult.get("success", false)):
		_require(restored.state.lattice().kind() == "square", "restored lattice is not square")

	var wrongKind: Dictionary = snapshot.duplicate(true)
	wrongKind["gridKind"] = "hex_flat"
	_expectFailure(wrongKind, ["grid_kind_mismatch", "coordinate_convention_mismatch"], "hex label")
	var octagon: Dictionary = snapshot.duplicate(true)
	octagon["gridKind"] = "octagon"
	_expectFailure(octagon, ["grid_kind_mismatch"], "octagon label")


func _expectFailure(snapshot: Dictionary, reasons: Array, label: String) -> void:
	var result := BattleReplayRunnerScript.replay(snapshot)
	_require(not bool(result.get("success", false)) and str(result.get("reason", "")) in reasons,
		"%s returned %s" % [label, str(result.get("reason", "success"))])
	var restoreResult := BattleSimulatorScript.new().restoreReplaySnapshot(snapshot)
	_require(not bool(restoreResult.get("success", false)) and str(restoreResult.get("reason", "")) in reasons,
		"%s restore returned %s" % [label, str(restoreResult.get("reason", "success"))])


func _checkHexDefault() -> void:
	var simulator := _simulator("")
	if simulator == null:
		return
	_require(simulator.state.gridKind == "hex_flat", "default grid is not hex")
	_require(simulator.state.lattice().kind() == "hex_flat", "default lattice is not hex")
	var outcome := simulator.runFullBattle(ROUND_CAP)
	_require(outcome != -1, "the default hex battle did not finish")
