local Context = ...
-- FEMUTILITY / fc.luau - V12 (3 direct-function hooks only)
-- One Silent Aim toggle controls predictShot, aimCFrame and ShotDirection.compute.
-- No __namecall, network hook, RemoteEvent replacement, or extra hook method.
-- Keeps native-hitbox targeting, cached rigs, and gradient FOV/snaplines.
-- Hitchance is the percentage of eligible shots for which redirection is attempted;
-- it is NOT the server-confirmed hit percentage.
-- A clean rejoin is required to remove hooks from previous versions.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

local TARGET_INTERVAL = 1 / 25
local PLAYER_INTERVAL = 0.25
local RIG_INTERVAL = 0.50
local MAX_SNAPSHOT_AGE = 0.16
local MAX_RAYS = 24
local MAX_HITBOX_TESTS_PER_SCAN = 125
local MAX_TARGET_CANDIDATES = 12
local CONE_TANGENT = math.tan(math.rad(0.35))
local CONE_OFFSETS = {
    Vector2.new(1, 0), Vector2.new(-1, 0),
    Vector2.new(0, 1), Vector2.new(0, -1),
}
local PARTS = {
    "UpperTorso", "Head", "HumanoidRootPart", "LowerTorso", "Torso",
    "ColliderMid", "ColliderTop", "ColliderBottom",
}
local PART_LOOKUP = {}
for _, name in ipairs(PARTS) do PART_LOOKUP[name] = true end

local RigCache = setmetatable({}, {__mode = "k"})
local PlayerList = {}
local PlayerListTime = -math.huge
local Candidates = {}
local HitboxModule = nil
local HitboxSettings = nil
local HitboxLoadError = nil

local function loadHitboxSupport()
    local shared = ReplicatedStorage:FindFirstChild("Shared")
    local logic = shared and shared:FindFirstChild("Logic")
    local hitboxSource = logic and logic:FindFirstChild("Hitbox")
    local configSource = logic and logic:FindFirstChild("HitboxConfig")
    if not hitboxSource or not configSource then
        HitboxLoadError = "Hitbox or HitboxConfig module missing"
        return false
    end
    local okHitbox, hitbox = pcall(require, hitboxSource)
    local okConfig, config = pcall(require, configSource)
    if not okHitbox or type(hitbox) ~= "table"
        or type(hitbox.boxes) ~= "function" or type(hitbox.raycast) ~= "function"
        or not okConfig or type(config) ~= "table" then
        HitboxLoadError = "Hitbox modules unavailable in this execution context"
        return false
    end
    HitboxModule = hitbox
    HitboxSettings = config
    HitboxLoadError = nil
    return true
end

local RayParams = RaycastParams.new()
RayParams.FilterType = Enum.RaycastFilterType.Exclude
RayParams.IgnoreWater = true
RayParams.RespectCanCollide = true

local FC = {
    Name = "fc",
    Destroyed = false,
    Config = {
        Enabled = false,
        FOV = 150,
        ShowFOV = true,
        Snaplines = false,
        TargetPart = "UpperTorso",
        AdaptiveAim = true,
        TeamCheck = true,
        VisibilityCheck = true,
        Prediction = 0,
        HitboxAlign = true,
        HitChance = 100,
    },
    Controls = {
        {Key = "Enabled", Type = "Toggle", Name = "Silent aim"},
        {Key = "FOV", Type = "Slider", Name = "Silent FOV", Min = 25, Max = 600, Step = 1},
        {Key = "ShowFOV", Type = "Toggle", Name = "Show FOV"},
        {Key = "Snaplines", Type = "Toggle", Name = "Silent aim snaplines"},
        {Key = "TargetPart", Type = "Dropdown", Name = "Target part", Values = PARTS},
        {Key = "AdaptiveAim", Type = "Toggle", Name = "Fallback to other named parts"},
        {Key = "TeamCheck", Type = "Toggle", Name = "Team check"},
        {Key = "VisibilityCheck", Type = "Toggle", Name = "Visibility check"},
        {Key = "Prediction", Type = "Slider", Name = "Prediction", Min = 0, Max = 0.2, Step = 0.005},
        {Key = "HitboxAlign", Type = "Toggle", Name = "Align to actual hitbox"},
        {Key = "HitChance", Type = "Slider", Name = "Hit chance", Min = 0, Max = 100, Step = 1},
    },
    Stats = {
        Scans = 0, Raycasts = 0, RigCacheHits = 0, RigCacheBuilds = 0,
        ShotsRedirected = 0, HitChanceSkipped = 0,
        SnapshotUpdates = 0, TargetPart = nil,
        HitboxTests = 0, HitboxMatches = 0, HitboxError = nil,
        ConeCoverage = 0, ConeChecked = 0, LastSelectionScore = nil,
        HookInstalled = false, HookError = nil,
        PredictHookInstalled = false, AimHookInstalled = false,
        ComputeHookInstalled = false,
        PredictCalls = 0, AimCalls = 0, ComputeCalls = 0,
        HardRedirects = 0, VisualSyncs = 0,
        ExpiredTickets = 0, MissingTarget = 0, HookContextError = nil,
        VisualError = nil, LastError = nil,
        MenuHiddenFrames = 0,
    },
    _cached = nil,
    _heartbeat = nil,
    _render = nil,
    _elapsed = 0,
}

