local function print(...) end
local ReportWarning = warn
local function warn(...) end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local Player = Players.LocalPlayer

local Renderer = {}
Renderer.__index = Renderer
Renderer.Version = "0.8.6-femutility.10"
Renderer.Revision = "no-sky.1"

local MASK_COLOR = Color3.fromRGB(255, 0, 255)

local function HasModels(Layers)
    return Layers.avatar ~= nil
end
local MAX_ANCHORS = 12
-- Keep every code in the existing high-purity magenta mask range.
-- A code identifies a projection owner, not an index in the depth-sorted array.
local MASK_SKEW = {-40, -14, 14, 40}
local function AnchorMaskColor(slot)
    local skew = MASK_SKEW[(slot-1)%4+1]
    local green = math.floor((slot-1)/4)*20
    return Color3.fromRGB(255+math.min(0,skew), green, 255-math.max(0,skew))
end

local Vertex = [[
struct VSOut
{
    float4 pos : SV_POSITION;
    float2 uv : TEXCOORD0;
};

VSOut main(uint id : SV_VertexID)
{
    VSOut o;

    float2 uv = float2(
        (id << 1)&2,
        id&2
    );

    o.pos = float4(
        uv.x*2.0-1.0,
        1.0-uv.y*2.0,
        0.0,
        1.0
    );

    o.uv = uv;

    return o;
}
]]

local Corners = {
    Vector3.new(-1,-1,-1),
    Vector3.new(-1,-1, 1),
    Vector3.new(-1, 1,-1),
    Vector3.new(-1, 1, 1),
    Vector3.new( 1,-1,-1),
    Vector3.new( 1,-1, 1),
    Vector3.new( 1, 1,-1),
    Vector3.new( 1, 1, 1)
}

local AnchorFields = {
    "X",
    "Y",
    "MinX",
    "MinY",
    "MaxX",
    "MaxY",
    "Zoom",
    "Depth",
    "MaskId"
}

local AnchorNames = {}

for Index = 1, MAX_ANCHORS do
    local Names = {}

    for _, Field in ipairs(AnchorFields) do
        Names[Field] =
            "PrismAnchor" .. Index .. Field
    end

    AnchorNames[Index] = Names
end


