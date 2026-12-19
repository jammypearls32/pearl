-- Place-specific adapter. Loaded by main.luau only for this place.
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local Adapter = {
    Name="realistichoodtesting", Destroyed=false,
    Config={ACSRoute=true, TargetPart="UpperTorso", NoRecoil=false},
    Controls={
        {Key="ACSRoute",Type="Toggle",Name="ACS route"},
        {Key="NoRecoil",Type="Toggle",Name="No recoil (ACS camera)"},
        {Key="TargetPart",Type="Dropdown",Name="Targeted part",
            Values={"Head","UpperTorso","HumanoidRootPart","LeftArm","RightArm","LeftLeg","RightLeg"}},
    },
}

-- FC-identical segment shader. The host renderer owns drawing objects,
-- while this place adapter supplies the reference palette/shimmer calculation.
function Adapter:SampleVisualGradient(t, phase, accent)
    if typeof(accent) ~= "Color3" then accent = Color3.fromRGB(211, 154, 174) end
    local dark = Color3.fromRGB(15, 15, 20)
    local distance = math.abs(t - phase)
    distance = math.min(distance, 1 - distance)
    local glow = math.exp(-((distance / 0.14) ^ 2))
    return dark:Lerp(accent, 0.24 + 0.76 * glow), 0.46 + 0.54 * glow
end

-- Place-specific Silent Aim FOV coverage: a visible piece of a character's
-- projected body can enter the ring even when the selected part's center does not.
-- Eligibility only; the selected TargetPart still determines bullet destination.
function Adapter:ScreenFOVDistance(camera, center, model, preferredPosition, radius)
    if not camera or not model or not model:IsA("Model") then return math.huge end
    local closest = math.huge
    if typeof(preferredPosition) == "Vector3" then
        local point = camera:WorldToViewportPoint(preferredPosition)
        if point.Z > 0 then
            closest = (Vector2.new(point.X, point.Y) - center).Magnitude
        end
    end
    local root = model:FindFirstChild("HumanoidRootPart", true) or model.PrimaryPart
    local numParts = 0
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart")
            and not part:FindFirstAncestorWhichIsA("Accessory")
            and not part:FindFirstAncestorWhichIsA("Tool")
            and (not root or (part.Position - root.Position).Magnitude <= 24) then
            numParts += 1
            if numParts > 32 then break end
            local half = part.Size * 0.5
            local centerPoint = camera:WorldToViewportPoint(part.Position)
            if centerPoint.Z > 0 then
                local focal = camera.ViewportSize.Y / (2 * math.tan(math.rad(camera.FieldOfView) * 0.5))
                local extent = half.Magnitude
                local projectedExtent = focal * extent / math.max(centerPoint.Z - extent, 0.1)
                local centerDistance = (Vector2.new(centerPoint.X, centerPoint.Y) - center).Magnitude
                -- Fast rejection: only construct a detailed projected box for
                -- parts plausibly overlapping the ring.
                if centerDistance <= radius + projectedExtent then
                    local minX, minY = math.huge, math.huge
                    local maxX, maxY = -math.huge, -math.huge
                    local projectedCorners = 0
                    for x = -1, 1, 2 do
                        for y = -1, 1, 2 do
                            for z = -1, 1, 2 do
                                local world = part.CFrame:PointToWorldSpace(Vector3.new(
                                    half.X * x, half.Y * y, half.Z * z))
                                local screen = camera:WorldToViewportPoint(world)
                                if screen.Z > 0 then
                                    minX = math.min(minX, screen.X)
                                    maxX = math.max(maxX, screen.X)
                                    minY = math.min(minY, screen.Y)
                                    maxY = math.max(maxY, screen.Y)
                                    projectedCorners += 1
                                end
                            end
                        end
                    end
                    if projectedCorners > 0 then
                        local dx = math.max(minX - center.X, 0, center.X - maxX)
                        local dy = math.max(minY - center.Y, 0, center.Y - maxY)
                        closest = math.min(closest, math.sqrt(dx * dx + dy * dy))
                        if closest == 0 then return 0 end
                    end
                end
            end
        end
    end
    return closest
end

function Adapter:CanStart()
    return not self.Destroyed and self.Config.ACSRoute and game.PlaceId == 12673840215
        and type(run_on_actor)=="function"
        and type(hookfunction)=="function"
        and type(getsenv)=="function"
end

local acsBridgeFolder, acsTargetValue, acsEnabledValue, acsActiveValue, acsPredictionValue, acsReadyValue, acsErrorValue, acsNoRecoilValue, acsRecoilReadyValue
local acsStartupError, ACSStarted, ACSTask, ACSDispatched
local function Write(object,value)
    if object and object.Parent and object.Value~=value then object.Value=value end
