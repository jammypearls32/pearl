local Context = ...
-- brm5.luau - femutility place module, using the original ESP renderer.
-- Handles custom character lookup and aim logic; no independent ESP drawing.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local CoreGui = game:GetService("CoreGui")
local LocalPlayer = Players.LocalPlayer

local BRM5 = {
    Name = "brm5",
    Version = "1.3.3",
    Destroyed = false,
    Config = {
        AimEnabled = false,
        AimPart = "Head",
        AimFOV = 250,
        AimSensitivity = 50,
        MouseSmoothing = 50,
        ShowFOV = false,
        MaxDistance = 1500,
        TargetNPCs = false,
        NoRecoil = false,
    },
    Controls = {
        {Key = "AimEnabled", Type = "Toggle", Name = "Mouse aimbot"},
        {Key = "AimPart", Type = "Dropdown", Name = "Aim part", Values = {"Head", "UpperTorso", "LowerTorso", "Root"}},
        {Key = "AimFOV", Type = "Slider", Name = "Aim FOV", Min = 50, Max = 600, Step = 1},
        {Key = "AimSensitivity", Type = "Slider", Name = "Aim sensitivity", Min = 1, Max = 100, Step = 1},
        {Key = "MouseSmoothing", Type = "Slider", Name = "Mouse smoothing", Min = 0, Max = 100, Step = 1},
        {Key = "ShowFOV", Type = "Toggle", Name = "Show aim FOV"},
        {Key = "MaxDistance", Type = "Slider", Name = "Aim distance", Min = 100, Max = 3000, Step = 25},
        {Key = "TargetNPCs", Type = "Toggle", Name = "Aim at NPCs"},
        {Key = "NoRecoil", Type = "Toggle", Name = "No recoil"},
    },
}

local C = BRM5.Config
local registry = {}
local byPlayer = setmetatable({}, {__mode = "kv"})
local connections = {}
local originalRecoil = setmetatable({}, {__mode = "k"})
local aliases = {
    Head = {"head", "headpart", "skull", "neck", "uppertorso", "torso", "body"},
    UpperTorso = {"uppertorso", "chest", "torso", "upperbody", "body", "spine"},
    LowerTorso = {"lowertorso", "pelvis", "hips", "lowerbody", "torso", "body"},
    Root = {"humanoidrootpart", "root", "rootpart", "pelvis", "lowertorso", "torso", "body"},
    LeftArm = {"leftupperarm", "leftlowerarm", "left arm", "lefthand"},
    RightArm = {"rightupperarm", "rightlowerarm", "right arm", "righthand"},
    LeftLeg = {"leftupperleg", "leftlowerleg", "left leg", "leftfoot"},
    RightLeg = {"rightupperleg", "rightlowerleg", "right leg", "rightfoot"},
}
local rootNames = aliases.Root
local ownerUserIdKeys = {"OwnerUserId", "PlayerUserId", "UserId"}
local ownerNameKeys = {"PlayerName", "OwnerName"}
local ownerValueKeys = {"Owner", "Player", "PlayerRef", "CharacterOwner"}
local bodyNames = {
    "head", "uppertorso", "lowertorso", "leftupperarm", "leftlowerarm", "lefthand",
    "rightupperarm", "rightlowerarm", "righthand", "leftupperleg", "leftlowerleg",
    "leftfoot", "rightupperleg", "rightlowerleg", "rightfoot", "torso", "left arm",
    "right arm", "left leg", "right leg",
}
local skeleton15 = {
    {"head", "uppertorso"}, {"uppertorso", "lowertorso"},
    {"uppertorso", "leftupperarm"}, {"leftupperarm", "leftlowerarm"},
    {"leftlowerarm", "lefthand"}, {"uppertorso", "rightupperarm"},
    {"rightupperarm", "rightlowerarm"}, {"rightlowerarm", "righthand"},
    {"lowertorso", "leftupperleg"}, {"leftupperleg", "leftlowerleg"},
    {"leftlowerleg", "leftfoot"}, {"lowertorso", "rightupperleg"},
    {"rightupperleg", "rightlowerleg"}, {"rightlowerleg", "rightfoot"},
}
local skeleton6 = {
    {"head", "torso"}, {"torso", "left arm"}, {"torso", "right arm"},
    {"torso", "left leg"}, {"torso", "right leg"},
}