local function Keys(Table)
    local Result = {}

    for Key in pairs(Table) do
        Result[#Result + 1] = Key
    end

    return Result
end

local function Disconnect(Connections)
    for _, Connection in pairs(Connections) do
        pcall(function()
            Connection:Disconnect()
        end)
    end

    table.clear(Connections)
end

local function ReleaseShader(Shader)
    if not Shader then
        return
    end

    pcall(function()
        Shader.Visible = false
    end)

    local Success = pcall(function()
        Shader:Destroy()
    end)

    if not Success then
        pcall(function()
            Shader:Remove()
        end)
    end
end

local function ReadTarget(Pixel)
    return Pixel and Pixel:match(
        "// PRISM_TARGET (%a+)"
    )
end

local function LoadTranslator(Config)
    if Config.Translator then
        assert(
            type(Config.Translator.Compose) == "function",
            "Translator requires Compose()"
        )

        return Config.Translator
    end

    local Chunk, Error = loadstring(
        readfile(
            Config.TranslatorPath
                or "Prism/translator.luau"
        )
    )

    assert(Chunk, Error)

    local Module = Chunk()

    assert(
        type(Module.Compose) == "function",
        "Requires compatible Prism translator"
    )

    return Module
end

local function SetUniform(Shader, Name, Value)
    assert(
        Shader:Set(Name, Value) ~= false,
        "Rejected uniform: " .. Name
    )
end

local function SetShaderOrder(Shader, Order)
    local Success, Accepted = pcall(function()
        Shader.ZIndex = Order
        return Shader.ZIndex == Order
    end)

    return Success and Accepted == true
end

function Renderer.new(Config)
    Config = Config or {}

    return setmetatable({
        Config = Config,
        Translator = LoadTranslator(Config),

        Active = false,
        Enabled = false,
        Destroyed = false,
        Compiling = false,
        Switching = false,

        Layers = {},

        Shader = nil,
        CurrentPixel = nil,

        Dynamic = false,
        DynamicFailure = nil,
        Uniforms = {},

        ShaderZIndex =
            tonumber(Config.ShaderZIndex) or 0,

        ShaderZIndexAccepted = false,

        Character = nil,
        Camera = nil,
        Head = nil,

        FirstPerson = false,

        MaskFolder = nil,
        Masks = {},
        MaskKinds = {},

        RemoteConnections = {},
        RemoteOwners = {}, -- Model -> ESP character descriptor
        CharacterData = nil,
        ModelIds = setmetatable({}, {__mode = "k"}),
        NextModelId = 0,

        ActiveModels = {},

        AnchorZoom = setmetatable({}, {
            __mode = "k"
        }),

        Anchors = {},
        AnchorSlots = {},
        AnchorCount = 0,
        AnchorOverflow = 0,

        TextureLockMode = "inactive",

        VisibleRemoteCount = 0,
        RegisteredRemoteCount = 0,

        ToolCount = 0,

        MaskBudget = math.floor(math.clamp(
            tonumber(Config.MaskBudget) or 200,
            16,
            240
        )),

        Connections = {},
        CharacterConnections = {},

        RefreshQueued = false,
        NextRemoteAudit = 0,

        RenderBinding =
            "Prism_" .. HttpService:GenerateGUID(false),

        Zoom = 1,
        BoundsActive = false,

        LastViewport = nil,
        LastVisible = false,

        Compilations = 0,
        UniformWrites = 0,
        TargetRefreshes = 0,
        CameraTransitions = 0,
        SkippedMasks = 0,

        OnDestroy = nil
    }, Renderer)
end

function Renderer:DetectFirstPerson(Camera)
    if Player.CameraMode ==
        Enum.CameraMode.LockFirstPerson then

        return true
    end

    local Position = Camera.CFrame.Position

    local EnterDistance =
        self.Config.FirstPersonEnter or 1.15

    local ExitDistance =
        self.Config.FirstPersonExit or 1.85

    local Threshold = self.FirstPerson
        and ExitDistance
        or EnterDistance

    local Head = self.Head

    if Head and Head.Parent then
        local Distance = (
            Position - Head.Position
        ).Magnitude

        if Distance <= Threshold then
            return true
        end

        if Distance < ExitDistance + 0.75
            and Head.LocalTransparencyModifier >= 0.85 then

            return true
        end
    end

    if Camera.CameraType ~= Enum.CameraType.Scriptable then
        local Subject = Camera.CameraSubject

        if Subject
            and self.Character
            and Subject:IsDescendantOf(self.Character) then

            local ZoomDistance = (
                Camera.Focus.Position - Position
            ).Magnitude

            if ZoomDistance <= Threshold then
                return true
            end
        end
    end

    return false
end

function Renderer:CreateMaskFolder()
    if self.MaskFolder and self.MaskFolder.Parent then
        return
    end

    local Folder = Instance.new("Folder")

    Folder.Name = "PrismRenderMasks"
    Folder.Parent = workspace

    self.MaskFolder = Folder
end

function Renderer:AddMask(Object, Kind)
    if not Object or not Object.Parent then
        return
    end

    if not Object:IsA("Model")
        and not Object:IsA("BasePart") then

        return
    end

    local Existing = self.Masks[Object]

    if Existing and Existing.Parent then
        return
    elseif Existing then
        self:RemoveMask(Object)
    end

    self:CreateMaskFolder()

    local Mask = Instance.new("Highlight")

    Mask.Name = "Prism_" .. Kind
    Mask.Adornee = Object

    Mask.FillColor = MASK_COLOR
    Mask.FillTransparency = 0
    Mask.OutlineTransparency = 1

    local always = self.Config.PlayerAlwaysOnTop == true
    Mask.DepthMode = always and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded

    Mask.Enabled = false
    Mask.Parent = self.MaskFolder

    self.Masks[Object] = Mask
    self.MaskKinds[Object] = Kind
end

function Renderer:RemoveMask(Object)
    local Mask = self.Masks[Object]

    self.Masks[Object] = nil
    self.MaskKinds[Object] = nil

    if Mask then
        pcall(function()
            Mask.Enabled = false
            Mask:Destroy()
        end)
    end
end

function Renderer:DisableMasks()
    for _, Mask in pairs(self.Masks) do
        if Mask.Enabled then
            Mask.Enabled = false
        end
    end
end

function Renderer:SetVisible(Value)
    Value = Value == true

    if not Value then
        self:DisableMasks()
    end

    if Value then
        assert(self.Shader, "Cannot enable masks without a shader")
        if self.Shader.Visible ~= true then
            self.Shader.Visible = true
        end
        assert(self.Shader.Visible == true, "Shader is not visible")
    elseif self.Shader then
        self.Shader.Visible = false
    end

    self.LastVisible = Value
end

local function ValidModel(Model)
    return typeof(Model) == "Instance" and (Model:IsA("Model") or Model:IsA("BasePart"))
        and Model.Parent ~= nil and Model:IsDescendantOf(workspace)
end

local function ModelPart(Model, Part)
    return typeof(Part) == "Instance" and Part:IsA("BasePart")
        and (Part == Model or Part:IsDescendantOf(Model)) and Part or nil
end

local function DescriptorPart(Data, Model, Kind)
    if Model:IsA("BasePart") then return Model end
    if Data then
        local Part = ModelPart(Model, Data[Kind])
        if Part then return Part end
        local Parts = Data.Parts
        if type(Parts) == "table" then
            local Names = Kind == "Root" and {"Root", "root", "HumanoidRootPart", "humanoidrootpart", "UpperTorso", "uppertorso", "Torso", "torso"}
                or {"Head", "head"}
            for _, Name in ipairs(Names) do
                Part = ModelPart(Model, Parts[Name])
                if Part then return Part end
            end
        end
    end
    if Kind == "Root" then
        return ModelPart(Model, Model:FindFirstChild("HumanoidRootPart", true))
            or ModelPart(Model, Model.PrimaryPart)
    end
    return ModelPart(Model, Model:FindFirstChild("Head", true))
end

-- Normalize only character registration. The original mask and shader pipeline
-- receives exactly the same Model/Player descriptor contract as before.
local function NormalizeCharacterRecords(Records)
    local Result, Seen = {}, {}
    local function Add(Key, Value)
        local Data = type(Value) == "table" and Value or nil
        local Model = Data and (Data.Model or Data.Character) or Value
        if not ValidModel(Model) and ValidModel(Key) then Model = Key end
        if not ValidModel(Model) then return end
        local Owner = Data and Data.Player or nil
        if Owner == nil and typeof(Key) == "Instance" and Key:IsA("Player") then
            Owner = Key
        end
        local Existing = Seen[Model]
        if Existing then
            if Existing.Player == nil then Existing.Player = Owner end
            if Data then
                for Field, Item in pairs(Data) do
                    if Existing[Field] == nil then Existing[Field] = Item end
                end
            end
            return
        end
        local Record = Data and table.clone(Data) or {}
        Record.Model = Model
        Record.Player = Owner
        if Model:IsA("BasePart") then Record.Root = Model end
        Seen[Model] = Record
        Result[#Result + 1] = Record
    end
    -- Preserve the order of the ESP snapshot (including its primary local model).
    local Count = #Records
    for Index = 1, Count do Add(Index, Records[Index]) end
    for Key, Value in pairs(Records) do
        if type(Key) ~= "number" or Key % 1 ~= 0 or Key < 1 or Key > Count then
            Add(Key, Value)
        end
    end
    return Result
end

function Renderer:GetCharacterModels()
    local Provider = self.Config.CharacterProvider
    if Provider ~= nil then
        local Now = os.clock()
        local OK, Records = pcall(function()
            local Raw = Provider()
            assert(type(Raw) == "table", "CharacterProvider must return a table")
            return NormalizeCharacterRecords(Raw)
        end)
        self.ProviderError = not OK and tostring(Records) or nil
        if not OK and Now >= (self.NextProviderWarning or 0) then
            self.NextProviderWarning = Now + 5
            ReportWarning("[Prism] Character provider failed:", self.ProviderError)
        end
        if OK and #Records > 0 then
            self.LastProviderRecords = Records
            self.LastProviderSuccess = Now
            self.ProviderHolding = false
            return Records
        end
        -- Do not destroy the entire mask set for a single transient empty
        -- or failed audit. An actually empty snapshot still expires promptly.
        -- Never substitute unrelated default rigs or keep invalid owners.
        local Grace = math.clamp(tonumber(self.Config.ProviderGrace) or 0.5, 0, 1)
        if self.LastProviderRecords and Now - self.LastProviderSuccess <= Grace then
            local Live = {}
            for _, Data in ipairs(self.LastProviderRecords) do
                local Owner = Data.Player
                if ValidModel(Data.Model) and (Owner == nil or
                    (typeof(Owner) == "Instance" and Owner:IsA("Player") and Owner.Parent == Players)) then
                    Live[#Live + 1] = Data
                end
            end
            self.ProviderHolding = #Live > 0
            return Live
        end
        self.LastProviderRecords = nil
        self.LastProviderSuccess = nil
        self.ProviderHolding = false
        return {}
    end
    local Records = {}
    for _, Other in ipairs(Players:GetPlayers()) do
        if ValidModel(Other.Character) then
            Records[#Records + 1] = {Player=Other, Model=Other.Character}
        end
    end
    return Records
end

function Renderer:GetModelId(Model, Data)
    local Id = self.ModelIds[Model]
    if not Id then
        self.NextModelId -= 1
        Id = self.NextModelId
        self.ModelIds[Model] = Id
    end
    return Id
end

function Renderer:IsRemoteEligible(Data, Character)
    if type(Data) ~= "table" or Data.Model ~= Character or not ValidModel(Character) then
        return false
    end
    local Other = Data.Player
    if Other then
        if typeof(Other) ~= "Instance" or not Other:IsA("Player")
            or Other == Player or Other.Parent ~= Players then return false end
    end
    if Character == self.Character then return false end
    if self.Config.TeamCheck == true and not Player.Neutral and Player.Team ~= nil then
        if Other then
            if not Other.Neutral and Other.Team == Player.Team then return false end
        elseif Data.Team == Player.Team then
            return false
        end
    end
    return true
end

function Renderer:TrackRemote(Other)
    if Other == Player
        or not self.Enabled or not HasModels(self.Layers)
        or self.RemoteConnections[Other] then

        return
    end

    local function Changed()
        self:QueueRefresh()
    end

    self.RemoteConnections[Other] = {
        Other.CharacterAdded:Connect(Changed),

        Other.CharacterRemoving:Connect(function(Character)
            if self.LastProviderRecords then
                for Index = #self.LastProviderRecords, 1, -1 do
                    if self.LastProviderRecords[Index].Player == Other then
                        table.remove(self.LastProviderRecords, Index)
                    end
                end
            end
            for Model, Data in pairs(self.RemoteOwners) do
                if Data.Player == Other then
                    self:RemoveMask(Model)
                    self.RemoteOwners[Model] = nil
                    self.AnchorZoom[Model] = nil
                end
            end
            Changed()
        end),

        Other:GetPropertyChangedSignal(
            "Team"
        ):Connect(Changed),

        Other:GetPropertyChangedSignal(
            "Neutral"
        ):Connect(Changed)
    }

    Changed()
end

function Renderer:UntrackRemote(Other)
    if self.LastProviderRecords then
        for Index = #self.LastProviderRecords, 1, -1 do
            if self.LastProviderRecords[Index].Player == Other then
                table.remove(self.LastProviderRecords, Index)
            end
        end
    end
    local Connections =
        self.RemoteConnections[Other]

    if Connections then
        Disconnect(Connections)
        self.RemoteConnections[Other] = nil
    end

    for Character, Owner in pairs(self.RemoteOwners) do
        if Owner.Player == Other then
            self:RemoveMask(Character)

            self.RemoteOwners[Character] = nil
            self.AnchorZoom[Character] = nil
        end
    end

    self:QueueRefresh()
end

function Renderer:SetDepthMode(slot, always)
    assert(slot == "avatar", "Invalid chams target")
    always = always == true
    self.Config.PlayerAlwaysOnTop = always
    local mode = always and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
    for object, mask in pairs(self.Masks) do
        local kind = self.MaskKinds[object]
        if kind == "Avatar" or kind == "RemoteAvatar" then
            mask.DepthMode = mode
        end
    end
end

function Renderer:SetTeamCheck(Value)
    self.Config.TeamCheck = Value == true

    for Character, Other in pairs(self.RemoteOwners) do
        if not self:IsRemoteEligible(Other, Character) then
            local Mask = self.Masks[Character]

            if Mask then
                Mask.Enabled = false
            end
        end
    end

    self:QueueRefresh()
end

function Renderer:SetTextureLock(Value)
    self.Config.ZoomLock = Value == true

    if not self.Config.ZoomLock then
        self.Zoom = 1
        table.clear(self.AnchorZoom)
    end
end

function Renderer:QueueRefresh()
    if self.Destroyed
        or not self.Active
        or not self.Enabled
        or not HasModels(self.Layers) then

        return
    end

    self.RefreshQueued = true
end

function Renderer:RefreshTargets()
    if not self.Active
        or not self.Enabled
        or not HasModels(self.Layers)
        or self.Destroyed then

        return
    end

    self.RefreshQueued = false
    self.TargetRefreshes += 1
    self.SkippedMasks = 0
    self.ToolCount = 0

    local Desired = {}
    local Owners = {}

    local Records = self:GetCharacterModels()
    self.ProviderTargetCount = #Records
    local LocalData
    for _, Data in ipairs(Records) do
        if type(Data) == "table" and Data.Player == Player and ValidModel(Data.Model) then
            -- Prefer the actual rig to a detached mesh supplied for its owner.
            if not LocalData or (LocalData.Model:IsA("BasePart") and Data.Model:IsA("Model")) then
                LocalData = Data
            end
        end
    end
    local Character = LocalData and LocalData.Model or nil
    local Camera = workspace.CurrentCamera
    self.CharacterData = LocalData
    if Character ~= self.Character then
        self:BindCharacter(Character)
        self.FirstPerson = Camera and self:DetectFirstPerson(Camera) or false
    end

    local Used = 0
    local RemoteCount = 0

    local function Register(Object, Kind)
        if not Object
            or not Object.Parent then

            return false
        end

        if Desired[Object] then
            return Desired[Object] == Kind
        end

        if Used >= self.MaskBudget then
            self.SkippedMasks += 1
            return false
        end

        Desired[Object] = Kind

        Used += 1

        return true
    end

    if Character and Character.Parent then
        self.Head = DescriptorPart(LocalData, Character, "Head")

        for _, Child in ipairs(Character:GetChildren()) do
            if Child:IsA("Tool") then
                self.ToolCount += 1
            end
        end

        if self.Layers.avatar and not self.FirstPerson
            and self.Config.MaskLocalPlayer ~= false then

            Register(Character, "Avatar")
        end
    end

    local Others = {}

    local Seen = {}
    for _, Data in pairs(Records) do
        local Model = type(Data) == "table" and Data.Model or nil
        if Model and not Seen[Model] and self:IsRemoteEligible(Data, Model) then
            Seen[Model] = true
            local Root = DescriptorPart(Data, Model, "Root")
            local Distance = math.huge
            if Camera then
                local Position = Root and Root.Position or Model:GetPivot().Position
                Distance = (Position - Camera.CFrame.Position).Magnitude
            end
            Others[#Others + 1] = {
                Data = Data, Character = Model, Distance = Distance,
                PriorityDistance = self.Masks[Model] and math.max(0, Distance - 8) or Distance,
                Id = self:GetModelId(Model, Data)
            }
        end
    end
    table.sort(Others, function(A, B)
        if A.PriorityDistance == B.PriorityDistance then return A.Id < B.Id end
        return A.PriorityDistance < B.PriorityDistance
    end)
    for _, Entry in ipairs(Others) do
        if Register(Entry.Character, "RemoteAvatar") then
            Owners[Entry.Character] = Entry.Data
            RemoteCount += 1
        end
    end

    self.RemoteOwners = Owners
    self.RegisteredRemoteCount = RemoteCount
    for _, Object in ipairs(Keys(self.Masks)) do
        if not Desired[Object]
            or self.MaskKinds[Object] ~= Desired[Object] then

            self:RemoveMask(Object)
        end
    end

    for Object, Kind in pairs(Desired) do
        self:AddMask(Object, Kind)
    end
end

function Renderer:BindCharacter(Character)
    Disconnect(self.CharacterConnections)

    self.Character = Character

    self.Head = Character
        and DescriptorPart(self.CharacterData, Character, "Head")

    self.Zoom = 1

    if not Character then
        return
    end

    local function Changed(Object)
        if Object:IsA("BasePart")
            or Object:IsA("Tool")
            or Object:IsA("Model")
            or Object:IsA("Accessory") then

            self:QueueRefresh()
        end
    end

    self.CharacterConnections.Added =
        Character.DescendantAdded:Connect(Changed)

    self.CharacterConnections.Removing =
        Character.DescendantRemoving:Connect(function(Object)
            self:RemoveMask(Object)
            Changed(Object)
        end)
end

function Renderer:BindCamera()
    self.Camera = workspace.CurrentCamera
end

function Renderer:ClearAvatar()
    self.RefreshQueued = false

    self:DisableMasks()

    Disconnect(self.CharacterConnections)


    for _, Object in ipairs(Keys(self.Masks)) do
        self:RemoveMask(Object)
    end

    table.clear(self.RemoteOwners)
    table.clear(self.AnchorZoom)
    table.clear(self.ActiveModels)
    table.clear(self.Anchors)
    table.clear(self.AnchorSlots)

    self.Character = nil
    self.CharacterData = nil
    self.LastProviderRecords = nil
    self.LastProviderSuccess = nil
    self.ProviderHolding = false
    self.Camera = nil
    self.Head = nil

    self.FirstPerson = false

    self.VisibleRemoteCount = 0
    self.RegisteredRemoteCount = 0


    self.ToolCount = 0

    self.AnchorCount = 0
    self.AnchorOverflow = 0
    self.TextureLockMode = "inactive"

    self.NextRemoteAudit = 0

    self.Zoom = 1
    self.BoundsActive = false
end

function Renderer:ValidateMasks(Camera, Enable, CollectOnly)
    local ActiveCount = 0
    local RemoteCount = 0

    table.clear(self.ActiveModels)

    for Object, Mask in pairs(self.Masks) do
        local Kind = self.MaskKinds[Object]

        local Valid = Object.Parent ~= nil
            and Mask.Parent ~= nil

        if Kind == "Avatar" then
            Valid = Valid and self.Layers.avatar ~= nil
                and not self.FirstPerson
                and self.Config.MaskLocalPlayer ~= false
                and Object == self.Character
                and ValidModel(Object)

        elseif Kind == "RemoteAvatar" then
            Valid = Valid and self.Layers.avatar ~= nil and self:IsRemoteEligible(
                self.RemoteOwners[Object],
                Object
            )

        else
            Valid = false
        end

        if Valid then
            ActiveCount += 1

            if Kind == "Avatar"
                or Kind == "RemoteAvatar" then

                self.ActiveModels[
                    #self.ActiveModels + 1
                ] = Object

                if Kind == "RemoteAvatar" then
                    RemoteCount += 1
                end
            end
        end

        -- Collection keeps valid existing masks stable and disables invalid ones.
        local State = Valid and (Enable or (CollectOnly and Mask.Enabled == true)) or false

        if Mask.Enabled ~= State then
            Mask.Enabled = State
        end
    end

    self.VisibleRemoteCount = RemoteCount

    return ActiveCount
end

function Renderer:UpdateUniform(Name, Value, Epsilon)
    if not self.Dynamic or not self.Shader then
        return
    end

    local Previous = self.Uniforms[Name]

    if Previous ~= nil
        and math.abs(Previous - Value)
            < (Epsilon or 0.0001) then

        return
    end

    SetUniform(
        self.Shader,
        Name,
        Value
    )

    self.Uniforms[Name] = Value
    self.UniformWrites += 1
end

function Renderer:ResetRuntimeCache()
    table.clear(self.Uniforms)
    table.clear(self.AnchorZoom)
    table.clear(self.AnchorSlots)
    for _,mask in pairs(self.Masks) do
        if mask.FillColor~=MASK_COLOR then mask.FillColor=MASK_COLOR end
    end

    self.LastViewport = nil
    self.LastVisible = false

    self.BoundsActive = false
    self.Zoom = 1

    self.AnchorCount = 0
    self.AnchorOverflow = 0
    self.TextureLockMode = "inactive"
end

function Renderer:DisableBounds()
    self.BoundsActive = false

    self:UpdateUniform(
        "PrismBoundsReady",
        0
    )
end

function Renderer:EmptyBounds()
    self:UpdateUniform("PrismBoundsMinX", 1)
    self:UpdateUniform("PrismBoundsMinY", 1)
    self:UpdateUniform("PrismBoundsMaxX", 0)
    self:UpdateUniform("PrismBoundsMaxY", 0)
    self:UpdateUniform("PrismBoundsReady", 1)

    self.BoundsActive = true
end

local function ProjectModelBounds(Camera, Model)
    local Success, Frame, Size = pcall(function()
        if Model:IsA("BasePart") then return Model.CFrame, Model.Size end
        return Model:GetBoundingBox()
    end)

    if not Success then
        return nil, "unsafe"
    end

    local Half = Size * 0.5

    local MinX = math.huge
    local MinY = math.huge

    local MaxX = -math.huge
    local MaxY = -math.huge

    local MinDepth = math.huge

    local Front = 0
    local Behind = 0
    local Near = 0.06
    local WorldPoints, ScreenPoints = {}, {}
    local FallbackPoint, FallbackDepth = nil, -math.huge

    local function Include(Point, WorldPoint)
        MinX = math.min(MinX, Point.X)
        MinY = math.min(MinY, Point.Y)
        MaxX = math.max(MaxX, Point.X)
        MaxY = math.max(MaxY, Point.Y)
        MinDepth = math.min(MinDepth, Point.Z)
        if Point.Z > FallbackDepth then
            FallbackPoint, FallbackDepth = WorldPoint, Point.Z
        end
    end

    for Index, Corner in ipairs(Corners) do
        local WorldPoint = Frame:PointToWorldSpace(Half * Corner)
        local Point = Camera:WorldToViewportPoint(WorldPoint)
        WorldPoints[Index], ScreenPoints[Index] = WorldPoint, Point
        if Point.Z < Near then
            Behind += 1
        else
            Front += 1
            Include(Point, WorldPoint)
        end
    end

    if Front == 0 then
        return nil, "offscreen"
    end

    -- Clip the twelve box edges against a positive near plane instead of
    -- invalidating all avatar anchors when one rig intersects the camera.
    if Behind > 0 then
        for I = 1, 8 do
            for _, Step in ipairs({1, 2, 4}) do
                if math.floor((I - 1) / Step) % 2 == 0 then
                    local J = I + Step
                    local A, B = ScreenPoints[I], ScreenPoints[J]
                    if (A.Z < Near) ~= (B.Z < Near) then
                        local Alpha = (Near - A.Z) / (B.Z - A.Z)
                        local WorldPoint = WorldPoints[I]:Lerp(WorldPoints[J], Alpha)
                        local Point = Camera:WorldToViewportPoint(WorldPoint)
                        Include(Point, WorldPoint)
                    end
                end
            end
        end
    end

    local Viewport = Camera.ViewportSize

    if MinX ~= MinX or MinY ~= MinY or MaxX ~= MaxX or MaxY ~= MaxY
        or math.abs(MinX) == math.huge or math.abs(MinY) == math.huge
        or math.abs(MaxX) == math.huge or math.abs(MaxY) == math.huge then
        return nil, "unsafe"
    end

    if MaxX < 0
        or MaxY < 0
        or MinX > Viewport.X
        or MinY > Viewport.Y then

        return nil, "offscreen"
    end

    return {
        MinX = MinX,
        MinY = MinY,
        MaxX = MaxX,
        MaxY = MaxY,
        Depth = MinDepth,
        WorldCenter = Frame.Position,
        FallbackPoint = FallbackPoint
    }, "visible"
end

local function OriginalTextureLock(
    Self,
    Camera,
    DT,
    Position,
    State
)
    local Viewport = Camera.ViewportSize

    local Center = Camera:WorldToViewportPoint(
        Position
    )

    if Center.Z <= 0.05 then
        return nil
    end

    local Top = Camera:WorldToViewportPoint(
        Position
        + Camera.CFrame.UpVector
        * (Self.Config.ReferenceStuds or 5)
    )

    local Height = math.max(math.abs(Top.Y - Center.Y), 1)
    -- Keep subpixel avatars from driving procedural textures into extreme frequencies.
    local MaxZoom = math.clamp(tonumber(Self.Config.MaxTextureZoom) or 8, 1, 30)
    local RawZoom = Viewport.Y * (Self.Config.ReferenceHeight or 0.55) / Height
    local Target = math.clamp(RawZoom, 0.025, MaxZoom)
    -- Ease out of object-relative scaling when the reference height is tiny.
    local Detail = math.clamp((Height - 4) / 20, 0, 1)
    Detail = Detail * Detail * (3 - 2 * Detail)
    Target = 1 + (Target - 1) * Detail
    State.Zoom = math.clamp(State.Zoom, 0.025, MaxZoom)

    local Alpha = 1 - math.exp(
        -math.max(DT, 0)
        * (Self.Config.ZoomSmoothing or 30)
    )

    State.Zoom += (
        Target - State.Zoom
    ) * Alpha

    return Center, State.Zoom
end

function Renderer:ResetAnchorUniforms(Mode)
    self.AnchorCount = 0
    self.AnchorOverflow = 0
    self.TextureLockMode = Mode or "inactive"
    table.clear(self.AnchorSlots)
    self:UpdateUniform("PrismAnchorCount", 0)
    for _, mask in pairs(self.Masks) do
        if mask.FillColor ~= MASK_COLOR then mask.FillColor = MASK_COLOR end
    end
end

-- Assign stable identities to the selected owners. Rectangles can overlap,
-- but their projection origins and scales are never merged.
function Renderer:AssignAnchorSlots(Anchors, Count)
    local selected, used = {}, {}
    for i=1,Count do selected[Anchors[i].Key] = true end
    for key,slot in pairs(self.AnchorSlots) do
        if selected[key] then used[slot] = true else self.AnchorSlots[key] = nil end
    end
    for i=1,Count do
        local anchor = Anchors[i]
        local slot = self.AnchorSlots[anchor.Key]
        if not slot then
            for candidate=1,MAX_ANCHORS do
                if not used[candidate] then slot=candidate; break end
            end
            self.AnchorSlots[anchor.Key]=slot
            used[slot]=true
        end
        anchor.MaskId=slot
    end
    -- All detached model masks belonging to an owner carry the same code.
    -- Unanchored/overflow masks retain neutral magenta and a fixed sample.
    for model,mask in pairs(self.Masks) do
        local data=model==self.Character and self.CharacterData or self.RemoteOwners[model]
        local key=(data and data.Player) or model
        local slot=self.AnchorSlots[key]
        local color=slot and AnchorMaskColor(slot) or MASK_COLOR
        if mask.FillColor~=color then mask.FillColor=color end
    end
end

function Renderer:UpdateAvatarCoordinates(
    Camera,
    DT,
    MaskCount
)
    if #self.ActiveModels == 0 then
        self:EmptyBounds()
        self:ResetAnchorUniforms("inactive")

        return
    end

    local Anchors = self.Anchors

    table.clear(Anchors)

    local Viewport = Camera.ViewportSize
    local Padding = self.Config.BoundsPadding or 12

    local GlobalMinX = math.huge
    local GlobalMinY = math.huge

    local GlobalMaxX = -math.huge
    local GlobalMaxY = -math.huge

    local HasBounds = false
    local UnsafeBounds = false
    local Groups = {}
    local GroupList = {}
    local LockEnabled = self.Config.ZoomLock ~= false

    if self.FirstPerson then self.Zoom = 1 end

    for _, Model in ipairs(self.ActiveModels) do
        if Model.Parent then
            local Bounds, Status = ProjectModelBounds(Camera, Model)
            if Status == "unsafe" then UnsafeBounds = true end
            if Bounds then
                HasBounds = true
                GlobalMinX = math.min(GlobalMinX, Bounds.MinX)
                GlobalMinY = math.min(GlobalMinY, Bounds.MinY)
                GlobalMaxX = math.max(GlobalMaxX, Bounds.MaxX)
                GlobalMaxY = math.max(GlobalMaxY, Bounds.MaxY)

                if LockEnabled then
                    local Data = Model == self.Character and self.CharacterData or self.RemoteOwners[Model]
                    local Owner = Data and Data.Player
                    -- Detached mesh masks belonging to one player use the same
                    -- texture origin and union of their projected rectangles.
                    local Key = Owner or Model
                    local Group = Groups[Key]
                    local Root = DescriptorPart(Data, Model, "Root")
                    local Position = Root and Root.Position or Bounds.WorldCenter
                    local Priority = Model:IsA("Model") and (Root and 3 or 2) or 1
                    if not Group then
                        Group = {
                            Key = Key, Model = Model, Owner = Owner,
                            MinX = Bounds.MinX, MinY = Bounds.MinY,
                            MaxX = Bounds.MaxX, MaxY = Bounds.MaxY,
                            Depth = Bounds.Depth, Position = Position,
                            Priority = Priority, FallbackPoint = Bounds.FallbackPoint,
                        }
                        Groups[Key] = Group
                        GroupList[#GroupList + 1] = Group
                    else
                        Group.MinX = math.min(Group.MinX, Bounds.MinX)
                        Group.MinY = math.min(Group.MinY, Bounds.MinY)
                        Group.MaxX = math.max(Group.MaxX, Bounds.MaxX)
                        Group.MaxY = math.max(Group.MaxY, Bounds.MaxY)
                        Group.Depth = math.min(Group.Depth, Bounds.Depth)
                        if Priority > Group.Priority or (Priority == Group.Priority
                            and self:GetModelId(Model, Data) > self:GetModelId(Group.Model)) then
                            Group.Model, Group.Position = Model, Position
                            Group.Priority, Group.FallbackPoint = Priority, Bounds.FallbackPoint
                        end
                    end
                end
            end
        end
    end

    for _, Group in ipairs(GroupList) do
        local State
        if Group.Owner == Player or Group.Model == self.Character then
            State = self
        else
            State = self.AnchorZoom[Group.Key]
            if not State then
                State = {Zoom = 1}
                self.AnchorZoom[Group.Key] = State
            end
        end
        local Center, Zoom = OriginalTextureLock(self, Camera, DT, Group.Position, State)
        if not Center and Group.FallbackPoint then
            Center, Zoom = OriginalTextureLock(self, Camera, DT, Group.FallbackPoint, State)
        end
        if Center then
            local AnchorPadding = math.max(0, Padding)
            Anchors[#Anchors + 1] = {
                X = Center.X, Y = Viewport.Y - Center.Y,
                MinX = Group.MinX - AnchorPadding,
                MinY = Viewport.Y - Group.MaxY - AnchorPadding,
                MaxX = Group.MaxX + AnchorPadding,
                MaxY = Viewport.Y - Group.MinY + AnchorPadding,
                Zoom = Zoom, Depth = Group.Depth,
                UserId = Group.Owner and Group.Owner.UserId or self:GetModelId(Group.Model),
                Key = Group.Key,
            }
        end
    end

    if UnsafeBounds
        or self.Config.PrecisionBounds == false then

        self:DisableBounds()

    elseif HasBounds then
        self:UpdateUniform(
            "PrismBoundsMinX",
            GlobalMinX - Padding,
            0.1
        )

        self:UpdateUniform(
            "PrismBoundsMinY",
            GlobalMinY - Padding,
            0.1
        )

        self:UpdateUniform(
            "PrismBoundsMaxX",
            GlobalMaxX + Padding,
            0.1
        )

        self:UpdateUniform(
            "PrismBoundsMaxY",
            GlobalMaxY + Padding,
            0.1
        )

        self:UpdateUniform(
            "PrismBoundsReady",
            1
        )

        self.BoundsActive = true
    else
        self:EmptyBounds()
    end

    if not LockEnabled then
        self:ResetAnchorUniforms("disabled")

        return
    end

    local Total = #Anchors
    local SafeCount = Total

    table.sort(Anchors, function(A, B)
        if A.Depth == B.Depth then
            return A.UserId < B.UserId
        end
        return A.Depth < B.Depth
    end)

    local Count = math.min(SafeCount, MAX_ANCHORS)
    if Count == 0 then
        self:ResetAnchorUniforms(UnsafeBounds and "screen-ambiguous" or "screen")
        return
    end

    self:AssignAnchorSlots(Anchors, Count)
    self.AnchorCount = Count
    self.AnchorOverflow = math.max(0, SafeCount - Count)
    self.TextureLockMode = Count < Total and "anchored-identity-partial" or "anchored-identity"


    for Index = 1, Count do
        local Anchor = Anchors[Index]
        local Names = AnchorNames[Index]

        for _, Field in ipairs(AnchorFields) do
            local Epsilon = 0.05

            if Field == "Zoom"
                or Field == "Depth" then

                Epsilon = 0.0001
            end

            self:UpdateUniform(
                Names[Field],
                Anchor[Field],
                Epsilon
            )
        end
    end

    self:UpdateUniform(
        "PrismAnchorCount",
        Count
    )
end

function Renderer:UpdateCameraMode(Camera)
    local FirstPerson =
        self:DetectFirstPerson(Camera)

    if FirstPerson == self.FirstPerson then
        return
    end

    -- Remote masks do not depend on local first-person state.
    if self.Character and self.Masks[self.Character] and FirstPerson then
        self.Masks[self.Character].Enabled = false
    end

    self.FirstPerson = FirstPerson
    self.CameraTransitions += 1

    self.Zoom = 1
    self.BoundsActive = false

    self:ResetAnchorUniforms("inactive")
    self:DisableBounds()

    self:RefreshTargets()
end

function Renderer:UpdateRuntime(DT)
    if not self.Enabled
        or self.Switching
        or self.Destroyed then

        return
    end

    local Camera = workspace.CurrentCamera

    if not Camera then
        self:SetVisible(false)

        return
    end

    if not self.Shader then
        self:SetVisible(false)
        return
    end

    if self.LastVisible and self.Shader.Visible ~= true then
        self:DisableMasks()
        self.LastVisible = false
    end

    local Size = Camera.ViewportSize

    if Size.X <= 0 or Size.Y <= 0 then
        self:SetVisible(false)

        return
    end

    if HasModels(self.Layers) then
        if Camera ~= self.Camera then
            self:BindCamera()

            self.RefreshQueued = true
        end

        self:UpdateCameraMode(Camera)

        local Now = os.clock()

        if Now >= self.NextRemoteAudit then
            self.NextRemoteAudit = Now + math.clamp(tonumber(self.Config.CharacterAuditInterval) or 0.25, 0.1, 2)
            self.RefreshQueued = true
        end

        if self.RefreshQueued then
            self:RefreshTargets()
        end
    end

    -- Collect targets without enabling new markers before uniforms are ready.
    local MaskCount = self:ValidateMasks(Camera, false, true)

    if MaskCount == 0
        and not self.Layers.scene then

        self:SetVisible(false)
        return
    end

    if self.LastViewport ~= Size then
        self.Shader.Size = Size
        self.LastViewport = Size
    end

    if self.Dynamic then
        if self.Layers.avatar then
            self:UpdateAvatarCoordinates(
                Camera,
                DT,
                MaskCount
            )
        end

    end

    self:SetVisible(true)
    self:ValidateMasks(Camera, true)
end

function Renderer:CreateShader(Pixel, Dynamic, Layers)
    local Shader
    local OrderAccepted = false

    local Success, Error = pcall(function()
        Shader = Drawing.new("Shader")

        local Camera = workspace.CurrentCamera

        Shader.Position = Vector2.zero

        Shader.Size = Camera
            and Camera.ViewportSize
            or Vector2.new(1920, 1080)

        Shader.Visible = false

        SetShaderOrder(
            Shader,
            self.ShaderZIndex
        )

        Shader.Vertex = Vertex

        Shader.Pixel = Dynamic
            and "#define PRISM_DYNAMIC 1\n" .. Pixel
            or Pixel

        assert(
            Shader:Create() ~= false,
            "HLSL compilation failed"
        )

        Shader.Visible = false

        OrderAccepted = SetShaderOrder(
            Shader,
            self.ShaderZIndex
        )

        if Dynamic then
            local function Verify(Name)
                SetUniform(Shader, Name, 0.75)

                local Value = Shader:Get(Name)

                assert(
                    type(Value) == "number"
                        and math.abs(Value - 0.75) < 0.001,

                    "Uniform validation failed: " .. Name
                )

                SetUniform(Shader, Name, 0)
            end

            if Layers.avatar then
                Verify("PrismBoundsReady")
                Verify("PrismAnchorCount")

                Verify("PrismAnchor1X")
                Verify("PrismAnchor1Zoom")
                Verify("PrismAnchor1Depth")
                Verify("PrismAnchor1MaskId")

                Verify(
                    "PrismAnchor"
                    .. MAX_ANCHORS
                    .. "Depth"
                )
            end

        end

        assert(
            not self.Destroyed,
            "Renderer destroyed"
        )
    end)

    if not Success then
        ReleaseShader(Shader)
        error(Error, 0)
    end

    self.Compilations += 1

    return Shader, OrderAccepted
end

function Renderer:Compile(Pixel, Layers)
    if not Pixel then
        return nil, false, false
    end

    assert(
        not self.Compiling,
        "Compilation busy"
    )

    self.Compiling = true
    self.DynamicFailure = nil

    local WantsDynamic = Layers.avatar ~= nil
    if WantsDynamic
        and self.Config.DynamicUniforms ~= false then

        local Success, Result, OrderAccepted =
            pcall(function()
                return self:CreateShader(
                    Pixel,
                    true,
                    Layers
                )
            end)

        if Success then
            self.Compiling = false

            return Result, true, OrderAccepted
        end

        self.DynamicFailure = tostring(Result)
        warn(
            "[Prism] Dynamic uniforms unavailable:",
            Result
        )

        warn(
            "[Prism] Falling back to screen coordinates"
        )
    end

    local Success, Result, OrderAccepted =
        pcall(function()
            return self:CreateShader(
                Pixel,
                false,
                Layers
            )
        end)

    self.Compiling = false

    if not Success then
        error(Result, 0)
    end

    return Result, false, OrderAccepted
end

function Renderer:DeactivateTargets()
    self:SetVisible(false)

    self:ClearAvatar()
    for _,connections in pairs(self.RemoteConnections) do Disconnect(connections) end
    table.clear(self.RemoteConnections)
end

function Renderer:SyncTargets(Previous)
    Previous = Previous or {}

    local HadAvatar = HasModels(Previous)
    local HasAvatar = HasModels(self.Layers)

    if HadAvatar ~= HasAvatar then
        if HasAvatar then
            for _,Other in ipairs(Players:GetPlayers()) do self:TrackRemote(Other) end
            self:BindCamera()

            local Camera = workspace.CurrentCamera

            self.FirstPerson = Camera
                and self:DetectFirstPerson(Camera)
                or false

            self:RefreshTargets()
        else
            self:ClearAvatar()
            for _,connections in pairs(self.RemoteConnections) do Disconnect(connections) end
            table.clear(self.RemoteConnections)
        end

    elseif HasAvatar then
        self:QueueRefresh()
    end
end

function Renderer:FailClosed(Error)
    self.Enabled = false
    self.Switching = false

    pcall(function()
        self:DisableMasks()
    end)

    pcall(function()
        self:SetVisible(false)
    end)

    pcall(function()
        self:ClearAvatar()
    end)

    warn(
        "[Prism] Rendering stopped:",
        Error
    )
    if type(self.Config.OnError) == "function" then
        pcall(self.Config.OnError, Error, self)
    end
end

function Renderer:SwapLayers(NewLayers)
    assert(
        self.Active and not self.Destroyed,
        "Renderer inactive"
    )

    assert(
        not self.Switching and not self.Compiling,
        "Shader switch busy"
    )

    local Pixel =
        self.Translator.Compose(NewLayers)

    local NewShader, NewDynamic, NewOrder =
        self:Compile(Pixel, NewLayers)

    local OldShader = self.Shader
    local OldDynamic = self.Dynamic
    local OldPixel = self.CurrentPixel
    local OldLayers = self.Layers

    local OldOrder = self.ShaderZIndexAccepted

    local WasEnabled = self.Enabled

    self.Switching = true

    local Success, Error = pcall(function()
        self:SetVisible(false)

        self.Shader = NewShader
        self.Dynamic = NewDynamic
        self.CurrentPixel = Pixel

        self.Layers = NewLayers

        self.ShaderZIndexAccepted = NewOrder

        self:ResetRuntimeCache()

        if WasEnabled then
            self:SyncTargets(OldLayers)
        end

        self.Switching = false

        if WasEnabled then
            self:UpdateRuntime(1)
        end
    end)

    if not Success then
        pcall(function()
            self:DeactivateTargets()
        end)

        ReleaseShader(NewShader)

        self.Shader = OldShader
        self.Dynamic = OldDynamic
        self.CurrentPixel = OldPixel

        self.Layers = OldLayers
        self.Enabled = WasEnabled

        self.ShaderZIndexAccepted = OldOrder

        self:ResetRuntimeCache()

        self.Switching = false

        if WasEnabled then
            local Restored, RestoreError =
                pcall(function()
                    self:SyncTargets({})
                    self:UpdateRuntime(1)
                end)

            if not Restored then
                self:FailClosed(RestoreError)
            end
        end

        error(Error, 0)
    end

    ReleaseShader(OldShader)

    if NewShader and not NewOrder then
        warn(
            "[Prism] Shader ZIndex unavailable"
        )
    end

    return true
end

function Renderer:ReplaceShader(Pixel)
    assert(
        type(Pixel) == "string",
        "Expected translated shader"
    )

    local Target = ReadTarget(Pixel)

    assert(
        Target == "avatar"
            or Target == "scene",

        "Invalid shader target"
    )

    local NewLayers = table.clone(self.Layers)

    if Target == "scene" then
        NewLayers = {
            scene = Pixel
        }
    else
        NewLayers.scene = nil

        local Slot = Target

        if NewLayers[Slot] == Pixel then
            return true
        end

        NewLayers[Slot] = Pixel
    end

    return self:SwapLayers(NewLayers)
end

function Renderer:ClearLayer(Target)
    if Target == "body" then
        Target = "avatar"
    end

    assert(
        Target == "avatar"
            or Target == "scene",

        "Invalid layer"
    )

    if not self.Layers[Target] then
        return true
    end

    local NewLayers = table.clone(self.Layers)

    NewLayers[Target] = nil

    return self:SwapLayers(NewLayers)
end

function Renderer:SetEnabled(Value)
    if not self.Active or self.Destroyed then
        return
    end

    Value = Value == true

    if self.Enabled == Value then
        return
    end

    self.Enabled = Value

    if not Value then
        self:DeactivateTargets()
        return
    end

    self:ResetRuntimeCache()

    local Success, Error = pcall(function()
        self:SyncTargets({})
        self:UpdateRuntime(1)
    end)

    if not Success then
        self:FailClosed(Error)
        error(Error, 0)
    end
end

function Renderer:Start(Pixel)
    assert(
        not self.Active,
        "Already running"
    )

    assert(
        not self.Destroyed,
        "Renderer destroyed"
    )

    self.Active = true
    self.Enabled = true

    local function Guard(Callback)
        local Success, Error = pcall(Callback)

        if not Success then
            self:FailClosed(Error)
        end
    end

    self.Connections.RemoteAdded =
        Players.PlayerAdded:Connect(function(Other)
            self:TrackRemote(Other)
        end)

    self.Connections.RemoteRemoving =
        Players.PlayerRemoving:Connect(function(Other)
            self:UntrackRemote(Other)
        end)

    self.Connections.LocalTeam =
        Player:GetPropertyChangedSignal(
            "Team"
        ):Connect(function()
            self:QueueRefresh()
        end)

    self.Connections.LocalNeutral =
        Player:GetPropertyChangedSignal(
            "Neutral"
        ):Connect(function()
            self:QueueRefresh()
        end)

    for _, Other in ipairs(Players:GetPlayers()) do
        self:TrackRemote(Other)
    end

    self.Connections.CharacterAdded =
        Player.CharacterAdded:Connect(function(Character)
            if self.Enabled and HasModels(self.Layers) then
                Guard(function()
                    self:QueueRefresh()
                end)
            end
        end)

    self.Connections.CharacterRemoving =
        Player.CharacterRemoving:Connect(function(Character)
            if self.LastProviderRecords then
                for Index = #self.LastProviderRecords, 1, -1 do
                    if self.LastProviderRecords[Index].Player == Player then
                        table.remove(self.LastProviderRecords, Index)
                    end
                end
            end
            if self.Character then
                self:RemoveMask(self.Character)
                self.CharacterData = nil
                self:BindCharacter(nil)
            end
            self:QueueRefresh()
        end)

    self.Connections.CameraChanged =
        workspace:GetPropertyChangedSignal(
            "CurrentCamera"
        ):Connect(function()
            if not self.Enabled then
                return
            end

            Guard(function()
                self:QueueRefresh()

            end)
        end)

    RunService:BindToRenderStep(
        self.RenderBinding,
        Enum.RenderPriority.Last.Value - 1,
        function(DT)
            if self.Enabled
                and not self.Switching
                and not self.Destroyed then

                Guard(function()
                    self:UpdateRuntime(DT)
                end)
            end
        end
    )

    if self.Config.LayerHotkeys ~= false then
        self.Connections.Input =
            UIS.InputBegan:Connect(function(Input, Processed)
                if Processed
                    or UIS:GetFocusedTextBox()
                    or not self.Active then

                    return
                end

                local Alt =
                    UIS:IsKeyDown(Enum.KeyCode.LeftAlt)
                    or UIS:IsKeyDown(Enum.KeyCode.RightAlt)

                if not Alt then
                    return
                end

                local Success, Error = pcall(function()
                    if Input.KeyCode == Enum.KeyCode.One then
                        self:ClearLayer("avatar")

                    end
                end)

                if not Success then
                    warn("[Prism]", Error)
                end
            end)
    end

    local Success, Error = pcall(function()
        if Pixel ~= nil then self:ReplaceShader(Pixel) end
    end)

    if not Success then
        self:Destroy()
        error(Error, 0)
    end

    print(
        "[Prism] Renderer v"
            .. Renderer.Version
    )

    print(
        "[Prism] Original texture locking enabled"
    )

    print(
        "[Prism] Maximum texture anchors:",
        MAX_ANCHORS
    )

    print(
        "[Prism] Registered remote characters:",
        self.RegisteredRemoteCount
    )

    print(
        "[Prism] Dynamic uniforms:",
        self.Dynamic
    )

    print(
        "[Prism] Shader ZIndex accepted:",
        self.ShaderZIndexAccepted
    )

    print(
        "[Prism] Shader ZIndex:",
        self.ShaderZIndex
    )
end

function Renderer:GetStats()
    local MaskCount = 0
    local EnabledMasks = 0
    local LayerCount = 0

    for _, Mask in pairs(self.Masks) do
        MaskCount += 1

        if Mask.Enabled then
            EnabledMasks += 1
        end
    end

    for _ in pairs(self.Layers) do
        LayerCount += 1
    end

    return {
        Version = Renderer.Version,

        Active = self.Active,
        Enabled = self.Enabled,

        FirstPerson = self.FirstPerson,

        CameraMode = self.FirstPerson
            and "FirstPerson"
            or "ThirdPerson",

        CameraTransitions =
            self.CameraTransitions,

        AvatarActive = self.Enabled
            and self.Layers.avatar ~= nil,


        SceneActive = self.Enabled
            and self.Layers.scene ~= nil,

        Layers = LayerCount,

        ActiveMasks = MaskCount,
        EnabledMasks = EnabledMasks,
        MaskBudget = self.MaskBudget,
        SkippedMasks = self.SkippedMasks,

        TeamCheck = self.Config.TeamCheck == true,

        SharedCharacterProvider = self.Config.CharacterProvider ~= nil,
        ProviderTargets = self.ProviderTargetCount or 0,
        ProviderError = self.ProviderError,
        ProviderHolding = self.ProviderHolding == true,
        Revision = Renderer.Revision,
        RegisteredRemoteCharacters =
            self.RegisteredRemoteCount,

        RemoteCharacters =
            self.VisibleRemoteCount,

        EquippedTools = self.ToolCount,

        TextureLock =
            self.Dynamic
            and self.Config.ZoomLock ~= false,

        TextureLockMode = self.Dynamic
            and self.TextureLockMode
            or "static-fallback",

        AnchorCount = self.AnchorCount,
        AnchorOverflow = self.AnchorOverflow,

        MaximumAnchors = MAX_ANCHORS,

        DynamicCoordinates = self.Dynamic,
        DynamicFailure = self.DynamicFailure,

        PrecisionBounds = self.BoundsActive,

        ShaderZIndex = self.ShaderZIndex,

        ShaderZIndexAccepted =
            self.ShaderZIndexAccepted,

        RenderOrderVerified = false,

        TargetRefreshes =
            self.TargetRefreshes,

        UniformWrites = self.UniformWrites,
        Compilations = self.Compilations,

        FullResolution = true,

        FullscreenPasses =
            self.Shader
            and self.Enabled
            and self.LastVisible
            and 1
            or 0,

        Zoom = self.Zoom,

        Target = LayerCount > 1 and "composite"
            or self.Layers.scene
            and "scene"
            or (
                self.Layers.avatar
                and "avatar"
            )
            or "none"
    }
end

function Renderer:Destroy()
    if self.Destroyed then
        return
    end

    self.Destroyed = true
    self.Active = false
    self.Enabled = false

    RunService:UnbindFromRenderStep(
        self.RenderBinding
    )

    Disconnect(self.Connections)

    for _, Connections in pairs(
        self.RemoteConnections
    ) do
        Disconnect(Connections)
    end

    table.clear(self.RemoteConnections)

    pcall(function()
        self:DisableMasks()
    end)

    pcall(function()
        self:DeactivateTargets()
    end)

    ReleaseShader(self.Shader)

    if self.MaskFolder then
        self.MaskFolder:Destroy()
        self.MaskFolder = nil
    end

    self.Shader = nil
    self.CurrentPixel = nil

    self.Dynamic = false
    self.ShaderZIndexAccepted = false

    table.clear(self.Layers)

    self:ResetRuntimeCache()

    if self.OnDestroy then
        pcall(self.OnDestroy)
        self.OnDestroy = nil
    end

    print("[Prism] All layers unloaded")
end

return Renderer
