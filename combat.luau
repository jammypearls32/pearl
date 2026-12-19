local function warn(...) end
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local Combat = {Config={Enabled=false,Silent=false,AimPart="UpperTorso",Prediction=0.007,Smoothness=2.5,Fov=150,FovCircle=false,SilentPrediction=0.007,SilentFov=150,SilentFovCircle=false,SilentMethod="Raycast",AdaptiveAim=false,TeamCheck=true,FriendCheck=false,WallCheck=false,DeadCheck=true,StickyAim=false},Destroyed=false}
local State = {Toggles=Combat.Config}
local GameAdapter, CharacterResolver, AimResolver
local sessionGeneration=0
local AimPartAliases = {
	HumanoidRootPart={"HumanoidRootPart","Torso"}, Head={"Head"}, UpperTorso={"UpperTorso","Torso"},
	LeftArm={"LeftUpperArm","LeftLowerArm","LeftHand","Left Arm"}, RightArm={"RightUpperArm","RightLowerArm","RightHand","Right Arm"},
	LeftLeg={"LeftUpperLeg","LeftLowerLeg","LeftFoot","Left Leg"}, RightLeg={"RightUpperLeg","RightLowerLeg","RightFoot","Right Leg"},
}
local FriendChecks = {}
do
	local friendCache = setmetatable({}, { __mode = "k" })
	local friendPending = setmetatable({}, { __mode = "k" })
	local function refreshFriend(player)
		if not player or player == LocalPlayer or friendCache[player] ~= nil or friendPending[player] then return end
		local generation=sessionGeneration
		friendPending[player] = generation
		task.spawn(function()
			local ok, result = pcall(function()
				return LocalPlayer:IsFriendsWith(player.UserId)
			end)
			if not Combat.Destroyed and generation==sessionGeneration and player.Parent == Players then friendCache[player] = ok and result == true or false end
			if friendPending[player]==generation then friendPending[player] = nil end
		end)
	end
	local function isFriend(player)
		if friendCache[player] == nil then refreshFriend(player) end
		return friendCache[player] == true
	end
	local function passesFriendCheck(player)
		if not State.Toggles.FriendCheck then return true end
		if not player or player == LocalPlayer then return false end
		if friendCache[player] == nil then
			refreshFriend(player)
			return false
		end
		return friendCache[player] ~= true
	end
	FriendChecks.cache = friendCache
	FriendChecks.pending = friendPending
	FriendChecks.refresh = refreshFriend
	FriendChecks.isFriend = isFriend
	FriendChecks.passes = passesFriendCheck
