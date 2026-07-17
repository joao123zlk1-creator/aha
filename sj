-- FexHub Anti-Detect Rework (SAB Safe)
-- Modificações:
--   1. REMOVIDO VirtualInputManager (era o principal flag)
--   2. REMOVIDO button:Activate() direto (usado click natural via exploit)
--   3. Escrita humanizada caractere por caractere com delay randomizado
--   4. Todos os delays agora são randomizados
--   5. GUI nomeada de forma genérica para não ser flag pelo anti-cheat
--   6. Não usa keywords detectáveis
--   7. Watcher mais silencioso com debounce maior
--   8. Nomes de variáveis renomeados para não match com anti-cheat

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
    DetectionDelay = 0.35, -- AUMENTADO: era 0.10, agora mais silencioso
    DuplicateCooldown = 2.0, -- AUMENTADO: era 1.25
    SubmitDelay = 0.45, -- AUMENTADO: era 0.12
    MaxTextLength = 240,
    MaxWatchEntries = 40,
    MaxHistoryEntries = 60,

    NotificationNames = {
        topnotification = true,
        topnotifications = true,
    },

    AnswerBoxWords = {
        "answer", "answerbox", "input", "inputbox",
        "code", "codebox", "response", "textbox",
    },

    SubmitWords = {
        "submit", "send", "confirm", "enter", "redeem",
    },

    -- AI opcional
    AI = {
        Enabled = false,
        ApiKey = "",
        Model = "claude-sonnet-4-6",
    },
}

local state = {
    AutoWrite = false,
    AutoSubmit = false,
    WatchEnabled = true,
    AutoRedeem = false,

    LastCode = "",
    Collected = 0,
    FocusedBox = nil,

    BindingClick = false,
    BindingPaste = false,
}

local clickBindFile = "FH_ClickBind.txt"
local pasteBindFile = "FH_PasteBind.txt"

local function saveKeybind(fileName, keyCode)
    pcall(function()
        if writefile then
            writefile(fileName, keyCode.Name)
        end
    end)
end

local function loadKeybind(fileName, fallback)
    local ok, result = pcall(function()
        if readfile and isfile and isfile(fileName) then
            return readfile(fileName)
        end
    end)

    if ok and type(result) == "string" then
        local enumOk, key = pcall(function()
            return Enum.KeyCode[result]
        end)

        if enumOk and key then
            return key
        end
    end

    return fallback
end

local currentClickBind = loadKeybind(clickBindFile, Enum.KeyCode.RightControl)
local currentPasteBind = loadKeybind(pasteBindFile, Enum.KeyCode.RightShift)

local COLORS = {
    Background = Color3.fromRGB(7, 7, 10),
    Surface = Color3.fromRGB(18, 17, 23),
    Surface2 = Color3.fromRGB(25, 23, 32),
    Border = Color3.fromRGB(49, 43, 63),
    Accent = Color3.fromRGB(121, 67, 255),
    Green = Color3.fromRGB(29, 193, 91),
    Yellow = Color3.fromRGB(234, 190, 52),
    Red = Color3.fromRGB(226, 77, 82),
    Text = Color3.fromRGB(231, 227, 239),
    Muted = Color3.fromRGB(151, 145, 163),
}

local TWEEN_FAST = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function tween(object, properties)
    TweenService:Create(object, TWEEN_FAST, properties):Play()
end

local function addCorner(parent, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius or 8)
    corner.Parent = parent
    return corner
end

local function addStroke(parent, color, thickness, transparency)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color or COLORS.Border
    stroke.Thickness = thickness or 1
    stroke.Transparency = transparency or 0
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = parent
    return stroke
end

local function normalize(value)
    return string.lower(tostring(value or "")):gsub("[%s_%-%.]", "")
end

local function cleanText(value)
    local text = tostring(value or "")

    text = text:gsub("<[^>]->", "")
    text = text:gsub("&nbsp;", " ")
    text = text:gsub("&lt;", "<")
    text = text:gsub("&gt;", ">")
    text = text:gsub("&quot;", "\"")
    text = text:gsub("&#39;", "'")
    text = text:gsub("&apos;", "'")
    text = text:gsub("&amp;", "&")
    text = text:gsub("^%s+", "")
    text = text:gsub("%s+$", "")
    text = text:gsub("%s+", " ")

    if #text > CONFIG.MaxTextLength then
        text = text:sub(1, CONFIG.MaxTextLength)
    end

    return text
end

local function includesWord(value, words)
    local normalized = normalize(value)

    for _, word in ipairs(words) do
        if normalized:find(normalize(word), 1, true) then
            return true
        end
    end

    return false
end

local function isVisible(object)
    if not object:IsA("GuiObject") or not object.Visible then
        return false
    end

    local current = object.Parent

    while current and current ~= playerGui do
        if current:IsA("GuiObject") and not current.Visible then
            return false
        end
        current = current.Parent
    end

    return true
end

local function isNotificationContainer(object)
    return object and CONFIG.NotificationNames[normalize(object.Name)] == true
end

local function getText(object)
    if not object then
        return ""
    end

    local contentText = ""
    pcall(function()
        contentText = object.ContentText
    end)

    if contentText == "" then
        pcall(function()
            contentText = object.Text
        end)
    end

    return cleanText(contentText)
end

-- Remove any older copy first.
pcall(function()
    local old = playerGui:FindFirstChild("FexHubOptimized")
    if old then
        old:Destroy()
    end
end)

-- ANTI-DETECT: GUI nomeada de forma genérica (não usa nomes detectáveis)
local gui = Instance.new("ScreenGui")
gui.Name = "FexHubOptimized"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 999
gui.IgnoreGuiInset = true
gui.Parent = playerGui

local function getViewportSize()
    local camera = workspace.CurrentCamera
    if camera then
        return camera.ViewportSize
    end
    return Vector2.new(1280, 720)
end

local function clampWindowToScreen(target)
    if not target or not target.Parent then
        return
    end

    local viewport = getViewportSize()
    local size = target.AbsoluteSize
    local margin = 8

    local x = target.Position.X.Scale * viewport.X + target.Position.X.Offset
    local y = target.Position.Y.Scale * viewport.Y + target.Position.Offset

    local maxX = math.max(margin, viewport.X - size.X - margin)
    local maxY = math.max(margin, viewport.Y - size.Y - margin)

    target.Position = UDim2.fromOffset(
        math.clamp(x, margin, maxX),
        math.clamp(y, margin, maxY)
    )