local function finiteNumber(x)
    return type(x) == "number" and x == x and math.abs(x) < math.huge
end

local function finiteVector(x)
    return typeof(x) == "Vector3"
        and finiteNumber(x.X) and finiteNumber(x.Y) and finiteNumber(x.Z)
end

local function getPlayers(now)
    if now - PlayerListTime >= PLAYER_INTERVAL then
        PlayerList = Players:GetPlayers()
        PlayerListTime = now
    end
    return PlayerList
end

local function teammates(player)
    return LocalPlayer.Team ~= nil and not LocalPlayer.Neutral
        and not player.Neutral and LocalPlayer.Team == player.Team
end

local function getRig(player, now)
    local character = player.Character
    local cached = RigCache[player]
    if cached and cached.Character == character and cached.Model.Parent
        and now < cached.ValidUntil then
        FC.Stats.RigCacheHits += 1
        return cached
    end

    local model = character
    local esp = Context and Context.ESP
    if esp and type(esp.GetCharacterData) == "function" then
        local success, data = pcall(esp.GetCharacterData, esp, player)
        if success and type(data) == "table" and typeof(data.Model) == "Instance"
            and data.Model:IsA("Model") and data.Model.Parent then
            model = data.Model
        end
    end
    if not model or not model.Parent then
        RigCache[player] = nil
        return nil
    end

    local parts = {}
    for _, child in ipairs(model:GetChildren()) do
        if child:IsA("BasePart") and PART_LOOKUP[child.Name] then
            parts[child.Name] = child
        end
    end
    local result = {
        Character = character,
        Model = model,
        Humanoid = model:FindFirstChildOfClass("Humanoid"),
        Parts = parts,
        ValidUntil = now + RIG_INTERVAL,
    }
    RigCache[player] = result
    FC.Stats.RigCacheBuilds += 1
    return result
end

local function rigAlive(rig)
    return rig and rig.Model and rig.Model.Parent and rig.Humanoid
        and rig.Humanoid.Parent == rig.Model and rig.Humanoid.Health > 0
end

-- Use approximate projected rectangular bounds rather than a huge sphere.
-- This makes near-crosshair selection more accurate for large custom parts.
local function partScore(camera, center, focal, part, fov)
    local projected = camera:WorldToViewportPoint(part.Position)
    if projected.Z <= 0.05 then return nil end

    local cf, size = part.CFrame, part.Size
    local right, up = camera.CFrame.RightVector, camera.CFrame.UpVector
    local ex = (math.abs(right:Dot(cf.RightVector)) * size.X
        + math.abs(right:Dot(cf.UpVector)) * size.Y
        + math.abs(right:Dot(cf.LookVector)) * size.Z) * 0.5
    local ey = (math.abs(up:Dot(cf.RightVector)) * size.X
        + math.abs(up:Dot(cf.UpVector)) * size.Y
        + math.abs(up:Dot(cf.LookVector)) * size.Z) * 0.5
    local scale = focal / projected.Z
    local dx = math.abs(projected.X - center.X)
    local dy = math.abs(projected.Y - center.Y)
    local nearX = math.max(0, dx - ex * scale)
    local nearY = math.max(0, dy - ey * scale)
    local distance = math.sqrt(nearX * nearX + nearY * nearY)
    if distance > fov then return nil end
    return distance + math.sqrt(dx * dx + dy * dy) * 0.025
end