end
	local workspaceModels = {}
	local lastWorkspaceSearch = -math.huge
	local function isValidEspModel(model)
		return model and model:IsA("Model") and model:IsDescendantOf(workspace) and model:FindFirstChildWhichIsA("BasePart", true) ~= nil
	end
	local function updateWorkspaceModels()
		if os.clock() - lastWorkspaceSearch < 2 then return end
		lastWorkspaceSearch = os.clock()
		local names = {}
		for _, player in ipairs(Players:GetPlayers()) do
			if player ~= LocalPlayer then names[string.lower(player.Name)] = player end
		end
		local best = {}
		for _, object in ipairs(workspace:GetChildren()) do
			if object:IsA("Model") then
				local player = names[string.lower(object.Name)]
				if player and isValidEspModel(object) then best[player] = object end
			end
		end
		for _, player in ipairs(Players:GetPlayers()) do
			if player ~= LocalPlayer then
				local character = player.Character
				if isValidEspModel(character) then
					workspaceModels[player] = character
				elseif best[player] then
					workspaceModels[player] = best[player]
				elseif not isValidEspModel(workspaceModels[player]) then
					workspaceModels[player] = nil
				end
			end
		end
	end
	local espResolvedModels = setmetatable({}, { __mode = "k" })
	local function getEspCharacter(player)
		if not player then return nil end
        if CharacterResolver then
            local ok, model=pcall(CharacterResolver,player)
            if ok and typeof(model)=="Instance" and isValidEspModel(model) then return model end
        end
		local current = player.Character
		if isValidEspModel(current) then
			espResolvedModels[player] = current
			return current
		end
		updateWorkspaceModels()
		local fallback = workspaceModels[player]
		if isValidEspModel(fallback) and (not current or not current:IsDescendantOf(workspace)) then
			espResolvedModels[player] = fallback
			return fallback
		end
		espResolvedModels[player] = nil
		return nil
	end
	local function getEspModelBounds(char)
		if not char or not char:IsA("Model") then return nil end
		local origin = char:FindFirstChild("HumanoidRootPart", true) or char:FindFirstChild("Root", true) or char.PrimaryPart
		local low = Vector3.new(math.huge, math.huge, math.huge)
		local high = Vector3.new(-math.huge, -math.huge, -math.huge)
		local count = 0
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and not part:FindFirstAncestorWhichIsA("Accessory") and not part:FindFirstAncestorWhichIsA("Tool") then
				if not origin or not origin:IsA("BasePart") or (part.Position - origin.Position).Magnitude < 30 then
					local half = part.Size * 0.5
					local cf = part.CFrame
					local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
					local ext = Vector3.new(math.abs(r.X)*half.X + math.abs(u.X)*half.Y + math.abs(l.X)*half.Z, math.abs(r.Y)*half.X + math.abs(u.Y)*half.Y + math.abs(l.Y)*half.Z, math.abs(r.Z)*half.X + math.abs(u.Z)*half.Y + math.abs(l.Z)*half.Z)
					low = low:Min(part.Position - ext)
					high = high:Max(part.Position + ext)
					count += 1
				end
			end
		end
		if count == 0 then return nil end
		return CFrame.new((low + high) * 0.5), high - low
	end
local function getModelTargetData(player)
	local model = getEspCharacter(player)
	if not model then return nil end
	local cf, size = getEspModelBounds(model)
	if not cf then return nil end
	local anchor = cf.Position
	local motionPart, minDist = nil, math.huge
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("BasePart") and not item:FindFirstAncestorWhichIsA("Accessory") and not item:FindFirstAncestorWhichIsA("Tool") then
			local dist = (item.Position - anchor).Magnitude
			if dist < minDist then motionPart, minDist = item, dist end
		end
	end
	return model, cf, size, motionPart
end
local modelPositionVisible
local function getModelAimPosition(player, selection, adaptive, reference)
	local model, cf, size, part = getModelTargetData(player)
	if not model then return nil end
	local half = size.Y * 0.5
	local offsets = {
		HumanoidRootPart = Vector3.new(0, 0, 0),
		Head = Vector3.new(0, half * 0.72, 0),
		UpperTorso = Vector3.new(0, half * 0.35, 0),
		LeftArm = Vector3.new(-size.X * 0.35, half * 0.15, 0),
		RightArm = Vector3.new(size.X * 0.35, half * 0.15, 0),
		LeftLeg = Vector3.new(-size.X * 0.18, -half * 0.5, 0),
		RightLeg = Vector3.new(size.X * 0.18, -half * 0.5, 0),
	}
	local chosen = cf:PointToWorldSpace(offsets[selection] or Vector3.zero)
	local camera = workspace.CurrentCamera or Camera
	if adaptive and camera and reference then
		if modelPositionVisible and modelPositionVisible(chosen, model) then
			return chosen, model, part
		end
		local candidates = {}
		for name, offset in pairs(offsets) do
			if name ~= selection then
				local candidate = cf:PointToWorldSpace(offset)
				local screen, shown = camera:WorldToViewportPoint(candidate)
				if shown and screen.Z > 0 then
					local distance = (Vector2.new(screen.X, screen.Y) - reference).Magnitude
					table.insert(candidates, { Position = candidate, Distance = distance })
				end
			end
		end
		table.sort(candidates, function(a, b) return a.Distance < b.Distance end)
		for _, candidate in ipairs(candidates) do
			if modelPositionVisible and modelPositionVisible(candidate.Position, model) then
				chosen = candidate.Position
				break
			end
		end
	end
	return chosen, model, part