end
local function CancelStartup()
    local taskThread=ACSTask; ACSTask=nil
    if taskThread and taskThread~=coroutine.running() and coroutine.status(taskThread)~="dead" then
        pcall(task.cancel,taskThread)
    end
end
local function ClearBridge()
    Write(acsEnabledValue,false); Write(acsTargetValue,nil); Write(acsActiveValue,false)
    if acsBridgeFolder then acsBridgeFolder:Destroy() end
    acsBridgeFolder,acsTargetValue,acsEnabledValue,acsActiveValue,acsPredictionValue,acsReadyValue,acsErrorValue=nil,nil,nil,nil,nil,nil,nil
    acsNoRecoilValue,acsRecoilReadyValue=nil,nil
    ACSStarted=false; ACSDispatched=false
end
function Adapter:Stop()
    Write(acsEnabledValue,false); Write(acsTargetValue,nil)
    if not ACSDispatched then CancelStartup(); ClearBridge() end
end
local AllowedTargetParts = {
    Head=true, UpperTorso=true, HumanoidRootPart=true,
    LeftArm=true, RightArm=true, LeftLeg=true, RightLeg=true,
}
function Adapter:Set(key,value)
    assert(not self.Destroyed and self.Config[key]~=nil, "Unknown module setting")
    if key=="ACSRoute" then
        self.Config.ACSRoute=value==true
        if not self.Config.ACSRoute then self:Stop() end
    elseif key=="TargetPart" then
        assert(AllowedTargetParts[value], "Invalid targeted part")
        self.Config.TargetPart=value
    elseif key=="NoRecoil" then
        self.Config.NoRecoil=value==true
        Write(acsNoRecoilValue,self.Config.NoRecoil)
    end
    return self.Config[key]
