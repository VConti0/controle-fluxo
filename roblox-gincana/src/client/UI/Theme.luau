--!strict
-- Aparência comum da tela e pequenas fábricas de objetos de interface.
-- Toda a interface é criada por código; nada vem do Studio.

local Theme = {}

Theme.FONT = Enum.Font.GothamBold
Theme.MIN_TEXT = 14 -- nenhum texto da tela fica menor que isto (legível no celular)
Theme.PANEL_COLOR = Color3.fromRGB(18, 20, 26)
Theme.PANEL_TRANSPARENCY = 0.3
Theme.TEXT = Color3.fromRGB(255, 255, 255)
Theme.MUTED = Color3.fromRGB(190, 195, 205)
Theme.GOLD = Color3.fromRGB(255, 220, 90) -- a linha do próprio jogador
Theme.RED = Color3.fromRGB(255, 95, 95)
Theme.GREEN = Color3.fromRGB(70, 175, 95)
Theme.DANGER = Color3.fromRGB(190, 70, 70)
Theme.BUTTON_HEIGHT = 44 -- altura mínima de toque

-- Uma parte da tela: o Hud chama update a cada quadro (um único RenderStepped).
export type Part = {
	update: (now: number) -> (),
}

-- O que cada parte enxerga do jogo, sem ler o servidor direto. Leituras tolerantes: atributo
-- que ainda não replicou devolve o valor padrão em vez de nil.
export type Context = {
	player: Player,
	phase: () -> string,
	serverNow: () -> number,
	roundNumber: (name: string, default: number) -> number,
	roundString: (name: string, default: string) -> string,
	meNumber: (name: string, default: number) -> number,
	meBool: (name: string, default: boolean) -> boolean,
	meString: (name: string, default: string) -> string,
	-- Painéis abertos; o botão da fila some atrás do resultado. voteHeight é a altura (em pixels)
	-- que o painel de votação ocupa logo abaixo da barra do topo (0 = escondido): os cartões de
	-- convite e avisos de dupla descem por baixo dele. partnerLine é verdadeiro enquanto a linha do
	-- parceiro está na tela (as linhas de prazo e aviso da corrida descem 30 pixels).
	flags: { resultsOpen: boolean, scoreboardOpen: boolean, voteHeight: number, partnerLine: boolean },
}

export type Column = {
	position: UDim2,
	size: UDim2,
	align: Enum.TextXAlignment,
}

function Theme.corner(parent: Instance, radius: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 8)
	corner.Parent = parent
end

function Theme.limit(parent: Instance, minSize: Vector2?, maxSize: Vector2?)
	local constraint = Instance.new("UISizeConstraint")
	if minSize then
		constraint.MinSize = minSize
	end
	if maxSize then
		constraint.MaxSize = maxSize
	end
	constraint.Parent = parent
end

-- Painel escuro semitransparente com cantos redondos.
function Theme.panel(parent: Instance, name: string): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = Theme.PANEL_COLOR
	frame.BackgroundTransparency = Theme.PANEL_TRANSPARENCY
	frame.BorderSizePixel = 0
	frame.Parent = parent
	Theme.corner(frame, 10)
	return frame
end

-- Texto que se ajusta ao tamanho da caixa, mas nunca abaixo de MIN_TEXT.
function Theme.label(parent: Instance, name: string, maxTextSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = Theme.FONT
	label.TextColor3 = Theme.TEXT
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = ""
	label.Parent = parent
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MinTextSize = Theme.MIN_TEXT
	constraint.MaxTextSize = maxTextSize
	constraint.Parent = label
	return label
end

function Theme.button(parent: Instance, name: string, text: string, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.Font = Theme.FONT
	button.TextColor3 = Theme.TEXT
	button.TextScaled = true
	button.TextWrapped = true
	button.Text = text
	button.AutoButtonColor = true
	button.Parent = parent
	Theme.corner(button, 8)
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MinTextSize = Theme.MIN_TEXT
	constraint.MaxTextSize = 22
	constraint.Parent = button
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.Parent = button
	return button
end

-- Só escreve se mudou: evita refazer o layout do texto a cada quadro.
function Theme.setText(label: TextLabel | TextButton, text: string)
	if label.Text ~= text then
		(label :: any).Text = text
	end
end

function Theme.setColor(label: TextLabel, color: Color3)
	if label.TextColor3 ~= color then
		label.TextColor3 = color
	end
end

function Theme.setVisible(gui: GuiObject, visible: boolean)
	if gui.Visible ~= visible then
		gui.Visible = visible
	end
end

-- Linha de tabela de altura fixa (placar e resultado): um TextLabel por coluna.
function Theme.row(parent: Instance, height: number, columns: { Column }): (Frame, { TextLabel })
	local frame = Instance.new("Frame")
	frame.Name = "Row"
	frame.BackgroundColor3 = Theme.PANEL_COLOR
	frame.BackgroundTransparency = 0.5
	frame.BorderSizePixel = 0
	frame.Size = UDim2.new(1, 0, 0, height)
	frame.Parent = parent
	Theme.corner(frame, 6)
	local cells: { TextLabel } = {}
	for index, column in columns do
		local cell = Instance.new("TextLabel")
		cell.Name = "Cell" .. index
		cell.BackgroundTransparency = 1
		cell.Font = Theme.FONT
		cell.TextSize = 16
		cell.TextColor3 = Theme.TEXT
		cell.TextXAlignment = column.align
		cell.TextTruncate = Enum.TextTruncate.AtEnd
		cell.Text = ""
		cell.Position = column.position
		cell.Size = column.size
		cell.Parent = frame
		cells[index] = cell
	end
	return frame, cells
end

-- Lista rolável com layout vertical e canvas automático (50 linhas é leve).
function Theme.scrollList(parent: Instance, name: string): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = scroll
	return scroll
end

return Theme