end
local function getStandardCombatModel(player)
    if CharacterResolver and player then
        local ok,model=pcall(CharacterResolver,player)
        if ok and typeof(model)=="Instance" and isValidEspModel(model) then return model end
    end
	local model = player and player.Character
	if model and model:IsA("Model") and model:IsDescendantOf(workspace) then
		return model
	end
	return nil
end
local function getStandardCombatPart(model, selection)
	if not model then return nil end
	local aliases = AimPartAliases[selection] or {selection}
	for _, name in ipairs(aliases) do
		local part = model:FindFirstChild(name, true)
		if part and part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			return part
		end
	end
	return nil
end
local function getStandardAdaptivePart(model, selection, reference)
	if not model then return nil end
	local camera = workspace.CurrentCamera or Camera
	if not camera then return getStandardCombatPart(model, selection) end
	local selected = getStandardCombatPart(model, selection)
	if selected and modelPositionVisible and modelPositionVisible(selected.Position, model) then
		return selected
	end
	local choices = {"HumanoidRootPart", "Head", "UpperTorso", "LeftArm", "RightArm", "LeftLeg", "RightLeg"}
	local candidates, seen = {}, {}
	for _, choice in ipairs(choices) do
		local part = getStandardCombatPart(model, choice)
		if part and part ~= selected and not seen[part] then
			seen[part] = true
			local screen, onScreen = camera:WorldToViewportPoint(part.Position)
			if onScreen and screen.Z > 0 then
				local distance = reference
					and (Vector2.new(screen.X, screen.Y) - reference).Magnitude
					or (part.Position - camera.CFrame.Position).Magnitude
				table.insert(candidates, { Part = part, Distance = distance })
			end
		end
	end
	table.sort(candidates, function(a, b) return a.Distance < b.Distance end)
	for _, candidate in ipairs(candidates) do
		if modelPositionVisible and modelPositionVisible(candidate.Part.Position, model) then
			return candidate.Part
		end
	end
	return selected or (candidates[1] and candidates[1].Part) or getStandardCombatPart(model, "HumanoidRootPart")
end
local function getCombatAimPosition(player, selection, adaptive, reference)
    if AimResolver then
        local ok, position, customModel, part=pcall(AimResolver,player,selection,adaptive,reference)
        if ok and typeof(position)=="Vector3" and typeof(customModel)=="Instance" and isValidEspModel(customModel)
            and (part==nil or (typeof(part)=="Instance" and part:IsA("BasePart") and part:IsDescendantOf(customModel))) then
            return position,customModel,part
        end
    end
	local model = getStandardCombatModel(player)
	if model then
		local part
		if adaptive and reference then
			part = getStandardAdaptivePart(model, selection, reference)
		else
			part = getStandardCombatPart(model, selection)
		end
		if part then
			local workspaceModel = getEspCharacter(player)
			local valid = true
			if workspaceModel and workspaceModel ~= model then
				local bounds, size = getEspModelBounds(workspaceModel)
				if bounds then
					local limit = math.max(size.Magnitude * 1.5, 12)
					valid = (part.Position - bounds.Position).Magnitude <= limit
				end
			end
			if valid then
				local root = getStandardCombatPart(model, "HumanoidRootPart")
				return part.Position, model, root or part
			end
		end
	end
	return getModelAimPosition(player, selection, adaptive, reference)
end
local visibilityRaycastParams = RaycastParams.new()
visibilityRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
local visibilityFilteredCharacter
modelPositionVisible = function(position, model)
	local camera = workspace.CurrentCamera or Camera
	if not position or not camera then return false end
	local character = LocalPlayer.Character
	if visibilityFilteredCharacter ~= character then
		visibilityFilteredCharacter = character
		visibilityRaycastParams.FilterDescendantsInstances = character and {character} or {}
	end
	local origin = camera.CFrame.Position
	local direction = position - origin
	if direction.Magnitude < 0.01 then return true end
	local result = workspace:Raycast(origin, direction, visibilityRaycastParams)
	return result == nil or (model ~= nil and result.Instance:IsDescendantOf(model))