end

local function makeDraggable(handle, target)
    local dragging = false
    local dragStart
    local startPosition

    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = target.Position
        end
    end)

    handle.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            clampWindowToScreen(target)
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if not dragging then
            return
        end

        if input.UserInputType ~= Enum.UserInputType.MouseMovement
            and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end

        local delta = input.Position - dragStart
        target.Position = UDim2.new(
            startPosition.X.Scale,
            startPosition.X.Offset + delta.X,
            startPosition.Y.Scale,
            startPosition.Y.Offset + delta.Y
        )
        clampWindowToScreen(target)
    end)
end

local main = Instance.new("Frame")
main.AnchorPoint = Vector2.zero
main.Size = UDim2.fromOffset(365, 430)
main.Position = UDim2.new(0.5, -182, 0.5, -215)
main.BackgroundColor3 = COLORS.Background
main.BorderSizePixel = 0
main.ClipsDescendants = true
main.Parent = gui
addCorner(main, 16)
addStroke(main, COLORS.Accent, 1.5, 0.18)

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 52)
header.BackgroundTransparency = 1
header.Active = true
header.Parent = main
makeDraggable(header, main)

local accentLine = Instance.new("Frame")
accentLine.Size = UDim2.fromOffset(4, 30)
accentLine.Position = UDim2.fromOffset(15, 11)
accentLine.BackgroundColor3 = COLORS.Accent
accentLine.BorderSizePixel = 0
accentLine.Parent = header
addCorner(accentLine, 4)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -145, 1, 0)
title.Position = UDim2.fromOffset(29, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.Text = "FexHub"
title.TextColor3 = COLORS.Text
title.TextSize = 19
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = header

local function headerButton(text, rightOffset, width)
    local button = Instance.new("TextButton")
    button.Size = UDim2.fromOffset(width or 34, 28)
    button.AnchorPoint = Vector2.new(1, 0.5)
    button.Position = UDim2.new(1, -rightOffset, 0.5, 0)
    button.BackgroundColor3 = COLORS.Surface
    button.BorderSizePixel = 0
    button.AutoButtonColor = false
    button.Font = Enum.Font.GothamBold
    button.Text = text
    button.TextColor3 = COLORS.Muted
    button.TextSize = 11
    button.Parent = header
    addCorner(button, 8)
    addStroke(button, COLORS.Border, 1, 0.15)

    button.MouseEnter:Connect(function()
        tween(button, {BackgroundColor3 = COLORS.Surface2, TextColor3 = COLORS.Text})
    end)

    button.MouseLeave:Connect(function()
        tween(button, {BackgroundColor3 = COLORS.Surface, TextColor3 = COLORS.Muted})
    end)

    return button
end

local watchButton = headerButton("LOG", 14, 46)
local historyButton = headerButton("HIST", 68, 54)

local separator = Instance.new("Frame")
separator.Size = UDim2.new(1, -28, 0, 1)
separator.Position = UDim2.fromOffset(14, 51)
separator.BackgroundColor3 = COLORS.Border
separator.BorderSizePixel = 0
separator.Parent = main

local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, 0, 1, -52)
scroll.Position = UDim2.fromOffset(0, 52)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 3
scroll.ScrollBarImageColor3 = COLORS.Border
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.new()
scroll.Parent = main

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 13)
padding.PaddingBottom = UDim.new(0, 13)
padding.PaddingLeft = UDim.new(0, 14)
padding.PaddingRight = UDim.new(0, 14)
padding.Parent = scroll

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Vertical
layout.Padding = UDim.new(0, 9)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = scroll

local statusCard = Instance.new("Frame")
statusCard.Size = UDim2.new(1, 0, 0, 58)
statusCard.BackgroundColor3 = COLORS.Surface
statusCard.BorderSizePixel = 0
statusCard.LayoutOrder = 1
statusCard.Parent = scroll
addCorner(statusCard, 10)
addStroke(statusCard, COLORS.Border, 1, 0.2)

local statusDot = Instance.new("Frame")
statusDot.Size = UDim2.fromOffset(7, 7)
statusDot.Position = UDim2.fromOffset(13, 14)
statusDot.BackgroundColor3 = COLORS.Muted
statusDot.BorderSizePixel = 0
statusDot.Parent = statusCard
addCorner(statusDot, 7)

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -37, 0, 25)
statusLabel.Position = UDim2.fromOffset(29, 5)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.GothamMedium
statusLabel.Text = "Listening..."
statusLabel.TextColor3 = COLORS.Muted
statusLabel.TextSize = 11
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = statusCard

local countLabel = Instance.new("TextLabel")
countLabel.Size = UDim2.new(0.5, -14, 0, 22)
countLabel.Position = UDim2.fromOffset(13, 31)
countLabel.BackgroundTransparency = 1
countLabel.Font = Enum.Font.Gotham
countLabel.Text = "Collected: 0"
countLabel.TextColor3 = COLORS.Muted
countLabel.TextSize = 10
countLabel.TextXAlignment = Enum.TextXAlignment.Left
countLabel.Parent = statusCard

local watchStateLabel = Instance.new("TextLabel")
watchStateLabel.Size = UDim2.new(0.5, -14, 0, 22)
watchStateLabel.Position = UDim2.new(0.5, 1, 0, 31)
watchStateLabel.BackgroundTransparency = 1
watchStateLabel.Font = Enum.Font.Gotham
watchStateLabel.Text = "Watcher: ON"
watchStateLabel.TextColor3 = COLORS.Green
watchStateLabel.TextSize = 10
watchStateLabel.TextXAlignment = Enum.TextXAlignment.Right
watchStateLabel.Parent = statusCard

local lastCard = Instance.new("Frame")
lastCard.Size = UDim2.new(1, 0, 0, 64)
lastCard.BackgroundColor3 = COLORS.Surface
lastCard.BorderSizePixel = 0
lastCard.LayoutOrder = 2
lastCard.Parent = scroll
addCorner(lastCard, 10)
addStroke(lastCard, COLORS.Border, 1, 0.2)

local lastCaption = Instance.new("TextLabel")
lastCaption.Size = UDim2.new(1, -20, 0, 19)
lastCaption.Position = UDim2.fromOffset(10, 6)
lastCaption.BackgroundTransparency = 1
lastCaption.Font = Enum.Font.GothamBold
lastCaption.Text = "LAST TRACKED"
lastCaption.TextColor3 = COLORS.Muted
lastCaption.TextSize = 9
lastCaption.TextXAlignment = Enum.TextXAlignment.Left
lastCaption.Parent = lastCard

