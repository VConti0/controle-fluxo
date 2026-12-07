--!strict
-- Nomes combinados entre a Equipe 1 (pista) e a Equipe 2 (sistemas).
-- A descrição completa está em docs/CONTRATO.md; qualquer mudança aqui muda lá.

local MapContract = {}

-- Etiquetas (CollectionService)
MapContract.Tags = table.freeze({
	StartPad = "StartPad",
	StartGate = "StartGate",
	Checkpoint = "Checkpoint",
	Finish = "Finish",
	Kill = "Kill",
	Obstacle = "Obstacle",
})

-- Atributos no modelo do mapa
MapContract.MapAttributes = table.freeze({
	DisplayName = "DisplayName",
	Order = "Order",
	TimeLimit = "TimeLimit",
	Difficulty = "Difficulty",
	Gravity = "Gravity",
	KillY = "KillY",
})

-- Atributos nas peças
MapContract.PartAttributes = table.freeze({
	CheckpointIndex = "Index",
	ObstacleType = "Type",
})

-- Pastas dentro do modelo do mapa
MapContract.Folders = table.freeze({
	Geometry = "Geometry",
	Checkpoints = "Checkpoints",
	Obstacles = "Obstacles",
	KillZones = "KillZones",
})

-- Espaço mínimo para 50 jogadores (em studs)
MapContract.MIN_START_PAD_SIZE = Vector2.new(40, 24)
MapContract.MIN_CHECKPOINT_DEPTH = 8
MapContract.MIN_TRACK_WIDTH = 24

return table.freeze(MapContract)