end
local function modelPassesWallCheck(position, model)
	return not State.Toggles.WallCheck or modelPositionVisible(position, model)
end
local function camIsValidTarget(plr)
	if not plr or plr == LocalPlayer or plr.Parent ~= Players then return false end
	local model = getStandardCombatModel(plr) or getEspCharacter(plr)
	if not model then return false end
	if State.Toggles.TeamCheck and LocalPlayer.Team ~= nil and plr.Team == LocalPlayer.Team then return false end
	if not FriendChecks.passes(plr) then return false end
	if State.Toggles.DeadCheck then
		local hum = model:FindFirstChildWhichIsA("Humanoid", true)
		if hum and hum.Health <= 0 then return false end
	end
	return true
end
local function camPlayerCanRemainLocked(plr)
	if not plr or plr == LocalPlayer or plr.Parent ~= Players then return false end
	if State.Toggles.TeamCheck and LocalPlayer.Team ~= nil and plr.Team == LocalPlayer.Team then return false end
	if not FriendChecks.passes(plr) then return false end
	return true
end

local RenderName = "FEM_Combat_" .. HttpService:GenerateGUID(false)
local Locked, Bound, LastSilentUpdate
local LastTool
local Connections = {}
local FovVisuals = {}
local silent = {enabled=false,updating=false,cache=nil,useAdapter=false,mouse=LocalPlayer:GetMouse()}
function Combat:SetResolvers(character, aim)
    assert(character==nil or type(character)=="function","Invalid character resolver")
    assert(aim==nil or type(aim)=="function","Invalid aim resolver")
    CharacterResolver, AimResolver=character,aim
    Locked=nil; silent.cache=nil; table.clear(workspaceModels); table.clear(espResolvedModels)
    lastWorkspaceSearch=-math.huge
end
function Combat:AttachAdapter(adapter)
    assert(not self.Destroyed, "Combat is destroyed")
    assert(type(adapter)=="table" and type(adapter.Destroy)=="function", "Invalid game adapter")
    if adapter.CanStart or adapter.Start or adapter.Update then
        assert(type(adapter.CanStart)=="function" and type(adapter.Start)=="function" and type(adapter.Update)=="function", "Invalid adapter lifecycle")
    end
    assert(not GameAdapter, "Game adapter already attached")
    GameAdapter=adapter
end
local function UpdateCircle(key, center, radius, visible)
    local circle=FovVisuals[key]
    if not circle and visible then
        local ok, object=pcall(Drawing.new,"Circle")
        if not ok then return end
        circle=object; FovVisuals[key]=object
        circle.Color=Color3.new(1,1,1); circle.Thickness=1; circle.Transparency=1
        circle.Filled=false; circle.NumSides=40; circle.ZIndex=8
    end
    if not circle then return end
    if not visible then pcall(function() circle:Remove() end); FovVisuals[key]=nil; return end
    if visible then
        if circle.Position~=center then circle.Position=center end
        if circle.Radius~=radius then circle.Radius=radius end
    end
    if circle.Visible~=visible then circle.Visible=visible end
end
local function SelectTarget(center,radius)
    local camera=workspace.CurrentCamera
    local best,bestDistance=nil,radius
    if not camera then return end
    for _,player in ipairs(Players:GetPlayers()) do
        if camIsValidTarget(player) then
            local position,model,part=getCombatAimPosition(player,Combat.Config.AimPart,Combat.Config.AdaptiveAim,center)
            if position and modelPassesWallCheck(position,model) then
                local screen,visible=camera:WorldToViewportPoint(position)
                if visible and screen.Z>0 then
                    local d=(Vector2.new(screen.X,screen.Y)-center).Magnitude
                    if d<bestDistance then best,bestDistance={player=player,position=position,model=model,part=part},d end
                end
            end
        end
    end
    return best