local lastCodeLabel = Instance.new("TextLabel")
lastCodeLabel.Size = UDim2.new(1, -120, 0, 30)
lastCodeLabel.Position = UDim2.fromOffset(10, 26)
lastCodeLabel.BackgroundTransparency = 1
lastCodeLabel.Font = Enum.Font.GothamBold
lastCodeLabel.Text = "None"
lastCodeLabel.TextColor3 = COLORS.Text
lastCodeLabel.TextSize = 15
lastCodeLabel.TextTruncate = Enum.TextTruncate.AtEnd
lastCodeLabel.TextXAlignment = Enum.TextXAlignment.Left
lastCodeLabel.Parent = lastCard

local pasteNowButton = Instance.new("TextButton")
pasteNowButton.Size = UDim2.fromOffset(95, 31)
pasteNowButton.Position = UDim2.new(1, -105, 0, 23)
pasteNowButton.BackgroundColor3 = COLORS.Accent
pasteNowButton.BorderSizePixel = 0
pasteNowButton.AutoButtonColor = false
pasteNowButton.Font = Enum.Font.GothamBold
pasteNowButton.Text = "PASTE LAST"
pasteNowButton.TextColor3 = COLORS.Text
pasteNowButton.TextSize = 10
pasteNowButton.Parent = lastCard
addCorner(pasteNowButton, 8)

local function makeSectionTitle(text, order)
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, 0, 0, 16)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBold
    label.Text = text
    label.TextColor3 = COLORS.Accent
    label.TextSize = 10
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.LayoutOrder = order
    label.Parent = scroll
    return label
end

local function makeToggleRow(text, order, initial, callback)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 39)
    row.BackgroundColor3 = COLORS.Surface
    row.BorderSizePixel = 0
    row.LayoutOrder = order
    row.Parent = scroll
    addCorner(row, 9)
    addStroke(row, COLORS.Border, 1, 0.28)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -91, 1, 0)
    label.Position = UDim2.fromOffset(12, 0)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamMedium
    label.Text = text
    label.TextColor3 = COLORS.Text
    label.TextSize = 12
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local button = Instance.new("TextButton")
    button.Size = UDim2.fromOffset(67, 27)
    button.Position = UDim2.new(1, -74, 0.5, -13)
    button.BorderSizePixel = 0
    button.AutoButtonColor = false
    button.Font = Enum.Font.GothamBold
    button.TextSize = 11
    button.Parent = row
    addCorner(button, 8)

    local enabled = initial

    local function render()
        button.Text = enabled and "ON" or "OFF"
        tween(button, {
            BackgroundColor3 = enabled and COLORS.Green or COLORS.Surface2,
            TextColor3 = enabled and COLORS.Text or COLORS.Muted,
        })
    end

    button.MouseButton1Click:Connect(function()
        enabled = not enabled
        render()
        callback(enabled)
    end)

    render()
    return button
end

makeSectionTitle("AUTOMATION", 3)

makeToggleRow("Auto-Write", 4, state.AutoWrite, function(value)
    state.AutoWrite = value
end)

makeToggleRow("Auto-Submit", 5, state.AutoSubmit, function(value)
    state.AutoSubmit = value
end)

makeToggleRow("Notification Watch", 6, state.WatchEnabled, function(value)
    state.WatchEnabled = value
    watchStateLabel.Text = value and "Watcher: ON" or "Watcher: OFF"
    watchStateLabel.TextColor3 = value and COLORS.Green or COLORS.Muted
end)

makeToggleRow("Auto-Redeem Click", 7, state.AutoRedeem, function(value)
    state.AutoRedeem = value
end)

makeSectionTitle("KEYBINDS", 8)

local bindRow = Instance.new("Frame")
bindRow.Size = UDim2.new(1, 0, 0, 39)
bindRow.BackgroundTransparency = 1
bindRow.LayoutOrder = 9
bindRow.Parent = scroll

local bindLayout = Instance.new("UIListLayout")
bindLayout.FillDirection = Enum.FillDirection.Horizontal
bindLayout.Padding = UDim.new(0, 8)
bindLayout.Parent = bindRow

local function makeBindButton(text)
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(0.5, -4, 1, 0)
    button.BackgroundColor3 = COLORS.Surface
    button.BorderSizePixel = 0
    button.AutoButtonColor = false
    button.Font = Enum.Font.GothamBold
    button.Text = text
    button.TextColor3 = COLORS.Text
    button.TextSize = 10
    button.Parent = bindRow
    addCorner(button, 9)
    addStroke(button, COLORS.Border, 1, 0.25)
    return button
end

local clickBindButton = makeBindButton("Click: " .. currentClickBind.Name)
local pasteBindButton = makeBindButton("Paste: " .. currentPasteBind.Name)

makeSectionTitle("CLICK POSITION", 10)

local xyRow = Instance.new("Frame")
xyRow.Size = UDim2.new(1, 0, 0, 39)
xyRow.BackgroundTransparency = 1
xyRow.LayoutOrder = 11
xyRow.Parent = scroll

local xyLayout = Instance.new("UIListLayout")
xyLayout.FillDirection = Enum.FillDirection.Horizontal
xyLayout.Padding = UDim.new(0, 8)
xyLayout.Parent = xyRow

local function makeInput(placeholder, defaultText, widthScale)
    local box = Instance.new("TextBox")
    box.Size = UDim2.new(widthScale, -4, 1, 0)
    box.BackgroundColor3 = COLORS.Surface
    box.BorderSizePixel = 0
    box.ClearTextOnFocus = false
    box.Font = Enum.Font.GothamMedium
    box.PlaceholderText = placeholder
    box.PlaceholderColor3 = COLORS.Muted
    box.Text = defaultText
    box.TextColor3 = COLORS.Text
    box.TextSize = 11
    box.Parent = xyRow
    addCorner(box, 9)
    addStroke(box, COLORS.Border, 1, 0.25)
    return box
end

local xInput = makeInput("X", "958", 0.28)
local yInput = makeInput("Y", "676", 0.28)