local function connect(signal, callback)
    local connection = signal:Connect(callback)
    connections[#connections + 1] = connection
    return connection
end

local function isModel(model)
    return typeof(model) == "Instance" and model:IsA("Model")
        and model:IsDescendantOf(Workspace)
end

local function isCustom(model)
    return model.Name == "Male" or model.Name == "Female"
end

local function explicitNPC(model)
    return model:GetAttribute("NPC") == true
        or model:GetAttribute("IsNPC") == true
        or model:GetAttribute("AI") == true
        or CollectionService:HasTag(model, "NPC")
        or CollectionService:HasTag(model, "AI")
end

local function aiPrefix(object)
    return (object:IsA("BasePart") or object:IsA("Model"))
        and object.Name:sub(1, 2):lower() == "ai"
end

local function getOwner(model)
    local current = model
    while current and current ~= Workspace do
        if current:IsA("Model") then
            local owner = Players:GetPlayerFromCharacter(current)
            if owner then return owner end
            -- Some games keep a model named after the Player around Male/Female.
            owner = Players:FindFirstChild(current.Name)
            if owner and owner:IsA("Player") then return owner end
            for _, key in ipairs(ownerUserIdKeys) do
                local id = current:GetAttribute(key)
                if type(id) == "number" then
                    owner = Players:GetPlayerByUserId(id)
                    if owner then return owner end
                end
            end
            for _, key in ipairs(ownerNameKeys) do
                local name = current:GetAttribute(key)
                if type(name) == "string" and name ~= "" then
                    owner = Players:FindFirstChild(name)
                    if owner and owner:IsA("Player") then return owner end
                end
            end
            for _, key in ipairs(ownerValueKeys) do
                local ref = current:FindFirstChild(key)
                if ref and ref:IsA("ObjectValue") then
                    local value = ref.Value
                    if value and value:IsA("Player") then return value end
                end
            end
        end
        current = current.Parent
    end
    local named = Players:FindFirstChild(model.Name)
    if named and named:IsA("Player") then return named end
    return nil
end

local function bodyPart(part, model)
    if not part:IsA("BasePart") or part.Name == "Default"
        or part.Name == "FakeHead" then
        return false
    end
    local parent = part.Parent
    while parent and parent ~= model do
        if parent:IsA("Accessory") or parent:IsA("Tool") then return false end
        if parent:IsA("Model") and parent:FindFirstChildOfClass("Humanoid") then
            return false
        end
        parent = parent.Parent
    end
    return parent == model
end

local function qualifies(model)
    if not isModel(model) then return false end
    return isCustom(model)
        or model:FindFirstChildOfClass("Humanoid") ~= nil
        or model:FindFirstChildOfClass("AnimationController") ~= nil
        or explicitNPC(model)
        or getOwner(model) ~= nil
end

local function refreshRig(model, data)
    if not isModel(model) then return end
    local lower = data.lowerParts
    table.clear(lower)
    table.clear(data.parts)
    table.clear(data.body)
    table.clear(data.bones)
    local parts = {}
    local partSet = {}
    local meshBounds = {}
    local joints = {}
    local hasAnimationController = false
    local hasHinge = false
    local hasDefaultHigh = false
    local hasAIPrefix = aiPrefix(model)

    for _, object in ipairs(model:GetDescendants()) do
        -- Full mesh geometry is independent of named limbs and combat.
        if object:IsA("MeshPart") then
            meshBounds[#meshBounds + 1] = object
        end
        if object:IsA("AnimationController") then
            hasAnimationController = true
        elseif object:IsA("HingeConstraint") then
            hasHinge = true
        elseif object:IsA("Motor6D") then
            joints[#joints + 1] = object
        end
        if object:IsA("BasePart") and object.Name == "DefaultHigh" then
            hasDefaultHigh = true
        end
        if aiPrefix(object) then hasAIPrefix = true end
        if bodyPart(object, model) then
            parts[#parts + 1] = object
            partSet[object] = true
            local name = object.Name
            local key = name:lower()
            if lower[key] == nil or object.Parent == model then
                lower[key] = object
                data.parts[name] = object
            end
        end
    end

    local root
    for _, name in ipairs(rootNames) do
        root = lower[name]
        if root then break end
    end
    if not root and model.PrimaryPart and partSet[model.PrimaryPart] then
        root = model.PrimaryPart
    end
    root = root or parts[1]

    for _, name in ipairs(bodyNames) do
        local part = lower[name]
        if part then data.body[#data.body + 1] = part end
    end
    if #data.body < 3 then
        table.clear(data.body)
        for _, part in ipairs(parts) do
            if part.Transparency < 1 then
                data.body[#data.body + 1] = part
            end
        end
        if #data.body == 0 and root then data.body[1] = root end
    end

    local template = lower.uppertorso and skeleton15 or skeleton6
    for _, pair in ipairs(template) do
        local a, b = lower[pair[1]], lower[pair[2]]
        if a and b then data.bones[#data.bones + 1] = {a, b} end
    end
    if #data.bones < 3 then
        table.clear(data.bones)
        for _, joint in ipairs(joints) do
            local a, b = joint.Part0, joint.Part1
            if a and b and a ~= b and partSet[a] and partSet[b] then
                data.bones[#data.bones + 1] = {a, b}
            end
        end
    end

    local owner = getOwner(model)
    local previousOwner = data.owner
    if previousOwner and previousOwner ~= owner and byPlayer[previousOwner] == model then
        byPlayer[previousOwner] = nil
    end
    if owner then byPlayer[owner] = model end
    local custom = isCustom(model)
    local npc = explicitNPC(model) or hasAIPrefix
    data.owner = owner
    data.root = root
    -- Resolve real head geometry, not a neck or torso aim fallback.
    data.head = lower.head or lower.headpart or lower.skull or lower.cranium
    data.chamsParts = parts
    data.BoundsMeshParts = meshBounds
    data.humanoid = model:FindFirstChildOfClass("Humanoid")
    data.isNPC = owner == nil and (npc or not custom)
    data.hasHinge = hasHinge
    data.hasAnimationController = hasAnimationController
    data.hasAIPrefix = hasAIPrefix
    data.hasDefaultHigh = hasDefaultHigh
    data.aimExcluded = hasHinge
    data.visualExcluded = (model.Name == "Male" and hasHinge)
    data.eligible = data.humanoid ~= nil or custom or npc or owner ~= nil or hasAnimationController
    data.dirty = false
    data.refreshed = os.clock()
end

local function register(model)
    if BRM5.Destroyed or registry[model] or not qualifies(model) then return end
    local data = {
        parts = {}, lowerParts = {}, body = {}, bones = {},
        dirty = true, refreshed = -math.huge, events = {},
    }
    registry[model] = data
    refreshRig(model, data)
    data.events[1] = model.AttributeChanged:Connect(function() data.dirty = true end)
    data.events[2] = model:GetPropertyChangedSignal("Name"):Connect(function() data.dirty = true end)
    data.events[3] = model:GetPropertyChangedSignal("PrimaryPart"):Connect(function() data.dirty = true end)
end

local function unregister(model)
    local data = registry[model]
    if not data then return end
    if data.owner and byPlayer[data.owner] == model then byPlayer[data.owner] = nil end
    for _, connection in ipairs(data.events) do connection:Disconnect() end
    registry[model] = nil
end

local function ensureData(model)
    if not isModel(model) then return nil end
    local data = registry[model]
    if not data then
        register(model)
        data = registry[model]
    end
    if data and data.dirty and os.clock() - data.refreshed >= 0.12 then
        refreshRig(model, data)
    end
    return data
end

local function valid(model, data)
    if not data or not data.eligible or not data.root
        or not data.root:IsDescendantOf(model)
        or not model:IsDescendantOf(Workspace)
        or model:GetAttribute("Dead") == true then return false end
    local humanoid = data.humanoid
    if humanoid and (not humanoid.Parent or humanoid.Health <= 0) then return false end
    local health = model:GetAttribute("Health")
    if type(health) == "number" and health <= 0 then return false end
    return true
end

local function isSelf(model, data)
    if data.owner == LocalPlayer then return true end
    local character = LocalPlayer.Character
    return character ~= nil and (model == character or model:IsDescendantOf(character))
end

function BRM5:CanTarget(model, data)
    if self.Destroyed then return false end
    data = data or ensureData(model)
    if not valid(model, data) or isSelf(model, data)
        or data.aimExcluded then return false end
    return C.TargetNPCs or not data.isNPC
end

function BRM5:CanRender(model, data)
    if self.Destroyed then return false end
    data = data or ensureData(model)
    return valid(model, data) and not isSelf(model, data)
        and not data.visualExcluded and not data.isNPC
        and not data.hasAIPrefix
end

local function usable(part, model)
    return part and part:IsA("BasePart") and part:IsDescendantOf(model)
        and part.Name ~= "Default"
        and part.Name ~= "FakeHead" and not part:FindFirstAncestorWhichIsA("Tool")
        and not part:FindFirstAncestorWhichIsA("Accessory")
end

local function aimPart(model, data, selection)
    selection = selection == "HumanoidRootPart" and "Root" or selection
    if selection == "Root" and usable(data.root, model) then return data.root end
    local exact = data.parts[selection]
    if usable(exact, model) then return exact end
    for _, alias in ipairs(aliases[selection] or aliases.Root) do
        local part = data.lowerParts[alias]
        if usable(part, model) then return part end
    end
    if usable(data.root, model) then return data.root end
    for _, part in ipairs(data.body) do
        if usable(part, model) then return part end
    end
    return nil
end

function BRM5:GetTargets()
    return registry
end

-- Character resolution is player-keyed because femutility ESP.Entities is
-- keyed by real Player objects. We never manufacture Player placeholders.
-- Prioritize the custom Male/Female rig over its outer character container.
local function characterScore(player, model)
    if not isModel(model) then return nil end
    local data = ensureData(model)
    if not data or data.owner ~= player or not BRM5:CanRender(model, data) then
        return nil
    end
    local score = #data.body
    if isCustom(model) then score += 10000 end
    if model == player.Character then score += 1000 end
    if data.humanoid then score += 100 end
    if model.PrimaryPart then score += 10 end
    return score
end

function BRM5:GetCharacter(player)
    if self.Destroyed or typeof(player) ~= "Instance" or not player:IsA("Player") then
        return nil
    end
    local current = player.Character
    local selected, best = nil, -math.huge
    local function consider(model, explicitReference)
        if explicitReference and isModel(model) then
            local data = ensureData(model)
            if data and (data.owner == nil or data.owner == player) then
                data.owner = player
                data.isNPC = false
                byPlayer[player] = model
            end
        end
        local score = characterScore(player, model)
        if score and score > best then
            best, selected = score, model
        end
    end
    -- Support both a standard Character and a nested Male/Female custom rig.
    if isModel(current) then
        consider(current)
        for _, nested in ipairs(current:GetDescendants()) do
            if nested:IsA("Model") and isCustom(nested) then
                consider(nested)
            end
        end
    end
    consider(byPlayer[player])
    -- Player ObjectValues explicitly referring to a detached character are
    -- authoritative even when that model has no owner attributes.
    for _, key in ipairs({"CharacterModel", "CustomCharacter", "Character", "Avatar", "Pawn", "ControlledCharacter"}) do
        local ref = player:FindFirstChild(key)
        if ref and ref:IsA("ObjectValue") then
            consider(ref.Value, true)
        end
    end
    -- Also handles custom rigs detached from player.Character that have
    -- an explicit OwnerUserId / PlayerName / ObjectValue owner reference.
    for model, data in pairs(registry) do
        if data.owner == player then consider(model) end
    end
    return selected
end

function BRM5:GetAimPosition(player, selection, adaptive, reference)
    local model = self:GetCharacter(player)
    if not model then return nil end
    local data = ensureData(model)
    if not self:CanTarget(model, data) then return nil end
    local selected = aimPart(model, data, selection)
    if not selected then return nil end
    if adaptive and typeof(reference) == "Vector2" then
        local camera = Workspace.CurrentCamera
        if camera then
            local bestPart, best = selected, math.huge
            for _, option in ipairs({"Head", "UpperTorso", "LowerTorso", "Root", "LeftArm", "RightArm", "LeftLeg", "RightLeg"}) do
                local part = aimPart(model, data, option)
                if part then
                    local p, visible = camera:WorldToViewportPoint(part.Position)
                    if visible and p.Z > 0 then
                        local delta = Vector2.new(p.X, p.Y) - reference
                        local squared = delta:Dot(delta)
                        if squared < best then best, bestPart = squared, part end
                    end
                end
            end
            selected = bestPart
        end
    end
    return selected.Position, model, selected
end

-- Export rigs to femutility's original ESP renderer. A real Player is
-- preferred; ownerless Male/Female rigs are represented as custom entities.
-- Every model here has already passed BRM5's visual/NPC exclusions.
function BRM5:GetESPModels()
    local models = {}
    if self.Destroyed then return models end
    local chosen = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            chosen[player] = self:GetCharacter(player)
        end
    end
    for model in pairs(registry) do
        local data = ensureData(model)
        if self:CanRender(model, data) and
            (not data.owner or chosen[data.owner] == model) then
            models[#models + 1] = {
                Model = model,
                Player = data.owner,
                Name = data.owner and data.owner.Name or model.Name,
                DisplayName = data.owner and data.owner.DisplayName or model.Name,
                Team = data.owner and data.owner.Team or nil,
                Parts = data.parts,
                Root = data.root,
                Head = data.head,
                BodyParts = data.body,
                BoundsMeshParts = data.BoundsMeshParts,
                ChamsTargets = data.chamsParts,
                Skeleton = data.bones,
            }
        end
    end
    return models
end

-- The same rig description is consumed by the existing ESP and combat code.
function BRM5:GetCharacterData(player)
    local model=self:GetCharacter(player)
    if not model then return nil end
    local data=ensureData(model)
    if not self:CanRender(model,data) then return nil end
    return {
        Player=player, Model=model,
        Parts=data.parts, Root=data.root,
        Head=data.head,
        BodyParts=data.body, BoundsMeshParts=data.BoundsMeshParts,
        ChamsTargets=data.chamsParts, Skeleton=data.bones,
    }
end

function BRM5:GetResolvers()
    return {
        Character = function(player) return BRM5:GetCharacter(player) end,
        CharacterData = function(player) return BRM5:GetCharacterData(player) end,
        Models = function() return BRM5:GetESPModels() end,
        Aim = function(player, selection, adaptive, reference)
            return BRM5:GetAimPosition(player, selection, adaptive, reference)
        end,
    }
end

local function setRecoil(enabled)
    if not enabled then
        for object, original in pairs(originalRecoil) do
            pcall(function()
                if rawget(object, "RecoilForce") == 0 then
                    rawset(object, "RecoilForce", original)
                end
            end)
        end
        table.clear(originalRecoil)
        return true
    end
    if type(getgc) ~= "function" then return false end
    local ok, objects = pcall(getgc, true)
    if not ok or type(objects) ~= "table" then return false end
    local changed = false
    for _, object in pairs(objects) do
        if type(object) == "table"
            and (type(table.isfrozen) ~= "function" or not table.isfrozen(object)) then
            local value = rawget(object, "RecoilForce")
            if type(value) == "number" then
                if originalRecoil[object] == nil then originalRecoil[object] = value end
                if pcall(rawset, object, "RecoilForce", 0) then changed = true end
            end
        end
    end
    return changed
end

function BRM5:SetRecoil(enabled)
    return setRecoil(enabled == true)
end

local aimHeld = false
local locked
local remainder = Vector2.zero
local renderName = "FEM_BRM5_" .. HttpService:GenerateGUID(false)
local bound = false
local circle, outline
local gui, panel

local function clearAim()
    locked = nil
    remainder = Vector2.zero
end

local function removeDrawing(object)
    if not object then return end
    if not pcall(function() object:Remove() end) then
        pcall(function() object:Destroy() end)
    end
end

local function hideFOV()
    if circle then circle.Visible = false end
    if outline then outline.Visible = false end
end

local function ensureFOV()
    if circle or type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then return end
    local ok, main = pcall(Drawing.new, "Circle")
    if not ok then return end
    local okOutline, border = pcall(Drawing.new, "Circle")
    if not okOutline then removeDrawing(main); return end
    circle, outline = main, border
    for _, object in ipairs({circle, outline}) do
        object.Visible = false
        object.Filled = false
        object.NumSides = 64
        object.Radius = C.AimFOV
        object.ZIndex = 7
    end
    circle.Color = Color3.fromRGB(235, 235, 240)
    circle.Transparency = 0.85
    circle.Thickness = 1
    outline.Color = Color3.fromRGB(8, 8, 10)
    outline.Transparency = 0.45
    outline.Thickness = 2.5
    outline.ZIndex = 6
end

local function menuOpen()
    if not gui or not gui.Parent then
        gui = CoreGui:FindFirstChild("Interface")
        panel = gui and gui:FindFirstChildWhichIsA("CanvasGroup") or nil
    end
    return gui and panel and gui.Enabled and panel.Visible or false
end

-- No custom ESP Drawing implementation. The existing femutility ESP consumes
-- GetResolvers().Character and owns every visual for real Player entities.

local function candidate(camera, model, data, origin)
    if not BRM5:CanTarget(model, data) then return nil end
    local part = aimPart(model, data, C.AimPart)
    if not part then return nil end
    local offset = part.Position - camera.CFrame.Position
    if offset:Dot(offset) > C.MaxDistance * C.MaxDistance then return nil end
    local projected, visible = camera:WorldToViewportPoint(part.Position)
    if not visible or projected.Z <= 0.1 then return nil end
    local screen = Vector2.new(projected.X, projected.Y)
    local delta = screen - origin
    local squared = delta:Dot(delta)
    if squared > C.AimFOV * C.AimFOV then return nil end
    return screen, squared
end

local function updateAim(camera, dt, origin)
    if not C.AimEnabled or not aimHeld or menuOpen()
        or type(mousemoverel) ~= "function" or UserInputService:GetFocusedTextBox() then
        clearAim()
        return
    end
    local point
    if locked then
        local data = registry[locked]
        if data then
            data = ensureData(locked)
            if data then point = candidate(camera, locked, data, origin) end
        end
    end
    if not point then
        clearAim()
        local nearest = math.huge
        for model, data in pairs(registry) do
            if not isModel(model) then
                unregister(model)
            else
                data = ensureData(model)
                if data then
                    local position, distance = candidate(camera, model, data, origin)
                    if position and distance < nearest then
                        nearest, point, locked = distance, position, model
                    end
                end
            end
        end
    end
    if not point then return end
    local smoothing = C.MouseSmoothing / 100
    local sensitivity = C.AimSensitivity / 100
    local response = 3 + (1 - smoothing) * 45
    local alpha = math.clamp((1 - math.exp(-response * math.min(dt, 0.1))) * sensitivity, 0, 1)
    local movement = (point - origin) * alpha + remainder
    local x, y = math.round(movement.X), math.round(movement.Y)
    remainder = movement - Vector2.new(x, y)
    if x ~= 0 or y ~= 0 then mousemoverel(x, y) end
end

local function render(dt)
    if BRM5.Destroyed then return end
    local camera = Workspace.CurrentCamera
    if not camera then hideFOV(); clearAim(); return end
    local origin = UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
        and camera.ViewportSize * 0.5 or UserInputService:GetMouseLocation()
    if C.AimEnabled and C.ShowFOV and not menuOpen() then
        ensureFOV()
        if circle and outline then
            circle.Position, outline.Position = origin, origin
            circle.Radius, outline.Radius = C.AimFOV, C.AimFOV
            circle.Visible, outline.Visible = true, true
        end
    else
        hideFOV()
    end
    updateAim(camera, dt, origin)
end

local function refreshRenderBinding()
    local needed = C.AimEnabled
    if needed and not bound then
        RunService:BindToRenderStep(renderName, Enum.RenderPriority.Camera.Value + 2, render)
        bound = true
    elseif not needed and bound then
        RunService:UnbindFromRenderStep(renderName)
        bound = false
        clearAim()
        hideFOV()
    end
end

function BRM5:Set(key, value)
    assert(not self.Destroyed and C[key] ~= nil, "Unknown BRM5 setting: " .. tostring(key))
    if key == "AimPart" then
        assert(type(value) == "string" and aliases[value], "Unsupported aim part")
    elseif type(C[key]) == "boolean" then
        value = value == true
    else
        assert(type(value) == "number" and value == value and math.abs(value) < math.huge, "Expected finite number")
        local limits = {
            AimFOV = {50, 600}, AimSensitivity = {1, 100},
            MouseSmoothing = {0, 100}, MaxDistance = {100, 3000},
        }
        value = math.clamp(value, limits[key][1], limits[key][2])
    end
    if C[key] == value then return value end
    C[key] = value
    if key == "AimEnabled" or key == "ShowFOV" then refreshRenderBinding() end
    if key == "AimPart" or key == "TargetNPCs" then clearAim() end
    if key == "NoRecoil" then setRecoil(value) end
    return value
end

local function onAdded(object)
    if BRM5.Destroyed then return end
    if object:IsA("Model") then
        register(object)
    elseif object:IsA("Humanoid") or object:IsA("AnimationController") then
        register(object.Parent)
    end
    if object:IsA("BasePart") or object:IsA("Motor6D")
        or object:IsA("HingeConstraint") or object:IsA("Humanoid")
        or object:IsA("AnimationController") or object:IsA("Model") then
        local parent = object:FindFirstAncestorWhichIsA("Model")
        while parent and parent ~= Workspace do
            local data = registry[parent]
            if data then data.dirty = true end
            parent = parent:FindFirstAncestorWhichIsA("Model")
        end
    end
end

local function onRemoving(object)
    if registry[object] then
        unregister(object)
        if locked == object then clearAim() end
    end
    if object:IsA("BasePart") or object:IsA("Motor6D")
        or object:IsA("HingeConstraint") or object:IsA("Humanoid")
        or object:IsA("AnimationController") or object:IsA("Model") then
        local parent = object:FindFirstAncestorWhichIsA("Model")
        while parent and parent ~= Workspace do
            local data = registry[parent]
            if data then data.dirty = true end
            parent = parent:FindFirstAncestorWhichIsA("Model")
        end
    end
end

connect(Workspace.DescendantAdded, onAdded)
connect(Workspace.DescendantRemoving, onRemoving)
for _, tag in ipairs({"NPC", "AI"}) do
    connect(CollectionService:GetInstanceAddedSignal(tag), function(object)
        if object:IsA("Model") then
            if registry[object] then registry[object].dirty = true else register(object) end
        end
    end)
    connect(CollectionService:GetInstanceRemovedSignal(tag), function(object)
        if registry[object] then registry[object].dirty = true end
    end)
end
local function watchPlayer(player)
    connect(player.CharacterAdded, function(model)
        if registry[model] then registry[model].dirty = true else register(model) end
    end)
end
for _, player in ipairs(Players:GetPlayers()) do watchPlayer(player) end
connect(Players.PlayerAdded, watchPlayer)
connect(UserInputService.InputBegan, function(input, processed)
    if not processed and input.UserInputType == Enum.UserInputType.MouseButton2 then
        aimHeld = true
    end
end)
connect(UserInputService.InputEnded, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        aimHeld = false
        clearAim()
    end
end)
connect(UserInputService.WindowFocusReleased, function()
    aimHeld = false
    clearAim()
    hideFOV()
end)
connect(Players.PlayerRemoving, function(player)
    for model, data in pairs(registry) do
        if data.owner == player then data.dirty = true end
    end
    clearAim()
end)

local function watchLocalCharacter(character)
    connect(character.ChildAdded, function(child)
        if child:IsA("Tool") and C.NoRecoil then
            task.defer(function()
                if not BRM5.Destroyed and C.NoRecoil then setRecoil(true) end
            end)
        end
    end)
end
if LocalPlayer.Character then watchLocalCharacter(LocalPlayer.Character) end
connect(LocalPlayer.CharacterAdded, function(character)
    clearAim()
    watchLocalCharacter(character)
end)

local scanThread = task.spawn(function()
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then register(player.Character) end
    end
    local descendants = Workspace:GetDescendants()
    for index, object in ipairs(descendants) do
        if BRM5.Destroyed then break end
        if object:IsA("Humanoid") or object:IsA("AnimationController") then
            register(object.Parent)
        elseif object:IsA("Model") and (isCustom(object)
            or object:GetAttribute("OwnerUserId") ~= nil
            or explicitNPC(object)) then
            register(object)
        end
        if index % 350 == 0 then task.wait() end
    end
end)

function BRM5:Destroy()
    if self.Destroyed then return end
    self.Destroyed = true
    C.AimEnabled = false
    C.NoRecoil = false
    if bound then RunService:UnbindFromRenderStep(renderName); bound = false end
    if scanThread and coroutine.status(scanThread) ~= "dead" then pcall(task.cancel, scanThread) end
    setRecoil(false)
    clearAim()
    removeDrawing(circle)
    removeDrawing(outline)
    circle, outline = nil, nil
    for _, connection in ipairs(connections) do connection:Disconnect() end
    table.clear(connections)
    for model in pairs(registry) do unregister(model) end
    table.clear(registry)
    table.clear(byPlayer)
end

refreshRenderBinding()

function BRM5:GetCharacterStats()
    local registered, owned, eligible, unmapped = 0, 0, 0, 0
    for model in pairs(registry) do
        if isModel(model) then
            local data = ensureData(model)
            registered += 1
            if data.owner then owned += 1 end
            if self:CanRender(model, data) then
                eligible += 1
                if not data.owner then unmapped += 1 end
            end
        end
    end
    return {
        Registered = registered,
        OwnedModels = owned,
        EligibleModels = eligible,
        UnmappedModels = unmapped,
        -- Unmapped models cannot be passed to a Player-only ESP renderer.
        PlayerESP = Context and Context.ESP or nil,
    }
end

return BRM5
