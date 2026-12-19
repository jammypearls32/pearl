local Context = ...
-- femutility / sevenm.luau
-- Place module: aim direction + automatic custom-rig descriptors for
-- femutility ESP and its existing shader / mesh chams pipelines.
-- No independent ESP drawings, ESP toggles, or Workspace:Raycast hooks.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

local TargetOrder = {
    "Head", "HumanoidRootPart", "UpperTorso", "LowerTorso", "Torso",
    "LeftUpperArm", "LeftLowerArm", "LeftHand",
    "RightUpperArm", "RightLowerArm", "RightHand",
    "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
    "RightUpperLeg", "RightLowerLeg", "RightFoot",
    "Left Arm", "Right Arm", "Left Leg", "Right Leg",
}
local AimFallbackOrder = {"Head", "HumanoidRootPart", "UpperTorso", "LowerTorso", "Torso"}
-- Both Part and MeshPart are supported. Use named body geometry and avoid
-- unrelated hitbox, accessory, and weapon attachments.
local ESPBodyOrder = {
    "Head", "UpperTorso", "LowerTorso", "Torso",
    "LeftUpperArm", "LeftLowerArm", "LeftHand",
    "RightUpperArm", "RightLowerArm", "RightHand",
    "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
    "RightUpperLeg", "RightLowerLeg", "RightFoot",
    "Left Arm", "Right Arm", "Left Leg", "Right Leg",
}
-- Limit ESP bounding boxes to the stable central body and legs. Skeleton
-- and chams still receive the entire actual rig (including arms/hands).
-- Animated hands and stretched accessories should not stretch ESP boxes.
local ESPBoundsOrder = {
    "Head", "UpperTorso", "LowerTorso", "Torso",
    "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg",
    "Left Leg", "Right Leg",
}
local ESPSkeletonEdges = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"},
    {"LeftLowerArm", "LeftHand"}, {"UpperTorso", "RightUpperArm"},
    {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"},
    {"LeftLowerLeg", "LeftFoot"}, {"LowerTorso", "RightUpperLeg"},
    {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"},
    {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"},
    {"Torso", "Left Leg"}, {"Torso", "Right Leg"},
}

local SevenM = {
    Name = "sevenm",
    Destroyed = false,
    Config = {
        Enabled = false,
        FOV = 150,
        ShowFOV = true,
        Snaplines = false,
        AdaptiveAim = true,
        NoRecoil = false,
        FastFire = false,
        HitSounds = true,
        HitSound = "Minecraft",
        HitSoundVolume = 60,
        TargetPart = "Head",
    },
    Controls = {
        {Key = "Enabled", Type = "Toggle", Name = "Silent aim"},
        {Key = "FOV", Type = "Slider", Name = "Aim FOV", Min = 25, Max = 600, Step = 1},
        {Key = "ShowFOV", Type = "Toggle", Name = "Show FOV"},
        {Key = "Snaplines", Type = "Toggle", Name = "Silent aim snaplines"},
        {Key = "AdaptiveAim", Type = "Toggle", Name = "Adaptive aim"},
        {Key = "NoRecoil", Type = "Toggle", Name = "No recoil"},
        {Key = "FastFire", Type = "Toggle", Name = "Fast fire"},
        {Key = "TargetPart", Type = "Dropdown", Name = "Target part", Values = TargetOrder},
        {Key = "HitSounds", Type = "Toggle", Name = "Hit sounds"},
        {Key = "HitSound", Type = "Dropdown", Name = "Hit sound", Values = {"Minecraft", "Click"}},
        {Key = "HitSoundVolume", Type = "Slider", Name = "Hit volume", Min = 0, Max = 100, Step = 1},
    },
}

local TrackedHumanoids = {}
local RegistryVersion = 0
local CachedESPModels = nil
local CachedESPOwners = {}
local CachedESPVersion = -1
local LastESPSnapshot = -math.huge
local ESPRefreshInterval = 0.25

local Connections = {}
local AimConnections = {}
local WeaponAimRay
local OriginalDirection
local HookedDirection
local OriginalPredictEnd
local HookedPredictEnd
local FOVOutline
local SnapOutline
local FOVSegments = {}
local SnapSegments = {}
local VisualDrawings = {}
local HitConnections = {}
local HitWindow = setmetatable({}, {__mode = "k"})
local SoundPools = {}
-- Explicit identity registry; another game sound cannot bypass the mute by name.
local OwnHitSounds = setmetatable({}, {__mode = "k"})

-- Shared caches for aim, ESP, and snaplines. Body positions are read live;
-- the final ray-hit snapshot is reused for at most one 30 Hz update interval.
local TargetNameSet = {}
for _, name in ipairs(TargetOrder) do
    TargetNameSet[name] = true
end

local RigCache = setmetatable({}, {__mode = "k"})
local OwnerCache = setmetatable({}, {__mode = "k"})
local AimCache = {
    PartsByModel = setmetatable({}, {__mode = "k"}),
    Candidates = {},
    CandidatesAt = -math.huge,
    CandidatesVersion = -1,
    CandidatesSelection = nil,
    Snapshot = {
        Part = nil,
        Humanoid = nil,
        Camera = nil,
        At = -math.huge,
        Version = -1,
        Selection = nil,
        FOV = nil,
        AdaptiveAim = nil,
        Origin = nil,
        MaxRange = nil,
        HitPosition = nil,
    },
    WeaponScript = nil,
    WeaponModule = nil,
}

local function InvalidateAimCache()
    AimCache.CandidatesAt = -math.huge
    AimCache.Snapshot.At = -math.huge
    AimCache.Snapshot.Part = nil
    AimCache.Snapshot.Humanoid = nil
end

local function Connect(signal, callback)
    local connection = signal:Connect(callback)
    Connections[#Connections + 1] = connection
    return connection
end

local function RegisterHumanoid(instance)
    if instance:IsA("Humanoid") and not TrackedHumanoids[instance] then
        TrackedHumanoids[instance] = true
        RegistryVersion += 1
        InvalidateAimCache()
    end
end

local function InvalidateModelPart(instance)
    if not instance:IsA("BasePart") or not TargetNameSet[instance.Name] then
        return
    end
    local model = instance:FindFirstAncestorOfClass("Model")
    if model then
        AimCache.PartsByModel[model] = nil
        RigCache[model] = nil
        InvalidateAimCache()
    end
end

-- New parts and characters invalidate only the relevant cached data.
Connect(Workspace.DescendantAdded, function(instance)
    RegisterHumanoid(instance)
    InvalidateModelPart(instance)
end)
Connect(Workspace.DescendantRemoving, function(instance)
    if instance:IsA("Humanoid") then
        local hitConnection = HitConnections[instance]
        if hitConnection then
            hitConnection:Disconnect()
            HitConnections[instance] = nil
        end
        HitWindow[instance] = nil
        if TrackedHumanoids[instance] then
            TrackedHumanoids[instance] = nil
            RegistryVersion += 1
            InvalidateAimCache()
        end
    end
    InvalidateModelPart(instance)
end)
Connect(LocalPlayer.CharacterAdded, InvalidateAimCache)

-- Incremental breadth-first scan: avoids allocating Workspace:GetDescendants()
-- at startup and never monopolizes an entire frame on a large map.
local InitialScan = task.defer(function()
    local queue = {Workspace}
    local head, tail = 1, 1
    local checked, found = 0, 0

    while head <= tail do
        if SevenM.Destroyed then return end

        local instance = queue[head]
        queue[head] = nil
        head += 1
        checked += 1

        if instance:IsA("Humanoid") then
            RegisterHumanoid(instance)
            found += 1
        end

        for _, child in ipairs(instance:GetChildren()) do
            tail += 1
            queue[tail] = child
        end

        if checked % 200 == 0 then
            task.wait()
        end
    end

    if not SevenM.Destroyed then
        print(("[femutility/SevenM] Workspace scan complete (%d objects, %d humanoids)")
            :format(checked, found))
    end
end)

-- Build the entire R6/R15 name index in ONE model walk instead of doing
-- dozens of recursive FindFirstChild calls on each target check.
-- Both Part and MeshPart inherit BasePart.
local function GetParts(model)
    local cached = AimCache.PartsByModel[model]
    if cached then
        local selected = cached[SevenM.Config.TargetPart]
        if not selected or selected:IsDescendantOf(model) then
            return cached
        end
    end

    local parts = {}
    for _, instance in ipairs(model:GetDescendants()) do
        if instance:IsA("BasePart") then
            local name = instance.Name
            if TargetNameSet[name] and not parts[name] then
                parts[name] = instance
            end
        end
    end

    -- Prefer actual direct rig parts over same-named nested attachments.
    for _, instance in ipairs(model:GetChildren()) do
        if instance:IsA("BasePart") and TargetNameSet[instance.Name] then
            parts[instance.Name] = instance
        end
    end

    AimCache.PartsByModel[model] = parts
    return parts
end

local function FindTargetPart(parts, model)
    local selected = parts[SevenM.Config.TargetPart]
    if selected and selected:IsDescendantOf(model) then return selected end
    for _, name in ipairs(AimFallbackOrder) do
        local part = parts[name]
        if part and part:IsDescendantOf(model) then return part end
    end
    return nil
end

local function IsOwnCharacter(model)
    local character = LocalPlayer.Character
    if not character then return false end
    if model == character or model:IsDescendantOf(character) then
        return true
    end
    -- Support games with a detached local character proxy. The close threshold
    -- avoids accidentally excluding an opponent merely standing nearby.
    local ownRoot = character:FindFirstChild("HumanoidRootPart")
    local modelRoot = model:FindFirstChild("HumanoidRootPart")
    return ownRoot ~= nil and modelRoot ~= nil
        and (ownRoot.Position - modelRoot.Position).Magnitude < 0.10
end

local OwnerIdAttributes = {"OwnerUserId", "PlayerUserId", "UserId"}
local OwnerNameAttributes = {"OwnerName", "PlayerName"}

local function ComputeOwner(model)
    local ancestor = model
    while ancestor and ancestor ~= Workspace do
        if ancestor:IsA("Model") or ancestor:IsA("Folder") then
            if ancestor:IsA("Model") then
                local direct = Players:GetPlayerFromCharacter(ancestor)
                if direct then return direct end
            end
            for _, key in ipairs(OwnerIdAttributes) do
                local userId = ancestor:GetAttribute(key)
                if type(userId) == "number" then
                    local owner = Players:GetPlayerByUserId(userId)
                    if owner then return owner end
                end
            end
            for _, key in ipairs(OwnerNameAttributes) do
                local name = ancestor:GetAttribute(key)
                if type(name) == "string" and name ~= "" then
                    local owner = Players:FindFirstChild(name)
                    if owner and owner:IsA("Player") then return owner end
                end
            end
            for _, name in ipairs({"Owner", "Player", "PlayerRef"}) do
                local ref = ancestor:FindFirstChild(name)
                if ref and ref:IsA("ObjectValue") and ref.Value
                    and ref.Value:IsA("Player") then
                    return ref.Value
                end
            end
        end
        ancestor = ancestor.Parent
    end
    return nil
end

-- Ownership rarely changes, so don't traverse every ancestor and attribute
-- for every player's ESP record on every renderer refresh.
local function ResolveOwner(model)
    local now = os.clock()
    local cached = OwnerCache[model]
    if cached and now - cached.At < 2 and cached.Parent == model.Parent then
        return cached.Player
    end
    local owner = ComputeOwner(model)
    OwnerCache[model] = {At = now, Parent = model.Parent, Player = owner}
    return owner
end

local function IsValidHumanoid(humanoid)
    if not humanoid:IsDescendantOf(Workspace) or humanoid.Health <= 0 then
        return false
    end
    local model = humanoid.Parent
    return model ~= nil and model:IsA("Model") and not IsOwnCharacter(model)
end

-- Require the selected BasePart (including MeshPart) to belong to the model
-- containing the candidate Humanoid. Reject environmental models and props.
local function IsTargetBodyPart(part, expectedHumanoid)
    if not part or not part:IsA("BasePart") or not expectedHumanoid
        or expectedHumanoid.Health <= 0 then
        return false
    end
    local node = part.Parent
    while node and node ~= Workspace do
        if node:IsA("Model") then
            local humanoid = node:FindFirstChildOfClass("Humanoid")
            if humanoid then
                return humanoid == expectedHumanoid and humanoid.Health > 0
            end
        end
        node = node.Parent
    end
    return false
end

-- Build the list of viable targets at most twice a second (or immediately
-- when a model/part/target setting changes). This is shared by the weapon hook
-- and the snapline renderer instead of traversing Workspace each time.
local function GetAimCandidates(now)
    if AimCache.CandidatesVersion == RegistryVersion
        and AimCache.CandidatesSelection == SevenM.Config.TargetPart
        and now - AimCache.CandidatesAt < 0.50 then
        return AimCache.Candidates
    end

    local candidates = {}
    for humanoid in pairs(TrackedHumanoids) do
        if IsValidHumanoid(humanoid) then
            local model = humanoid.Parent
            local part = FindTargetPart(GetParts(model), model)
            if IsTargetBodyPart(part, humanoid) then
                candidates[#candidates + 1] = {
                    Humanoid = humanoid,
                    Model = model,
                    Part = part,
                    Parts = GetParts(model),
                }
            end
        end
    end

    AimCache.Candidates = candidates
    AimCache.CandidatesAt = now
    AimCache.CandidatesVersion = RegistryVersion
    AimCache.CandidatesSelection = SevenM.Config.TargetPart
    return candidates
end

-- Visibility rays exclude only the local character/viewmodel. Environment
-- geometry, doors, and other targets remain valid occluders.
local VisibilityParams = RaycastParams.new()
VisibilityParams.FilterType = Enum.RaycastFilterType.Exclude
VisibilityParams.IgnoreWater = false
-- R6/R15 body parts commonly have CanCollide=false but CanQuery=true.
VisibilityParams.RespectCanCollide = false
local VisibilityCharacter
local VisibilityCamera

local function UpdateVisibilityFilter(camera)
    local character = LocalPlayer.Character
    if VisibilityCharacter == character and VisibilityCamera == camera then return end
    VisibilityCharacter = character
    VisibilityCamera = camera
    local excluded = {}
    if character then excluded[#excluded + 1] = character end
    if camera then excluded[#excluded + 1] = camera end
    VisibilityParams.FilterDescendantsInstances = excluded
end

-- Check the real line of sight: the first ray hit must belong to a valid
-- target body part. A wall or a different character wins the ray and blocks aim.
-- Return the ray's actual surface impact, not a through-wall predicted point.
local function ProbeBodyPoint(origin, position, humanoid, maxRange, budget)
    local displacement = position - origin
    local distance = displacement.Magnitude
    if distance < 0.01 or (maxRange and distance > maxRange + 0.01) then
        return nil
    end
    if budget.Remaining <= 0 then return nil end
    budget.Remaining -= 1
    local result = Workspace:Raycast(origin, displacement.Unit * (distance + 0.05), VisibilityParams)
    if result and TargetNameSet[result.Instance.Name]
        and IsTargetBodyPart(result.Instance, humanoid) then
        if maxRange and (result.Position - origin).Magnitude > maxRange + 0.01 then
            return nil
        end
        return result.Instance, result.Position
    end
    return nil
end

local function FindVisibleBodyPoint(origin, part, humanoid, maxRange, budget)
    local hitPart, point = ProbeBodyPoint(origin, part.Position, humanoid, maxRange, budget)
    if hitPart then return hitPart, point end

    -- A part's center may be concealed by a corner while its edges are exposed.
    -- Sample four inset points on its actual oriented geometry before failing.
    local right = part.CFrame.RightVector * (part.Size.X * 0.32)
    local up = part.CFrame.UpVector * (part.Size.Y * 0.32)
    hitPart, point = ProbeBodyPoint(origin, part.Position + right, humanoid, maxRange, budget)
    if hitPart then return hitPart, point end
    hitPart, point = ProbeBodyPoint(origin, part.Position - right, humanoid, maxRange, budget)
    if hitPart then return hitPart, point end
    hitPart, point = ProbeBodyPoint(origin, part.Position + up, humanoid, maxRange, budget)
    if hitPart then return hitPart, point end
    return ProbeBodyPoint(origin, part.Position - up, humanoid, maxRange, budget)
end

local function GetClosestTarget(origin, maxRange)
    if SevenM.Destroyed or not SevenM.Config.Enabled then return nil end
    local camera = Workspace.CurrentCamera
    if not camera then return nil end
    origin = typeof(origin) == "Vector3" and origin or camera.CFrame.Position
    if type(maxRange) ~= "number" or maxRange <= 0 then maxRange = nil end

    local now = os.clock()
    local snapshot = AimCache.Snapshot
    if snapshot.Version == RegistryVersion
        and snapshot.Camera == camera
        and snapshot.Selection == SevenM.Config.TargetPart
        and snapshot.AdaptiveAim == SevenM.Config.AdaptiveAim
        and snapshot.FOV == SevenM.Config.FOV
        and snapshot.MaxRange == maxRange
        and snapshot.Origin and (snapshot.Origin - origin).Magnitude < 0.2
        and now - snapshot.At < (1 / 30) then
        local previous = snapshot.Part
        if not previous or (snapshot.Humanoid
            and snapshot.Humanoid.Health > 0
            and previous:IsDescendantOf(Workspace)) then
            return previous, snapshot.HitPosition, snapshot.Humanoid
        end
    end

    if SevenM.Config.AdaptiveAim then UpdateVisibilityFilter(camera) end
    local center = camera.ViewportSize * 0.5
    local closest, closestPosition, closestHumanoid = nil, nil, nil
    local closestDistance = SevenM.Config.FOV
    -- Bound raycasts under crowded maps; a failed visibility test falls back
    -- to the game's original aim rather than inventing an unobstructed hit.
    local rayBudget = {Remaining = 100}

    local function TryPart(part, candidate)
        if not part or not part:IsDescendantOf(candidate.Model)
            or not IsTargetBodyPart(part, candidate.Humanoid) then
            return false
        end
        local screen, onScreen = camera:WorldToViewportPoint(part.Position)
        if not onScreen or screen.Z <= 0 then return false end
        local distance = (Vector2.new(screen.X, screen.Y) - center).Magnitude
        if distance >= closestDistance then return false end

        local actualPart, hitPosition
        if SevenM.Config.AdaptiveAim then
            actualPart, hitPosition = FindVisibleBodyPoint(origin, part, candidate.Humanoid, maxRange, rayBudget)
            if not actualPart then return false end
        else
            if maxRange and (part.Position - origin).Magnitude > maxRange then
                return false
            end
            actualPart, hitPosition = part, part.Position
        end
        local hitScreen, hitOnScreen = camera:WorldToViewportPoint(hitPosition)
        if not hitOnScreen or hitScreen.Z <= 0 then return false end
        local hitDistance = (Vector2.new(hitScreen.X, hitScreen.Y) - center).Magnitude
        if hitDistance >= closestDistance then return false end

        closest, closestPosition, closestHumanoid = actualPart, hitPosition, candidate.Humanoid
        closestDistance = hitDistance
        return true
    end

    for _, candidate in ipairs(GetAimCandidates(now)) do
        if candidate.Humanoid.Health <= 0
            or not candidate.Model:IsDescendantOf(Workspace) then
            continue
        end
        -- Preserve the requested body part as first choice per target, then
        -- fall back through the remaining R6/R15 parts that a ray can hit.
        local found = TryPart(candidate.Part, candidate)
        if SevenM.Config.AdaptiveAim and not found then
            for _, name in ipairs(TargetOrder) do
                local part = candidate.Parts[name]
                if part and part ~= candidate.Part and TryPart(part, candidate) then
                    break
                end
            end
        end
    end

    snapshot.Part = closest
    snapshot.HitPosition = closestPosition
    snapshot.Humanoid = closestHumanoid
    snapshot.Camera = camera
    snapshot.At = now
    snapshot.Version = RegistryVersion
    snapshot.Selection = SevenM.Config.TargetPart
    snapshot.AdaptiveAim = SevenM.Config.AdaptiveAim
    snapshot.FOV = SevenM.Config.FOV
    snapshot.Origin = origin
    snapshot.MaxRange = maxRange
    return closest, closestPosition, closestHumanoid
end

local function DescribeRig(model, humanoid, owner)
    -- The part references and skeleton do not change every frame. Cache them
    -- instead of repeatedly doing recursive part searches for every ESP update.
    local cached = RigCache[model]
    if cached and cached.Humanoid == humanoid and cached.Root
        and cached.Root:IsDescendantOf(model) then
        local data = cached.Data
        data.Player = owner
        data.Name = owner and owner.Name or model.Name
        data.DisplayName = owner and owner.DisplayName or model.Name
        data.Team = owner and owner.Team or nil
        data.Health = humanoid.Health
        data.MaxHealth = humanoid.MaxHealth
        return data
    end

    -- The renderer receives both ordinary Parts and MeshParts.
    local parts = GetParts(model)

    local head = parts.Head
    local root = parts.HumanoidRootPart or parts.UpperTorso
        or parts.LowerTorso or parts.Torso or head
    if not root then return nil end

    local body = {}
    local seen = {}
    for _, name in ipairs(ESPBodyOrder) do
        local part = parts[name]
        if part and part.Transparency < 1 and not seen[part] then
            seen[part] = true
            body[#body + 1] = part
        end
    end
    -- Do not force an invisible root into chams when no visible Parts exist.

    local skeleton = {}
    for _, edge in ipairs(ESPSkeletonEdges) do
        local a, b = parts[edge[1]], parts[edge[2]]
        if a and b and a ~= b then
            skeleton[#skeleton + 1] = {a, b}
        end
    end

    -- Bounds are intentionally not based on animated hands/arms. The renderer
    -- still receives the whole visible body for skeletons and chams.
    local bounds = {}
    for _, name in ipairs(ESPBoundsOrder) do
        local part = parts[name]
        if part and part.Transparency < 1 then
            bounds[#bounds + 1] = part
        end
    end
    if #bounds == 0 then bounds[1] = root end

    -- ChamsTargets is consumed by femutility ESP:GetShaderTargets(); its
    -- shader and mesh chams systems own the visuals and their global settings.
    -- Avoid adding the often-invisible HumanoidRootPart as a second shader
    -- primitive: femutility still gets Root separately for tracking.
    local chams = body

    local descriptor = {
        Model = model,
        Player = owner,
        Name = owner and owner.Name or model.Name,
        DisplayName = owner and owner.DisplayName or model.Name,
        Team = owner and owner.Team or nil,
        Parts = parts,
        Head = head,
        Root = root,
        BodyParts = body,
        BoundsParts = bounds,
        ChamsTargets = chams,
        Skeleton = skeleton,
        Health = humanoid.Health,
        MaxHealth = humanoid.MaxHealth,
    }
    RigCache[model] = {Humanoid = humanoid, Root = root, Data = descriptor}
    return descriptor
end

-- Feed the original femutility ESP renderer, as BRM5 does. Unknown owners
-- stay as model-backed ESP entities rather than being dropped from the list.
function SevenM:GetESPModels()
    if self.Destroyed then return {} end

    local now = os.clock()
    if CachedESPModels and CachedESPVersion == RegistryVersion
        and now - LastESPSnapshot < ESPRefreshInterval then
        return CachedESPModels
    end

    local models = {}
    local owners = {}
    local character = LocalPlayer.Character
    for humanoid in pairs(TrackedHumanoids) do
        if IsValidHumanoid(humanoid) then
            local model = humanoid.Parent
            -- Do not publish duplicated local avatars even if their owner
            -- attributes are present only on an ancestor folder.
            if model ~= character then
                local owner = ResolveOwner(model)
                if owner ~= LocalPlayer then
                    local descriptor = DescribeRig(model, humanoid, owner)
                    if descriptor then
                        models[#models + 1] = descriptor
                        if owner then owners[owner] = descriptor end
                    end
                end
            end
        end
    end

    CachedESPModels = models
    CachedESPOwners = owners
    CachedESPVersion = RegistryVersion
    LastESPSnapshot = now
    return models
end

function SevenM:GetCharacterData(player)
    if self.Destroyed or typeof(player) ~= "Instance"
        or not player:IsA("Player") or player == LocalPlayer then
        return nil
    end
    self:GetESPModels()
    return CachedESPOwners[player]
end

function SevenM:GetCharacter(player)
    local data = self:GetCharacterData(player)
    return data and data.Model or nil
end

function SevenM:GetAimPosition(player, selection)
    local data = self:GetCharacterData(player)
    if not data then return nil end
    local part = data.Parts[selection]
    if not part and selection == "Root" then part = data.Root end
    if not part then part = data.Head or data.Root end
    if not part then return nil end
    return part.Position, data.Model, part
end

local CachedResolvers
function SevenM:GetResolvers()
    if CachedResolvers then return CachedResolvers end
    CachedResolvers = {
        Character = function(player) return SevenM:GetCharacter(player) end,
        CharacterData = function(player) return SevenM:GetCharacterData(player) end,
        Models = function() return SevenM:GetESPModels() end,
        Aim = function(player, selection)
            return SevenM:GetAimPosition(player, selection)
        end,
    }
    return CachedResolvers
end

-- Embedded OGG audio converted from the supplied WAV files. No HTTP audio host.
-- Local audio playback requires the executor's writefile + getcustomasset/getsynasset.
local HitSoundBase64 = {
    Minecraft = [[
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
]],
    Click = [[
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
]]
}
local Base64Map = {}
for index = 1, #"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/" do
    Base64Map[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", index)] = index - 1
end

local function DecodeBase64(input)
    local buffer, bits, output = 0, 0, {}
    for index = 1, #input do
        local value = Base64Map[string.byte(input, index)]
        if value then
            buffer = buffer * 64 + value
            bits += 6
            if bits >= 8 then
                bits -= 8
                output[#output + 1] = string.char(math.floor(buffer / 2 ^ bits) % 256)
                buffer %= 2 ^ bits
            end
        end
    end
    return table.concat(output)
end

local WarnedAudio = false
local function EnsureSoundPool(name)
    local existing = SoundPools[name]
    if existing then return existing end
    local customAsset = getcustomasset or getsynasset
    if type(writefile) ~= "function" or type(customAsset) ~= "function" then
        if not WarnedAudio then
            warn("[SevenM] Local hit sounds need writefile and getcustomasset/getsynasset")
            WarnedAudio = true
        end
        return nil
    end
    local payload = HitSoundBase64[name]
    if not payload then return nil end
    local path = "femutility_sevenm_hit_" .. string.lower(name) .. "_v2.ogg"
    local ok, asset = pcall(function()
        if type(isfile) ~= "function" or not isfile(path) then
            writefile(path, DecodeBase64(payload))
        end
        return customAsset(path)
    end)
    if not ok or type(asset) ~= "string" or asset == "" then
        if not WarnedAudio then
            warn("[SevenM] Cannot load embedded hit sound: " .. tostring(asset))
            WarnedAudio = true
        end
        return nil
    end
    local pool = {Sounds = {}, Cursor = 0}
    for index = 1, 4 do
        local sound = Instance.new("Sound")
        sound.Name = "SevenMHit_" .. name
        sound.SoundId = asset
        sound.Volume = SevenM.Config.HitSoundVolume / 100
        OwnHitSounds[sound] = true
        sound.Parent = SoundService
        pool.Sounds[index] = sound
    end
    SoundPools[name] = pool
    return pool
end

local LastHitPlayed = 0
local function PlayHitSound()
    if not SevenM.Config.Enabled or not SevenM.Config.HitSounds then return end
    local now = os.clock()
    if now - LastHitPlayed < 0.055 then return end
    LastHitPlayed = now
    local pool = EnsureSoundPool(SevenM.Config.HitSound)
    if not pool then return end
    pool.Cursor = pool.Cursor % #pool.Sounds + 1
    local sound = pool.Sounds[pool.Cursor]
    sound.Volume = SevenM.Config.HitSoundVolume / 100
    sound.TimePosition = 0
    sound:Play()
end

-- A predicted shot by itself does NOT prove damage. Only play if a Humanoid
-- actually loses replicated health shortly afterwards. This is an association
-- heuristic; the game's server still decides damage and source attribution.
local function MarkPotentialHit(humanoid)
    if not humanoid or humanoid.Health <= 0 then return end
    HitWindow[humanoid] = os.clock() + 0.9
    if HitConnections[humanoid] then return end
    local previousHealth = humanoid.Health
    HitConnections[humanoid] = humanoid.HealthChanged:Connect(function(health)
        local now = os.clock()
        if health < previousHealth - 0.001 and now <= (HitWindow[humanoid] or 0)
            and humanoid:IsDescendantOf(Workspace) then
            PlayHitSound()
        end
        previousHealth = health
    end)
end

local function NewVisual(kind, settings)
    if not Drawing or type(Drawing.new) ~= "function" then return nil end
    local ok, drawing = pcall(Drawing.new, kind)
    if not ok or not drawing then return nil end
    for property, value in pairs(settings) do drawing[property] = value end
    VisualDrawings[#VisualDrawings + 1] = drawing
    return drawing
end

-- Precompute unit-circle coordinates once; shader-like shimmer is applied by
-- a traveling accent highlight, matching femutility's moving gradient style.
local CircleUnitSegments = {}
local SegmentCount = 72
for index = 1, SegmentCount do
    local a = (index - 1) * math.pi * 2 / SegmentCount
    local b = index * math.pi * 2 / SegmentCount
    CircleUnitSegments[index] = {
        From = Vector2.new(math.cos(a), math.sin(a)),
        To = Vector2.new(math.cos(b), math.sin(b)),
    }
end
local SnapSegmentCount = 14
local function AnimateSegments(phase)
    local accent = Context and Context.ESP and Context.ESP.Config
        and Context.ESP.Config.AccentColor or Color3.fromRGB(211, 154, 174)
    if typeof(accent) ~= "Color3" then accent = Color3.fromRGB(211, 154, 174) end
    local dark = Color3.fromRGB(15, 15, 20)
    local function Shimmer(t, travel)
        local distance = math.abs(t - travel)
        distance = math.min(distance, 1 - distance)
        local glow = math.exp(-((distance / 0.14) ^ 2))
        return dark:Lerp(accent, 0.24 + 0.76 * glow), 0.46 + 0.54 * glow
    end
    for index, line in ipairs(FOVSegments) do
        local t = (index - 0.5) / SegmentCount
        line.Color, line.Transparency = Shimmer(t, phase)
    end
    for index, line in ipairs(SnapSegments) do
        local t = (index - 0.5) / SnapSegmentCount
        line.Color, line.Transparency = Shimmer(t, phase)
    end
end

local function CreateVisuals()
    FOVOutline = NewVisual("Circle", {
        Thickness = 3, NumSides = 100, Radius = SevenM.Config.FOV,
        Filled = false, Visible = false, ZIndex = 998,
        Transparency = 0.28, Color = Color3.fromRGB(3, 3, 8),
    })
    SnapOutline = NewVisual("Line", {
        Thickness = 3.5, Visible = false, ZIndex = 998,
        Transparency = 0.30, Color = Color3.fromRGB(3, 3, 8),
    })
    for index = 1, SegmentCount do
        local line = NewVisual("Line", {
            Thickness = 1.45, Visible = false, ZIndex = 999,
            Transparency = 0.6, Color = Color3.fromRGB(211, 154, 174),
        })
        if line then FOVSegments[index] = line end
    end
    for index = 1, SnapSegmentCount do
        local line = NewVisual("Line", {
            Thickness = 1.4, Visible = false, ZIndex = 999,
            Transparency = 0.6, Color = Color3.fromRGB(211, 154, 174),
        })
        if line then SnapSegments[index] = line end
    end
    local lastGradientUpdate = -math.huge
    AimConnections[#AimConnections + 1] = RunService.RenderStepped:Connect(function()
        local camera = Workspace.CurrentCamera
        local active = not SevenM.Destroyed and SevenM.Config.Enabled and camera ~= nil
        local showFOV = active and SevenM.Config.ShowFOV
        local showLine = active and SevenM.Config.Snaplines
        local center = camera and camera.ViewportSize * 0.5
        if FOVOutline then
            FOVOutline.Visible = showFOV
            if showFOV then
                FOVOutline.Position = center
                FOVOutline.Radius = SevenM.Config.FOV
            end
        end
        for index, line in ipairs(FOVSegments) do
            line.Visible = showFOV
            if showFOV then
                local pair = CircleUnitSegments[index]
                line.From = center + pair.From * SevenM.Config.FOV
                line.To = center + pair.To * SevenM.Config.FOV
            end
        end
        local targetPoint
        if showLine then
            local target = GetClosestTarget()
            if target and target.Parent then
                local screen, visible = camera:WorldToViewportPoint(target.Position)
                if visible and screen.Z > 0 then
                    targetPoint = Vector2.new(screen.X, screen.Y)
                end
            end
        end
        showLine = showLine and targetPoint ~= nil
        if SnapOutline then
            SnapOutline.Visible = showLine
            if showLine then
                SnapOutline.From = center
                SnapOutline.To = targetPoint
            end
        end
        for index, line in ipairs(SnapSegments) do
            line.Visible = showLine
            if showLine then
                local a, b = (index - 1) / SnapSegmentCount, index / SnapSegmentCount
                line.From = center:Lerp(targetPoint, a)
                line.To = center:Lerp(targetPoint, b)
            end
        end
        if showFOV or showLine then
            local now = os.clock()
            if now - lastGradientUpdate > 1 / 30 then
                lastGradientUpdate = now
                AnimateSegments((now / 3.8) % 1)
            end
        end
    end)
end

local function FindWeaponAimRay()
    local scripts = LocalPlayer:FindFirstChild("PlayerScripts")
    local app = scripts and scripts:FindFirstChild("App")
    local modules = app and app:FindFirstChild("Modules")
    local weapon = modules and modules:FindFirstChild("Weapon")
    local moduleScript = weapon and weapon:FindFirstChild("WeaponAimRay")
    return moduleScript and moduleScript:IsA("ModuleScript") and moduleScript or nil
end

local function StopAim()
    if WeaponAimRay and WeaponAimRay.direction == HookedDirection then
        WeaponAimRay.direction = OriginalDirection
    end
    if WeaponAimRay and WeaponAimRay.predictEnd == HookedPredictEnd then
        WeaponAimRay.predictEnd = OriginalPredictEnd
    end
    WeaponAimRay = nil
    OriginalDirection = nil
    HookedDirection = nil
    OriginalPredictEnd = nil
    HookedPredictEnd = nil
    for _, connection in ipairs(AimConnections) do
        connection:Disconnect()
    end
    table.clear(AimConnections)
    for _, drawing in ipairs(VisualDrawings) do
        pcall(function() drawing:Remove() end)
    end
    table.clear(VisualDrawings)
    table.clear(FOVSegments)
    table.clear(SnapSegments)
    FOVOutline = nil
    SnapOutline = nil
    table.clear(HitWindow)
    InvalidateAimCache()
end

local function StartAim()
    if WeaponAimRay then return end
    local moduleScript = AimCache.WeaponScript
    if not moduleScript or not moduleScript:IsDescendantOf(game) then
        moduleScript = FindWeaponAimRay()
    end
    assert(moduleScript, "SevenM: WeaponAimRay module unavailable")

    if moduleScript ~= AimCache.WeaponScript or not AimCache.WeaponModule then
        AimCache.WeaponModule = require(moduleScript)
        AimCache.WeaponScript = moduleScript
    end
    local module = AimCache.WeaponModule
    assert(type(module) == "table" and type(module.direction) == "function",
        "SevenM: WeaponAimRay.direction unavailable")
    assert(type(module.predictEnd) == "function",
        "SevenM: WeaponAimRay.predictEnd unavailable")

    local original = module.direction
    local originalPredict = module.predictEnd
    local replacement = function(runtime)
        if SevenM.Destroyed or not SevenM.Config.Enabled
            or type(runtime) ~= "table" then
            return original(runtime)
        end
        local originPart = runtime.head
        if typeof(originPart) ~= "Instance" or not originPart:IsA("BasePart") then
            return original(runtime)
        end
        local target, targetPosition = GetClosestTarget(originPart.Position)
        if not target or not targetPosition then return original(runtime) end
        local displacement = targetPosition - originPart.Position
        if displacement.Magnitude <= 0.001 then return original(runtime) end
        return displacement.Unit
    end

    -- Preserve the game's original prediction/collision path. This hook only
    -- associates a plausible visible shot with a later replicated health drop;
    -- it cannot force a hit or route a bullet through an obstacle.
    local replacementPredict = function(origin, direction, length)
        if not SevenM.Destroyed and SevenM.Config.Enabled
            and SevenM.Config.HitSounds
            and typeof(origin) == "Vector3" and typeof(direction) == "Vector3"
            and type(length) == "number" and length > 0 then
            local maxDistance = direction.Magnitude * length
            if maxDistance > 0.01 then
                local target, targetPosition, humanoid = GetClosestTarget(origin, maxDistance)
                if target and targetPosition and humanoid then
                    local towardHit = targetPosition - origin
                    -- Do not link health changes to an unrelated ray, such as
                    -- a camera hover or another weapon's separate prediction.
                    if towardHit.Magnitude > 0.01
                        and towardHit.Unit:Dot(direction.Unit) > 0.98 then
                        MarkPotentialHit(humanoid)
                    end
                end
            end
        end
        return originalPredict(origin, direction, length)
    end

    WeaponAimRay = module
    OriginalDirection = original
    HookedDirection = replacement
    OriginalPredictEnd = originalPredict
    HookedPredictEnd = replacementPredict
    module.direction = replacement
    module.predictEnd = replacementPredict

    CreateVisuals()
end

-- Weapon config adjustments are cached per ModuleScript. The original numbers
-- are captured once and restored when a toggle is disabled or SevenM unloads.
-- These are *local require() tables*, not server-authoritative gun state.
local WeaponStats = {
    Folder = nil,
    Records = setmetatable({}, {__mode = "k"}),
    FolderConnection = nil,
    ScanActive = false,
}

local function AnyWeaponStatEnabled()
    return SevenM.Config.NoRecoil or SevenM.Config.FastFire
end

local function ApplyWeaponRecord(record)
    local config = record.Config
    local before = record.Before

    local ok, err = pcall(function()
        if type(config.recoil) == "table" then
            for key, originalValue in pairs(before.Recoil) do
                config.recoil[key] = SevenM.Config.NoRecoil and 0 or originalValue
            end
        end
        config.fireMode = SevenM.Config.FastFire and "Auto" or before.FireMode
        config.rpm = SevenM.Config.FastFire and 1200 or before.RPM
    end)

    if not ok and not record.Warned then
        record.Warned = true
        warn("[SevenM] Cannot modify weapon configuration: " .. tostring(err))
    end
end

local function CaptureWeaponModule(moduleScript)
    if SevenM.Destroyed or not moduleScript:IsA("ModuleScript") then return end
    local existing = WeaponStats.Records[moduleScript]
    if existing then
        ApplyWeaponRecord(existing)
        return
    end

    -- Requiring the public config is normally cheap after the first call,
    -- because Roblox caches the module's returned table.
    local ok, config = pcall(require, moduleScript)
    if not ok or type(config) ~= "table" then return end

    local recoil = {}
    if type(config.recoil) == "table" then
        for key, value in pairs(config.recoil) do
            if type(value) == "number" then
                recoil[key] = value
            end
        end
    end

    local record = {
        Config = config,
        Before = {
            Recoil = recoil,
            FireMode = config.fireMode,
            RPM = config.rpm,
        },
        Warned = false,
    }
    WeaponStats.Records[moduleScript] = record
    ApplyWeaponRecord(record)
end

local function RefreshWeaponStats()
    for _, record in pairs(WeaponStats.Records) do
        ApplyWeaponRecord(record)
    end

    if SevenM.Destroyed or not AnyWeaponStatEnabled()
        or not WeaponStats.Folder or WeaponStats.ScanActive then
        return
    end

    WeaponStats.ScanActive = true
    task.spawn(function()
        local folder = WeaponStats.Folder
        for index, child in ipairs(folder:GetChildren()) do
            if SevenM.Destroyed then break end
            if not AnyWeaponStatEnabled() then break end
            if child:IsA("ModuleScript") then
                CaptureWeaponModule(child)
            end
            if index % 8 == 0 then task.wait() end
        end
        WeaponStats.ScanActive = false
    end)
end

-- Hit-sound isolation: mute every Sound/AudioPlayer belonging to the current
-- game while the HitSounds toggle is on, but never touch SevenM's own hits.
-- Only Volume is changed, so running playback is not interrupted and the
-- original (or most recently game-authored) volume is restored when disabled.
local GameAudioMute = {
    Enabled = false,
    Tracked = setmetatable({}, {__mode = "k"}),
    AddedConnection = nil,
    ScanTask = nil,
}

local function SetSourceVolume(source, entry, volume)
    if entry.Editing or source.Volume == volume then return end
    entry.Editing = true
    pcall(function() source.Volume = volume end)
    entry.Editing = false
end

local function TrackGameAudio(source)
    if not (source:IsA("Sound") or source:IsA("AudioPlayer"))
        or OwnHitSounds[source] or GameAudioMute.Tracked[source] then
        return
    end
    local entry = {OriginalVolume = source.Volume, Editing = false}
    GameAudioMute.Tracked[source] = entry
    entry.Connection = source:GetPropertyChangedSignal("Volume"):Connect(function()
        if entry.Editing then return end
        local current = source.Volume
        if GameAudioMute.Enabled and not SevenM.Destroyed then
            -- Game scripts can still adjust their intended volume while muted.
            entry.OriginalVolume = current
            if current ~= 0 then SetSourceVolume(source, entry, 0) end
        else
            entry.OriginalVolume = current
        end
    end)
    if GameAudioMute.Enabled then SetSourceVolume(source, entry, 0) end
end

local function SetGameAudioMute(enabled)
    enabled = enabled == true and not SevenM.Destroyed
    if GameAudioMute.Enabled == enabled then return end
    GameAudioMute.Enabled = enabled
    if enabled then
        GameAudioMute.AddedConnection = game.DescendantAdded:Connect(function(instance)
            if GameAudioMute.Enabled then TrackGameAudio(instance) end
        end)
        -- Incremental walk avoids freezing the UI in maps with many instances.
        GameAudioMute.ScanTask = task.spawn(function()
            local queue = {game}
            local head = 1
            while head <= #queue and GameAudioMute.Enabled and not SevenM.Destroyed do
                local current = queue[head]
                head += 1
                if current ~= game then TrackGameAudio(current) end
                for _, child in ipairs(current:GetChildren()) do
                    queue[#queue + 1] = child
                end
                if head % 300 == 0 then task.wait() end
            end
            GameAudioMute.ScanTask = nil
        end)
    else
        if GameAudioMute.AddedConnection then
            GameAudioMute.AddedConnection:Disconnect()
            GameAudioMute.AddedConnection = nil
        end
        if GameAudioMute.ScanTask then
            pcall(task.cancel, GameAudioMute.ScanTask)
            GameAudioMute.ScanTask = nil
        end
        for source, entry in pairs(GameAudioMute.Tracked) do
            if entry.Connection then entry.Connection:Disconnect() end
            if source.Parent then SetSourceVolume(source, entry, entry.OriginalVolume) end
            GameAudioMute.Tracked[source] = nil
        end
    end
end

-- The existing default is HitSounds = true; apply the corresponding audio
-- state immediately instead of waiting for a user setting-change callback.
SetGameAudioMute(SevenM.Config.HitSounds)

-- Keep the existing weapon statistics pipeline independent of audio muting.
-- Weapon configs live in ReplicatedStorage.App.Config.Weapons.
task.defer(function()
    local app = ReplicatedStorage:WaitForChild("App", 10)
    local configs = app and app:WaitForChild("Config", 10)
    local weaponConfigs = configs and configs:WaitForChild("Weapons", 10)
    if SevenM.Destroyed then return end
    if weaponConfigs then
        WeaponStats.Folder = weaponConfigs
        WeaponStats.FolderConnection = weaponConfigs.ChildAdded:Connect(function(child)
            if AnyWeaponStatEnabled() and child:IsA("ModuleScript") then
                task.defer(CaptureWeaponModule, child)
            end
        end)
        RefreshWeaponStats()
    end
end)

function SevenM:Set(key, value)
    assert(not self.Destroyed, "SevenM module destroyed")
    assert(self.Config[key] ~= nil, "Unknown SevenM setting: " .. tostring(key))

    if key == "Enabled" then
        value = value == true
        if value ~= self.Config.Enabled then
            if value then
                StartAim()
                self.Config.Enabled = true
            else
                self.Config.Enabled = false
                StopAim()
            end
        end
    elseif key == "FOV" then
        self.Config.FOV = math.clamp(math.floor((tonumber(value) or 150) + 0.5), 25, 600)
        InvalidateAimCache()
    elseif key == "TargetPart" then
        assert(table.find(TargetOrder, value), "Invalid SevenM target part")
        self.Config.TargetPart = value
        InvalidateAimCache()
    elseif key == "NoRecoil" or key == "FastFire" then
        self.Config[key] = value == true
        RefreshWeaponStats()
    elseif key == "HitSounds" then
        self.Config.HitSounds = value == true
        SetGameAudioMute(self.Config.HitSounds)
    elseif key == "HitSound" then
        assert(value == "Minecraft" or value == "Click", "Invalid SevenM hit sound")
        self.Config.HitSound = value
    elseif key == "HitSoundVolume" then
        self.Config.HitSoundVolume = math.clamp(math.floor((tonumber(value) or 60) + 0.5), 0, 100)
    else
        self.Config[key] = value == true
    end
    return self.Config[key]
end

function SevenM:Destroy()
    if self.Destroyed then return end
    self.Destroyed = true
    self.Config.Enabled = false
    StopAim()

    -- Undo local config modifications before the module is unloaded.
    self.Config.NoRecoil = false
    self.Config.FastFire = false
    for _, record in pairs(WeaponStats.Records) do
        ApplyWeaponRecord(record)
    end
    if WeaponStats.FolderConnection then
        WeaponStats.FolderConnection:Disconnect()
        WeaponStats.FolderConnection = nil
    end
    table.clear(WeaponStats.Records)

    self.Config.HitSounds = false
    SetGameAudioMute(false)

    for humanoid, connection in pairs(HitConnections) do
        connection:Disconnect()
        HitConnections[humanoid] = nil
    end
    for _, pool in pairs(SoundPools) do
        for _, sound in ipairs(pool.Sounds) do sound:Destroy() end
    end
    table.clear(SoundPools)
    table.clear(HitWindow)
    for _, connection in ipairs(Connections) do
        connection:Disconnect()
    end
    table.clear(Connections)
    if InitialScan and coroutine.status(InitialScan) ~= "dead" then
        pcall(task.cancel, InitialScan)
    end
    table.clear(TrackedHumanoids)
    table.clear(RigCache)
    table.clear(AimCache.PartsByModel)
    table.clear(AimCache.Candidates)
    AimCache.WeaponModule = nil
    AimCache.WeaponScript = nil
    CachedResolvers = nil
    table.clear(OwnerCache)
    table.clear(CachedESPOwners)
    CachedESPModels = nil
end

return SevenM