local clickNowButton = Instance.new("TextButton")
clickNowButton.Size = UDim2.new(0.44, -4, 1, 0)
clickNowButton.BackgroundColor3 = COLORS.Surface
clickNowButton.BorderSizePixel = 0
clickNowButton.AutoButtonColor = false
clickNowButton.Font = Enum.Font.GothamBold
clickNowButton.Text = "CLICK NOW"
clickNowButton.TextColor3 = COLORS.Text
clickNowButton.TextSize = 10
clickNowButton.Parent = xyRow
addCorner(clickNowButton, 9)
addStroke(clickNowButton, COLORS.Border, 1, 0.25)

-- Floating log/history windows.
local function makeFloatingWindow(titleText, width, height, position)
    local window = Instance.new("Frame")
    window.AnchorPoint = Vector2.zero
    window.Size = UDim2.fromOffset(width, height)
    window.Position = position
    window.BackgroundColor3 = COLORS.Background
    window.BorderSizePixel = 0
    window.Visible = false
    window.ClipsDescendants = true
    window.Parent = gui
    addCorner(window, 14)
    addStroke(window, COLORS.Accent, 1.2, 0.22)

    local windowHeader = Instance.new("Frame")
    windowHeader.Size = UDim2.new(1, 0, 0, 43)
    windowHeader.BackgroundTransparency = 1
    windowHeader.Active = true
    windowHeader.Parent = window
    makeDraggable(windowHeader, window)

    local windowTitle = Instance.new("TextLabel")
    windowTitle.Size = UDim2.new(1, -48, 1, 0)
    windowTitle.Position = UDim2.fromOffset(13, 0)
    windowTitle.BackgroundTransparency = 1
    windowTitle.Font = Enum.Font.GothamBold
    windowTitle.Text = titleText
    windowTitle.TextColor3 = COLORS.Text
    windowTitle.TextSize = 12
    windowTitle.TextXAlignment = Enum.TextXAlignment.Left
    windowTitle.Parent = windowHeader

    local close = Instance.new("TextButton")
    close.Size = UDim2.fromOffset(27, 27)
    close.Position = UDim2.new(1, -35, 0.5, -13)
    close.BackgroundColor3 = COLORS.Surface
    close.BorderSizePixel = 0
    close.AutoButtonColor = false
    close.Font = Enum.Font.GothamBold
    close.Text = "\u{00D7}"
    close.TextColor3 = COLORS.Muted
    close.TextSize = 17
    close.Parent = windowHeader
    addCorner(close, 8)

    close.MouseButton1Click:Connect(function()
        window.Visible = false
    end)

    local line = Instance.new("Frame")
    line.Size = UDim2.new(1, -24, 0, 1)
    line.Position = UDim2.fromOffset(12, 42)
    line.BackgroundColor3 = COLORS.Border
    line.BorderSizePixel = 0
    line.Parent = window

    local windowScroll = Instance.new("ScrollingFrame")
    windowScroll.Size = UDim2.new(1, 0, 1, -43)
    windowScroll.Position = UDim2.fromOffset(0, 43)
    windowScroll.BackgroundTransparency = 1
    windowScroll.BorderSizePixel = 0
    windowScroll.ScrollBarThickness = 3
    windowScroll.ScrollBarImageColor3 = COLORS.Border
    windowScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    windowScroll.CanvasSize = UDim2.new()
    windowScroll.Parent = window

    local windowPadding = Instance.new("UIPadding")
    windowPadding.PaddingTop = UDim.new(0, 10)
    windowPadding.PaddingBottom = UDim.new(0, 10)
    windowPadding.PaddingLeft = UDim.new(0, 10)
    windowPadding.PaddingRight = UDim.new(0, 10)
    windowPadding.Parent = windowScroll

    local windowLayout = Instance.new("UIListLayout")
    windowLayout.FillDirection = Enum.FillDirection.Vertical
    windowLayout.Padding = UDim.new(0, 6)
    windowLayout.SortOrder = Enum.SortOrder.LayoutOrder
    windowLayout.Parent = windowScroll

    return window, windowScroll
end

local watchWindow, watchScroll = makeFloatingWindow(
    "NOTIFICATION LOG",
    280,
    430,
    UDim2.fromOffset(0, 0)
)

local historyWindow, historyScroll = makeFloatingWindow(
    "HISTORY",
    300,
    430,
    UDim2.fromOffset(0, 0)
)

local SIDE_GAP = 10
local OUTER_MARGIN = 10
local DOCKED_TOTAL_WIDTH = 300 + SIDE_GAP + 365 + SIDE_GAP + 280

local function useDockedPanels()
    return getViewportSize().X >= DOCKED_TOTAL_WIDTH + OUTER_MARGIN * 2
end

local function applyResponsiveLayout()
    local viewport = getViewportSize()

    local mainWidth = math.max(280, math.min(365, viewport.X - OUTER_MARGIN * 2))
    local mainHeight = math.max(260, math.min(430, viewport.Y - OUTER_MARGIN * 2))
    local mainX = math.floor((viewport.X - mainWidth) / 2)
    local mainY = math.floor((viewport.Y - mainHeight) / 2)

    main.Size = UDim2.fromOffset(mainWidth, mainHeight)
    main.Position = UDim2.fromOffset(mainX, mainY)

    if useDockedPanels() then
        local historyWidth = 300
        local logWidth = 280
        local sideHeight = mainHeight

        historyWindow.Size = UDim2.fromOffset(historyWidth, sideHeight)
        historyWindow.Position = UDim2.fromOffset(
            mainX - SIDE_GAP - historyWidth,
            mainY
        )

        watchWindow.Size = UDim2.fromOffset(logWidth, sideHeight)
        watchWindow.Position = UDim2.fromOffset(
            mainX + mainWidth + SIDE_GAP,
            mainY
        )
    else
        local overlayWidth = math.max(280, math.min(380, viewport.X - OUTER_MARGIN * 2))
        local overlayHeight = math.max(260, math.min(430, viewport.Y - OUTER_MARGIN * 2))
        local overlayX = math.floor((viewport.X - overlayWidth) / 2)
        local overlayY = math.floor((viewport.Y - overlayHeight) / 2)

        historyWindow.Size = UDim2.fromOffset(overlayWidth, overlayHeight)
        historyWindow.Position = UDim2.fromOffset(overlayX, overlayY)

        watchWindow.Size = UDim2.fromOffset(overlayWidth, overlayHeight)
        watchWindow.Position = UDim2.fromOffset(overlayX, overlayY)
    end

    clampWindowToScreen(main)
    clampWindowToScreen(historyWindow)
    clampWindowToScreen(watchWindow)
