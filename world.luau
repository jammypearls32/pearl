local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local AssetService = game:GetService("AssetService")
local World = {Config = {
    NoFog=false, NoShadows=false, NoTextures=false, NoReflections=false,
    HighContrast=false, NoDepthOfField=false, FlatShading=false, NoParticles=false,
    NoBloom=false, WireframeMeshes=false, NoGrass=false, LowPolyMode=false,
    HighReflections=false, WorldRain=false,
}, Destroyed=false}
local Saved, Properties, Connections, Scans, Generations = {}, {}, {}, {}, {}
local Effects, Failures, Wires, Pending = {}, {}, {}, {}
local WireCount, PendingCount = 0, 0
local MAX_WIRES, MAX_FACES = 64, 8000
local WireWanted, WireFailed, WireCache = {}, {}, {}
local WireCacheOrder = {}
for key in pairs(World.Config) do Saved[key]={} end
local function Failure(key, reason)
    Failures[key]=(Failures[key] or 0)+1
    if Failures[key]==1 then warn("[FEMUTILITY world] "..key..": "..tostring(reason)) end
end
-- A shared property ledger prevents overlapping toggles from restoring each other's values.
local function SetProperty(key, object, property, value)
    local ok, old = pcall(function() return object[property] end)
    if not ok then Failure(key,old); return false end
    local group=Properties[object]
    local entry=group and group[property]
    if entry and entry.Owners[key]~=nil then return true end
    local priorities={NoReflections=4,HighReflections=3,FlatShading=2,WorldRain=1}
    local priority=priorities[key] or 0
    local top=entry and entry.Order[#entry.Order]
    local apply=not top or priority>=(priorities[top] or 0)
    if apply and old~=value then
        local applied,err=pcall(function() object[property]=value end)
        if not applied then Failure(key,err); return false end
    end
    if not group then group={}; Properties[object]=group end
    if not entry then entry={Original=old,Owners={},Order={}}; group[property]=entry end
    entry.Owners[key]=value
    if apply then table.insert(entry.Order,key); entry.Applied=value
    else
        local index=#entry.Order+1
        for i,owner in ipairs(entry.Order) do if priority<(priorities[owner] or 0) then index=i; break end end
        table.insert(entry.Order,index,key)
    end
    Saved[key][object]=Saved[key][object] or {}
    Saved[key][object][property]=true
    return true
end
local function RestoreObject(key,object)
    local saved=Saved[key][object]
    if not saved then return end
    Saved[key][object]=nil
    local group=Properties[object]
    if not group then return end
    for property in pairs(saved) do
        local entry=group[property]
        if entry then
            entry.Owners[key]=nil
            local i=table.find(entry.Order,key)
            if i then table.remove(entry.Order,i) end
            local nextKey=entry.Order[#entry.Order]
            local nextValue=entry.Original
            if nextKey then nextValue=entry.Owners[nextKey] end
            pcall(function()
                if object[property]==entry.Applied then object[property]=nextValue end
            end)
            entry.Applied=nextValue
            if not nextKey then group[property]=nil end
        end
    end
    if next(group)==nil then Properties[object]=nil end
end
local function Restore(key)
    for object in pairs(Saved[key]) do RestoreObject(key,object) end
end
local function IsCharacterObject(object)
    local camera=workspace.CurrentCamera
    if camera and object:IsDescendantOf(camera) then return true end
    local model=object:FindFirstAncestorOfClass("Model")
    while model do
        if Players:GetPlayerFromCharacter(model) then return true end
        model=model:FindFirstAncestorOfClass("Model")
    end
    return false
end
local function IsParticle(object)
    return object:IsA("ParticleEmitter") or object:IsA("Trail") or object:IsA("Beam")
        or object:IsA("Fire") or object:IsA("Smoke") or object:IsA("Sparkles")
end
local function RemoveWire(object)
    local wire=Wires[object]
    if wire then Wires[object]=nil; WireCount-=1; wire:Destroy() end
end
local function Wire(object)
    if Wires[object] or Pending[object] or WireCount+PendingCount>=MAX_WIRES then return end
    local token=Generations.WireframeMeshes
    Pending[object]=token; PendingCount+=1
    task.spawn(function()
        local mesh, adornment
        local ok,reason=pcall(function()
            local id=object.MeshId
            local cached=WireCache[id]
            if not cached then
                mesh=AssetService:CreateEditableMeshAsync(Content.fromUri(id))
                assert(mesh,"EditableMesh unavailable")
                local faces=mesh:GetFaces()
                assert(#faces<=MAX_FACES,"Mesh exceeds wireframe face budget")
                local size=mesh:GetSize()
                local center=mesh:GetCenter()
                local edges,points={},{}
                for _,face in ipairs(faces) do
                    local vertices=mesh:GetFaceVertices(face)
                    for i,a in ipairs(vertices) do
                        local b=vertices[i%#vertices+1]
                        local edge=tostring(math.min(a,b))..":"..tostring(math.max(a,b))
                        if not edges[edge] then
                            edges[edge]=true
                            points[#points+1]=mesh:GetPosition(a)-center
                            points[#points+1]=mesh:GetPosition(b)-center
                        end
                    end
                end
                cached={Size=size,Points=points}
                if not WireCache[id] then
                    if #WireCacheOrder>=24 then WireCache[table.remove(WireCacheOrder,1)]=nil end
                    WireCache[id]=cached; WireCacheOrder[#WireCacheOrder+1]=id
                end
            end
            local size=cached.Size
            local scale=Vector3.new(object.Size.X/math.max(size.X,0.0001),object.Size.Y/math.max(size.Y,0.0001),object.Size.Z/math.max(size.Z,0.0001))
            adornment=Instance.new("WireframeHandleAdornment")
            adornment.Name="FemutilityWorldWireframe"
            adornment.Adornee=object; adornment.Color3=Color3.fromRGB(220,220,220); adornment.AlwaysOnTop=false
            local points={}
            for i,point in ipairs(cached.Points) do points[i]=point*scale end
            adornment:AddLines(points)
        end)
        if mesh then mesh:Destroy() end
        if Pending[object]==token then Pending[object]=nil; PendingCount-=1 end
        if not ok and Generations.WireframeMeshes==token then WireFailed[object]=os.clock(); Failure("WireframeMeshes",reason) end
        if ok and adornment and not World.Destroyed and World.Config.WireframeMeshes
            and Generations.WireframeMeshes==token and WireWanted[object] and object:IsDescendantOf(workspace) then
            adornment.Parent=object
            Wires[object]=adornment; WireCount+=1
        elseif adornment then adornment:Destroy() end
    end)
end
-- Local-only weather and sampled terrain wireframe. No terrain writes.
local RunService=game:GetService("RunService")
local RNG=Random.new()
local TerrainWire, WireAudit, RainState
local function LocalFolder(name)
    local folder=Instance.new("Folder")
    folder.Name=name; folder:SetAttribute("FemutilityWorldEffect",true); folder.Parent=workspace
    return folder
end
local function IsEffect(object)
    while object and object~=workspace do
        if object:GetAttribute("FemutilityWorldEffect") then return true end
        object=object.Parent
    end
    return false
end
local function UpdateTerrainWire(position)
    local step, radius=8,8
    local center=Vector3.new(math.floor(position.X/step)*step,position.Y,math.floor(position.Z/step)*step)
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances={workspace.Terrain}; params.IgnoreWater=false
    local grid={}
    for x=-radius,radius do
        local row={}; grid[x]=row
        for z=-radius,radius do
            local start=center+Vector3.new(x*step,100,z*step)
            local hit=workspace:Raycast(start,Vector3.new(0,-240,0),params)
            if hit then row[z]={Point=hit.Position+Vector3.new(0,0.08,0),Water=hit.Material==Enum.Material.Water} end
        end
    end
    local ground,water={},{}
    local function edge(a,b)
        if not a or not b or a.Water~=b.Water or math.abs(a.Point.Y-b.Point.Y)>step*1.5 then return end
        local list=a.Water and water or ground
        list[#list+1]=a.Point; list[#list+1]=b.Point
    end
    for x=-radius,radius do for z=-radius,radius do
        local a=grid[x][z]
        if x<radius then edge(a,grid[x+1][z]) end
        if z<radius then edge(a,grid[x][z+1]) end
        if x<radius and z<radius then edge(a,grid[x+1][z+1]) end
    end end
    if not TerrainWire then
        TerrainWire=Instance.new("WireframeHandleAdornment")
        TerrainWire.Name="FemutilityTerrainWireframe"; TerrainWire.Adornee=workspace.Terrain
        TerrainWire.AlwaysOnTop=false; TerrainWire.Parent=workspace.Terrain
    end
    -- Terrain's CFrame is the world origin, but use its local coordinates explicitly.
    local frame=workspace.Terrain.CFrame
    for _,list in ipairs({ground,water}) do for i,p in ipairs(list) do list[i]=frame:PointToObjectSpace(p) end end
    TerrainWire:Clear()
    TerrainWire.Color3=Color3.fromRGB(195,215,202); TerrainWire:AddLines(ground)
    TerrainWire.Color3=Color3.fromRGB(105,200,255); TerrainWire:AddLines(water)
end
local function StopWireAudit()
    if WireAudit then WireAudit:Disconnect(); WireAudit=nil end
    if TerrainWire then TerrainWire:Destroy(); TerrainWire=nil end
    table.clear(WireWanted); table.clear(WireFailed)
end
local function StartWireAudit()
    local elapsed,terrainElapsed=1,3
    WireAudit=RunService.Heartbeat:Connect(function(dt)
        elapsed+=dt; terrainElapsed+=dt
        if elapsed<0.65 then return end
        elapsed=0
        local camera=workspace.CurrentCamera
        if not camera then return end
        local pos=camera.CFrame.Position
        local params=OverlapParams.new(); params.MaxParts=700
        local candidates={}
        for _,part in ipairs(workspace:GetPartBoundsInRadius(pos,160,params)) do
            if part:IsA("MeshPart") and part.MeshId~="" and not IsEffect(part) and not IsCharacterObject(part) then
                candidates[#candidates+1]={Part=part,Distance=(part.Position-pos).Magnitude}
            end
        end
        table.sort(candidates,function(a,b) return a.Distance<b.Distance end)
        table.clear(WireWanted)
        for i=1,math.min(#candidates,MAX_WIRES) do WireWanted[candidates[i].Part]=true end
        for part in pairs(Wires) do if not WireWanted[part] then RemoveWire(part) end end
        for i=1,math.min(#candidates,MAX_WIRES) do
            if PendingCount>=3 then break end
            local part=candidates[i].Part
            if not WireFailed[part] or os.clock()-WireFailed[part]>30 then Wire(part) end
        end
        for part in pairs(WireFailed) do if not part.Parent then WireFailed[part]=nil end end
        if terrainElapsed>=2 then
            terrainElapsed=0
            local ok,err=pcall(UpdateTerrainWire,pos)
            if not ok then Failure("WireframeMeshes",err) end
        end
    end)
end
local function WeatherPart(parent,name)
    local part=Instance.new("Part")
    part.Name=name; part.Anchored=true; part.CanCollide=false; part.CanTouch=false; part.CanQuery=false
    part.CastShadow=false; part.TopSurface=Enum.SurfaceType.Smooth; part.BottomSurface=Enum.SurfaceType.Smooth
    part.Parent=parent
    return part
end
-- Weather is a separate post-process. The scene texture is the only GPU input;
-- physical puddle placement and depth-tested mask surfaces are managed by Luau.
local WEATHER_VERTEX = [[
struct VSOut { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };
VSOut main(uint id : SV_VertexID) {
    VSOut o; float2 uv=float2((id<<1)&2,id&2);
    o.pos=float4(uv.x*2-1,1-uv.y*2,0,1); o.uv=uv; return o;
}
]]
local WEATHER_PIXEL = [[
Texture2D SceneTexture : register(t0);
cbuffer Params : register(b0) { float time; float2 resolution; float2 mouse; };
cbuffer WeatherRuntime : register(b1) {
    float Wx; float Wy; float Wz;
    float Rx; float Ry; float Rz;
    float Ux; float Uy; float Uz;
    float Fx; float Fy; float Fz;
    float TanX; float TanY; float RainAmount; float ReflectAmount;
    float GroundY; float WeatherTime;
    float MaskReady; float MaskMinX; float MaskMinY; float MaskMaxX; float MaskMaxY;
};
float hash(float2 v) { return frac(sin(dot(v,float2(127.1,311.7)))*43758.5453); }
float3 sampleScene(float2 uv, int2 sz) {
    float2 p=saturate(uv)*float2(sz)-0.5;
    int2 q=int2(floor(p)); float2 f=frac(p);
    return lerp(lerp(SceneTexture.Load(int3(clamp(q,int2(0,0),sz-1),0)).rgb,
                     SceneTexture.Load(int3(clamp(q+int2(1,0),int2(0,0),sz-1),0)).rgb,f.x),
                lerp(SceneTexture.Load(int3(clamp(q+int2(0,1),int2(0,0),sz-1),0)).rgb,
                     SceneTexture.Load(int3(clamp(q+int2(1,1),int2(0,0),sz-1),0)).rgb,f.x),f.y);
}
float marker(float3 c) {
    // Distinct from Prism's magenta avatar and green sky masks.
    float d=length(c-float3(17,253,113)/255.0);
    return 1-smoothstep(0.075,0.19,d);
}
float2 ripple(float2 p,float t) {
    float2 cell=floor(p); float2 localPos=frac(p); float2 result=0;
    [unroll] for(int y=-1;y<=1;y++) { [unroll] for(int x=-1;x<=1;x++) {
        float2 k=float2(x,y); float2 id=cell+k;
        float h=hash(id); float2 center=k+float2(h,hash(id+17.3));
        float2 d=localPos-center; float r=length(d);
        float age=frac(t*(0.65+h*0.5)+hash(id+43.1));
        float wave=r-age*0.9;
        float envelope=exp(-wave*wave*180)*(1-age)*saturate(r*18);
        result+=d/max(r,0.001)*sin(wave*38)*envelope;
    }}
    return result;
}
float rainLayer(float2 uv,float t,float scale,float speed,float seed,float2 fall) {
    float2 side=float2(fall.y,-fall.x);
    float2 p=float2(dot(uv,side),dot(uv,fall));
    p*=float2(scale,scale*0.34);
    p.y-=t*speed;
    float2 id=floor(p); float2 f=frac(p);
    float h=hash(id+seed); float cx=0.12+0.76*hash(id+seed+12.7);
    float len=0.13+0.45*h;
    float a=(1-smoothstep(0.015,0.075,abs(f.x-cx))) *
        smoothstep(0.02,0.18,f.y)*(1-smoothstep(len,len+0.18,f.y));
    return a*step(0.63,h)*(0.3+0.7*h);
}
float4 main(float4 position : SV_POSITION,float2 uv : TEXCOORD0) : SV_Target {
    uint w,h; SceneTexture.GetDimensions(w,h); int2 sz=int2(w,h);
    if(w==0 || h==0) return float4(0,0,0,0);
    float4 scene=SceneTexture.Load(int3(clamp(int2(uv*float2(sz)),int2(0,0),sz-1),0));
    float3 right=float3(Rx,Ry,Rz), up=float3(Ux,Uy,Uz), forward=float3(Fx,Fy,Fz);
    float2 screen=float2(uv.x*2-1,1-uv.y*2);
    float3 ray=normalize(forward+right*screen.x*TanX+up*screen.y*TanY);
    float3 color=scene.rgb;
    float mask=0;
    if(MaskReady>0.5 && uv.x>=MaskMinX && uv.x<=MaskMaxX && uv.y>=MaskMinY && uv.y<=MaskMaxY) mask=marker(color);
    [branch] if(mask>0.005) {
        float denom=min(ray.y,-0.015);
        float distanceToGround=clamp((GroundY-Wy)/denom,0,130);
        float2 p=(float3(Wx,Wy,Wz)+ray*distanceToGround).xz;
        float2 rip=ripple(p*1.8,WeatherTime);
        float3 normal=normalize(float3(rip.x*0.11,1,rip.y*0.11));
        float3 reflected=reflect(ray,normal);
        float depth=dot(reflected,forward);
        float2 refUV=float2(0.5+0.5*dot(reflected,right)/max(depth*TanX,0.001),
                            0.5-0.5*dot(reflected,up)/max(depth*TanY,0.001));
        float edge=min(min(refUV.x,1-refUV.x),min(refUV.y,1-refUV.y));
        float valid=smoothstep(0,0.12,edge)*smoothstep(0.01,0.12,depth);
        float3 sky=lerp(float3(0.17,0.22,0.27),float3(0.49,0.58,0.67),saturate(reflected.y));
        float3 reflectedColor=sky;
        [branch] if(valid>0.001) {
            float2 blur=float2(1.5,1.5)/float2(sz);
            float3 a=sampleScene(refUV,sz);
            float3 b=sampleScene(refUV+blur,sz);
            float3 c=sampleScene(refUV-blur,sz);
            a=lerp(a,sky,marker(a)); b=lerp(b,sky,marker(b)); c=lerp(c,sky,marker(c));
            reflectedColor=lerp(sky,a*0.6+(b+c)*0.2,valid);
        }
        float fresnel=0.04+0.96*pow(1-saturate(-dot(ray,normal)),5);
        float reflectivity=saturate((0.32+fresnel*0.68)*ReflectAmount);
        float3 wetBase=float3(0.12,0.15,0.17);
        float3 water=lerp(wetBase,reflectedColor,reflectivity)+length(rip)*0.017;
        // Mask pixels must be replaced even with reflections disabled.
        color=water;
    }
    [branch] if(RainAmount>0.001) {
        float2 aspectUV=uv*float2(float(w)/max(float(h),1),1);
        float2 fall=float2(-right.y,up.y);
        fall+=float2(0.075,0.001);
        fall=length(fall)>0.01 ? normalize(fall) : float2(0,1);
        float a=rainLayer(aspectUV,WeatherTime,92,17,1,fall);
        float b=rainLayer(aspectUV,WeatherTime,155,22,53,fall);
        float c=rainLayer(aspectUV,WeatherTime,53,12,91,fall);
        float rain=saturate(a*0.24+b*0.13+c*0.31)*RainAmount;
        color=lerp(color,float3(0.72,0.82,0.91),rain);
    }
    return float4(saturate(color),scene.a);
}
]]
local function RainParams(state)
    local ignored={state.Folder}
    local camera=workspace.CurrentCamera
    if camera then ignored[#ignored+1]=camera end
    for _,player in ipairs(Players:GetPlayers()) do if player.Character then ignored[#ignored+1]=player.Character end end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude; params.FilterDescendantsInstances=ignored
    params.IgnoreWater=false; params.RespectCanCollide=true
    return params
end
local function OpenSky(point,params)
    return workspace:Raycast(point+Vector3.new(0,0.15,0),Vector3.new(0,220,0),params)==nil
end
local function StopRain()
    local state=RainState; RainState=nil
    if not state then return end
    if state.Connection then state.Connection:Disconnect() end
    if state.Folder then state.Folder:Destroy() end -- remove masks before shader
    if state.Shader then
        pcall(function() state.Shader.Visible=false end)
        if not pcall(function() state.Shader:Destroy() end) then pcall(function() state.Shader:Remove() end) end
    end
end
local function MakePuddle(state)
    local plane=WeatherPart(state.Folder,"HLSLWaterMask")
    plane.Transparency=1
    local gui=Instance.new("SurfaceGui")
    gui.Face=Enum.NormalId.Top; gui.CanvasSize=Vector2.new(128,128)
    gui.LightInfluence=0; gui.AlwaysOnTop=false; gui.Enabled=false; gui.Parent=plane
    local marker=Instance.new("Frame")
    marker.Size=UDim2.fromScale(1,1); marker.BackgroundColor3=Color3.fromRGB(17,253,113)
    marker.BorderSizePixel=0; marker.Parent=gui
    local rounding=Instance.new("UICorner"); rounding.CornerRadius=UDim.new(0.5,0); rounding.Parent=marker
    local p={Plane=plane,Gui=gui,Active=false}
    state.Puddles[#state.Puddles+1]=p
    return p
end
local function HidePuddle(p)
    p.Active=false; p.Gui.Enabled=false
end
local function PlacePuddle(state,p,center,params)
    local angle=RNG:NextNumber(0,math.pi*2)
    local distance=math.sqrt(RNG:NextNumber())*54
    local offset=Vector3.new(math.cos(angle)*distance,0,math.sin(angle)*distance)
    local hit=workspace:Raycast(center+offset+Vector3.new(0,12,0),Vector3.new(0,-65,0),params)
    if not hit or hit.Material==Enum.Material.Water or hit.Normal.Y<0.97 or not OpenSky(hit.Position,params) then return false end
    local radiusX,radiusZ=RNG:NextNumber(0.9,2.5),RNG:NextNumber(0.65,1.7)
    local up=hit.Normal
    local direction=Vector3.new(math.cos(angle),0,math.sin(angle))
    local right=(direction-up*direction:Dot(up)).Unit
    local back=right:Cross(up)
    for _,v in ipairs({right*radiusX,-right*radiusX,back*radiusZ,-back*radiusZ}) do
        local other=workspace:Raycast(hit.Position+v+up*1.2,-up*2.4,params)
        if not other or other.Instance~=hit.Instance or other.Normal:Dot(up)<0.97 or math.abs((other.Position-hit.Position):Dot(up))>0.035 then return false end
    end
    for _,other in ipairs(state.Puddles) do
        if other~=p and other.Active and (other.Position-hit.Position).Magnitude<radiusX+other.Radius+0.4 then return false end
    end
    p.Position=hit.Position; p.Radius=math.max(radiusX,radiusZ); p.Active=true
    p.Plane.Size=Vector3.new(radiusX*2,0.01,radiusZ*2)
    p.Plane.CFrame=CFrame.fromMatrix(hit.Position+up*0.045,right,up,back)
    -- Enable only after the current frame's bounds and uniforms are committed.
    return true
end
local function WriteWeather(state,key,value,epsilon)
    local old=state.Uniforms[key]
    if old~=nil and math.abs(old-value)<(epsilon or 0.00001) then return end
    assert(state.Shader:Set(key,value)~=false,"Weather uniform rejected: "..key)
    state.Uniforms[key]=value
end
local function StartRain()
    local state={Folder=LocalFolder("FemutilityHLSLWeather"),Puddles={},Clock=0,NextUpdate=0,NextPuddle=0,Uniforms={},Rain=0,TargetRain=0}
    RainState=state
    local shader=Drawing.new("Shader"); state.Shader=shader
    local camera=workspace.CurrentCamera
    shader.Position=Vector2.zero; shader.Size=camera and camera.ViewportSize or Vector2.new(1920,1080)
    shader.Visible=false; shader.Vertex=WEATHER_VERTEX; shader.Pixel=WEATHER_PIXEL
    pcall(function() shader.ZIndex=1 end)
    assert(shader:Create()~=false,"HLSL weather compilation failed")
    shader.Visible=false
    pcall(function() shader.ZIndex=1 end)
    -- Validate the actual custom-uniform capability before making any masks visible.
    for _,key in ipairs({"Wx","Wy","Wz","Rx","Ry","Rz","Ux","Uy","Uz","Fx","Fy","Fz","TanX","TanY","RainAmount","ReflectAmount","GroundY","WeatherTime","MaskReady","MaskMinX","MaskMinY","MaskMaxX","MaskMaxY"}) do
        assert(shader:Set(key,0.75)~=false,"HLSL weather uniform unavailable: "..key)
        local value=shader:Get(key)
        assert(type(value)=="number" and math.abs(value-0.75)<0.001,"HLSL weather uniform verification failed: "..key)
        assert(shader:Set(key,0)~=false,"HLSL weather uniform reset failed: "..key)
    end
    for i=1,24 do MakePuddle(state) end
    local function Update(dt)
        local camera=workspace.CurrentCamera
        if not camera or camera.ViewportSize.X<=0 or camera.ViewportSize.Y<=0 then
            for _,p in ipairs(state.Puddles) do p.Gui.Enabled=false end
            shader.Visible=false; state.WasVisible=false; return
        end
        if state.WasVisible and shader.Visible~=true then error("Weather shader stopped rendering") end
        state.Clock+=dt
        local frame=camera:GetRenderCFrame(); local pos=frame.Position
        if state.Clock>=state.NextUpdate then
            state.NextUpdate=state.Clock+0.22
            local params=RainParams(state)
            state.TargetRain=OpenSky(pos,params) and 1 or 0
            local ground=workspace:Raycast(pos+Vector3.new(0,1,0),Vector3.new(0,-160,0),params)
            state.GroundY=ground and ground.Position.Y or pos.Y-5
            for _,p in ipairs(state.Puddles) do
                if p.Active and (p.Position-pos).Magnitude>80 then HidePuddle(p) end
            end
            if state.Clock>=state.NextPuddle then
                state.NextPuddle=state.Clock+0.22
                for _,p in ipairs(state.Puddles) do
                    if not p.Active then
                        for _=1,4 do if PlacePuddle(state,p,pos,params) then break end end
                        break
                    end
                end
            end
        end
        state.Rain+=(state.TargetRain-state.Rain)*(1-math.exp(-dt*5))
        local size=camera.ViewportSize
        if state.Size~=size then shader.Size=size; state.Size=size end
        local right,up,forward=frame.RightVector,frame.UpVector,frame.LookVector
        local tanY=math.tan(math.rad(camera.FieldOfView)*0.5)
        WriteWeather(state,"Wx",pos.X,0.001); WriteWeather(state,"Wy",pos.Y,0.001); WriteWeather(state,"Wz",pos.Z,0.001)
        WriteWeather(state,"Rx",right.X); WriteWeather(state,"Ry",right.Y); WriteWeather(state,"Rz",right.Z)
        WriteWeather(state,"Ux",up.X); WriteWeather(state,"Uy",up.Y); WriteWeather(state,"Uz",up.Z)
        WriteWeather(state,"Fx",forward.X); WriteWeather(state,"Fy",forward.Y); WriteWeather(state,"Fz",forward.Z)
        WriteWeather(state,"TanX",tanY*size.X/size.Y); WriteWeather(state,"TanY",tanY)
        WriteWeather(state,"GroundY",state.GroundY or pos.Y-5,0.001)
        WriteWeather(state,"RainAmount",state.Rain,0.002)
        WriteWeather(state,"ReflectAmount",World.Config.NoReflections and 0 or (World.Config.HighReflections and 1 or 0.8))
        WriteWeather(state,"WeatherTime",state.Clock)
        -- Conservative screen bounds restrict the chroma key to the puddle region.
        local minX,minY,maxX,maxY=1,1,0,0
        local any,unsafe=false,false
        for _,p in ipairs(state.Puddles) do
            if p.Active then
                any=true
                local half=p.Plane.Size*0.5
                for x=-1,1,2 do for z=-1,1,2 do
                    local q=camera:WorldToViewportPoint(p.Plane.CFrame:PointToWorldSpace(Vector3.new(x*half.X,half.Y,z*half.Z)))
                    if q.Z<=0.05 then unsafe=true else
                        minX=math.min(minX,q.X/size.X); maxX=math.max(maxX,q.X/size.X)
                        minY=math.min(minY,q.Y/size.Y); maxY=math.max(maxY,q.Y/size.Y)
                    end
                end end
            end
        end
        if unsafe then minX,minY,maxX,maxY=0,0,1,1 end
        WriteWeather(state,"MaskReady",any and 1 or 0)
        WriteWeather(state,"MaskMinX",math.clamp(minX-0.01,0,1))
        WriteWeather(state,"MaskMinY",math.clamp(minY-0.01,0,1))
        WriteWeather(state,"MaskMaxX",math.clamp(maxX+0.01,0,1))
        WriteWeather(state,"MaskMaxY",math.clamp(maxY+0.01,0,1))
        if shader.Visible~=true then shader.Visible=true; assert(shader.Visible==true,"Weather shader is not visible") end
        state.WasVisible=true
        for _,p in ipairs(state.Puddles) do
            if p.Gui.Enabled~=p.Active then p.Gui.Enabled=p.Active end
        end
    end
    state.Connection=RunService.RenderStepped:Connect(function(dt)
        if RainState~=state then return end
        local ok,err=pcall(Update,math.min(dt,0.25))
        if not ok then
            StopRain(); Restore("WorldRain"); World.Config.WorldRain=false
            Failure("WorldRain",err)
        end
    end)
end

local function Apply(key,object)
    if IsEffect(object) then return end
    if key=="NoFog" then
        if object:IsA("Atmosphere") then
            SetProperty(key,object,"Density",0); SetProperty(key,object,"Haze",0)
        elseif object:IsA("BlurEffect") or object:IsA("DepthOfFieldEffect") then SetProperty(key,object,"Enabled",false) end
    elseif key=="NoDepthOfField" then
        if object:IsA("DepthOfFieldEffect") then SetProperty(key,object,"Enabled",false) end
    elseif key=="NoBloom" then
        if object:IsA("BloomEffect") then SetProperty(key,object,"Enabled",false) end
    elseif key=="NoParticles" then
        if IsParticle(object) then SetProperty(key,object,"Enabled",false) end
    elseif key=="NoTextures" then
        if not (object:IsA("Decal") or object:IsA("Texture") or IsParticle(object) or object:IsA("SpecialMesh") or object:IsA("BasePart")) then return end
        if IsCharacterObject(object) then return end
        if object:IsA("Decal") or object:IsA("Texture") then SetProperty(key,object,"Transparency",1)
        elseif IsParticle(object) then SetProperty(key,object,"Enabled",false)
        elseif object:IsA("MeshPart") then
            SetProperty(key,object,"TextureID",""); SetProperty(key,object,"Material",Enum.Material.SmoothPlastic); SetProperty(key,object,"MaterialVariant","")
        elseif object:IsA("SpecialMesh") then SetProperty(key,object,"TextureId","")
        elseif object:IsA("BasePart") and not object:IsA("Terrain") then
            SetProperty(key,object,"Material",Enum.Material.SmoothPlastic); SetProperty(key,object,"MaterialVariant","")
        end
    elseif key=="NoReflections" then
        if object:IsA("BasePart") and not object:IsA("Terrain") and not IsCharacterObject(object) then SetProperty(key,object,"Reflectance",0) end
    elseif key=="LowPolyMode" then
        if object:IsA("MeshPart") and not IsCharacterObject(object) then SetProperty(key,object,"RenderFidelity",Enum.RenderFidelity.Performance) end
    elseif key=="HighReflections" then
        if object:IsA("BasePart") and not object:IsA("Terrain") and not IsCharacterObject(object) then
            local mat=object.Material
            local strong=mat==Enum.Material.Metal or mat==Enum.Material.DiamondPlate or mat==Enum.Material.CorrodedMetal or mat==Enum.Material.Glass or mat==Enum.Material.Ice
            local hard=strong or mat==Enum.Material.SmoothPlastic or mat==Enum.Material.Plastic or mat==Enum.Material.Marble or mat==Enum.Material.Granite or mat==Enum.Material.Concrete or mat==Enum.Material.Asphalt
            if hard or object.Reflectance>0 then SetProperty(key,object,"Reflectance",math.max(object.Reflectance,strong and 0.52 or 0.22)) end
        end
    end
end
local function Watch(key, services)
    local group={}; Connections[key]=group
    local token=Generations[key]
    for _,service in ipairs(services) do
        table.insert(group,service.DescendantAdded:Connect(function(object)
            if World.Config[key] then Apply(key,object) end
        end))
        table.insert(group,service.DescendantRemoving:Connect(function(object)
            RestoreObject(key,object)
            if key=="WireframeMeshes" then RemoveWire(object) end
        end))
    end
    Scans[key]=task.defer(function()
        for _,service in ipairs(services) do
            for index,object in ipairs(service:GetDescendants()) do
                if World.Destroyed or not World.Config[key] or Generations[key]~=token then return end
                if object:IsDescendantOf(service) then Apply(key,object) end
                if index%150==0 then task.wait() end
            end
        end
        if Generations[key]==token then Scans[key]=nil end
    end)
end
function World:Set(key,value)
    assert(not self.Destroyed and self.Config[key]~=nil,"Unknown environment option")
    value=value==true
    if self.Config[key]==value then return value end
    -- These two reflection modes are mutually exclusive; UI synchronizes Config.
    if value and key=="HighReflections" and self.Config.NoReflections then self:Set("NoReflections",false) end
    if value and key=="NoReflections" and self.Config.HighReflections then self:Set("HighReflections",false) end
    self.Config[key]=value
    Generations[key]=(Generations[key] or 0)+1
    if not value then
        local thread=Scans[key]; Scans[key]=nil
        if thread and thread~=coroutine.running() and coroutine.status(thread)~="dead" then pcall(task.cancel,thread) end
        for _,connection in ipairs(Connections[key] or {}) do connection:Disconnect() end
        Connections[key]=nil
        if Effects[key] then Effects[key]:Destroy(); Effects[key]=nil end
        if key=="WorldRain" then StopRain() end
        if key=="WireframeMeshes" then
            StopWireAudit()
            table.clear(WireCache); table.clear(WireCacheOrder)
            for object in pairs(Wires) do RemoveWire(object) end
            table.clear(Pending); PendingCount=0
        end
        Restore(key)
        return false
    end
    Failures[key]=nil
    if key=="NoShadows" then SetProperty(key,Lighting,"GlobalShadows",false)
    elseif key=="NoFog" then
        SetProperty(key,Lighting,"FogStart",100000); SetProperty(key,Lighting,"FogEnd",100000); Watch(key,{Lighting})
    elseif key=="NoReflections" then
        SetProperty(key,Lighting,"EnvironmentSpecularScale",0)
        SetProperty(key,workspace.Terrain,"WaterReflectance",0)
        Watch(key,{workspace})
    elseif key=="HighReflections" then
        SetProperty(key,Lighting,"EnvironmentSpecularScale",1)
        SetProperty(key,workspace.Terrain,"WaterReflectance",1)
        Watch(key,{workspace})
    elseif key=="WireframeMeshes" then StartWireAudit()
    elseif key=="WorldRain" then
        SetProperty(key,Lighting,"EnvironmentSpecularScale",1)
        local ok,err=pcall(StartRain)
        if not ok then StopRain(); Restore(key); self.Config[key]=false; error(err,0) end
    elseif key=="HighContrast" then
        local effect=Instance.new("ColorCorrectionEffect")
        effect.Name="FemutilityHighContrast"; effect.Contrast=0.35; effect.Saturation=0.08; effect.Parent=Lighting; Effects[key]=effect
    elseif key=="FlatShading" then
        SetProperty(key,Lighting,"GlobalShadows",false)
        SetProperty(key,Lighting,"Ambient",Color3.fromRGB(160,160,160))
        SetProperty(key,Lighting,"OutdoorAmbient",Color3.fromRGB(160,160,160))
        SetProperty(key,Lighting,"EnvironmentDiffuseScale",0)
        SetProperty(key,Lighting,"EnvironmentSpecularScale",0)
    elseif key=="NoGrass" then
        if not SetProperty(key,workspace.Terrain,"Decoration",false) then
            self.Config[key]=false
            error("Terrain.Decoration is not writable in this runtime",0)
        end
    elseif key=="NoDepthOfField" or key=="NoBloom" then Watch(key,{Lighting,workspace})
    else Watch(key,{workspace}) end
    return true
end
function World:GetStatus()
    local listeners,records,scans=0,0,0
    for _,group in pairs(Connections) do listeners+=#group end
    for _,group in pairs(Saved) do for _ in pairs(group) do records+=1 end end
    for _ in pairs(Scans) do scans+=1 end
    return {Connections=listeners,SavedObjects=records,PendingScans=scans,Wireframes=WireCount,PendingWireframes=PendingCount,WeatherPuddles=RainState and #RainState.Puddles or 0,WeatherBackend=RainState and "HLSL" or "inactive",Failures=table.clone(Failures)}
end
function World:Destroy()
    if self.Destroyed then return end
    for key in pairs(self.Config) do self:Set(key,false) end
    self.Destroyed=true
end
return World