end
local function UpdateCamera(dt,center)
    local c=Combat.Config
    if Locked and not camIsValidTarget(Locked) then
        if c.StickyAim and camPlayerCanRemainLocked(Locked) then return end
        Locked=nil
    end
    if not Locked then
        local hit=SelectTarget(center,c.Fov)
        Locked=hit and hit.player or nil
    end
    if not Locked then return end
    local pos,model,part=getCombatAimPosition(Locked,c.AimPart,c.AdaptiveAim,center)
    if not pos then return end
    if not modelPassesWallCheck(pos,model) then if not c.StickyAim then Locked=nil end; return end
    local camera=workspace.CurrentCamera
    if not camera then return end
    local current=camera.CFrame
    local predicted=pos+(part and part.AssemblyLinearVelocity or Vector3.zero)*c.Prediction
    if (predicted-current.Position).Magnitude>0.001 then
        local alpha=1-(1-1/math.max(c.Smoothness,1))^(math.clamp(dt,0,1/15)*60)
        camera.CFrame=current:Lerp(CFrame.lookAt(current.Position,predicted,current.UpVector),alpha)
    end
end
local function UpdateSilent(center)
    local character=LocalPlayer.Character
    local tool=character and character:FindFirstChildOfClass("Tool")
    if tool~=LastTool then LastTool=tool; silent.cache=nil end
    silent.updating=true
    local ok,result=pcall(SelectTarget,center,Combat.Config.SilentFov)
    silent.updating=false
    if not ok or not result then silent.cache=nil; return end
    local part=result.part
    if not part or not part.Parent or not part:IsDescendantOf(result.model) then part=result.model:FindFirstChildWhichIsA("BasePart",true) end
    if not part then silent.cache=nil; return end
    silent.cache={part=part,position=result.position+part.AssemblyLinearVelocity*Combat.Config.SilentPrediction,model=result.model,player=result.player,stamp=os.clock()}
end
local function UpdateAdapter()
    if not GameAdapter or not GameAdapter.Update then
        silent.useAdapter=false
        return
    end
    if (not silent.enabled or (GameAdapter.CanStart and not GameAdapter:CanStart())) and GameAdapter.Stop then
        GameAdapter:Stop(); silent.useAdapter=false; return
    end
    silent.useAdapter=GameAdapter:Update(
        silent.cache and silent.cache.part or nil,
        silent.enabled,
        Combat.Config.SilentPrediction
    ) == true
end
-- Install generic hooks once per executor environment. They delegate to a live
-- module context and pass through unchanged after unload.
local env=type(getgenv)=="function" and getgenv() or shared
local HookState=env.__FEMUTILITY_COMBAT_HOOKS
if type(HookState)~="table" then HookState={}; env.__FEMUTILITY_COMBAT_HOOKS=HookState end
local function Redirect()
    if Combat.Destroyed or not silent.enabled or silent.updating or silent.useAdapter then return end
    local cache=silent.cache
    if not cache or not cache.part.Parent or not cache.model or not cache.part:IsDescendantOf(cache.model) or not cache.player or cache.player.Parent~=Players or os.clock()-cache.stamp>0.2 then return end
    if type(checkcaller)=="function" then local ok, own=pcall(checkcaller); if ok and own then return end end
    return cache