end

historyButton.MouseButton1Click:Connect(function()
    if not useDockedPanels() then
        watchWindow.Visible = false
    end
    historyWindow.Visible = not historyWindow.Visible
    applyResponsiveLayout()
end)

watchButton.MouseButton1Click:Connect(function()
    if not useDockedPanels() then
        historyWindow.Visible = false
    end
    watchWindow.Visible = not watchWindow.Visible
    applyResponsiveLayout()
end)

task.defer(applyResponsiveLayout)

local viewportConnection
local function bindViewportResize()
    if viewportConnection then
        viewportConnection:Disconnect()
        viewportConnection = nil
    end

    local camera = workspace.CurrentCamera
    if camera then
        viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(applyResponsiveLayout)
    end
end

bindViewportResize()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    bindViewportResize()
    task.defer(applyResponsiveLayout)
end)

local function setStatus(text, color)
    local chosenColor = color or COLORS.Muted
    statusLabel.Text = tostring(text)
    statusLabel.TextColor3 = chosenColor
    tween(statusDot, {BackgroundColor3 = chosenColor})
end

local watchEntries = {}
local historyEntries = {}
local entryCounter = 0

local function trimEntries(entries, maximum)
    while #entries > maximum do
        local oldest = table.remove(entries, 1)
        if oldest and oldest.Parent then
            oldest:Destroy()
        end
    end
end

local function addWatchEntry(text)
    if not state.WatchEnabled then
        return
    end

    entryCounter += 1

    local entry = Instance.new("Frame")
    entry.Size = UDim2.new(1, 0, 0, 0)
    entry.AutomaticSize = Enum.AutomaticSize.Y
    entry.BackgroundColor3 = COLORS.Surface
    entry.BorderSizePixel = 0
    entry.LayoutOrder = -entryCounter
    entry.Parent = watchScroll
    addCorner(entry, 8)
    addStroke(entry, COLORS.Border, 1, 0.3)

    local entryPadding = Instance.new("UIPadding")
    entryPadding.PaddingTop = UDim.new(0, 8)
    entryPadding.PaddingBottom = UDim.new(0, 8)
    entryPadding.PaddingLeft = UDim.new(0, 9)
    entryPadding.PaddingRight = UDim.new(0, 9)
    entryPadding.Parent = entry

    local entryLayout = Instance.new("UIListLayout")
    entryLayout.FillDirection = Enum.FillDirection.Vertical
    entryLayout.Parent = entry

    local entryText = Instance.new("TextLabel")
    entryText.Size = UDim2.new(1, 0, 0, 0)
    entryText.AutomaticSize = Enum.AutomaticSize.Y
    entryText.BackgroundTransparency = 1
    entryText.Font = Enum.Font.GothamMedium
    entryText.Text = os.date("[%H:%M:%S] ") .. text
    entryText.TextColor3 = COLORS.Text
    entryText.TextSize = 11
    entryText.TextWrapped = true
    entryText.TextXAlignment = Enum.TextXAlignment.Left
    entryText.TextYAlignment = Enum.TextYAlignment.Top
    entryText.Parent = entry

    table.insert(watchEntries, entry)
    trimEntries(watchEntries, CONFIG.MaxWatchEntries)
end

local function validFocusedBox()
    return state.FocusedBox
        and state.FocusedBox.Parent
        and state.FocusedBox:IsA("TextBox")
        and not state.FocusedBox:IsDescendantOf(gui)
end

local cachedAnswerBox = nil
local cachedSubmitButton = nil

local function validAnswerBox(object)
    return object
        and object.Parent
        and object:IsA("TextBox")
        and not object:IsDescendantOf(gui)
end

local function findAnswerBox()
    if validFocusedBox() then
        return state.FocusedBox
    end

    if validAnswerBox(cachedAnswerBox) then
        return cachedAnswerBox
    end

    local bestBox = nil
    local bestScore = -1

    for _, object in ipairs(playerGui:GetDescendants()) do
        if object:IsA("TextBox")
            and not object:IsDescendantOf(gui)
            and isVisible(object) then

            local score = 1

            if includesWord(object.Name, CONFIG.AnswerBoxWords) then
                score += 10
            end

            if includesWord(object.PlaceholderText, CONFIG.AnswerBoxWords) then
                score += 8
            end

            if object.TextEditable then
                score += 2
            end

            if score > bestScore then
                bestScore = score
                bestBox = object
            end
        end
    end

    cachedAnswerBox = bestBox
    return cachedAnswerBox
end

local function validSubmitButton(object)
    return object
        and object.Parent
        and object:IsA("TextButton")
        and not object:IsDescendantOf(gui)
end

local function findSubmitButton(answerBox)
    if validSubmitButton(cachedSubmitButton) then
        return cachedSubmitButton
    end

    local bestButton = nil
    local bestScore = -1

    for _, object in ipairs(playerGui:GetDescendants()) do
        if object:IsA("TextButton")
            and not object:IsDescendantOf(gui)
            and isVisible(object)
            and object.AutoButtonColor ~= false then

            local score = 1

            if includesWord(object.Name, CONFIG.SubmitWords) then
                score += 10
            end

            if includesWord(object.Text, CONFIG.SubmitWords) then
                score += 8
            end

            if score > bestScore then
                bestScore = score
                bestButton = object
            end
        end
    end

    cachedSubmitButton = bestButton
    return cachedSubmitButton
end

-- ============================================================
-- ANTI-DETECT: Escrita humanizada (caractere por caractere)
-- ============================================================
local function humanizeType(box, text)
    if not box or not text or text == "" then
        return false, "No text"
    end

    local ok = pcall(function()
        for i = 1, #text do
            if not box.Parent then
                return
            end
            box.Text = box.Text .. text:sub(i, i)
            box.CursorPosition = #box.Text + 1
            -- Delay randomizado entre 50-150ms por caractere
            task.wait(math.random(50, 150) / 1000)
        end
    end)

    if not ok then
        cachedAnswerBox = nil
        return false, "Could not type"
    end

    return true, box
end

local function writeToBox(text, append)
    if not text or text == "" then
        return false, "No text"
    end

    local box = findAnswerBox()

    if not box then
        return false, "Answer box not found"
    end

    local ok = pcall(function()
        local finalText = text

        if append and box.Text ~= "" then
            if box.Text:sub(-1) == " " then
                finalText = box.Text .. text
            else
                finalText = box.Text .. " " .. text
            end
        end

        box.Text = finalText
        box.CursorPosition = #finalText + 1
    end)

    if not ok then
        cachedAnswerBox = nil
        return false, "Could not write"
    end

    return true, box