local function getHitboxes(rig, now)
    if not HitboxModule or not HitboxSettings then return nil end
    local root = rig.Parts.HumanoidRootPart
    if not root or not root.Parent then return nil end

    local cf = root.CFrame
    local crouched = rig.Model:GetAttribute("Crouching") == true
    local config = Workspace:GetAttribute("HitboxRig") == "Vane"
        and HitboxSettings or (HitboxSettings.Slim or HitboxSettings)

    if rig.HitboxData and rig.LastHitboxCFrame == cf
        and rig.LastHitboxCrouch == crouched and rig.LastHitboxConfig == config
        and now - (rig.LastHitboxAt or 0) <= 0.04 then
        return rig.HitboxData
    end

    local ok, boxes = pcall(HitboxModule.boxes, cf, crouched, config)
    if not ok or not boxes then
        FC.Stats.HitboxError = tostring(boxes)
        return nil
    end
    rig.HitboxData = boxes
    rig.LastHitboxAt = now
    rig.LastHitboxCFrame = cf
    rig.LastHitboxCrouch = crouched
    rig.LastHitboxConfig = config
    return boxes
end

-- Evaluate the center ray plus four small angular offsets against a hitbox.
-- Prefer a point deep enough inside the target to tolerate small shot drift.
-- This is a geometric heuristic, not a prediction of the game's random spread.
local function coneCoverage(origin, point, boxes, budget)
    local delta = point - origin
    if delta.Magnitude <= 0.01 or budget.Count >= MAX_HITBOX_TESTS_PER_SCAN then
        return 0
    end
    local forward = delta.Unit
    local function rayHits(direction)
        if budget.Count >= MAX_HITBOX_TESTS_PER_SCAN then return false end
        budget.Count += 1
        FC.Stats.HitboxTests += 1
        local ok, hit, distance = pcall(HitboxModule.raycast, origin, direction, 1000, boxes)
        if not ok then
            FC.Stats.HitboxError = tostring(hit)
            return false
        end
        if hit and type(distance) == "number" and distance >= 0 and distance <= 1000 then
            FC.Stats.HitboxMatches += 1
            return true
        end
        return false
    end
    if not rayHits(forward) then return 0 end

    local reference = math.abs(forward.Y) < 0.9 and Vector3.yAxis or Vector3.xAxis
    local right = forward:Cross(reference).Unit
    local up = right:Cross(forward).Unit
    local coverage = 1
    for _, offset in ipairs(CONE_OFFSETS) do
        if rayHits((forward + right * (offset.X * CONE_TANGENT)
            + up * (offset.Y * CONE_TANGENT)).Unit) then
            coverage += 1
        end
    end
    return coverage
end