end
local function EnsureHook(method)
    if method=="Raycast" then
        if HookState.Raycast then return true end
        if type(hookmetamethod)~="function" or type(getnamecallmethod)~="function" then return false end
        local old
        local callback=function(self,...)
            local context=HookState.Context
            if context and context.Method()=="Raycast" and self==workspace and getnamecallmethod()=="Raycast" then
                local cache=context.Redirect()
                if cache then
                    local args=table.pack(...)
                    if typeof(args[1])=="Vector3" and typeof(args[2])=="Vector3" and (args[3]==nil or typeof(args[3])=="RaycastParams") then
                        local diff=cache.position-args[1]
                        if diff.Magnitude>0.001 then args[2]=diff.Unit*1000; return old(self,table.unpack(args,1,args.n)) end
                    end
                end
            end
            return old(self,...)
        end
        local ok,previous=pcall(hookmetamethod,game,"__namecall",type(newcclosure)=="function" and newcclosure(callback) or callback)
        if ok and type(previous)=="function" then old=previous; HookState.Raycast=true end
        return HookState.Raycast==true
    else
        if HookState.Mouse then return true end
        if type(hookmetamethod)~="function" then return false end
        local old
        local callback=function(self,key)
            local context=HookState.Context
            if context and context.Method()=="Mouse.Hit/Target" and self==context.Mouse and (key=="Hit" or key=="hit" or key=="Target" or key=="target") then
                local cache=context.Redirect()
                if cache then if key=="Target" or key=="target" then return cache.part end; return CFrame.new(cache.position) end
            end
            return old(self,key)
        end
        local ok,previous=pcall(hookmetamethod,game,"__index",type(newcclosure)=="function" and newcclosure(callback) or callback)
        if ok and type(previous)=="function" then old=previous; HookState.Mouse=true end
        return HookState.Mouse==true
    end
end
local Context={Mouse=silent.mouse,Method=function() return Combat.Config.SilentMethod end,Redirect=Redirect}
local function Update(dt)
    local c=Combat.Config
    Camera=workspace.CurrentCamera
    if Combat.Destroyed then return end
    if not Camera then
        UpdateCircle("Cam",Vector2.zero,0,false); UpdateCircle("Silent",Vector2.zero,0,false); silent.cache=nil; UpdateAdapter(); return
    end
    local center=Camera.ViewportSize/2
    local mouse=c.Silent and UserInputService:GetMouseLocation() or Vector2.zero
    UpdateCircle("Cam",center,c.Fov,c.Enabled and c.FovCircle)
    UpdateCircle("Silent",mouse,c.SilentFov,c.Silent and c.SilentFovCircle)
    if c.Enabled then UpdateCamera(dt,center) end
    if c.Silent and os.clock()-(LastSilentUpdate or 0)>=1/60 then
        LastSilentUpdate=os.clock(); UpdateSilent(mouse); UpdateAdapter()
    end
end
local function AttachListeners()
    if #Connections>0 then return end