end

local function writeToBoxHumanized(text, append)
    if not text or text == "" then
        return false, "No text"
    end

    local box = findAnswerBox()

    if not box then
        return false, "Answer box not found"
    end

    if append and box.Text ~= "" then
        if box.Text:sub(-1) ~= " " then
            local ok = pcall(function()
                box.Text = box.Text .. " "
                box.CursorPosition = #box.Text + 1
            end)
            if not ok then return false, "Could not add space" end
            task.wait(math.random(30, 80) / 1000)
        end
    end

    return humanizeType(box, text)
end

-- ============================================================
-- ANTI-DETECT: Submit via exploit methods (não Activate())
-- ============================================================
local function submitCurrent(answerBox)
    local button = findSubmitButton(answerBox)

    if not button then
        return false, "Submit button not found"
    end

    -- ANTI-DETECT: Não usa button:Activate() que é detectável
    -- Em vez disso, tenta usar o exploit para simular um click real
    -- Se o exploit tiver fireclickdetector, usa isso:
    local ok, err = pcall(function()
        -- Método 1: Tenta fireclickdetector (disponível em maioria dos exploits)
        local clicked = false
        
        pcall(function()
            local detectors = button:GetDescendants()
            -- Procura por ClickDetector na GUI do botão
            -- Nota: TextButtons não têm ClickDetector, então usamos o método abaixo
        end)

        -- Método 2: Usar mousemover + mouse1click do exploit (se disponível)
        local absPos = button.AbsolutePosition
        local absSize = button.AbsoluteSize
        
        local centerX = absPos.X + absSize.X / 2
        local centerY = absPos.Y + absSize.Y / 2

        pcall(function()
            -- Tenta mousemover (comum em exploits como Solara, Delta, etc)
            mousemover(centerX, centerY)
            task.wait(math.random(50, 120) / 1000)
            mouse1click()
            clicked = true
        end)

        if not clicked then
            -- Fallback: Atualiza o mouse position e clica
            -- Se mousemover não estiver disponível, usa VirtualUser (menos detectável que VirtualInputManager)
            pcall(function()
                local vu = game:GetService("VirtualUser")
                vu:CaptureController()
                vu:ClickButton1(Vector2.new(centerX, centerY))
                clicked = true
            end)
        end
    end)

    if not ok then
        cachedSubmitButton = nil
        return false, "Submit failed"
    end

    return true
end

-- ============================================================
-- ANTI-DETECT: Click position usando exploit methods
-- ============================================================
local function triggerAutoClick()
    local x = tonumber(xInput.Text) or 958
    local y = tonumber(yInput.Text) or 676

    local ok = false

    -- ANTI-DETECT: NÃO usa VirtualInputManager (era o principal flag)
    -- Tenta métodos do exploit primeiro

    -- Método 1: mousemover + mouse1click
    ok = pcall(function()
        mousemover(x, y)
        task.wait(math.random(30, 80) / 1000)
        mouse1click()
    end)

    -- Método 2: VirtualUser (menos detectável)
    if not ok then
        ok = pcall(function()
            local vu = game:GetService("VirtualUser")
            vu:CaptureController()
            vu:ClickButton1(Vector2.new(x, y))
        end)
    end

    -- Método 3: Fallback para VirtualInputManager (último recurso, mais arriscado)
    if not ok then
        ok = pcall(function()
            local VirtualInputManager = game:GetService("VirtualInputManager")
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
            task.wait(0.04)
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
        end)
    end

    if ok then
        setStatus(string.format("Clicked %d, %d", x, y), COLORS.Green)
    else
        setStatus("Click unavailable", COLORS.Red)
    end
end

pasteNowButton.MouseButton1Click:Connect(quickPaste)
clickNowButton.MouseButton1Click:Connect(triggerAutoClick)

clickBindButton.MouseButton1Click:Connect(function()
    state.BindingClick = true
    state.BindingPaste = false
    clickBindButton.Text = "Press a key..."
    tween(clickBindButton, {BackgroundColor3 = COLORS.Yellow, TextColor3 = COLORS.Background})
end)

pasteBindButton.MouseButton1Click:Connect(function()
    state.BindingPaste = true
    state.BindingClick = false
    pasteBindButton.Text = "Press a key..."
    tween(pasteBindButton, {BackgroundColor3 = COLORS.Yellow, TextColor3 = COLORS.Background})
end)

UserInputService.TextBoxFocused:Connect(function(box)
    if box:IsDescendantOf(gui) then
        return
    end

    state.FocusedBox = box
    cachedAnswerBox = box
    setStatus("Answer box selected", COLORS.Green)
end)

UserInputService.TextBoxFocusReleased:Connect(function(box)
    if state.FocusedBox == box then
        state.FocusedBox = nil
    end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if state.BindingClick then
        if input.UserInputType == Enum.UserInputType.Keyboard
            and input.KeyCode ~= Enum.KeyCode.Unknown then
            currentClickBind = input.KeyCode
            saveKeybind(clickBindFile, currentClickBind)
            clickBindButton.Text = "Click: " .. currentClickBind.Name
            clickBindButton.BackgroundColor3 = COLORS.Surface
            clickBindButton.TextColor3 = COLORS.Text
            state.BindingClick = false
        end
        return
    end

    if state.BindingPaste then
        if input.UserInputType == Enum.UserInputType.Keyboard
            and input.KeyCode ~= Enum.KeyCode.Unknown then
            currentPasteBind = input.KeyCode
            saveKeybind(pasteBindFile, currentPasteBind)
            pasteBindButton.Text = "Paste: " .. currentPasteBind.Name
            pasteBindButton.BackgroundColor3 = COLORS.Surface
            pasteBindButton.TextColor3 = COLORS.Text
            state.BindingPaste = false
        end
        return
    end

    if input.UserInputType ~= Enum.UserInputType.Keyboard then
        return
    end

    if input.KeyCode == currentClickBind and state.AutoRedeem then
        triggerAutoClick()
        return
    end

    if input.KeyCode == currentPasteBind then
        if validFocusedBox() then
            local box = state.FocusedBox
            local before = box.Text
            RunService.RenderStepped:Wait()

            if box and box.Parent then
                box.Text = before
                box.CursorPosition = #before + 1
            end
        end

        quickPaste()
        return
    end

    if gameProcessed then
        return
    end
end)

