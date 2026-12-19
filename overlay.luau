-- Compact quick controls shown while the main menu is closed.
local Overlay = {}

local GROUPS = {
    Visuals = {
        {"ESP.Enabled", "Enable ESP"}, {"ESP.Box", "Boxes"},
        {"ESP.Name", "Username"}, {"ESP.HealthBar", "Health bar"},
        {"ESP.HealthText", "Health text"}, {"ESP.Distance", "Distance"},
        {"ESP.Weapon", "Equipped weapon"}, {"ESP.Skeleton", "Skeleton"},
        {"ESP.Tracers", "Tracers"}, {"ESP.WorldSpace", "World rendering"},
        {"ESP.BoxFill", "Gradient fill"}, {"ESP.DisplayName", "Display name"},
    },
    Aim = {
        {"Combat.Enabled", "Aimbot"}, {"Combat.Silent", "Silent aim"},
        {"Combat.FovCircle", "Aimbot FOV"}, {"Combat.SilentFovCircle", "Silent FOV"},
        {"Combat.TeamCheck", "Team check"}, {"Combat.FriendCheck", "Friend check"},
        {"Combat.WallCheck", "Wall check"}, {"Combat.DeadCheck", "Skip dead"},
    },
    Misc = {
        {"Movement.Fly", "Fly"}, {"Movement.Noclip", "Noclip"},
        {"Movement.InfJump", "Infinite jump"}, {"Movement.AntiAfk", "Anti-AFK"},
        {"Movement.AutoPickup", "Automatic pickup"}, {"World.NoFog", "No fog"},
        {"World.NoShadows", "No shadows"}, {"World.NoTextures", "No textures"},
        {"World.NoReflections", "No reflections"}, {"World.NoBloom", "No bloom"},
    },
}

local function make(className, parent, properties)
    local object = Instance.new(className)
    for key, value in pairs(properties or {}) do object[key] = value end
    object.Parent = parent
    return object
end

local function round(object, radius)
    make("UICorner", object, {CornerRadius = UDim.new(0, radius)})
end

local function outline(object, color, transparency)
    make("UIStroke", object, {
        Color = color, Transparency = transparency or 0.35,
        Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })
end