end
function Adapter:Start(prediction)
		if self.Destroyed then return end
		if not self:CanStart() then
			acsStartupError="Executor is missing run_on_actor, hookfunction, or getsenv"
			return
		end
        if ACSStarted then
            Write(acsPredictionValue,tonumber(prediction) or 0)
            Write(acsEnabledValue,true)
            Write(acsNoRecoilValue,self.Config.NoRecoil)
            return
        end
        ACSStarted=true; acsStartupError=nil
		ACSTask=task.defer(function()
			local playerScripts=LocalPlayer:FindFirstChild("PlayerScripts") or LocalPlayer:WaitForChild("PlayerScripts",10)
			if not playerScripts then acsStartupError="PlayerScripts was not available";return end
			if Adapter.Destroyed then return end
			local previous=playerScripts:FindFirstChild("FEMUTILITY_ACSBridge")
			if previous then pcall(function() previous:Destroy() end) end
			local folder=Instance.new("Folder")
			folder.Name="FEMUTILITY_ACSBridge"
			local function makeValue(className,name,value)
				local object=Instance.new(className)
				object.Name=name
				object.Value=value
				object.Parent=folder
				return object
			end
			acsTargetValue=makeValue("ObjectValue","Target",nil)
			acsEnabledValue=makeValue("BoolValue","Enabled",true)
			acsActiveValue=makeValue("BoolValue","Active",true)
			acsPredictionValue=makeValue("NumberValue","Prediction",tonumber(prediction) or 0)
            acsNoRecoilValue=makeValue("BoolValue","NoRecoil",Adapter.Config.NoRecoil)
            acsRecoilReadyValue=makeValue("BoolValue","RecoilHookReady",false)
			acsReadyValue=makeValue("BoolValue","Ready",false)
			acsErrorValue=makeValue("StringValue","Error","")
			folder.Parent=playerScripts
			acsBridgeFolder=folder
			local payload = [==[
local actor,targetValue,enabledValue,activeValue,predictionValue,readyValue,errorValue,noRecoilValue,recoilReadyValue = ...
local clone = type(clonefunction)=="function" and clonefunction or function(fn) return fn end
local wrap = type(newcclosure)=="function" and newcclosure or function(fn) return fn end
local RunService = game:GetService("RunService")
local activeState
local function readValue(object,default)
    if not object or not object.Parent then return default end
    local ok,value=pcall(function() return object.Value end)
    if ok then return value end
    return default
end
activeState = readValue(activeValue,false)==true
local enabledState = readValue(enabledValue,false)==true
local targetState = readValue(targetValue,nil)
-- Clamp malformed prediction inputs, while preserving the configured 0..0.1 range.
local function safePrediction(value)
    value = tonumber(value)
    if not value or value ~= value or value == math.huge or value == -math.huge then return 0 end
    return math.clamp(value, 0, 0.1)
end
local predictionState = safePrediction(readValue(predictionValue,0))
-- Restore the original tracked-projectile / Heartbeat redirection model.
-- Bullets retain the target selected when they were fired; no collision changes.
local activeBullets = setmetatable({}, {__mode="k"})
local heartbeatConnection, pollTask, setEnabled
local hooked = setmetatable({}, {__mode="k"})
local hookedRecoil = setmetatable({}, {__mode="k"})
local actorConnections={}
local function stopRuntime()
    targetState=nil
    table.clear(activeBullets)
    if heartbeatConnection then
        heartbeatConnection:Disconnect()
        heartbeatConnection=nil
    end
    local thread=pollTask; pollTask=nil
    if thread and thread~=coroutine.running() and coroutine.status(thread)~="dead" then pcall(task.cancel,thread) end
end
local function stopActor()
    activeState=false; enabledState=false
    pcall(function() if recoilReadyValue and recoilReadyValue.Parent then recoilReadyValue.Value=false end end)
    stopRuntime()
    for _,connection in ipairs(actorConnections) do connection:Disconnect() end
    table.clear(actorConnections)
end
local function watchValue(object,callback)
    if not object or not object.Parent then return end
    actorConnections[#actorConnections+1]=object:GetPropertyChangedSignal("Value"):Connect(function()
        local ok,value=pcall(function() return object.Value end)
        if ok then callback(value) end
    end)
end
watchValue(activeValue,function(value)
    activeState=value==true
    if not activeState then
        stopActor()
    end
end)
watchValue(enabledValue,function(value)
    enabledState=value==true
    if setEnabled then setEnabled(enabledState) end
end)
watchValue(targetValue,function(value) targetState=value end)
watchValue(predictionValue,function(value) predictionState=safePrediction(value) end)
if activeValue then actorConnections[#actorConnections+1]=activeValue.Destroying:Connect(stopActor) end
local function active()
    return activeState
end
local function setReady(value)
    pcall(function() if readyValue and readyValue.Parent then readyValue.Value=value end end)
end
local function setError(value)
    pcall(function() if errorValue and errorValue.Parent then errorValue.Value=tostring(value or "") end end)
end
local function findThrowRayCast()
    if not actor or not actor.Parent then
        setError("ACS Actor unavailable")
        return nil
    end
    -- First direct child, then nested scripts: avoid assuming the first script
    -- owns ThrowRayCast when ACS has additional Actor workers.
    local candidates = actor:GetDescendants()
    for _, scriptObject in ipairs(candidates) do
        if scriptObject:IsA("LocalScript") then
            local ok, environment = pcall(getsenv, scriptObject)
            if ok and type(environment) == "table" then
                local fn = rawget(environment, "ThrowRayCast")
                if type(fn) == "function" then return scriptObject, fn end
            end
        end
    end
    setError("ThrowRayCast not available in ACS Actor scripts")
    return nil
end
local function install(fn)
    if hooked[fn] then setReady(true);return true end
    local original
    local callback=function(...)
        if not activeState or not enabledState or not readValue(activeValue,false) or not readValue(enabledValue,false) then return original(...) end
        local args=table.pack(...)
        local bullet=args[2]
        local target=targetState
        if typeof(bullet)=="Instance" and bullet:IsA("BasePart") and bullet.Parent
            and typeof(target)=="Instance" and target:IsA("BasePart") and target.Parent then
            -- Snapshot the selected body part at fire time; a later target
            -- switch will not retarget an already-tracked projectile.
            activeBullets[bullet]=target
        end
        return original(table.unpack(args,1,args.n))
    end
    local hookOk,previous=pcall(function() return hookfunction(fn,wrap(callback)) end)
    if not hookOk or type(previous)~="function" then setReady(false);setError(previous);return false end
    local cloneOk,copy=pcall(clone,previous)
    original=(cloneOk and type(copy)=="function") and copy or previous
    hooked[fn]=true
    setError("")
    setReady(true)
    return true
end
-- Optional camera recoil interception. Function name confirmed by the ACS inventory.
-- Viewmodel recoil (renderGunRecoil) and shot spread are deliberately untouched:
-- their return values, call contracts, and spread calculation were not supplied.
local function setRecoilReady(value)
    pcall(function()
        if recoilReadyValue and recoilReadyValue.Parent then recoilReadyValue.Value=value end
    end)
end
local function installRecoil(scriptObject)
    if not scriptObject then setRecoilReady(false); return end
    local ok, environment = pcall(getsenv, scriptObject)
    if not ok or type(environment)~="table" then setRecoilReady(false); return end
    local fn=rawget(environment,"Recoil")
    if type(fn)~="function" then setRecoilReady(false); return end
    if hookedRecoil[fn] then setRecoilReady(true); return end
    local originalRecoil
    local callback=function(...)
        if not originalRecoil then return end
        if activeState and enabledState
            and readValue(activeValue,false) and readValue(enabledValue,false)
            and readValue(noRecoilValue,false) then
            -- The ACS Recoil function may apply camera kick; skipping the call
            -- is opt-in and does not modify ballistic spread or hit validation.
            return
        end
        return originalRecoil(...)
    end
    local hookOk, previous = pcall(function()
        return hookfunction(fn,wrap(callback))
    end)
    if not hookOk or type(previous)~="function" then setRecoilReady(false); return end
    local cloneOk,copy=pcall(clone,previous)
    originalRecoil=(cloneOk and type(copy)=="function") and copy or previous
    hookedRecoil[fn]=true
    setRecoilReady(true)
end
local function startRuntime()
    if not activeState or not enabledState or heartbeatConnection then return end
    targetState=readValue(targetValue,nil)
    heartbeatConnection=RunService.Heartbeat:Connect(function()
        if not activeState or not readValue(activeValue,false) then
            stopActor()
            return
        end
        if not enabledState or not readValue(enabledValue,false) then
            stopRuntime()
            setReady(false)
            return
        end
        for bullet, target in pairs(activeBullets) do
            if not bullet.Parent or not target or not target.Parent then
                activeBullets[bullet]=nil
            else
                -- Keep the original per-Heartbeat position update, but discard
                -- any projectile that errors rather than breaking the loop.
                local ok=pcall(function()
                    local position=target.Position
                    if predictionState~=0 then
                        position=position+target.AssemblyLinearVelocity*predictionState
                    end
                    bullet.Position=position
                end)
                if not ok then activeBullets[bullet]=nil end
            end
        end
    end)
    pollTask=task.defer(function()
    while active() and enabledState and readValue(activeValue,false) and readValue(enabledValue,false) do
        local ok,scriptObject,fn=pcall(findThrowRayCast)
        if ok and type(fn)=="function" then
            local installedOk=pcall(install,fn)
            if not installedOk then setReady(false) end
            pcall(installRecoil,scriptObject)
        else
            setReady(false)
        end
        task.wait(0.5)
    end
    setReady(false)
end)
end
setEnabled=function(value)
    if value and activeState then startRuntime()
    else stopRuntime(); setReady(false) end
end
setEnabled(enabledState)
]==]
			local actor
			for attempt=1,100 do
				if Adapter.Destroyed then return end
				actor=nil
				if type(get_actors)=="function" then
					local ok,actors=pcall(get_actors)
					if ok and type(actors)=="table" then
						for _,candidate in ipairs(actors) do
							if candidate.Parent==playerScripts then actor=candidate;break end
						end
					end
				end
				if not actor then actor=playerScripts:FindFirstChildOfClass("Actor") end
				if actor and (actor:FindFirstChildOfClass("LocalScript") or actor:FindFirstChildWhichIsA("LocalScript",true)) then break end
				task.wait(0.05)
			end
			if not actor then
				acsReadyValue.Value=false
				acsErrorValue.Value="ACS Actor was not found under PlayerScripts"
				return
			end
			ACSDispatched=true
			local ok,err=pcall(run_on_actor,actor,payload,actor,acsTargetValue,acsEnabledValue,acsActiveValue,acsPredictionValue,acsReadyValue,acsErrorValue,acsNoRecoilValue,acsRecoilReadyValue)
			if not ok then
                ACSDispatched=false
				acsReadyValue.Value=false
				warn("[Wave] ACS route injection failed: "..tostring(err))
			end
		end)
	end

function Adapter:Update(target, enabled, prediction)
    if not self.Config.ACSRoute or not enabled then self:Stop(); return false end
    if self.Destroyed or not acsBridgeFolder or not acsBridgeFolder.Parent then return false end
    Write(acsPredictionValue,tonumber(prediction) or 0)
    Write(acsTargetValue,target)
    Write(acsEnabledValue,true)
    return acsReadyValue.Value==true
end

function Adapter:GetStatus()
    return {
        ACSRouteEnabled = not self.Destroyed and acsEnabledValue~=nil and acsEnabledValue.Parent~=nil and acsEnabledValue.Value==true,
        ACSRouteReady = not self.Destroyed and acsReadyValue ~= nil
            and acsReadyValue.Parent ~= nil and acsReadyValue.Value == true,
        ACSRouteError = (acsErrorValue and acsErrorValue.Parent and acsErrorValue.Value) or acsStartupError,
        ACSRecoilHookReady = not self.Destroyed and acsRecoilReadyValue ~= nil
            and acsRecoilReadyValue.Parent ~= nil and acsRecoilReadyValue.Value == true,
    }
end

function Adapter:Destroy()
    if self.Destroyed then return end
    self.Destroyed=true
    CancelStartup()
    ClearBridge()
end

return Adapter
