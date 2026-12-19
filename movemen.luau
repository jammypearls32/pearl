local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local PhysicsService = game:GetService("PhysicsService")
local StarterPlayer = game:GetService("StarterPlayer")
local VirtualUser = game:GetService("VirtualUser")
local Player = Players.LocalPlayer
local Mouse = Player:GetMouse()

local Movement = {
    Config = {Fly=false, FlySpeed=10, FlyMultiplier=1, FlyType="CFrame",
        TweenTP=false, TpMode="Tween", TweenSpeed=110, Noclip=false,
        Maxzoom=false, Spinbot=false, SpinSpeed=10, InfJump=false,
        AntiSeat=false, AntiAfk=false, AutoPickup=false},
    Destroyed=false,
}
local C = Movement.Config
local connections, featureConnections = {}, {}
local activeTween, tpCompleted, flyTween, flyClock, activeFlyType
local savedHumanoid, flightRoot, spinSaved, zoomSaved
local flyLastMoveDirection = Vector3.new(0,0,1)
local collisionRecords, pickupBuckets, itemParts, promptCooldown = {}, {}, {}, {}
local noclipGroup = "FEMGhost_" .. game:GetService("HttpService"):GenerateGUID(false)
local groupReady, groupAttempted, groupOwned = false, false, false
local jumpDown, lastJump, lastPickup = false, 0, 0
local pickupGeneration, pickupTask = 0, nil
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude

local function Disconnect(connection)
    if connection then connection:Disconnect() end
end
local function Bind(key, signal, callback)
    Disconnect(featureConnections[key])
    featureConnections[key] = signal and signal:Connect(callback) or nil