function Overlay.Create(UI)
    assert(UI and UI.Gui and UI.Main and UI.Controls and UI.Flags, "Overlay requires the menu window")

    local Players = game:GetService("Players")
    local UserInputService = game:GetService("UserInputService")
    local alive = true
    local connections = {}
    local rows = {}
    local activeGroup
    local dragging, dragOrigin, frameOrigin
    local accent = UI.Accent or Color3.fromRGB(180, 130, 255)
    local background = Color3.fromRGB(17, 19, 24)
    local muted = Color3.fromRGB(145, 150, 162)
    local textColor = Color3.fromRGB(239, 241, 247)

    local playerGui = UI.Gui.Parent or Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
    assert(playerGui, "PlayerGui is unavailable")
    local screen = make("ScreenGui", playerGui, {
        Name = "FEMUTILITY_QuickOverlay", ResetOnSpawn = false,
        IgnoreGuiInset = true, DisplayOrder = (UI.Gui.DisplayOrder or 1) + 10,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })

    local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
    local barWidth, barHeight = 248, 42
    local root = make("Frame", screen, {
        Name = "QuickBar", Size = UDim2.fromOffset(barWidth, barHeight),
        Position = UDim2.fromOffset(math.floor((viewport.X - barWidth) / 2), math.floor(viewport.Y - 72)),
        BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 20,
    })
    local bar = make("Frame", root, {
        Name = "Bar", Size = UDim2.fromScale(1, 1), BackgroundColor3 = background,
        BackgroundTransparency = 0.08, BorderSizePixel = 0, ZIndex = 20,
    })
    round(bar, 15)
    outline(bar, Color3.fromRGB(80, 85, 99), 0.24)
    local accentLine = make("Frame", bar, {
        Name = "AccentLine", Position = UDim2.new(0, 14, 1, -2),
        Size = UDim2.new(1, -28, 0, 2), BackgroundColor3 = accent,
        BorderSizePixel = 0, ZIndex = 22,
    })
    round(accentLine, 2)

    local dragArea = make("TextButton", bar, {
        Name = "DragArea", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
        Text = "", AutoButtonColor = false, ZIndex = 21,
    })
    local panel = make("Frame", root, {
        Name = "QuickPanel", Position = UDim2.fromOffset(0, barHeight + 8),
        Size = UDim2.fromOffset(barWidth, 226), BackgroundColor3 = background,
        BackgroundTransparency = 0.04, BorderSizePixel = 0, Visible = false, ZIndex = 20,
    })
    round(panel, 13)
    outline(panel, Color3.fromRGB(80, 85, 99), 0.24)
    local panelTitle = make("TextLabel", panel, {
        Name = "Title", Position = UDim2.fromOffset(14, 9), Size = UDim2.new(1, -28, 0, 24),
        BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 12,
        TextColor3 = textColor, TextXAlignment = Enum.TextXAlignment.Left,
        Text = "Quick controls", ZIndex = 22,
    })
    local scroll = make("ScrollingFrame", panel, {
        Name = "Controls", Position = UDim2.fromOffset(8, 38),
        Size = UDim2.new(1, -16, 1, -46), BackgroundTransparency = 1,
        BorderSizePixel = 0, CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3,
        ScrollBarImageColor3 = muted, ZIndex = 22,
    })
    make("UIListLayout", scroll, {
        Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder,
    })

    local function connect(signal, callback)
        local connection = signal:Connect(callback)
        connections[#connections + 1] = connection
        return connection
    end

    local function makeButton(name, icon, x, width, onClick)
        local button = make("TextButton", bar, {
            Name = name, Position = UDim2.fromOffset(x, 4), Size = UDim2.fromOffset(width, 34),
            BackgroundColor3 = Color3.fromRGB(31, 34, 42), BackgroundTransparency = 1,
            BorderSizePixel = 0, Text = icon, Font = Enum.Font.GothamMedium,
            TextSize = 17, TextColor3 = muted, AutoButtonColor = false,
            ZIndex = 23,
        })
        round(button, 10)
        connect(button.Activated, onClick)
        return button
    end

    local function closePanel()
        activeGroup = nil
        panel.Visible = false
    end

    local function clearRows()
        for _, child in ipairs(scroll:GetChildren()) do
            if child:IsA("GuiObject") and not child:IsA("UIListLayout") then child:Destroy() end
        end
        table.clear(rows)
    end

    local function positionPanel()
        local camera = workspace.CurrentCamera
        local size = camera and camera.ViewportSize or Vector2.new(1280, 720)
        panel.Position = root.Position.Y.Offset > size.Y * 0.5
            and UDim2.fromOffset(0, -234)
            or UDim2.fromOffset(0, barHeight + 8)
    end

    local function toggle(flag)
        if not UI.Controls[flag] then return end
        UI:SetFlag(flag, UI.Flags[flag] ~= true)
    end

    local function addRow(flag, label, order)
        if not UI.Controls[flag] then return end
        local row = make("TextButton", scroll, {
            Name = flag:gsub("[^%w]", "_"), Size = UDim2.new(1, -2, 0, 30),
            BackgroundColor3 = Color3.fromRGB(28, 31, 38), BackgroundTransparency = 1,
            BorderSizePixel = 0, Text = "", AutoButtonColor = false,
            LayoutOrder = order, ZIndex = 23,
        })
        round(row, 7)
        local labelText = make("TextLabel", row, {
            Size = UDim2.new(1, -58, 1, 0), Position = UDim2.fromOffset(9, 0),
            BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 11,
            TextColor3 = textColor, TextXAlignment = Enum.TextXAlignment.Left,
            Text = label, ZIndex = 24,
        })
        local switch = make("Frame", row, {
            Name = "Switch", AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(30, 17),
            BackgroundColor3 = Color3.fromRGB(62, 66, 76), BorderSizePixel = 0, ZIndex = 24,
        })
        round(switch, 9)
        local knob = make("Frame", switch, {
            Name = "Knob", AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 2, 0.5, 0), Size = UDim2.fromOffset(13, 13),
            BackgroundColor3 = textColor, BorderSizePixel = 0, ZIndex = 25,
        })
        round(knob, 8)
        rows[#rows + 1] = {Flag = flag, Row = row, Switch = switch, Knob = knob, Label = labelText}
        connect(row.Activated, function() toggle(flag) end)
        connect(row.MouseEnter, function() row.BackgroundTransparency = 0.45 end)
        connect(row.MouseLeave, function() row.BackgroundTransparency = 1 end)
    end

    local function showGroup(group)
        if activeGroup == group then closePanel(); return end
        activeGroup = group
        panelTitle.Text = group .. " quick controls"
        clearRows()
        for index, item in ipairs(GROUPS[group]) do addRow(item[1], item[2], index) end
        panel.Visible = #rows > 0
        positionPanel()
    end

    local eye = makeButton("QuickVisualToggle", "◉", 5, 36, function()
        toggle("ESP.Enabled")
    end)
    local visualButton = makeButton("Visuals", "⌄", 45, 36, function() showGroup("Visuals") end)
    local aimButton = makeButton("Aim", "⌖", 85, 36, function() showGroup("Aim") end)
    local miscButton = makeButton("Misc", "✦", 125, 36, function() showGroup("Misc") end)
    local menuButton = makeButton("Menu", "☰", 205, 36, function()
        closePanel()
        UI:SetVisible(true)
    end)
    local buttons = {eye, visualButton, aimButton, miscButton, menuButton}

    local function sync()
        if not alive then return end
        local menuOpen = UI.Gui.Enabled and (UI.Visible or UI.Main.Visible)
        root.Visible = UI.Gui.Enabled and not UI.Destroyed and not menuOpen
        if menuOpen then panel.Visible = false end
        if panel.Visible then positionPanel() end
        local enabled = UI.Flags["ESP.Enabled"] == true
        eye.TextColor3 = enabled and accent or muted
        eye.BackgroundTransparency = enabled and 0.18 or 1
        for _, row in ipairs(rows) do
            local on = UI.Flags[row.Flag] == true
            row.Switch.BackgroundColor3 = on and accent or Color3.fromRGB(62, 66, 76)
            row.Knob.Position = on and UDim2.new(1, -15, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
        end
        for _, button in ipairs(buttons) do
            local selected = activeGroup ~= nil and button.Name == activeGroup
            button.TextColor3 = selected and accent or (button == eye and enabled and accent or muted)
        end
    end

    local function clampPosition(x, y)
        local camera = workspace.CurrentCamera
        local size = camera and camera.ViewportSize or Vector2.new(1280, 720)
        local maxX = math.max(0, size.X - barWidth)
        local maxY = math.max(0, size.Y - barHeight)
        if panel.Visible and y <= size.Y * 0.5 then maxY = math.max(0, maxY - 234) end
        if panel.Visible and y > size.Y * 0.5 then y = math.max(234, y) end
        return math.clamp(x, 0, maxX), math.clamp(y, 0, maxY)
    end

    connect(dragArea.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = input
            dragOrigin = input.Position
            frameOrigin = Vector2.new(root.Position.X.Offset, root.Position.Y.Offset)
        end
    end)
    connect(UserInputService.InputChanged, function(input)
        if dragging and ((dragging.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) or input == dragging) then
            local delta = Vector2.new(input.Position.X, input.Position.Y) - Vector2.new(dragOrigin.X, dragOrigin.Y)
            local x, y = clampPosition(frameOrigin.X + delta.X, frameOrigin.Y + delta.Y)
            root.Position = UDim2.fromOffset(x, y)
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if dragging and (input == dragging or input.UserInputType == Enum.UserInputType.MouseButton1) then dragging = nil end
    end)
    connect(UI.Main:GetPropertyChangedSignal("Visible"), sync)
    connect(UI.Gui:GetPropertyChangedSignal("Enabled"), sync)
    if UI.BindAccent then UI:BindAccent(function(color) accent = color; accentLine.BackgroundColor3 = color end) end

    local widget = {}
    function widget:Destroy()
        if not alive then return end
        alive = false
        for _, connection in ipairs(connections) do pcall(function() connection:Disconnect() end) end
        table.clear(connections)
        if screen.Parent then screen:Destroy() end
    end
    function widget:SetVisible(visible)
        if alive then root.Visible = visible == true end
    end
    connect(UI.Gui.Destroying, function() widget:Destroy() end)

    sync()
    task.spawn(function()
        while alive do
            task.wait(0.12)
            sync()
        end
    end)
    return widget
end

return Overlay
