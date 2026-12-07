-- Lista explícita do que o simulador implementa por conta própria (o resto vem do @lune/roblox, que
-- só tem a árvore, propriedades, atributos, etiquetas e alguns métodos de navegação).
-- Qualquer membro fora desta lista e fora do Lune dá erro "não implementado no simulador: Classe.Membro".
-- Propriedades daqui são conferidas contra o banco de reflexão do Lune na partida do simulador
-- (nome inexistente no Roblox = erro). Métodos e eventos não têm banco: cada um foi conferido à mão
-- na documentação do Roblox (create.roblox.com/docs/reference/engine).

return {
	Instance = {
		WaitForChild = "method",
		SetAttribute = "method", -- interceptado para disparar os sinais de atributo
		AddTag = "method",
		RemoveTag = "method",
		Destroy = "method",
		ClearAllChildren = "method",
		GetAttributeChangedSignal = "method",
		GetPropertyChangedSignal = "method",
		AttributeChanged = "event",
		ChildAdded = "event",
		ChildRemoved = "event",
		DescendantAdded = "event",
		DescendantRemoving = "event",
		AncestryChanged = "event",
		Destroying = "event",
	},
	DataModel = {
		BindToClose = "method",
	},
	-- DataStore em memória (ver World:_dataStoreGet/_dataStoreUpdate): serializa como o real, sem limites de taxa.
	DataStoreService = {
		GetDataStore = "method",
		GetRequestBudgetForRequestType = "method",
	},
	GlobalDataStore = {
		GetAsync = "method",
		UpdateAsync = "method",
	},
	PVInstance = {
		PivotTo = "method",
		GetPivot = "method",
	},
	BasePart = {
		Position = "prop",
		AssemblyLinearVelocity = "prop",
		AssemblyAngularVelocity = "prop",
		AssemblyMass = "prop",
		SetNetworkOwner = "method",
		GetNetworkOwner = "method",
		Touched = "event",
		TouchEnded = "event",
	},
	Attachment = {
		Position = "prop",
		WorldPosition = "prop",
		WorldCFrame = "prop",
	},
	Humanoid = {
		Health = "prop",
		RootPart = "prop",
		MoveDirection = "prop",
		ChangeState = "method",
		GetState = "method",
		Died = "event",
	},
	Player = {
		CharacterAdded = "event",
		CharacterRemoving = "event",
		LoadCharacter = "method",
	},
	Players = {
		LocalPlayer = "prop",
		GetPlayers = "method",
		GetPlayerByUserId = "method",
		GetPlayerFromCharacter = "method",
		PlayerAdded = "event",
		PlayerRemoving = "event",
	},
	Workspace = {
		GetServerTimeNow = "method",
		Raycast = "method",
		GetPartBoundsInRadius = "method",
		CurrentCamera = "prop",
	},
	Camera = {
		CameraSubject = "prop",
		CameraType = "prop",
	},
	RunService = {
		IsServer = "method",
		IsClient = "method",
		IsStudio = "method",
		Heartbeat = "event",
		RenderStepped = "event",
		Stepped = "event",
		PreSimulation = "event",
		PostSimulation = "event",
	},
	CollectionService = {
		GetTagged = "method",
		HasTag = "method",
		AddTag = "method",
		RemoveTag = "method",
		GetInstanceAddedSignal = "method",
		GetInstanceRemovedSignal = "method",
	},
	PhysicsService = {
		RegisterCollisionGroup = "method",
		CollisionGroupSetCollidable = "method",
		CollisionGroupsAreCollidable = "method",
		IsCollisionGroupRegistered = "method",
	},
	StarterGui = {
		SetCore = "method",
		GetCore = "method",
	},
	RemoteEvent = {
		FireServer = "method",
		FireClient = "method",
		FireAllClients = "method",
		OnServerEvent = "event",
		OnClientEvent = "event",
	},
	BindableEvent = {
		Fire = "method",
		Event = "event",
	},
	GuiButton = {
		Activated = "event",
		MouseButton1Click = "event",
	},
	GuiBase2d = {
		AbsoluteSize = "prop",
		AbsolutePosition = "prop",
	},
	ScrollingFrame = {
		AbsoluteCanvasSize = "prop",
	},
}