Connections[#Connections+1]=Players.PlayerRemoving:Connect(function(player)
    if Locked==player then Locked=nil end
    if silent.cache and silent.cache.player==player then silent.cache=nil; UpdateAdapter() end
    workspaceModels[player]=nil; espResolvedModels[player]=nil
end)
Connections[#Connections+1]=LocalPlayer.CharacterAdded:Connect(function() Locked=nil; silent.cache=nil; LastTool=nil; UpdateAdapter() end)
Connections[#Connections+1]=LocalPlayer.CharacterRemoving:Connect(function()
    Locked=nil; silent.cache=nil; LastTool=nil
    visibilityFilteredCharacter=nil
    visibilityRaycastParams.FilterDescendantsInstances={}
    UpdateAdapter()
end)
end
local function ClearActiveState()
    sessionGeneration+=1
    Locked=nil; LastTool=nil; silent.cache=nil; LastSilentUpdate=nil
    visibilityFilteredCharacter=nil; visibilityRaycastParams.FilterDescendantsInstances={}
    table.clear(workspaceModels); table.clear(espResolvedModels); lastWorkspaceSearch=-math.huge
    table.clear(FriendChecks.cache); table.clear(FriendChecks.pending)
    for _,connection in ipairs(Connections) do connection:Disconnect() end
    table.clear(Connections)
end
local function RefreshBinding()
    local wanted=Combat.Config.Enabled or Combat.Config.Silent
    if wanted and not Bound then
        AttachListeners(); RunService:BindToRenderStep(RenderName,Enum.RenderPriority.Camera.Value+1,Update); Bound=true
    elseif not wanted then
        if Bound then RunService:UnbindFromRenderStep(RenderName); Bound=false end
        ClearActiveState()
    end
    if not Combat.Config.Enabled then UpdateCircle("Cam",Vector2.zero,0,false) end
    if not Combat.Config.Silent then UpdateCircle("Silent",Vector2.zero,0,false) end
end
local Ranges={Prediction={0,0.1},SilentPrediction={0,0.1},Smoothness={1,10},Fov={50,500},SilentFov={50,500}}
function Combat:Set(key,value)
    assert(not self.Destroyed and self.Config[key]~=nil,"Unknown combat option")
    local c=self.Config
    if type(c[key])=="boolean" then value=value==true
    elseif Ranges[key] then assert(type(value)=="number" and value==value,"Invalid value"); value=math.clamp(value,Ranges[key][1],Ranges[key][2])
    elseif key=="AimPart" then assert(AimPartAliases[value],"Invalid aim part")
    elseif key=="SilentMethod" then assert(value=="Raycast" or value=="Mouse.Hit/Target","Invalid silent method") end
    if c[key]==value then return value end
    if (key=="Silent" and value) or (key=="SilentMethod" and c.Silent) then
        local method=key=="SilentMethod" and value or c.SilentMethod
        local generic=EnsureHook(method)
        local adapterPossible=GameAdapter and GameAdapter.CanStart and GameAdapter:CanStart()
        assert(generic or adapterPossible,"Selected method is unsupported by this executor")
        HookState.Context=Context
        if adapterPossible then GameAdapter:Start(c.SilentPrediction) end
    end
    c[key]=value
    if key=="Enabled" then Locked=nil; if value then c.Silent=false end end
    if key=="Silent" and value then c.Enabled=false; Locked=nil end
    silent.enabled=c.Silent
    if not c.Enabled then Locked=nil end
    if not c.Silent then
        silent.cache=nil; LastTool=nil
        if HookState.Context==Context then HookState.Context=nil end
    end
    UpdateAdapter()
    RefreshBinding()
    return c[key]
end
function Combat:RefreshAdapter()
    if self.Destroyed then return end
    if silent.enabled and GameAdapter and GameAdapter.CanStart and GameAdapter:CanStart() then
        GameAdapter:Start(self.Config.SilentPrediction)
    end
    if silent.enabled and not (GameAdapter and GameAdapter.CanStart and GameAdapter:CanStart()) then
        local method=self.Config.SilentMethod
        if (method=="Raycast" and not HookState.Raycast) or (method=="Mouse.Hit/Target" and not HookState.Mouse) then
            self:Set("Silent",false); return
        end
    end
    UpdateAdapter()
end
function Combat:GetStatus()
    local status={Enabled=self.Config.Enabled, Silent=self.Config.Silent, Method=self.Config.SilentMethod,
        HookReady=HookState.Raycast==true or HookState.Mouse==true,
        Target=(silent.cache and silent.cache.player and silent.cache.player.Name) or (Locked and Locked.Name)}
    status.RenderBound=Bound==true; status.Connections=#Connections
    if GameAdapter and GameAdapter.GetStatus then
        for key,value in pairs(GameAdapter:GetStatus()) do status[key]=value end
    end
    return status
end
function Combat:Destroy()
    if self.Destroyed then return end
    self:Set("Enabled",false); self:Set("Silent",false)
    self.Destroyed=true
    if HookState.Context==Context then HookState.Context=nil end
    if GameAdapter then
        pcall(GameAdapter.Destroy,GameAdapter)
        GameAdapter=nil
    end
    silent.useAdapter=false
    CharacterResolver=nil; AimResolver=nil
    Locked=nil; LastTool=nil; silent.cache=nil; Camera=nil
    visibilityFilteredCharacter=nil; visibilityRaycastParams.FilterDescendantsInstances={}
    table.clear(workspaceModels); table.clear(espResolvedModels)
    table.clear(FriendChecks.cache)
    for _,connection in ipairs(Connections) do connection:Disconnect() end
    for _,circle in pairs(FovVisuals) do pcall(function() circle:Remove() end) end
    table.clear(FovVisuals); table.clear(Connections)
end
return Combat