local function sampleAimPoints(candidate)
    local part = candidate.Part
    local root = candidate.Rig.Parts.HumanoidRootPart
    local samples = {{Point = part.Position, Anchor = part}}
    if root and root ~= part then
        local cf = root.CFrame
        local rootCenter = root.Position
        local upperTorso = candidate.Rig.Parts.UpperTorso
        if upperTorso and upperTorso ~= part then
            samples[#samples + 1] = {Point = upperTorso.Position, Anchor = upperTorso}
        end
        -- These are fallbacks for games whose damage hitboxes are positioned
        -- relative to HumanoidRootPart rather than the visual body meshes.
        samples[#samples + 1] = {Point = rootCenter + cf.UpVector * 0.65, Anchor = root}
        samples[#samples + 1] = {Point = rootCenter, Anchor = root}
        samples[#samples + 1] = {Point = rootCenter + cf.UpVector * 1.25, Anchor = root}
        samples[#samples + 1] = {Point = rootCenter + cf.RightVector * 0.4, Anchor = root}
        samples[#samples + 1] = {Point = rootCenter - cf.RightVector * 0.4, Anchor = root}
    end
    return samples
end

function FC:UpdateTarget()
    self.Stats.Scans += 1
    local camera = Workspace.CurrentCamera
    if not camera then self._cached = nil; return end
    local now = os.clock()
    local center = camera.ViewportSize * 0.5
    local focal = camera.ViewportSize.Y / (2 * math.tan(math.rad(camera.FieldOfView) * 0.5))
    local previous = self._cached
    local sourceOrigin = camera.CFrame.Position
    table.clear(Candidates)

    for _, player in ipairs(getPlayers(now)) do
        if player ~= LocalPlayer and (not self.Config.TeamCheck or not teammates(player)) then
            local rig = getRig(player, now)
            if rigAlive(rig) then
                for _, name in ipairs(PARTS) do
                    if name == self.Config.TargetPart or self.Config.AdaptiveAim then
                        local part = rig.Parts[name]
                        if part and part.Parent == rig.Model then
                            local score = partScore(camera, center, focal, part, self.Config.FOV)
                            if score then
                                -- Prefer the requested part but still allow a closer
                                -- valid hitbox when that part cannot be hit.
                                if name ~= self.Config.TargetPart then score += 32 end
                                if previous and previous.Player == player then score -= 15 end
                                if previous and previous.Part == part then score -= 9 end
                                Candidates[#Candidates + 1] = {
                                    Score = score, Part = part, Rig = rig, Player = player,
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(Candidates, function(a, b) return a.Score < b.Score end)

    local selected, rays = nil, 0
    local bestCoverage, bestScore = -1, math.huge
    local budget = {Count = 0}
    local attempted = 0

    for _, candidate in ipairs(Candidates) do
        attempted += 1
        if attempted > MAX_TARGET_CANDIDATES then break end
        if budget.Count >= MAX_HITBOX_TESTS_PER_SCAN then break end

        local boxes = self.Config.HitboxAlign and getHitboxes(candidate.Rig, now) or nil
        local samples = boxes and sampleAimPoints(candidate)
            or {{Point = candidate.Part.Position, Anchor = candidate.Part}}

        local filters = {candidate.Rig.Model, camera}
        if LocalPlayer.Character then filters[#filters + 1] = LocalPlayer.Character end
        RayParams.FilterDescendantsInstances = filters

        for _, sample in ipairs(samples) do
            if budget.Count >= MAX_HITBOX_TESTS_PER_SCAN then break end
            local point = sample.Point
            local diff = point - sourceOrigin
            if diff.Magnitude > 0.01 then
                local coverage = boxes and coneCoverage(sourceOrigin, point, boxes, budget) or 1
                -- Aim must intersect the real hitbox, but among intersections,
                -- prefer points with more angular room before missing.
                local competitive = coverage > bestCoverage
                    or (coverage == bestCoverage and candidate.Score < bestScore)
                if coverage > 0 and competitive then
                    local clear = true
                    if self.Config.VisibilityCheck then
                        if rays >= MAX_RAYS then break end
                        rays += 1
                        clear = Workspace:Raycast(sourceOrigin, diff, RayParams) == nil
                    end
                    if clear then
                        selected = {
                            Part = candidate.Part, Rig = candidate.Rig,
                            Player = candidate.Player, Point = point,
                            Anchor = sample.Anchor, Score = candidate.Score,
                        }
                        bestCoverage = coverage
                        bestScore = candidate.Score
                        -- Full 5/5 coverage at the highest-ranked candidate is
                        -- already robust; keep selection stable and save work.
                        if coverage == 5 and attempted == 1 then break end
                    end
                end
            end
        end
        if bestCoverage == 5 or (self.Config.VisibilityCheck and rays >= MAX_RAYS) then break end
    end
    self.Stats.ConeChecked += budget.Count
    self.Stats.ConeCoverage = math.max(bestCoverage, 0)
    self.Stats.Raycasts += rays

    if selected then
        local cache = previous
        if not cache or cache.Part ~= selected.Part then cache = {} end
        cache.Part = selected.Part
        cache.Anchor = selected.Anchor
        cache.Offset = selected.Anchor.CFrame:PointToObjectSpace(selected.Point)
        cache.Model = selected.Rig.Model
        cache.Humanoid = selected.Rig.Humanoid
        cache.Player = selected.Player
        cache.Acquired = now
        cache.Point = selected.Point
        cache.Velocity = selected.Anchor.AssemblyLinearVelocity
        cache.Sampled = now
        self._cached = cache
        self.Stats.TargetPart = selected.Part.Name
        self.Stats.LastSelectionScore = selected.Score
    elseif previous and now - previous.Acquired < 0.06
        and previous.Part and previous.Part.Parent == previous.Model
        and previous.Humanoid and previous.Humanoid.Health > 0 then
        self._cached = previous
    else
        self._cached = nil
        self.Stats.TargetPart = nil
        self.Stats.LastSelectionScore = nil
    end
end

-- Executed every rendered frame EVEN WHEN SNAPLINES ARE DISABLED.
-- The hooked aimCFrame function reads the cached Point/Velocity snapshots.
function FC:RefreshSnapshot()
    local cache = self._cached
    if not cache then return end
    local part = cache.Part
    local anchor = cache.Anchor or part
    if not part or part.Parent ~= cache.Model or not anchor or anchor.Parent ~= cache.Model
        or not cache.Humanoid or cache.Humanoid.Health <= 0 then
        self._cached = nil
        self.Stats.TargetPart = nil
        return
    end
    cache.Point = anchor.CFrame:PointToWorldSpace(cache.Offset or Vector3.zero)
    cache.Velocity = anchor.AssemblyLinearVelocity
    cache.Sampled = os.clock()
    self.Stats.SnapshotUpdates += 1
end

function FC:GetAimDirection(origin)
    if not self.Config.Enabled or self.Destroyed or not finiteVector(origin) then return nil end
    local cache = self._cached
    if not cache then return nil end
    local elapsed = os.clock() - cache.Sampled
    if elapsed < 0 or elapsed > MAX_SNAPSHOT_AGE then return nil end

    -- Optional movement prediction: zero means exact sampled part center.
    local prediction = self.Config.Prediction
    local point = cache.Point + cache.Velocity * prediction
    local diff = point - origin
    if not finiteVector(diff) or diff.Magnitude < 0.01 then return nil end
    return diff.Unit
end

-- SevenM-identical FOV renderer: 72 animated segments, the same 100-sided
-- outline, palette, glow, segment thickness, and 30 Hz traveling shimmer.
-- FC keeps its menu-hide behavior (Drawing renders above Roblox ScreenGui).
local Visual = {
    Items = {}, FOV = {}, Snap = {}, FOVOutline = nil, SnapOutline = nil,
    LastGradient = -math.huge,
}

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

local function draw(kind, properties)
    if not Drawing or type(Drawing.new) ~= "function" then return nil end
    local ok, obj = pcall(Drawing.new, kind)
    if not ok or not obj then return nil end
    local configured = pcall(function()
        for key, value in pairs(properties) do obj[key] = value end
    end)
    if not configured then
        pcall(function() obj:Remove() end)
        return nil
    end
    Visual.Items[#Visual.Items + 1] = obj
    return obj
end

local function clearDrawings()
    for _, obj in ipairs(Visual.Items) do pcall(function() obj:Remove() end) end
    table.clear(Visual.Items)
    table.clear(Visual.FOV)
    table.clear(Visual.Snap)
    Visual.FOVOutline = nil
    Visual.SnapOutline = nil
    Visual.LastGradient = -math.huge
end

-- Same accent, shimmer falloff, and animation speed as sevenm.luau.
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
    for index, line in ipairs(Visual.FOV) do
        local t = (index - 0.5) / SegmentCount
        line.Color, line.Transparency = Shimmer(t, phase)
    end
    for index, line in ipairs(Visual.Snap) do
        local t = (index - 0.5) / SnapSegmentCount
        line.Color, line.Transparency = Shimmer(t, phase)
    end
end

local function setupDrawings()
    if not Drawing or type(Drawing.new) ~= "function" then
        FC.Stats.VisualError = "Drawing.new unavailable"
        return
    end
    -- Preserve SevenM's settings verbatim.
    Visual.FOVOutline = draw("Circle", {
        Thickness = 3, NumSides = 100, Radius = FC.Config.FOV,
        Filled = false, Visible = false, ZIndex = 998,
        Transparency = 0.28, Color = Color3.fromRGB(3, 3, 8),
    })
    Visual.SnapOutline = draw("Line", {
        Thickness = 3.5, Visible = false, ZIndex = 998,
        Transparency = 0.30, Color = Color3.fromRGB(3, 3, 8),
    })
    for index = 1, SegmentCount do
        local line = draw("Line", {
            Thickness = 1.45, Visible = false, ZIndex = 999,
            Transparency = 0.6, Color = Color3.fromRGB(211, 154, 174),
        })
        if line then Visual.FOV[index] = line end
    end
    for index = 1, SnapSegmentCount do
        local line = draw("Line", {
            Thickness = 1.4, Visible = false, ZIndex = 999,
            Transparency = 0.6, Color = Color3.fromRGB(211, 154, 174),
        })
        if line then Visual.Snap[index] = line end
    end
end

-- FEMUTILITY interface is a ScreenGui named Interface with a visible Frame.
-- Drawing objects have no ScreenGui ZIndex; hide the visual while menu is open.
local MenuState = {CheckedAt = -math.huge, Open = false, GUI = nil, Body = nil}
local function menuOpen()
    local now = os.clock()
    if now - MenuState.CheckedAt < 0.055 then return MenuState.Open end
    MenuState.CheckedAt = now
    local ok, open = pcall(function()
        local gui = MenuState.GUI
        if not gui or not gui.Parent then
            gui = game:GetService("CoreGui"):FindFirstChild("Interface")
            MenuState.GUI = gui
            MenuState.Body = nil
        end
        if not gui or not gui:IsA("ScreenGui") or not gui.Enabled then return false end
        local body = MenuState.Body
        if not body or not body.Parent then
            local screen = gui:FindFirstChildWhichIsA("CanvasGroup")
            body = screen and screen:FindFirstChildWhichIsA("Frame") or nil
            MenuState.Body = body
        end
        return body ~= nil and body.Visible == true
    end)
    if ok then MenuState.Open = open end
    return MenuState.Open
end

-- Mirror SevenM's per-RenderStepped circle geometry, not FC's older cached
-- geometry. FC's existing cached target point is still used for snaplines.
local function updateVisuals(camera)
    if #Visual.Items == 0 then return end
    local center = camera.ViewportSize * 0.5
    local hidden = menuOpen()
    if hidden then FC.Stats.MenuHiddenFrames += 1 end
    local showFOV = FC.Config.ShowFOV and not hidden
    local showLine = FC.Config.Snaplines and not hidden

    if Visual.FOVOutline then
        Visual.FOVOutline.Visible = showFOV
        if showFOV then
            Visual.FOVOutline.Position = center
            Visual.FOVOutline.Radius = FC.Config.FOV
        end
    end
    for index, line in ipairs(Visual.FOV) do
        line.Visible = showFOV
        if showFOV then
            local pair = CircleUnitSegments[index]
            line.From = center + pair.From * FC.Config.FOV
            line.To = center + pair.To * FC.Config.FOV
        end
    end

    local targetPoint
    if showLine then
        local cache = FC._cached
        if cache and cache.Point then
            local screen, visible = camera:WorldToViewportPoint(cache.Point)
            if visible and screen.Z > 0 then
                targetPoint = Vector2.new(screen.X, screen.Y)
            end
        end
    end
    showLine = showLine and targetPoint ~= nil
    if Visual.SnapOutline then
        Visual.SnapOutline.Visible = showLine
        if showLine then
            Visual.SnapOutline.From = center
            Visual.SnapOutline.To = targetPoint
        end
    end
    for index, line in ipairs(Visual.Snap) do
        line.Visible = showLine
        if showLine then
            local a, b = (index - 1) / SnapSegmentCount, index / SnapSegmentCount
            line.From = center:Lerp(targetPoint, a)
            line.To = center:Lerp(targetPoint, b)
        end
    end
    if showFOV or showLine then
        local now = os.clock()
        if now - Visual.LastGradient > 1 / 30 then
            Visual.LastGradient = now
            AnimateSegments((now / 3.8) % 1)
        end
    end
end

-- Only three scoped Luau function hooks. No namecall/network interception.
-- Both the ShotDirection and aim hooks share a short-lived shot table. The
-- aim hook never depends on a network callback to feed the visual-sync hook.
local env = (type(getgenv) == "function" and getgenv()) or _G
local KEY = "__FEMUTILITY_FC_DIRECT_V12"
local registry = rawget(env, KEY)
if type(registry) ~= "table" then
    registry = {
        Active = nil,
        PredictInstalled = false,
        AimInstalled = false,
        ComputeInstalled = false,
        Shot = {
            PendingAt = nil, Index = 0, Consumed = 0,
            Direction = nil, At = nil,
        },
    }
    rawset(env, KEY, registry)
end
local Shot = registry.Shot
local HitRng = Random.new()

-- Disarm earlier versions; a clean rejoin physically clears their hooks.
for _, oldKey in ipairs({
    "__FEMUTILITY_FC_AIMDIR_HOOK_V1",
    "__FEMUTILITY_FC_FIRE_HOOK_V2",
    "__FEMUTILITY_FC_FIRE_HOOK_V3",
    "__FEMUTILITY_FC_FIRE_NAMECALL_V4",
    "__FEMUTILITY_FC_HARD_HOOK_V1",
    "__FEMUTILITY_FC_LAYERED_V10",
}) do
    local old = rawget(env, oldKey)
    if type(old) == "table" then
        old.Active = nil
        old.PendingAt = nil
        old.VisualPending = nil
        old.VisualAt = nil
    end
end

local function clearShot()
    Shot.PendingAt = nil
    Shot.Consumed = Shot.Index
    Shot.Direction = nil
    Shot.At = nil
end

local function loadModules()
    local playerScripts = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerScripts")
    local client = playerScripts and playerScripts:FindFirstChild("Client")
    local controllers = client and client:FindFirstChild("Controllers")
    local shared = ReplicatedStorage:FindFirstChild("Shared")
    local logic = shared and shared:FindFirstChild("Logic")
    local errors = {}

    local function load(source, method, label)
        if not source or not source:IsA("ModuleScript") then
            errors[#errors + 1] = label .. ": source not found"
            return nil
        end
        local ok, module = pcall(require, source)
        if not ok or type(module) ~= "table" or type(module[method]) ~= "function" then
            errors[#errors + 1] = label .. ": inaccessible (" .. tostring(module) .. ")"
            return nil
        end
        return module
    end

    local state = load(logic and logic:FindFirstChild("ClientWeaponState"),
        "predictShot", "ClientWeaponState.predictShot")
    local camera = load(controllers and controllers:FindFirstChild("Camera"),
        "aimCFrame", "Camera.aimCFrame")
    local direction = load(logic and logic:FindFirstChild("ShotDirection"),
        "compute", "ShotDirection.compute")
    return state, camera, direction, errors
end

local function installHooks()
    if registry.PredictInstalled and registry.AimInstalled
        and registry.ComputeInstalled then
        return true
    end
    if type(hookfunction) ~= "function" then
        return false, "hookfunction unavailable"
    end
    local state, camera, direction, issues = loadModules()

    if state and not registry.PredictInstalled then
        local original
        local function onPredict(...)
            local result = original(...)
            local active = registry.Active
            if active and not active.Destroyed and active.Config.Enabled then
                active.Stats.PredictCalls += 1
                Shot.Index += 1
                Shot.PendingAt = os.clock()
                -- Never reuse a pending visual sync from an earlier shot.
                Shot.Direction = nil
                Shot.At = nil
            end
            return result
        end
        local ok, previous = pcall(hookfunction, state.predictShot, onPredict)
        if ok and type(previous) == "function" then
            original = previous
            registry.PredictInstalled = true
        else
            issues[#issues + 1] = "predictShot hook: " .. tostring(previous)
        end
    end

    if camera and not registry.AimInstalled then
        local original
        local function onAim(...)
            local base = original(...)
            local active = registry.Active
            if not active or active.Destroyed or not active.Config.Enabled then
                return base
            end
            active.Stats.AimCalls += 1
            local pending = Shot.PendingAt
            if not pending or Shot.Consumed == Shot.Index then return base end
            Shot.Consumed = Shot.Index
            Shot.PendingAt = nil
            Shot.Direction = nil
            Shot.At = nil
            if os.clock() - pending > 0.075 then
                active.Stats.ExpiredTickets += 1
                return base
            end
            if typeof(base) ~= "CFrame" then
                active.Stats.HookContextError = "aimCFrame returned " .. typeof(base)
                return base
            end

            local chance = active.Config.HitChance
            if chance <= 0 or (chance < 100 and HitRng:NextNumber(0, 100) >= chance) then
                active.Stats.HitChanceSkipped += 1
                return base
            end

            local ok, newDirection = pcall(active.GetAimDirection, active, base.Position)
            if not ok then
                active.Stats.HookContextError = tostring(newDirection)
                return base
            end
            if not newDirection then
                active.Stats.MissingTarget += 1
                return base
            end
            local success, aimed = pcall(CFrame.lookAt,
                base.Position, base.Position + newDirection, base.UpVector)
            if not success or typeof(aimed) ~= "CFrame" then
                active.Stats.HookContextError = tostring(aimed)
                return base
            end
            -- Handoff directly to ShotDirection.compute, without any remote hook.
            Shot.Direction = newDirection
            Shot.At = os.clock()
            active.Stats.HardRedirects += 1
            active.Stats.ShotsRedirected += 1
            return aimed
        end
        local ok, previous = pcall(hookfunction, camera.aimCFrame, onAim)
        if ok and type(previous) == "function" then
            original = previous
            registry.AimInstalled = true
        else
            issues[#issues + 1] = "aimCFrame hook: " .. tostring(previous)
        end
    end

    if direction and not registry.ComputeInstalled then
        local original
        local function onCompute(baseDirection, ...)
            local active = registry.Active
            if active and not active.Destroyed and active.Config.Enabled then
                active.Stats.ComputeCalls += 1
                local pending, at = Shot.Direction, Shot.At
                Shot.Direction = nil
                Shot.At = nil
                if pending and at and os.clock() - at <= 0.12
                    and finiteVector(baseDirection) then
                    active.Stats.VisualSyncs += 1
                    return original(pending, ...)
                end
            end
            return original(baseDirection, ...)
        end
        local ok, previous = pcall(hookfunction, direction.compute, onCompute)
        if ok and type(previous) == "function" then
            original = previous
            registry.ComputeInstalled = true
        else
            issues[#issues + 1] = "ShotDirection.compute hook: " .. tostring(previous)
        end
    end

    local all = registry.PredictInstalled and registry.AimInstalled
        and registry.ComputeInstalled
    return all, #issues > 0 and table.concat(issues, " | ") or nil
end

local function updateHookStats()
    local stats = FC.Stats
    stats.PredictHookInstalled = registry.PredictInstalled == true
    stats.AimHookInstalled = registry.AimInstalled == true
    stats.ComputeHookInstalled = registry.ComputeInstalled == true
    stats.HookInstalled = stats.PredictHookInstalled and stats.AimHookInstalled
        and stats.ComputeHookInstalled
end

local function startHooks()
    local ok, installed, reason = pcall(installHooks)
    updateHookStats()
    FC.Stats.HookError = (not ok and tostring(installed))
        or (not installed and tostring(reason or "direct hooks unavailable"))
        or reason
    if FC.Stats.HookError then
        warn("[FC] Direct hooks: " .. FC.Stats.HookError)
    end
end

function FC:Set(key, value)
    assert(not self.Destroyed, "FC module destroyed")
    assert(self.Config[key] ~= nil, "Unknown FC setting: " .. tostring(key))

    if key == "Enabled" then
        if value == true then
            if self.Config.HitboxAlign and not HitboxModule then
                local ok, loaded = pcall(loadHitboxSupport)
                if not ok or not loaded then
                    self.Stats.HitboxError = HitboxLoadError or tostring(loaded)
                    warn("[FC] Hitbox support unavailable; falling back to named parts")
                else
                    self.Stats.HitboxError = nil
                end
            end
            self.Config.Enabled = true
            registry.Active = self
            clearShot()
            self._elapsed = TARGET_INTERVAL
            if not self._heartbeat then
                self._heartbeat = RunService.Heartbeat:Connect(function(dt)
                    if self.Destroyed or not self.Config.Enabled then return end
                    self._elapsed += math.min(dt, 0.1)
                    if self._elapsed < TARGET_INTERVAL then return end
                    self._elapsed = 0
                    local ok, err = pcall(self.UpdateTarget, self)
                    if not ok then
                        self.Stats.LastError = tostring(err)
                        self._cached = nil
                    end
                end)
            end
            if not self._render then
                local ok, err = pcall(setupDrawings)
                if not ok then
                    self.Stats.VisualError = tostring(err)
                    clearDrawings()
                end
                self._render = RunService.RenderStepped:Connect(function()
                    if self.Destroyed or not self.Config.Enabled then return end
                    local sampled, sampleError = pcall(self.RefreshSnapshot, self)
                    if not sampled then self.Stats.LastError = tostring(sampleError) end
                    if #Visual.Items > 0 then
                        local camera = Workspace.CurrentCamera
                        if camera then
                            local drawn, drawingError = pcall(updateVisuals, camera)
                            if not drawn then
                                self.Stats.VisualError = tostring(drawingError)
                                clearDrawings()
                            end
                        end
                    end
                end)
            end
            startHooks()
        else
            self.Config.Enabled = false
            self._cached = nil
            self.Stats.TargetPart = nil
            if registry.Active == self then registry.Active = nil end
            clearShot()
            if self._heartbeat then self._heartbeat:Disconnect(); self._heartbeat = nil end
            if self._render then self._render:Disconnect(); self._render = nil end
            clearDrawings()
            updateHookStats()
        end
    elseif key == "FOV" then
        assert(finiteNumber(value), "FOV must be finite")
        self.Config.FOV = math.clamp(value, 25, 600)
    elseif key == "Prediction" then
        assert(finiteNumber(value), "Prediction must be finite")
        self.Config.Prediction = math.clamp(value, 0, 0.2)
    elseif key == "HitChance" then
        assert(finiteNumber(value), "HitChance must be finite")
        self.Config.HitChance = math.clamp(math.floor(value + 0.5), 0, 100)
    elseif key == "TargetPart" then
        assert(PART_LOOKUP[value], "Invalid target part")
        self.Config.TargetPart = value
    else
        assert(type(value) == "boolean", "Toggle expects boolean")
        self.Config[key] = value
        if key == "HitboxAlign" and value and not HitboxModule then
            local ok, loaded = pcall(loadHitboxSupport)
            if not ok or not loaded then
                self.Stats.HitboxError = HitboxLoadError or tostring(loaded)
            else
                self.Stats.HitboxError = nil
            end
        end
    end
    if key ~= "Enabled" then self._cached = nil end
    return self.Config[key]
end

function FC:Destroy()
    if self.Destroyed then return end
    self:Set("Enabled", false)
    self.Destroyed = true
    table.clear(Candidates)
    table.clear(PlayerList)
    table.clear(RigCache)
    clearShot()
end

return FC