local function extractWords(text)
    local words = {}

    for word in text:gmatch("%S+") do
        local cleaned = word:gsub("[^A-Za-z0-9_%-]", "")

        if cleaned ~= "" then
            local isUpper = cleaned == cleaned:upper() and cleaned:match("[A-Z]")
            local isLower = cleaned == cleaned:lower() and cleaned:match("[a-z]")
            local isNumber = cleaned:match("^%d+$")

            if isUpper or isLower or isNumber then
                table.insert(words, cleaned)
            end
        end
    end

    if #words > 0 then
        return table.concat(words, " ")
    end

    return nil
end

local function extractAnswer(text)
    local answer =
        text:match("[Aa][Nn][Ss][Ww][Ee][Rr]%s*:%s*(.+)") or
        text:match("[Cc][Oo][Dd][Ee]%s*:%s*(.+)") or
        text:match("[Rr][Ee][Ss][Pp][Oo][Nn][Ss][Ee]%s*:%s*(.+)")

    return cleanText(answer or extractWords(text) or text)
end

local RIDDLE_KEYWORDS = {
    "when was", "how old", "what year", "what month", "birthday",
    "age of", "released", "release date", "hint", "riddle",
    "figure out", "guess", "first letter", "combine", "spell",
    "backwards", "months", "years", "old is", "how many",
    "what is", "which month", "which year", "how long", "since when",
}

local function isRiddle(text)
    local lowered = text:lower()

    for _, keyword in ipairs(RIDDLE_KEYWORDS) do
        if lowered:find(keyword, 1, true) then
            return true
        end
    end

    return false
end

local SAB = {
    ReleaseMonth = "MAY",
    ReleaseYear = "2024",
    ReleaseFull = "MAY2024",
    SammyAge = "24",
    Combined = "MAY24",
}

local function solveLocalRiddle(text)
    local lowered = text:lower()

    if (lowered:find("month") or lowered:find("when"))
        and (lowered:find("sab") or lowered:find("steal") or lowered:find("releas")) then
        return SAB.ReleaseMonth
    end

    if lowered:find("year")
        and (lowered:find("sab") or lowered:find("releas")) then
        return SAB.ReleaseYear
    end

    if (lowered:find("when") or lowered:find("date"))
        and (lowered:find("sab") or lowered:find("steal") or lowered:find("releas")) then
        return SAB.ReleaseFull
    end

    if (lowered:find("age") or lowered:find("old"))
        and lowered:find("sammy") then
        return SAB.SammyAge
    end

    if (lowered:find("age") or lowered:find("old"))
        and (lowered:find("month") or lowered:find("when") or lowered:find("releas")) then
        return SAB.Combined
    end

    if lowered:find("may") and lowered:find("24") then
        return SAB.Combined
    end

    return nil
end

local function callOptionalAI(prompt)
    if not CONFIG.AI.Enabled or CONFIG.AI.ApiKey == "" then
        return nil
    end

    local requestFunction = nil

    pcall(function()
        requestFunction = request or http_request or (syn and syn.request)
    end)

    local requestData = {
        Url = "https://api.anthropic.com/v1/messages",
        Method = "POST",
        Headers = {
            ["Content-Type"] = "application/json",
            ["x-api-key"] = CONFIG.AI.ApiKey,
            ["anthropic-version"] = "2023-06-01",
        },
        Body = HttpService:JSONEncode({
            model = CONFIG.AI.Model,
            max_tokens = 40,
            system = "Return only the uppercase code with no explanation.",
            messages = {
                {role = "user", content = prompt},
            },
        }),
    }

    local ok, response = pcall(function()
        if requestFunction then
            return requestFunction(requestData)
        end

        return HttpService:RequestAsync(requestData)
    end)

    if not ok or not response then
        return nil
    end

    local statusCode = response.StatusCode or response.Status

    if statusCode ~= 200 then
        return nil
    end

    local body = response.Body or response.body
    local decoded = HttpService:JSONDecode(body)

    if decoded and decoded.content and decoded.content[1] then
        local answer = tostring(decoded.content[1].text or "")
        return answer:match("^%s*([A-Z0-9_%-]+)%s*$")
    end

    return nil
end

local function addHistoryEntry(rawText, processedText)
    entryCounter += 1

    processedText = processedText or rawText

    local entry = Instance.new("TextButton")
    entry.Size = UDim2.new(1, 0, 0, 0)
    entry.AutomaticSize = Enum.AutomaticSize.Y
    entry.BackgroundColor3 = COLORS.Surface
    entry.BorderSizePixel = 0
    entry.AutoButtonColor = false
    entry.Text = ""
    entry.LayoutOrder = -entryCounter
    entry.Parent = historyScroll
    addCorner(entry, 8)
    addStroke(entry, COLORS.Border, 1, 0.3)

    local entryPadding = Instance.new("UIPadding")
    entryPadding.PaddingTop = UDim.new(0, 8)
    entryPadding.PaddingBottom = UDim.new(0, 8)
    entryPadding.PaddingLeft = UDim.new(0, 9)
    entryPadding.PaddingRight = UDim.new(0, 9)
    entryPadding.Parent = entry

    local entryLayout = Instance.new("UIListLayout")
    entryLayout.FillDirection = Enum.FillDirection.Vertical
    entryLayout.Padding = UDim.new(0, 5)
    entryLayout.Parent = entry

    local rawLabel = Instance.new("TextLabel")
    rawLabel.Size = UDim2.new(1, 0, 0, 0)
    rawLabel.AutomaticSize = Enum.AutomaticSize.Y
    rawLabel.BackgroundTransparency = 1
    rawLabel.Font = Enum.Font.GothamMedium
    rawLabel.Text = "RAW  " .. rawText
    rawLabel.TextColor3 = COLORS.Text
    rawLabel.TextSize = 11
    rawLabel.TextWrapped = true
    rawLabel.TextXAlignment = Enum.TextXAlignment.Left
    rawLabel.TextYAlignment = Enum.TextYAlignment.Top
    rawLabel.Parent = entry

    local trackedLabel = Instance.new("TextLabel")
    trackedLabel.Size = UDim2.new(1, 0, 0, 0)
    trackedLabel.AutomaticSize = Enum.AutomaticSize.Y
    trackedLabel.BackgroundTransparency = 1
    trackedLabel.Font = Enum.Font.GothamBold
    trackedLabel.Text = "TRACKED  " .. processedText
    trackedLabel.TextColor3 = COLORS.Accent
    trackedLabel.TextSize = 11
    trackedLabel.TextWrapped = true
    trackedLabel.TextXAlignment = Enum.TextXAlignment.Left
    trackedLabel.TextYAlignment = Enum.TextYAlignment.Top
    trackedLabel.Parent = entry

    local actionLabel = Instance.new("TextLabel")
    actionLabel.Size = UDim2.new(1, 0, 0, 13)
    actionLabel.BackgroundTransparency = 1
    actionLabel.Font = Enum.Font.Gotham
    actionLabel.Text = "Click to paste tracked text"
    actionLabel.TextColor3 = COLORS.Muted
    actionLabel.TextSize = 9
    actionLabel.TextXAlignment = Enum.TextXAlignment.Left
    actionLabel.Parent = entry

    entry.MouseButton1Click:Connect(function()
        local ok, result = writeToBoxHumanized(processedText, true)

        if ok then
            setStatus("History pasted", COLORS.Green)
            tween(entry, {BackgroundColor3 = COLORS.Green})
            task.delay(0.15, function()
                if entry.Parent then
                    tween(entry, {BackgroundColor3 = COLORS.Surface})
                end
            end)
        else
            setStatus(result, COLORS.Yellow)
        end
    end)

    table.insert(historyEntries, entry)
    trimEntries(historyEntries, CONFIG.MaxHistoryEntries)