end
local function Listen(signal, callback)
    local connection = signal:Connect(callback)
    connections[#connections+1] = connection
    return connection
end
local function Character()
    local char = Player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if root and hum and hum.Health > 0 then return root, hum, char end
end
local function ResetVelocity(root)
    if root and root.Parent then
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
end
local function DisposeTween(tween)
    if not tween then return end
    tween:Cancel()
    tween:Destroy()
end
local function CancelTP()
    Disconnect(tpCompleted); tpCompleted = nil
    local tween=activeTween; activeTween=nil
    DisposeTween(tween)
end
local function CancelFlyTween()
    local tween=flyTween; flyTween=nil; flyClock=0
    DisposeTween(tween)
end
local function RestoreSpin()
    local record=spinSaved; spinSaved=nil
    if not record then return end
    Disconnect(record.AutoRotateConnection)
    if record.Object.Parent then
        record.Object.AutoRotate=record.AutoRotate
    end
end
local function RestoreFlight()
    CancelFlyTween(); activeFlyType=nil
    local record=savedHumanoid; savedHumanoid=nil
    if record and record.Object.Parent then
        local hum=record.Object
        hum.PlatformStand=record.PlatformStand
        hum.AutoRotate=record.AutoRotate
        hum.WalkSpeed=record.WalkSpeed
        if hum.Health>0 then hum:ChangeState(Enum.HumanoidStateType.Running) end
    end
    ResetVelocity(flightRoot); flightRoot=nil
    flyLastMoveDirection=Vector3.new(0,0,1)
end
local FlyDesync = 1.25
local function getFlySpeed()
    local modeMax = 50
    local speed = tonumber(C.FlySpeed) or 25
    return math.clamp(speed, 1, modeMax)
end
local function StepFlight(deltaTime)
    local currentRoot, currentHumanoid = Character()
    local camera = workspace.CurrentCamera
    if not currentRoot or not currentHumanoid or not camera or currentHumanoid.Health <= 0 then
        RestoreFlight()
        return
    end
    if currentRoot ~= flightRoot then
        -- Do not cancel an independently enabled spinbot when flight starts.
        RestoreFlight()
        flightRoot = currentRoot
        savedHumanoid = {
            Object = currentHumanoid,
            PlatformStand = currentHumanoid.PlatformStand,
            AutoRotate = currentHumanoid.AutoRotate,
            WalkSpeed = currentHumanoid.WalkSpeed,
        }
        ResetVelocity(currentRoot)
        pcall(function()
            currentHumanoid.PlatformStand = false
            currentHumanoid.AutoRotate = not C.Spinbot
            currentHumanoid.WalkSpeed = 0
            currentHumanoid:ChangeState(Enum.HumanoidStateType.Running)
        end)
    end
    local speed = getFlySpeed() * math.max(0.01, tonumber(C.FlyMultiplier) or 1)
    local cameraLook = camera.CFrame.LookVector
    local cameraRight = camera.CFrame.RightVector
    local moveDirection = Vector3.zero
    if UIS:IsKeyDown(Enum.KeyCode.W) then moveDirection += cameraLook end
    if UIS:IsKeyDown(Enum.KeyCode.S) then moveDirection -= cameraLook end
    if UIS:IsKeyDown(Enum.KeyCode.A) then moveDirection -= cameraRight end
    if UIS:IsKeyDown(Enum.KeyCode.D) then moveDirection += cameraRight end
    if UIS:IsKeyDown(Enum.KeyCode.Space) then moveDirection += Vector3.new(0, 1, 0) end
    if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then moveDirection -= Vector3.new(0, 1, 0) end
    local isMoving = moveDirection.Magnitude > 0
    if isMoving then
    	moveDirection = moveDirection.Unit
    	flyLastMoveDirection = moveDirection
    end
    -- Tweening the root CFrame fights continuous spin rotation.
    local flyType = C.Spinbot and "CFrame" or (C.FlyType or "CFrame")
    if activeFlyType ~= flyType then
    	if flyTween then
    		DisposeTween(flyTween)
    		flyTween = nil
    	end
    	flyClock = 0
    	activeFlyType = flyType
    	ResetVelocity(currentRoot)
    	pcall(function()
    		if flyType == "Tween" then
    			currentHumanoid.PlatformStand = true
    			currentHumanoid.AutoRotate = false
    		else
    			currentHumanoid.PlatformStand = false
    			currentHumanoid.AutoRotate = not C.Spinbot
    			currentHumanoid:ChangeState(Enum.HumanoidStateType.Running)
    		end
    	end)
    end
    if flyType == "Tween" then
    	local duration = 0.06
    	flyClock += deltaTime or 0
    	currentRoot.AssemblyLinearVelocity = Vector3.zero
    	currentRoot.AssemblyAngularVelocity = Vector3.zero
    	pcall(function()
    		currentHumanoid.WalkSpeed = 0
    		currentHumanoid.PlatformStand = true
    		currentHumanoid.AutoRotate = false
    	end)
    	if not isMoving then
    		if flyTween then
    			DisposeTween(flyTween)
    			flyTween = nil
    		end
    		flyClock = 0
    	elseif flyClock >= duration then
    		flyClock -= duration
    		if flyTween then DisposeTween(flyTween) end
    		local equivalentStudsPerSecond = speed * 60
    		local targetPosition =
    			currentRoot.Position
    			+ (moveDirection * equivalentStudsPerSecond * duration)
    		local targetCFrame =
    			CFrame.new(targetPosition)
    			* currentRoot.CFrame.Rotation
    		flyTween = TweenService:Create(
    			currentRoot,
    			TweenInfo.new(
    				duration,
    				Enum.EasingStyle.Linear,
    				Enum.EasingDirection.Out
    			),
    			{ CFrame = targetCFrame }
    		)
    		flyTween:Play()
    	end
    else
    	if flyTween then
    		DisposeTween(flyTween)
    		flyTween = nil
    	end
    	flyClock = 0
    	local stepScale = math.clamp((deltaTime or 0) * 60, 0, 1.25)
    	local targetPosition = currentRoot.Position + (moveDirection * speed * stepScale)
    	local targetCFrame = isMoving
    		and CFrame.lookAt(targetPosition, targetPosition + moveDirection)
    		or CFrame.new(targetPosition) * CFrame.lookAt(Vector3.zero, flyLastMoveDirection).Rotation
    	if C.Spinbot and spinSaved and spinSaved.Root==currentRoot then
    		targetCFrame = CFrame.new(targetPosition)
    			* spinSaved.Basis * CFrame.Angles(0, spinSaved.Angle, 0)
    	end
    	if isMoving then
    		local desyncOffset = (moveDirection * FlyDesync) + Vector3.new(
    			math.sin(time() * 3.2) * 0.18,
    			math.cos(time() * 2.7) * 0.12,
    			0
    		)
    		currentRoot.CFrame = targetCFrame + desyncOffset
    		currentRoot.AssemblyLinearVelocity = moveDirection * speed * 0.65
    	else
    		currentRoot.CFrame = targetCFrame
    		currentRoot.AssemblyLinearVelocity = Vector3.zero
    	end
    	currentRoot.AssemblyAngularVelocity = Vector3.zero
    	pcall(function()
    		currentHumanoid.WalkSpeed = 0
    		currentHumanoid.PlatformStand = false
    		currentHumanoid.AutoRotate = not C.Spinbot
    		currentHumanoid:ChangeState(Enum.HumanoidStateType.Running)
    	end)
    end
end
function Movement:TeleportToCursor()
    if self.Destroyed or not C.TweenTP or C.Fly or UIS:GetFocusedTextBox() then return false end
    local root,hum=Character()
    if not root or not Mouse.Target then return false end
    local instant=C.TpMode=="Instant"
    local destination=Mouse.Hit.Position+Vector3.new(0,instant and math.max(3,hum.HipHeight+2) or 3,0)
    local distance=(destination-root.Position).Magnitude
    if not instant and (distance<=0.1 or distance>2000) then return false end
    CancelTP(); ResetVelocity(root)
    local duration=instant and math.clamp(distance/5000,0.02,0.08) or distance/C.TweenSpeed
    local tween=TweenService:Create(root,TweenInfo.new(duration,Enum.EasingStyle.Linear),{CFrame=CFrame.new(destination)*root.CFrame.Rotation})
    activeTween=tween
    tpCompleted=tween.Completed:Once(function()
        if activeTween~=tween then return end
        activeTween=nil; tpCompleted=nil
        ResetVelocity(root); tween:Destroy()
    end)
    tween:Play(); return true
end

local function PrepareGroup()
    if groupAttempted then return groupReady end
    groupAttempted=true
    groupReady=pcall(function()
        local found=false
        for _,info in ipairs(PhysicsService:GetRegisteredCollisionGroups()) do
            if (info.name or info.Name)==noclipGroup then found=true; break end
        end
        if not found then PhysicsService:RegisterCollisionGroup(noclipGroup); groupOwned=true end
        for _,info in ipairs(PhysicsService:GetRegisteredCollisionGroups()) do
            PhysicsService:CollisionGroupSetCollidable(noclipGroup,info.name or info.Name,false)
        end
    end)
    return groupReady
end
local function RestorePart(part)
    local record=collisionRecords[part]; collisionRecords[part]=nil
    if not record then return end
    pcall(function() part.CanCollide=record.CanCollide; part.CollisionGroup=record.CollisionGroup end)
end
local function RestoreNoclip()
    Bind("NoclipStep"); Bind("NoclipAdded"); Bind("NoclipRemoving")
    for part in pairs(collisionRecords) do RestorePart(part) end
    if groupOwned then
        local ok=pcall(function() PhysicsService:UnregisterCollisionGroup(noclipGroup) end)
        if ok then groupOwned=false end
    end
    groupReady=false; groupAttempted=false
end
local function ForcePart(part)
    if not part:IsA("BasePart") then return end
    if not collisionRecords[part] then collisionRecords[part]={CanCollide=part.CanCollide,CollisionGroup=part.CollisionGroup} end
    if part.CanCollide then part.CanCollide=false end
    if groupReady and part.CollisionGroup~=noclipGroup then pcall(function() part.CollisionGroup=noclipGroup end) end
end
local function AttachNoclip(character)
    RestoreNoclip()
    if not C.Noclip or not character then return end
    PrepareGroup()
    for _,part in ipairs(character:GetDescendants()) do ForcePart(part) end
    Bind("NoclipAdded",character.DescendantAdded,ForcePart)
    Bind("NoclipRemoving",character.DescendantRemoving,RestorePart)
    Bind("NoclipStep",RunService.PreSimulation,function()
        for part in pairs(collisionRecords) do
            if part:IsDescendantOf(character) then ForcePart(part) else RestorePart(part) end
        end
    end)
end

local function SetZoom(enabled)
    if enabled then
        if not zoomSaved then zoomSaved={Player=Player.CameraMaxZoomDistance,Starter=StarterPlayer.CameraMaxZoomDistance} end
        pcall(function() Player.CameraMaxZoomDistance=100000 end)
        pcall(function() StarterPlayer.CameraMaxZoomDistance=100000 end)
    elseif zoomSaved then
        local old=zoomSaved; zoomSaved=nil
        pcall(function() Player.CameraMaxZoomDistance=old.Player end)
        pcall(function() StarterPlayer.CameraMaxZoomDistance=old.Starter end)
    end
end
local function StepSpin(dt)
    local root,hum=Character()
    if not root then RestoreSpin(); return end
    if not spinSaved or spinSaved.Object~=hum or spinSaved.Root~=root then
        RestoreSpin()
        local record={Object=hum, Root=root, AutoRotate=hum.AutoRotate,
            Basis=root.CFrame.Rotation, Angle=0}
        record.AutoRotateConnection=hum:GetPropertyChangedSignal("AutoRotate"):Connect(function()
            if C.Spinbot and not Movement.Destroyed and hum.Parent and hum.AutoRotate then
                hum.AutoRotate=false
            end
        end)
        spinSaved=record
    end
    -- An absolute accumulated phase prevents movement scripts from resetting
    -- the spin angle on each frame. Preserve the current root position.
    local record=spinSaved
    record.Angle=(record.Angle + math.rad(C.SpinSpeed*80)*math.clamp(dt or 0,0,0.1)) % (2*math.pi)
    hum.AutoRotate=false
    root.CFrame=CFrame.new(root.Position)*record.Basis*CFrame.Angles(0,record.Angle,0)
    root.AssemblyAngularVelocity=Vector3.zero
end

local function GiverPart(model)
    return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart",true)
end
local function PickupPart(item)
    local parent=item.Parent
    if parent and parent:IsA("Attachment") then parent=parent.Parent end
    if parent and parent:IsA("BasePart") then return parent end
    if parent and parent:IsA("Model") then return GiverPart(parent) end
    return item:FindFirstAncestorWhichIsA("BasePart")
end
local function RegisterPickup(item)
    if not C.AutoPickup or itemParts[item] or not item:IsDescendantOf(workspace) then return end
    local kind
    if item:IsA("ProximityPrompt") then kind="prompts"
    elseif item:IsA("ClickDetector") then kind="clicks"
    elseif item:IsA("Model") and type(item:GetAttribute("ToolName"))=="string" then kind="givers" end
    if kind then
        local part=kind=="givers" and GiverPart(item) or PickupPart(item)
        if part and part:IsA("BasePart") and part:IsDescendantOf(workspace) then
            local bucket=pickupBuckets[part]
            if not bucket then bucket={prompts={},clicks={},givers={}}; pickupBuckets[part]=bucket end
            bucket[kind][item]=true; itemParts[item]={Part=part,Kind=kind}
            return
        end
    end
    local ancestor=item:FindFirstAncestorOfClass("Model")
    while ancestor do
        if type(ancestor:GetAttribute("ToolName"))=="string" then RegisterPickup(ancestor); break end
        ancestor=ancestor:FindFirstAncestorOfClass("Model")
    end
end
local function UnregisterPickup(item)
    local entry=itemParts[item]; itemParts[item]=nil; promptCooldown[item]=nil
    if entry then
        local bucket=pickupBuckets[entry.Part]
        if bucket then
            bucket[entry.Kind][item]=nil
            if not next(bucket.prompts) and not next(bucket.clicks) and not next(bucket.givers) then pickupBuckets[entry.Part]=nil end
        end
    end
    local bucket=pickupBuckets[item]
    if bucket then
        for _,items in pairs(bucket) do
            for object in pairs(items) do itemParts[object]=nil; promptCooldown[object]=nil end
        end
        pickupBuckets[item]=nil
    end
end
local function StopPickup()
    pickupGeneration+=1
    Bind("PickupAdded"); Bind("PickupRemoving")
    if pickupTask and coroutine.status(pickupTask)~="dead" then task.cancel(pickupTask) end
    pickupTask=nil; table.clear(itemParts); table.clear(pickupBuckets); table.clear(promptCooldown)
    overlap.FilterDescendantsInstances={}
end
local function StartPickup()
    StopPickup(); local token=pickupGeneration
    Bind("PickupAdded",workspace.DescendantAdded,RegisterPickup)
    Bind("PickupRemoving",workspace.DescendantRemoving,UnregisterPickup)
    pickupTask=task.defer(function()
        for index,item in ipairs(workspace:GetDescendants()) do
            if Movement.Destroyed or token~=pickupGeneration or not C.AutoPickup then return end
            RegisterPickup(item)
            if index%250==0 then task.wait() end
        end
        if token==pickupGeneration then pickupTask=nil end
    end)
end
local function ScanPickup(root,now)
    overlap.FilterDescendantsInstances=Player.Character and {Player.Character} or {}
    local nearby=workspace:GetPartBoundsInRadius(root.Position,12,overlap)
    local nearest,best=nil,math.huge
    local backpack=Player:FindFirstChildOfClass("Backpack")
    local remotes=game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
    local giver=remotes and remotes:FindFirstChild("GiverPressed")
    local function Consider(item,position,limit,cooldown)
        local offset=root.Position-position
        local distance=offset:Dot(offset)
        if distance<=limit*limit and distance<best and now-(promptCooldown[item] or 0)>cooldown then nearest,best=item,distance end
    end
    for _,part in ipairs(nearby) do
        local bucket=pickupBuckets[part]
        if bucket then
            for prompt in pairs(bucket.prompts) do
                if prompt.Parent and prompt.Enabled then
                    local action=(prompt.ActionText.." "..prompt.ObjectText):lower()
                    if action:find("pick",1,true) or action:find("collect",1,true) or action:find("grab",1,true) or action:find("loot",1,true) then
                        Consider(prompt,prompt.Parent:IsA("Attachment") and prompt.Parent.WorldPosition or part.Position,math.min(prompt.MaxActivationDistance,12),1.5)
                    end
                end
            end
            if type(fireclickdetector)=="function" then
                for detector in pairs(bucket.clicks) do
                    local target=detector.Parent and PickupPart(detector)
                    local model=target and target:FindFirstAncestorOfClass("Model")
                    if target and not target:FindFirstAncestorOfClass("Accessory") and not (model and Players:GetPlayerFromCharacter(model)) then
                        Consider(detector,target.Position,math.min(detector.MaxActivationDistance,12),2)
                    end
                end
            end
            if giver and giver:IsA("RemoteEvent") then
                for model in pairs(bucket.givers) do
                    local toolName=model:GetAttribute("ToolName")
                    local target=GiverPart(model)
                    if model.Parent and type(toolName)=="string" and toolName~="" and target and not (backpack and backpack:FindFirstChild(toolName)) and not (Player.Character and Player.Character:FindFirstChild(toolName)) then
                        local offset=root.Position-target.Position
                        if offset:Dot(offset)<=144 and now-(promptCooldown[model] or 0)>=1.5 then
                            promptCooldown[model]=now; pcall(function() giver:FireServer(model) end)
                        end
                    end
                end
            end
        end
    end
    if nearest then
        local fire=nearest:IsA("ProximityPrompt") and fireproximityprompt or nearest:IsA("ClickDetector") and fireclickdetector
        if type(fire)=="function" then promptCooldown[nearest]=now; pcall(fire,nearest) end
    end
end

local function Jump()
    local _,hum=Character()
    if C.InfJump and hum and not hum.Sit then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end
local function Step(dt)
    if Movement.Destroyed then return end
    if C.Fly then StepFlight(dt) end
    if C.Spinbot then StepSpin(dt) end
    if not (C.InfJump or C.AntiSeat or C.AutoPickup) then return end
    local root,hum=Character()
    local now=os.clock()
    if C.InfJump and jumpDown and not UIS:GetFocusedTextBox() and now-lastJump>=0.11 then lastJump=now; Jump() end
    if C.AntiSeat and hum and hum.Sit then hum.Sit=false end
    if C.AutoPickup and root and now-lastPickup>=0.6 then lastPickup=now; pcall(ScanPickup,root,now) end
end
local function RefreshLifecycle()
    local characterNeeded = C.Fly or C.Spinbot or C.Noclip or C.Maxzoom or C.TweenTP or C.InfJump or C.AntiSeat or C.AutoPickup
    if characterNeeded and not featureConnections.CharacterRemoving then
        Bind("CharacterRemoving",Player.CharacterRemoving,function()
            CancelTP(); RestoreSpin(); RestoreFlight(); RestoreNoclip(); jumpDown=false
            overlap.FilterDescendantsInstances={}
        end)
        Bind("CharacterAdded",Player.CharacterAdded,function(char)
            if C.Noclip then AttachNoclip(char) end
            if C.Maxzoom then SetZoom(true) end
        end)
    elseif not characterNeeded then
        Bind("CharacterRemoving"); Bind("CharacterAdded")
    end
end
local function RefreshStep()
    local wanted=C.Fly or C.Spinbot or C.InfJump or C.AntiSeat or C.AutoPickup
    if wanted and not featureConnections.Step then Bind("Step",RunService.Heartbeat,Step)
    elseif not wanted then Bind("Step") end
end
local ranges={FlySpeed={1,50},FlyMultiplier={0.25,10},TweenSpeed={5,250},SpinSpeed={1,100}}
function Movement:Set(key,value)
    assert(not self.Destroyed and C[key]~=nil,"Unknown movement option")
    if type(C[key])=="boolean" then value=value==true
    elseif ranges[key] then assert(type(value)=="number" and value==value,"Invalid speed"); value=math.clamp(value,ranges[key][1],ranges[key][2])
    elseif key=="FlyType" then assert(value=="CFrame" or value=="Tween","Invalid fly type")
    elseif key=="TpMode" then assert(value=="Tween" or value=="Instant","Invalid teleport mode") end
    if C[key]==value then return value end
    C[key]=value
    if key=="Fly" then
        if value then CancelTP() else RestoreFlight() end
    elseif key=="FlyType" then CancelFlyTween(); activeFlyType=nil
    elseif key=="TweenTP" or key=="TpMode" then CancelTP()
    elseif key=="Noclip" then if value then AttachNoclip(Player.Character) else RestoreNoclip() end
    elseif key=="Maxzoom" then SetZoom(value)
    elseif key=="Spinbot" then
        if value then
            -- Move flight to its direct mode while spinning, regardless of UI fly type.
            CancelFlyTween(); activeFlyType=nil
        else
            RestoreSpin(); activeFlyType=nil
        end
    elseif key=="InfJump" then
        jumpDown=value and UIS:IsKeyDown(Enum.KeyCode.Space) or false
        Bind("Jump",value and UIS.JumpRequest or nil,Jump)
        Bind("JumpBegan",value and UIS.InputBegan or nil,function(input,processed)
            if not processed and input.KeyCode==Enum.KeyCode.Space then jumpDown=true end
        end)
        Bind("JumpEnded",value and UIS.InputEnded or nil,function(input)
            if input.KeyCode==Enum.KeyCode.Space then jumpDown=false end
        end)
        Bind("JumpFocus",value and UIS.WindowFocusReleased or nil,function() jumpDown=false end)
    elseif key=="AntiAfk" then
        Bind("Idle",value and Player.Idled or nil,function()
            pcall(function() VirtualUser:CaptureController(); VirtualUser:ClickButton2(Vector2.zero,workspace.CurrentCamera and workspace.CurrentCamera.CFrame or CFrame.new()) end)
        end)
    elseif key=="AutoPickup" then if value then StartPickup() else StopPickup() end end
    RefreshStep(); RefreshLifecycle(); return C[key]
end
function Movement:GetStatus()
    local active=0
    for _,connection in pairs(featureConnections) do if connection.Connected then active+=1 end end
    return {Connections=active, Heartbeat=featureConnections.Step~=nil, PickupIndexed=next(itemParts)~=nil,
        TeleportActive=activeTween~=nil, FlightActive=flightRoot~=nil}
end
function Movement:Destroy()
    if self.Destroyed then return end
    for key,value in pairs(C) do if type(value)=="boolean" then C[key]=false end end
    self.Destroyed=true
    for _,connection in pairs(featureConnections) do Disconnect(connection) end
    table.clear(featureConnections)
    for _,connection in ipairs(connections) do Disconnect(connection) end
    table.clear(connections)
    CancelTP(); RestoreSpin(); RestoreFlight(); RestoreNoclip(); StopPickup(); SetZoom(false)
end
return Movement