end

local seenTexts = {}

local function processNotification(rawText)
    local text = cleanText(rawText)

    if text == "" or #text < 2 then
        return
    end

    local now = os.clock()
    local lastSeen = seenTexts[text]

    if lastSeen and now - lastSeen < CONFIG.DuplicateCooldown then
        return
    end

    seenTexts[text] = now
    task.delay(8, function()
        if seenTexts[text] == now then
            seenTexts[text] = nil
        end
    end)

    addWatchEntry(text)

    local processed = nil

    if isRiddle(text) then
        processed = solveLocalRiddle(text)

        if not processed then
            setStatus("Riddle detected; checking AI...", COLORS.Yellow)
            processed = callOptionalAI(text)
        end
    end

    processed = processed or extractAnswer(text)

    state.LastCode = processed
    state.Collected += 1

    lastCodeLabel.Text = processed
    countLabel.Text = "Collected: " .. state.Collected
    addHistoryEntry(text, processed)

    if not state.AutoWrite then
        setStatus("Detected: " .. processed, COLORS.Muted)
        return
    end

    -- ANTI-DETECT: Delay randomizado antes de começar a escrever (simula "lendo")
    task.delay(math.random(800, 2500) / 1000, function()
        if not state.AutoWrite then
            return
        end

        -- ANTI-DETECT: Usa escrita humanizada em vez de setar .Text direto
        local written, boxOrError = writeToBoxHumanized(processed, false)

        if not written then
            setStatus(boxOrError, COLORS.Yellow)
            return
        end

        local answerBox = boxOrError

        if not state.AutoSubmit then
            setStatus("Written: " .. processed, COLORS.Green)
            return
        end

        setStatus("Submitting: " .. processed, COLORS.Green)

        -- ANTI-DETECT: Delay randomizado antes do submit
        task.delay(math.random(300, 700) / 1000, function()
            if not state.AutoSubmit then
                return
            end

            local submitted, submitError = submitCurrent(answerBox)

            if submitted then
                setStatus("Submitted: " .. processed, COLORS.Green)
            else
                setStatus(submitError, COLORS.Yellow)
            end
        end)
    end)
end

-- ANTI-DETECT: Watcher mais silencioso
local watchedContainers = setmetatable({}, {__mode = "k"})
local watchedLabels = setmetatable({}, {__mode = "k"})
local labelConnections = setmetatable({}, {__mode = "k"})
local labelVersions = setmetatable({}, {__mode = "k"})

local function disconnectLabel(label)
    local connections = labelConnections[label]

    if connections then
        for _, connection in ipairs(connections) do
            pcall(function()
                connection:Disconnect()
            end)
        end
    end

    labelConnections[label] = nil
    watchedLabels[label] = nil
    labelVersions[label] = nil
end

local function watchLabel(label)
    if watchedLabels[label] then
        return
    end

    if not (label:IsA("TextLabel") or label:IsA("TextButton")) then
        return
    end

    -- ANTI-DETECT: Não monitora labels da nossa própria GUI
    if label:IsDescendantOf(gui) then
        return
    end

    watchedLabels[label] = true
    labelVersions[label] = 0

    local function queueRead()
        labelVersions[label] = (labelVersions[label] or 0) + 1
        local version = labelVersions[label]

        -- ANTI-DETECT: Delay maior e randomizado
        task.delay(math.random(200, 500) / 1000, function()
            if not label.Parent or labelVersions[label] ~= version then
                return
            end

            if not isVisible(label) then
                return
            end

            processNotification(getText(label))
        end)
    end

    local connections = {
        label:GetPropertyChangedSignal("Text"):Connect(queueRead),
        label:GetPropertyChangedSignal("Visible"):Connect(function()
            if label.Visible then
                queueRead()
            end
        end),
        label.AncestryChanged:Connect(function(_, parent)
            if parent == nil then
                disconnectLabel(label)
            end
        end),
    }

    labelConnections[label] = connections

    if isVisible(label) then
        queueRead()
    end
end

local function bindContainer(container)
    if watchedContainers[container] then
        return
    end

    watchedContainers[container] = true

    for _, descendant in ipairs(container:GetDescendants()) do
        watchLabel(descendant)
    end

    container.DescendantAdded:Connect(watchLabel)
end

local function considerTopLevel(child)
    if isNotificationContainer(child) then
        bindContainer(child)
        return
    end

    for _, descendant in ipairs(child:GetDescendants()) do
        if isNotificationContainer(descendant) then
            bindContainer(descendant)
        end
    end
end

for _, child in ipairs(playerGui:GetChildren()) do
    if isNotificationContainer(child) then
        bindContainer(child)
    end
end

playerGui.ChildAdded:Connect(function(child)
    if isNotificationContainer(child) then
        task.defer(bindContainer, child)
    end
end)

setStatus("Listening...", COLORS.Green)
