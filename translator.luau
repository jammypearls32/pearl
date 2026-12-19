local Translator = {}
Translator.Version = "0.8.3-femutility.6"

local Cache = {}
local CacheOrder = {}
local CacheLimit = 24

local Types = {}
local Families = {
    {"vec", "float"},
    {"ivec", "int"},
    {"uvec", "uint"},
    {"bvec", "bool"}
}

for _, Family in ipairs(Families) do
    for N = 2, 4 do
        Types[Family[1] .. N] = Family[2] .. N
    end
end

local Tokens = {
    mix = "lerp",
    fract = "frac",
    inversesqrt = "rsqrt",
    atan = "PrismAtan",
    mod = "PrismMod",
    dFdx = "ddx",
    dFdy = "PrismDdy",
    roundEven = "round",

    lessThan = "PrismLess",
    lessThanEqual = "PrismLessEqual",
    greaterThan = "PrismGreater",
    greaterThanEqual = "PrismGreaterEqual",
    equal = "PrismEqual",
    notEqual = "PrismNotEqual",
    ["not"] = "PrismNot",

    floatBitsToInt = "asint",
    floatBitsToUint = "asuint",
    intBitsToFloat = "asfloat",
    uintBitsToFloat = "asfloat",

    iTime = "PrismTime()",
    iGlobalTime = "PrismTime()",
    iResolution = "PrismResolution",
    iMouse = "PrismMouse",

    lowp = "",
    mediump = "",
    highp = ""
}

local Header = [[

Texture2D SceneTexture : register(t0);

cbuffer Params : register(b0)
{
    float time;
    float2 resolution;
    float2 mouse;
};

#ifdef PRISM_DYNAMIC

cbuffer PrismRuntime : register(b1)
{
    float PrismCenterX;
    float PrismCenterY;
    float PrismZoom;
    float PrismAvatarReady;
    float PrismAnchorCount;
    float PrismAnchor1X;
    float PrismAnchor1Y;
    float PrismAnchor1MinX;
    float PrismAnchor1MinY;
    float PrismAnchor1MaxX;
    float PrismAnchor1MaxY;
    float PrismAnchor1Zoom;
    float PrismAnchor1Depth;
    float PrismAnchor1MaskId;
    float PrismAnchor1RightY;
    float PrismAnchor1UpX;
    float PrismAnchor1UpY;
    float PrismAnchor2X;
    float PrismAnchor2Y;
    float PrismAnchor2MinX;
    float PrismAnchor2MinY;
    float PrismAnchor2MaxX;
    float PrismAnchor2MaxY;
    float PrismAnchor2Zoom;
    float PrismAnchor2Depth;
    float PrismAnchor2MaskId;
    float PrismAnchor2RightY;
    float PrismAnchor2UpX;
    float PrismAnchor2UpY;
    float PrismAnchor3X;
    float PrismAnchor3Y;
    float PrismAnchor3MinX;
    float PrismAnchor3MinY;
    float PrismAnchor3MaxX;
    float PrismAnchor3MaxY;
    float PrismAnchor3Zoom;
    float PrismAnchor3Depth;
    float PrismAnchor3MaskId;
    float PrismAnchor3RightY;
    float PrismAnchor3UpX;
    float PrismAnchor3UpY;
    float PrismAnchor4X;
    float PrismAnchor4Y;
    float PrismAnchor4MinX;
    float PrismAnchor4MinY;
    float PrismAnchor4MaxX;
    float PrismAnchor4MaxY;
    float PrismAnchor4Zoom;
    float PrismAnchor4Depth;
    float PrismAnchor4MaskId;
    float PrismAnchor4RightY;
    float PrismAnchor4UpX;
    float PrismAnchor4UpY;
    float PrismAnchor5X;
    float PrismAnchor5Y;
    float PrismAnchor5MinX;
    float PrismAnchor5MinY;
    float PrismAnchor5MaxX;
    float PrismAnchor5MaxY;
    float PrismAnchor5Zoom;
    float PrismAnchor5Depth;
    float PrismAnchor5MaskId;
    float PrismAnchor5RightY;
    float PrismAnchor5UpX;
    float PrismAnchor5UpY;
    float PrismAnchor6X;
    float PrismAnchor6Y;
    float PrismAnchor6MinX;
    float PrismAnchor6MinY;
    float PrismAnchor6MaxX;
    float PrismAnchor6MaxY;
    float PrismAnchor6Zoom;
    float PrismAnchor6Depth;
    float PrismAnchor6MaskId;
    float PrismAnchor6RightY;
    float PrismAnchor6UpX;
    float PrismAnchor6UpY;
    float PrismAnchor7X;
    float PrismAnchor7Y;
    float PrismAnchor7MinX;
    float PrismAnchor7MinY;
    float PrismAnchor7MaxX;
    float PrismAnchor7MaxY;
    float PrismAnchor7Zoom;
    float PrismAnchor7Depth;
    float PrismAnchor7MaskId;
    float PrismAnchor7RightY;
    float PrismAnchor7UpX;
    float PrismAnchor7UpY;
    float PrismAnchor8X;
    float PrismAnchor8Y;
    float PrismAnchor8MinX;
    float PrismAnchor8MinY;
    float PrismAnchor8MaxX;
    float PrismAnchor8MaxY;
    float PrismAnchor8Zoom;
    float PrismAnchor8Depth;
    float PrismAnchor8MaskId;
    float PrismAnchor8RightY;
    float PrismAnchor8UpX;
    float PrismAnchor8UpY;
    float PrismAnchor9X;
    float PrismAnchor9Y;
    float PrismAnchor9MinX;
    float PrismAnchor9MinY;
    float PrismAnchor9MaxX;
    float PrismAnchor9MaxY;
    float PrismAnchor9Zoom;
    float PrismAnchor9Depth;
    float PrismAnchor9MaskId;
    float PrismAnchor9RightY;
    float PrismAnchor9UpX;
    float PrismAnchor9UpY;
    float PrismAnchor10X;
    float PrismAnchor10Y;
    float PrismAnchor10MinX;
    float PrismAnchor10MinY;
    float PrismAnchor10MaxX;
    float PrismAnchor10MaxY;
    float PrismAnchor10Zoom;
    float PrismAnchor10Depth;
    float PrismAnchor10MaskId;
    float PrismAnchor10RightY;
    float PrismAnchor10UpX;
    float PrismAnchor10UpY;
    float PrismAnchor11X;
    float PrismAnchor11Y;
    float PrismAnchor11MinX;
    float PrismAnchor11MinY;
    float PrismAnchor11MaxX;
    float PrismAnchor11MaxY;
    float PrismAnchor11Zoom;
    float PrismAnchor11Depth;
    float PrismAnchor11MaskId;
    float PrismAnchor11RightY;
    float PrismAnchor11UpX;
    float PrismAnchor11UpY;
    float PrismAnchor12X;
    float PrismAnchor12Y;
    float PrismAnchor12MinX;
    float PrismAnchor12MinY;
    float PrismAnchor12MaxX;
    float PrismAnchor12MaxY;
    float PrismAnchor12Zoom;
    float PrismAnchor12Depth;
    float PrismAnchor12MaskId;
    float PrismAnchor12RightY;
    float PrismAnchor12UpX;
    float PrismAnchor12UpY;

    float PrismBoundsMinX;
    float PrismBoundsMinY;
    float PrismBoundsMaxX;
    float PrismBoundsMaxY;

    float PrismBoundsReady;
    float3 PrismReserved;
};

#endif

#define PrismResolution (float3(resolution,1.0))
#define PrismMouse (float4(mouse.x,resolution.y-mouse.y,0,0))

#define PrismMod(x,y) ((x)-(y)*floor((x)/(y)))
#define PrismDdy(x) (-ddy(x))

#define PrismLess(x,y) ((x)<(y))
#define PrismLessEqual(x,y) ((x)<=(y))
#define PrismGreater(x,y) ((x)>(y))
#define PrismGreaterEqual(x,y) ((x)>=(y))
#define PrismEqual(x,y) ((x)==(y))
#define PrismNotEqual(x,y) ((x)!=(y))
#define PrismNot(x) (!(x))

float PrismTime()
{
    return time;
}

int2 PrismTextureSize(int lod)
{
    uint w,h;
    SceneTexture.GetDimensions(w,h);

    return lod == 0
        ? int2(w,h)
        : int2(0,0);
}

float4 PrismLoad(int2 p,int2 size)
{
    return SceneTexture.Load(
        int3(clamp(p,int2(0,0),size-1),0)
    );
}

float4 PrismTexelFetch(int2 p,int lod)
{
    int2 size = PrismTextureSize(lod);

    if(any(size <= 0))
        return float4(0,0,0,0);

    p.y = size.y-1-p.y;

    return PrismLoad(p,size);
}

float4 PrismScene(float2 uv)
{
    int2 size = PrismTextureSize(0);

    if(any(size <= 0))
        return float4(0,0,0,0);

    uv = saturate(uv);
    uv.y = 1.0-uv.y;

    float2 pixel = uv*float2(size)-0.5;
    int2 p = int2(floor(pixel));
    float2 f = frac(pixel);

    return lerp(
        lerp(
            PrismLoad(p,size),
            PrismLoad(p+int2(1,0),size),
            f.x
        ),
        lerp(
            PrismLoad(p+int2(0,1),size),
            PrismLoad(p+int2(1,1),size),
            f.x
        ),
        f.y
    );
}

float2 PrismScreenCoordinates(float2 uv)
{
    return float2(
        uv.x,
        1.0-uv.y
    )*resolution;
}

// Use bounded, isotropic avatar-relative mapping. A projected local
// right/up matrix becomes singular when the camera sees it edge-on.
// Never invert that matrix or use its potentially flipped axes here.
float2 PrismStableAvatarLocal(float2 delta,float zoom)
{
    return delta*clamp(zoom,0.025,30.0);
}

// Match owner codes in the captured scene, rather than assuming the nearest
// projected rectangle owns every pixel. Ambiguous pixels use a fixed sample.
float2 PrismMaskSignature(float3 c)
{
    float high = max(max(c.r,c.b),0.0001);
    return float2((c.r-c.b)/high,c.g/high);
}
float2 PrismExpectedMask(float id)
{
    float index = clamp(floor(id+0.5)-1.0,0.0,11.0);
    float col = fmod(index,4.0);
    float skew = col < 0.5 ? -40.0 : (col < 1.5 ? -14.0 : (col < 2.5 ? 14.0 : 40.0));
    return float2(skew,floor(index/4.0)*20.0)/255.0;
}
float2 PrismAvatarCoordinates(float2 uv,float scale)
{
    float2 p = PrismScreenCoordinates(uv);
#ifdef PRISM_DYNAMIC
    if(PrismAnchorCount > 0.5)
    {
        int2 size = PrismTextureSize(0);
        float3 c = PrismLoad(int2(saturate(uv)*float2(size)),size).rgb;
        float2 signature = PrismMaskSignature(c);
        float best = 1e30;
        float2 center = p;
        float zoom = 1.0;
        float2 onlyCenter = p;
        float onlyZoom = 1.0;
        int candidates = 0;
        bool neutral = abs(signature.x) < 0.025 && signature.y < 0.025;
        bool core = min(c.r,c.b) > 0.5 && min(c.r,c.b)-c.g > 0.40;
        if(PrismAnchorCount >= 1.0 && PrismAnchor1Depth > 0.0 &&
            all(p >= float2(PrismAnchor1MinX,PrismAnchor1MinY)) &&
            all(p <= float2(PrismAnchor1MaxX,PrismAnchor1MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor1MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor1X,PrismAnchor1Y);
            onlyZoom = PrismAnchor1Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 2.0 && PrismAnchor2Depth > 0.0 &&
            all(p >= float2(PrismAnchor2MinX,PrismAnchor2MinY)) &&
            all(p <= float2(PrismAnchor2MaxX,PrismAnchor2MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor2MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor2X,PrismAnchor2Y);
            onlyZoom = PrismAnchor2Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 3.0 && PrismAnchor3Depth > 0.0 &&
            all(p >= float2(PrismAnchor3MinX,PrismAnchor3MinY)) &&
            all(p <= float2(PrismAnchor3MaxX,PrismAnchor3MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor3MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor3X,PrismAnchor3Y);
            onlyZoom = PrismAnchor3Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 4.0 && PrismAnchor4Depth > 0.0 &&
            all(p >= float2(PrismAnchor4MinX,PrismAnchor4MinY)) &&
            all(p <= float2(PrismAnchor4MaxX,PrismAnchor4MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor4MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor4X,PrismAnchor4Y);
            onlyZoom = PrismAnchor4Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 5.0 && PrismAnchor5Depth > 0.0 &&
            all(p >= float2(PrismAnchor5MinX,PrismAnchor5MinY)) &&
            all(p <= float2(PrismAnchor5MaxX,PrismAnchor5MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor5MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor5X,PrismAnchor5Y);
            onlyZoom = PrismAnchor5Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 6.0 && PrismAnchor6Depth > 0.0 &&
            all(p >= float2(PrismAnchor6MinX,PrismAnchor6MinY)) &&
            all(p <= float2(PrismAnchor6MaxX,PrismAnchor6MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor6MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor6X,PrismAnchor6Y);
            onlyZoom = PrismAnchor6Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 7.0 && PrismAnchor7Depth > 0.0 &&
            all(p >= float2(PrismAnchor7MinX,PrismAnchor7MinY)) &&
            all(p <= float2(PrismAnchor7MaxX,PrismAnchor7MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor7MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor7X,PrismAnchor7Y);
            onlyZoom = PrismAnchor7Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 8.0 && PrismAnchor8Depth > 0.0 &&
            all(p >= float2(PrismAnchor8MinX,PrismAnchor8MinY)) &&
            all(p <= float2(PrismAnchor8MaxX,PrismAnchor8MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor8MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor8X,PrismAnchor8Y);
            onlyZoom = PrismAnchor8Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 9.0 && PrismAnchor9Depth > 0.0 &&
            all(p >= float2(PrismAnchor9MinX,PrismAnchor9MinY)) &&
            all(p <= float2(PrismAnchor9MaxX,PrismAnchor9MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor9MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor9X,PrismAnchor9Y);
            onlyZoom = PrismAnchor9Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 10.0 && PrismAnchor10Depth > 0.0 &&
            all(p >= float2(PrismAnchor10MinX,PrismAnchor10MinY)) &&
            all(p <= float2(PrismAnchor10MaxX,PrismAnchor10MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor10MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor10X,PrismAnchor10Y);
            onlyZoom = PrismAnchor10Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 11.0 && PrismAnchor11Depth > 0.0 &&
            all(p >= float2(PrismAnchor11MinX,PrismAnchor11MinY)) &&
            all(p <= float2(PrismAnchor11MaxX,PrismAnchor11MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor11MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor11X,PrismAnchor11Y);
            onlyZoom = PrismAnchor11Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        if(PrismAnchorCount >= 12.0 && PrismAnchor12Depth > 0.0 &&
            all(p >= float2(PrismAnchor12MinX,PrismAnchor12MinY)) &&
            all(p <= float2(PrismAnchor12MaxX,PrismAnchor12MaxY)))
        {
            float2 delta = signature-PrismExpectedMask(PrismAnchor12MaskId);
            float error = dot(delta,delta);
            candidates++;
            onlyCenter = float2(PrismAnchor12X,PrismAnchor12Y);
            onlyZoom = PrismAnchor12Zoom;
            if(error < best)
            {
                best = error;
                center = onlyCenter;
                zoom = onlyZoom;
            }
        }
        // Avoid transferring a neighboring owner's projection on mixed or
        // unrecognized mask colors. A lone candidate may recover AA edges.
        if(!neutral && core && best < 0.001225)
            return PrismStableAvatarLocal(p-center,zoom)*scale+resolution*0.5;
        if(!neutral && candidates == 1)
            return PrismStableAvatarLocal(p-onlyCenter,onlyZoom)*scale+resolution*0.5;
    }
#endif
    return resolution*0.5;
}

// HLSL entry UV uses the top-left convention, unlike GLSL fragCoord.
float2 PrismAvatarUV(float2 uv,float scale)
{
    float2 localUV = PrismAvatarCoordinates(uv,scale)/max(resolution,float2(1.0,1.0));
    return float2(localUV.x,1.0-localUV.y);
}

bool PrismInsideAvatarBounds(float2 uv)
{
#ifdef PRISM_DYNAMIC

    if(PrismBoundsReady > 0.5)
    {
        float2 p = uv*resolution;

        return all(p >= float2(
            PrismBoundsMinX,
            PrismBoundsMinY
        )) && all(p <= float2(
            PrismBoundsMaxX,
            PrismBoundsMaxY
        ));
    }

    // Unknown bounds are not positive evidence of avatar coverage.
    // Strong mask pixels and adjacent edge pixels still shade normally.
    return false;

#else

    // Static backend has no bounds uniforms.
    return true;

#endif
}

bool PrismAvatarCore(float3 c)
{
    float low = min(c.r,c.b);
    float high = max(c.r,c.b);
    return low >= 0.55 && c.g <= 0.18
        && low-c.g >= 0.48
        && low >= high*0.82;
}

bool PrismAvatarBoundsEmpty()
{
#ifdef PRISM_DYNAMIC
    return PrismBoundsReady > 0.5 &&
        (PrismBoundsMaxX < PrismBoundsMinX ||
         PrismBoundsMaxY < PrismBoundsMinY);
#else
    return false;
#endif
}

float PrismAvatarMask(float3 c, int2 pixel, int2 size, bool inBounds)
{
    if(PrismAvatarBoundsEmpty()) return 0.0;
    if(PrismAvatarCore(c)) return 1.0;

    float low = min(c.r,c.b);
    float high = max(c.r,c.b);
    float excess = low-c.g;
    if(excess <= 0.012 || high <= 0.025) return 0.0;
    float purity = excess/max(high,0.0001);
    float balance = low/max(high,0.0001);
    if(balance < 0.40 || purity < 0.07) return 0.0;

    bool neighbor =
        PrismAvatarCore(PrismLoad(pixel+int2(1,0),size).rgb) ||
        PrismAvatarCore(PrismLoad(pixel+int2(-1,0),size).rgb) ||
        PrismAvatarCore(PrismLoad(pixel+int2(0,1),size).rgb) ||
        PrismAvatarCore(PrismLoad(pixel+int2(0,-1),size).rgb);

    if(!inBounds && !neighbor) return 0.0;
    if(neighbor) return saturate(max(excess,0.015)/0.65);

    return saturate(smoothstep(0.018,0.65,excess)
        *smoothstep(0.10,0.40,purity)
        *smoothstep(0.45,0.75,balance));
}

// Native HLSL UVs use a top-left origin, unlike GLSL texture coordinates.
float4 PrismSampleScreen(float2 uv)
{
    return PrismScene(float2(uv.x,1.0-uv.y));
}

float3 PrismAvatarDespill(float3 c)
{
    float excess = max(
        min(c.r,c.b)-c.g,
        0.0
    );

    c.r -= excess;
    c.b -= excess;

    return saturate(c);
}

]]

local function GenerateCompatibility()
    local Output = {}

    for N = 1, 4 do
        local T = N == 1 and "float" or "float" .. N

        Output[#Output+1] = string.format(
            "%s PrismAtan(%s x){return atan(x);}",
            T,T
        )

        Output[#Output+1] = string.format(
            "%s PrismAtan(%s y,%s x){return atan2(y,x);}",
            T,T,T
        )
    end

    local function Partition(Remaining,Parts,Callback)
        if Remaining == 0 then
            Callback(Parts)
            return
        end

        for N = 1, Remaining do
            local Next = table.clone(Parts)
            Next[#Next+1] = N

            Partition(Remaining-N,Next,Callback)
        end
    end

    for _, Family in ipairs(Families) do
        local Prefix = Family[1]
        local Scalar = Family[2]

        for N = 2, 4 do
            local T = Scalar .. N
            local Name = "Prism_" .. Prefix .. N
            local Values = {}

            for I = 1, N do
                Values[I] = "x"
            end

            Output[#Output+1] = string.format(
                "%s %s(%s x){return %s(%s);}",
                T,Name,Scalar,T,
                table.concat(Values,",")
            )

            Partition(N,{},function(Parts)
                local Args = {}
                local Params = {}

                for I, Size in ipairs(Parts) do
                    local Kind = Size == 1
                        and Scalar
                        or Scalar .. Size

                    Args[I] = Kind .. " a" .. I
                    Params[I] = "a" .. I
                end

                Output[#Output+1] = string.format(
                    "%s %s(%s){return %s(%s);}",
                    T,Name,
                    table.concat(Args,","),
                    T,
                    table.concat(Params,",")
                )
            end)

            for Larger = N+1, 4 do
                Output[#Output+1] = string.format(
                    "%s %s(%s%d x){return x.%s;}",
                    T,Name,Scalar,Larger,
                    ("xyzw"):sub(1,N)
                )
            end
        end
    end

    return table.concat(Output,"\n")
end

local Compatibility = GenerateCompatibility()

local Compositor = [[

float4 main(
    float4 position : SV_POSITION,
    float2 uv : TEXCOORD0
) : SV_Target
{
    int2 size = PrismTextureSize(0);

    if(any(size <= 0))
        return float4(0,0,0,0);

    int2 pixel = clamp(
        int2(uv*float2(size)),
        int2(0,0),
        size-1
    );

    float4 scene = PrismLoad(pixel,size);

#ifdef PRISM_HAS_SCENE

    float4 material =
        PrismSceneLayer::Shade(uv);

    return float4(
        lerp(
            scene.rgb,
            saturate(material.rgb),
            saturate(material.a)
        ),
        scene.a
    );

#else

    float bodyMask = 0.0;

#ifdef PRISM_HAS_AVATAR

    bodyMask = PrismAvatarMask(scene.rgb,pixel,size,
        PrismInsideAvatarBounds(uv));

#endif

// Derivatives require coherent pixel execution.

#if defined(PRISM_HAS_AVATAR) && defined(PRISM_AVATAR_DERIVATIVES)

    float4 avatarColor =
        PrismAvatarLayer::Shade(uv);

#endif

#ifdef PRISM_HAS_AVATAR

    [branch]
    if(bodyMask > 0.0)
    {

#ifndef PRISM_AVATAR_DERIVATIVES

        float4 avatarColor =
            PrismAvatarLayer::Shade(uv);

#endif

        float3 material =
            saturate(avatarColor.rgb);

        if(bodyMask >= 0.999)
            return float4(material,1.0);

        return float4(
            lerp(
                PrismAvatarDespill(scene.rgb),
                material,
                bodyMask
            ),
            1.0
        );
    }

#endif

    return scene;

#endif
}

]]

local Namespaces = {
    avatar = "PrismAvatarLayer",
    scene = "PrismSceneLayer"
}

local function ReadMetadata(Source)
    local Target = (
        Source:match(
            "//%s*@prism%s+target%s+(%a+)"
        ) or "avatar"
    ):lower()

    assert(
        Namespaces[Target],
        "Unknown target: " .. Target
    )

    return Target
end

local function Blank(Text)
    return Text:gsub("[^\r\n]"," ")
end

local function Preprocess(Source)
    Source = Source:gsub("^\239\187\191","")
    Source = Source:gsub("/%*.-%*/",Blank)
    Source = Source:gsub("//[^\r\n]*",Blank)
    Source = Source:gsub("#version[^\r\n]*",Blank)

    assert(
        not Source:match("#%s*include"),
        "External includes unsupported"
    )

    assert(
        not Source:match("#%s*extension"),
        "GLSL extensions unsupported"
    )

    Source = Source:gsub(
        "precision%s+[%w_]+%s+[%w_]+%s*;",
        Blank
    )

    local Uniforms = {
        iTime = "float",
        iGlobalTime = "float",
        iResolution = "vec3",
        iMouse = "vec4",
        iChannel0 = "sampler2D",
        iChannel1 = "sampler2D",
        iChannel2 = "sampler2D"
    }

    Source = Source:gsub(
        "(uniform%s+([%w_]+)%s+([%w_]+)%s*;)",
        function(Declaration,Kind,Name)
            assert(
                Uniforms[Name] == Kind,
                "Unsupported uniform: " .. Name
            )

            return Blank(Declaration)
        end
    )

    return Source
end

local Unsupported = {
    uniform = true,
    sampler2D = true,
    sampler3D = true,
    samplerCube = true,

    iFrame = true,
    iTimeDelta = true,
    iFrameRate = true,
    iDate = true,
    iChannelResolution = true,
    iChannelTime = true,

    textureLod = true,
    textureGrad = true,
    gl_FragCoord = true,
    gl_FragColor = true,
    discard = true
}

local function Convert(Source)
    local Output = {}
    local Position = 1
    local Previous = ""
    local Line = 1

    while Position <= #Source do
        local C = Source:sub(Position,Position)

        if C:match("[%a_]") then
            local A,B = Source:find(
                "[%a_][%w_]*",Position
            )

            local Token = Source:sub(A,B)

            assert(
                not Unsupported[Token],
                "Line " .. Line .. ": unsupported " .. Token
            )

            assert(
                not Token:match("^mat[234]$")
                and not Token:match("^mat[234]x[234]$"),
                "Matrix translation unsupported"
            )

            local Next = Source:find("%S",B+1)

            local Following =
                Next and Source:sub(Next,Next)

            local Converted = Tokens[Token] or Token

            if Types[Token] then
                Converted = Following == "("
                    and "Prism_" .. Token
                    or Types[Token]

            elseif Previous == "."
                and #Token <= 4
                and Token:match("^[stpq]+$") then

                Converted = Token:gsub(
                    "[stpq]",
                    {
                        s = "x",
                        t = "y",
                        p = "z",
                        q = "w"
                    }
                )
            end

            Output[#Output+1] = Converted

            Previous = Token
            Position = B+1
        else
            Output[#Output+1] = C

            if C == "\n" then
                Line += 1
            end

            if not C:match("%s") then
                Previous = C
            end

            Position += 1
        end
    end

    return table.concat(Output)
end

local function BuildBuffers(Source)
    local Prototypes = {}
    local Functions = {}

    local function Replace(Channel,Function)
        for _, Name in ipairs({"texture","texture2D"}) do
            Source = Source:gsub(
                "%f[%w_]" .. Name
                    .. "%s*%(%s*"
                    .. Channel .. "%s*,",
                Function .. "("
            )
        end
    end

    Replace("iChannel0","PrismScene")

    for Index, Name in ipairs({"A","B"}) do
        if Source:match(
            "void%s+buffer" .. Name .. "%s*%("
        ) then
            Prototypes[#Prototypes+1] =
                "float4 PrismBuffer" .. Name .. "(float2 uv);"

            Functions[#Functions+1] = string.format([[

float4 PrismBuffer%s(float2 uv)
{
    float4 color = float4(0,0,0,1);

    buffer%s(color,uv*resolution);

    return color;
}

]],Name,Name)

            Replace(
                "iChannel" .. Index,
                "PrismBuffer" .. Name
            )
        end
    end

    Source = Source:gsub(
        "textureSize%s*%(%s*iChannel0%s*,",
        "PrismTextureSize("
    )

    Source = Source:gsub(
        "texelFetch%s*%(%s*iChannel0%s*,",
        "PrismTexelFetch("
    )

    assert(
        not Source:match(
            "%f[%w_]iChannel[0123]%f[^%w_]"
        ),
        "Unsupported channel or missing buffer"
    )

    return Source,
        table.concat(Prototypes,"\n"),
        table.concat(Functions,"\n")
end

-- Detect source language before choosing a translation frontend.
local function ReadLanguage(Source)
    local Language = Source:match("//%s*@prism%s+language%s+([%w_]+)")
    if Language then
        Language = Language:lower()
        assert(Language == "hlsl" or Language == "glsl", "Unknown shader language: " .. Language)
        return Language
    end
    local Clean = Source:gsub("/%*.-%*/",Blank):gsub("//[^\r\n]*",Blank)
    if Clean:match("[%w_]+%s+main%s*%(") or Clean:match("[%w_]+%s+PrismMain%s*%(") then
        return "hlsl"
    end
    return "glsl"
end

-- Lightweight HLSL compatibility frontend. The GPU backend still compiles HLSL.
-- Only the exposed scene texture is available; no new resource slots are created.
local NativeAliases = {
    half = "float", min16float = "float", min10float = "float",
    min16int = "int", min12int = "int", min16uint = "uint",
    float16_t = "float", int16_t = "int", uint16_t = "uint",
    ddx_fine = "ddx", ddx_coarse = "ddx",
    ddy_fine = "ddy", ddy_coarse = "ddy",
}
for _, Pair in ipairs({{"half","float"},{"min16float","float"},{"min10float","float"},
    {"min16int","int"},{"min12int","int"},{"min16uint","uint"},
    {"float16_t","float"},{"int16_t","int"},{"uint16_t","uint"}}) do
    for N = 2,4 do
        NativeAliases[Pair[1] .. N] = Pair[2] .. N
        if Pair[2] == "float" then
            for M = 2,4 do
                NativeAliases[Pair[1] .. N .. "x" .. M] = "float" .. N .. "x" .. M
            end
        end
    end
end

local NativeHelpers = [[
float4 PrismCompatLoad(int3 p)
{
    int2 size = PrismTextureSize(0);
    if(p.z != 0 || any(p.xy < 0) || any(p.xy >= size))
        return float4(0,0,0,0);
    return PrismLoad(p.xy,size);
}
void PrismCompatDimensions(out uint w,out uint h)
{
    int2 size = PrismTextureSize(0);
    w = uint(max(size.x,0)); h = uint(max(size.y,0));
}
void PrismCompatDimensions(out int w,out int h)
{
    int2 size = PrismTextureSize(0);
    w = size.x; h = size.y;
}
void PrismCompatDimensions(out float w,out float h)
{
    int2 size = PrismTextureSize(0);
    w = float(size.x); h = float(size.y);
}
float4 PrismCompatSample(float2 uv, int2 offset)
{
    int2 size = PrismTextureSize(0);
    if(any(size <= 0)) return float4(0,0,0,0);
    return PrismSampleScreen(uv + float2(offset)/float2(size));
}
float4 PrismCompatSample(float2 uv)
{
    return PrismCompatSample(uv,int2(0,0));
}
float4 PrismCompatBias(float2 uv,float bias,int2 offset)
{
    return PrismCompatSample(uv,offset);
}
float4 PrismCompatBias(float2 uv,float bias)
{
    return PrismCompatSample(uv);
}
float4 PrismCompatGrad(float2 uv,float2 dx,float2 dy,int2 offset)
{
    return PrismCompatSample(uv,offset);
}
float4 PrismCompatGrad(float2 uv,float2 dx,float2 dy)
{
    return PrismCompatSample(uv);
}
float4 PrismCompatLoad(int3 p,int2 offset)
{
    return PrismCompatLoad(int3(p.xy+offset,p.z));
}
void PrismCompatDimensions(uint mip,out uint w,out uint h,out uint levels)
{
    PrismCompatDimensions(w,h); levels=1;
    if(mip != 0) {w=0;h=0;}
}
void PrismCompatDimensions(uint mip,out float w,out float h,out float levels)
{
    PrismCompatDimensions(w,h); levels=1.0;
    if(mip != 0) {w=0;h=0;}
}
void PrismCompatDimensions(uint mip,out int w,out int h,out int levels)
{
    PrismCompatDimensions(w,h); levels=1;
    if(mip != 0) {w=0;h=0;}
}
float4 PrismCompatGather(float2 uv,int2 offset,int channel)
{
    int2 size=PrismTextureSize(0);
    if(any(size<=0)) return float4(0,0,0,0);
    int2 p=int2(floor(saturate(uv)*float2(size)-0.5))+offset;
    // Direct3D order: lower left, lower right, upper right, upper left.
    return float4(PrismLoad(p+int2(0,1),size)[channel],
                  PrismLoad(p+int2(1,1),size)[channel],
                  PrismLoad(p+int2(1,0),size)[channel],
                  PrismLoad(p,size)[channel]);
}

float4 PrismCompatGather(float2 uv,int2 offset) { return PrismCompatGather(uv,offset,0); }
float4 PrismCompatGather(float2 uv) { return PrismCompatGather(uv,int2(0,0),0); }
float4 PrismCompatGatherRed(float2 uv,int2 offset) { return PrismCompatGather(uv,offset,0); }
float4 PrismCompatGatherRed(float2 uv) { return PrismCompatGather(uv,int2(0,0),0); }
float4 PrismCompatGatherGreen(float2 uv,int2 offset) { return PrismCompatGather(uv,offset,1); }
float4 PrismCompatGatherGreen(float2 uv) { return PrismCompatGather(uv,int2(0,0),1); }
float4 PrismCompatGatherBlue(float2 uv,int2 offset) { return PrismCompatGather(uv,offset,2); }
float4 PrismCompatGatherBlue(float2 uv) { return PrismCompatGather(uv,int2(0,0),2); }
float4 PrismCompatGatherAlpha(float2 uv,int2 offset) { return PrismCompatGather(uv,offset,3); }
float4 PrismCompatGatherAlpha(float2 uv) { return PrismCompatGather(uv,int2(0,0),3); }

]]

-- Retain original offsets and line numbers for edits and diagnostics.
local function NativeLex(Source)
    local Tokens = {}
    local I,Line = 1,1
    while I <= #Source do
        local C = Source:sub(I,I)
        if C:match("%s") then
            if C == "\n" then Line = Line + 1 end
            I = I + 1
        else
            local Finish = I
            if C:match("[%a_]") then
                local _, B = Source:find("^[%a_][%w_]*",I)
                Finish = B
            elseif C:match("%d") or (C == "." and Source:sub(I+1,I+1):match("%d")) then
                local _, B = Source:find("^0[xX][%da-fA-F]+[uUlL]*",I)
                if not B then _, B = Source:find("^%d+%.%d*[eE][+-]?%d+[fFhHlL]*",I) end
                if not B then _, B = Source:find("^%d*%.?%d+[eE][+-]?%d+[fFhHlL]*",I) end
                if not B then _, B = Source:find("^%d+%.%d*[fFhHlL]*",I) end
                if not B then _, B = Source:find("^%d*%.?%d+[fFhHuUlL]*",I) end
                Finish = B or I
            elseif C == '"' or C == "'" then
                Finish = I+1
                while Finish <= #Source and Source:sub(Finish,Finish) ~= C do
                    if Source:sub(Finish,Finish) == "\\" then Finish = Finish+1 end
                    Finish = Finish+1
                end
                assert(Finish <= #Source,"HLSL line " .. Line .. ": unterminated string")
            end
            Tokens[#Tokens+1] = {Text=Source:sub(I,Finish),A=I,B=Finish,Line=Line}
            I = Finish+1
        end
    end
    return Tokens
end

local function NativeError(Token,Message)
    error("HLSL line " .. (Token and Token.Line or 1) .. ": " .. Message,0)
end

-- Small deterministic HLSL preprocessor. Never evaluates source as Luau.
local function NativePreprocess(Source)
    local Macros,Stack,Output = {},{},{}
    local OutputSize = 0
    local Active,Line = true,0
    local function Fail(Message) error("HLSL preprocessor line " .. Line .. ": " .. Message,0) end
    local function Lex(Text)
        local Result = {}
        for _,T in ipairs(NativeLex(Text)) do Result[#Result+1] = T.Text end
        return Result
    end
    local function Name(S) return S and S:match("^[%a_][%w_]*$") ~= nil end
    local function Reserved(S)
        return S:match("^Prism") or S:match("^PRISM_HAS_") or S == "PRISM_DYNAMIC"
    end
    local function Join(T)
        -- Separate identifiers/numbers without splitting multi-character operators.
        return table.concat(T," ")
    end
    -- Preserve compound punctuation during expansion (including matrix swizzles).
    local function Tokens(Text)
        local Raw,Out = NativeLex(Text),{}
        local I=1
        while I<=#Raw do
            local A,B=Raw[I],Raw[I+1]
            local Pair=B and A.B+1==B.A and A.Text..B.Text or ""
            if Pair:match("^[=!<>+%-*/%%&|^]=$") or Pair=="&&" or Pair=="||" or Pair=="++" or Pair=="--" or Pair=="<<" or Pair==">>" or Pair=="##" or Pair=="::" then
                local C=Raw[I+2]
                if (Pair=="<<" or Pair==">>") and C and B.B+1==C.A and C.Text=="=" then
                    Out[#Out+1]=Pair.."="; I=I+3
                else Out[#Out+1]=Pair; I=I+2 end
            else Out[#Out+1]=A.Text; I=I+1 end
        end
        return Out
    end
    local function Expand(T,Disabled,Depth)
        if Depth>32 then Fail("macro expansion depth exceeded") end
        local R,I={},1
        while I<=#T do
            local V=T[I]; local M=Macros[V]
            if M and not Disabled[V] and (not M.Params or T[I+1]=="(") then
                local Replacement={}
                local Args={}
                if M.Params then
                    local J,D=I+2,0
                    local Arg={}
                    while J<=#T do
                        local W=T[J]
                        if W==")" and D==0 then
                            if #Arg>0 or #Args>0 or #M.Params>0 then Args[#Args+1]=Arg end
                            break
                        elseif W=="," and D==0 then Args[#Args+1]=Arg; Arg={}
                        else
                            if W=="(" then D=D+1 elseif W==")" then D=D-1 end
                            Arg[#Arg+1]=W
                        end
                        J=J+1
                    end
                    if J>#T or #Args~=#M.Params then Fail("invalid arguments for macro "..V) end
                    I=J
                end
                local Values={}
                if M.Params then for K,P in ipairs(M.Params) do Values[P]=Expand(Args[K],Disabled,Depth+1) end end
                for _,W in ipairs(M.Body) do
                    if Values[W] then for _,A in ipairs(Values[W]) do Replacement[#Replacement+1]=A end
                    else Replacement[#Replacement+1]=W end
                end
                Disabled[V]=true
                local E=Expand(Replacement,Disabled,Depth+1)
                Disabled[V]=nil
                for _,W in ipairs(E) do R[#R+1]=W end
            else R[#R+1]=V end
            if #R>65536 then Fail("macro expansion too large") end
            I=I+1
        end
        return R
    end
    local function Evaluate(Text)
        local T=Tokens(Text); local D={}; local I=1
        while I<=#T do
            if T[I]=="defined" then
                local P=T[I+1]=="("; local N=T[I+(P and 2 or 1)]
                if not Name(N) or (P and T[I+3]~=")") then Fail("invalid defined expression") end
                if Reserved(N) then Fail("backend macro unavailable in compatibility preprocessor: "..N) end
                D[#D+1]=Macros[N] and "1" or "0"; I=I+(P and 4 or 2)
            else D[#D+1]=T[I]; I=I+1 end
        end
        T=Expand(D,{},0); I=1
        local Prec={ ["||"]=1,["&&"]=2,["=="]=3,["!="]=3,["<"]=4,[">"]=4,["<="]=4,[">="]=4,["+"]=5,["-"]=5,["*"]=6,["/"]=6,["%"]=6 }
        local Parse
        local function Atom(Run)
            local V=T[I]; I=I+1
            if V=="(" then local X=Parse(1,Run); if T[I]~=")" then Fail("missing ) in #if") end; I=I+1; return X end
            if V=="!" then return Atom(Run)==0 and 1 or 0 end
            if V=="-" then return -Atom(Run) end
            if V=="+" then return Atom(Run) end
            if Name(V) then
                if Reserved(V) then Fail("backend macro unavailable in #if: "..V) end
                return 0
            end
            local N=V and tonumber((V:gsub("[uUlL]+$","")))
            if not N or N%1~=0 then Fail("expected integer expression in #if") end
            return N
        end
        Parse=function(Min,Run)
            local A=Atom(Run)
            while Prec[T[I]] and Prec[T[I]]>=Min do
                local Op=T[I]; local P=Prec[Op]; I=I+1
                local B=Parse(P+1,Run and not (Op=="&&" and A==0) and not (Op=="||" and A~=0))
                if Run then
                    if Op=="+" then A=A+B elseif Op=="-" then A=A-B elseif Op=="*" then A=A*B
                    elseif Op=="/" or Op=="%" then
                        if B==0 then Fail("division by zero in #if") end
                        local Q=A/B; Q=Q<0 and math.ceil(Q) or math.floor(Q)
                        A=Op=="/" and Q or A-Q*B
                    elseif Op=="==" then A=A==B and 1 or 0 elseif Op=="!=" then A=A~=B and 1 or 0
                    elseif Op=="<" then A=A<B and 1 or 0 elseif Op==">" then A=A>B and 1 or 0
                    elseif Op=="<=" then A=A<=B and 1 or 0 elseif Op==">=" then A=A>=B and 1 or 0
                    elseif Op=="&&" then A=(A~=0 and B~=0) and 1 or 0 elseif Op=="||" then A=(A~=0 or B~=0) and 1 or 0 end
                end
            end
            return A
        end
        local N=Parse(1,true)
        if I<=#T then Fail("unsupported #if operator: "..T[I]) end
        return N~=0
    end
    local Pending,PendingLines="",0
    for Raw in (Source.."\n"):gmatch("([^\n]*)\n") do
        Line=Line+1
        Raw=Raw:gsub("\r$","")
        if Raw:match("\\$") then Pending=Pending..Raw:sub(1,-2); PendingLines=PendingLines+1
        else
            local Text=Pending..Raw; Pending=""
            local Directive,Rest=Text:match("^%s*#%s*([%a_]+)%s*(.-)%s*$")
            local Result=""
            if Directive=="if" or Directive=="ifdef" or Directive=="ifndef" then
                local Take=false
                if Active then
                    if Directive=="if" then Take=Evaluate(Rest)
                    else
                        if not Name(Rest) or Reserved(Rest) then Fail("unsupported macro name: "..Rest) end
                        Take=Macros[Rest]~=nil; if Directive=="ifndef" then Take=not Take end
                    end
                end
                Stack[#Stack+1]={Parent=Active,Taken=Take,Else=false}; Active=Active and Take
            elseif Directive=="elif" or Directive=="else" or Directive=="endif" then
                local F=Stack[#Stack]; if not F then Fail("unmatched #"..Directive) end
                if Directive=="endif" then Active=F.Parent; Stack[#Stack]=nil
                else
                    if F.Else then Fail("branch after #else") end
                    if Directive=="else" then F.Else=true end
                    local Take=F.Parent and not F.Taken and (Directive=="else" or Evaluate(Rest))
                    Active=Take; F.Taken=F.Taken or Take
                end
            elseif Active and Directive then
                if Directive=="define" then
                    local N,Tail=Rest:match("^([%a_][%w_]*)(.*)$")
                    if not N or Reserved(N) then Fail("reserved or invalid macro: "..tostring(N)) end
                    local Params=nil
                    if Tail:sub(1,1)=="(" then
                        local P,B=Tail:match("^%(([^()]*)%)(.*)$"); if not P then Fail("invalid macro parameter list") end
                        Params={}; if P:match("%S") then for A in (P..","):gmatch("(.-),") do
                            A=A:match("^%s*(.-)%s*$"); if not Name(A) then Fail("variadic or invalid macro parameter") end; Params[#Params+1]=A
                        end end; Tail=B
                    end
                    local Body=Tokens(Tail)
                    for _,V in ipairs(Body) do if V=="#" or V=="##" then Fail("macro stringification and token pasting unsupported") end end
                    if N=="PRISM_PATTERN_SCALE" and Params then Fail("pattern scale must be an object macro") end
                    Macros[N]={Params=Params,Body=Body}
                elseif Directive=="undef" then if not Name(Rest) or Reserved(Rest) then Fail("invalid #undef") end; Macros[Rest]=nil
                elseif Directive=="error" then Fail(Rest)
                elseif Directive=="include" then Fail("external HLSL includes unsupported")
                else Fail("unsupported directive #"..Directive) end
            elseif Active then
                -- Leave untouched lines byte-identical unless a macro actually occurs.
                local T=Tokens(Text); local Found=false
                for _,V in ipairs(T) do if Macros[V] then Found=true; break end end
                Result=Found and Join(Expand(T,{},0)) or Text
            end
            OutputSize=OutputSize+#Result+PendingLines+1
            if OutputSize>2097152 then Fail("expanded source too large") end
            Output[#Output+1]=Result..string.rep("\n",PendingLines); PendingLines=0
        end
    end
    if PendingLines>0 then Fail("unfinished line continuation") end
    if #Stack>0 then Fail("unclosed conditional") end
    if Macros.PRISM_PATTERN_SCALE then
        Output[#Output+1]="#define PRISM_PATTERN_SCALE "..Join(Expand(Macros.PRISM_PATTERN_SCALE.Body,{},0))
    end
    local Result=table.concat(Output,"\n")
    if #Result>2097152 then Fail("expanded source too large") end
    local MatrixFallback = Macros.PRISM_COMPAT_MATRIX ~= nil and Evaluate("PRISM_COMPAT_MATRIX")
    return Result,MatrixFallback
end

-- Lower generic vector/matrix spellings before resource and entry analysis.
local function NativeNormalizeTypes(Source)
    local T=NativeLex(Source); local Edits={}; local I=1
    local function At(J) return T[J] and T[J].Text or "" end
    local function Dim(S) return S:match("^[1-4]$")~=nil end
    while I<=#T do
        local V=At(I)
        if (V=="matrix" or V=="vector") and At(I+1)=="<" then
            local Base=NativeAliases[At(I+2)] or At(I+2)
            if Base~="float" and Base~="int" and Base~="uint" and Base~="bool" then NativeError(T[I],"unsupported generic numeric type") end
            local R,C,J="4","4",I+3
            if At(J)=="," then R=At(J+1); J=J+2 end
            if V=="matrix" and At(J)=="," then C=At(J+1); J=J+2 end
            if At(J)~=">" or not Dim(R) or not Dim(C) then NativeError(T[I],"expected literal dimensions 1 through 4") end
            local S=Base..R..(V=="matrix" and ("x"..C) or "")
            Edits[#Edits+1]={A=T[I].A,B=T[J].B,Value=S}; I=J+1
        elseif V=="matrix" or V=="vector" then
            Edits[#Edits+1]={A=T[I].A,B=T[I].B,Value=V=="matrix" and "float4x4" or "float4"}; I=I+1
        else I=I+1 end
    end
    local Out,Cursor={},1
    for _,E in ipairs(Edits) do Out[#Out+1]=Source:sub(Cursor,E.A-1); Out[#Out+1]=E.Value; Cursor=E.B+1 end
    Out[#Out+1]=Source:sub(Cursor); return table.concat(Out)
end

-- Opt-in float matrix polyfills. Native HLSL operators remain the default.
local function NativeMatrixHelpers(Used)
    if not next(Used) then return "" end
    local Out = {}
    local function V(N) return "float" .. N end
    local function M(R,C) return V(R) .. "x" .. C end
    local function E(A,I,J) return A .. "[" .. I .. "][" .. J .. "]" end
    local function Make(Type,Items) return Type .. "(" .. table.concat(Items,",") .. ")" end
    local function Emit(Type,Name,Params,Expr)
        Out[#Out+1] = Type .. " " .. Name .. "(" .. Params .. "){return " .. Expr .. ";}"
    end
    local function Sum(N,F)
        local Items={}
        for I=0,N-1 do Items[#Items+1]=F(I) end
        return "("..table.concat(Items,"+")..")"
    end
    local function Determinant(N,Rows,Cols)
        if #Rows==1 then return E("a",Rows[1],Cols[1]) end
        local Terms={}
        for J=1,#Cols do
            local RR,CC={},{}
            for I=2,#Rows do RR[#RR+1]=Rows[I] end
            for I=1,#Cols do if I~=J then CC[#CC+1]=Cols[I] end end
            Terms[#Terms+1]=(J%2==1 and "(" or "(-")..E("a",Rows[1],Cols[J]).."*"..Determinant(N,RR,CC)..")"
        end
        return "("..table.concat(Terms,"+")..")"
    end
    for R=2,4 do
        if Used.determinant then
            local Axis={}; for I=0,R-1 do Axis[#Axis+1]=I end
            Emit("float","PrismCompatDeterminant",M(R,R).." a",Determinant(R,Axis,Axis))
        end
        if Used.mul then
            Emit(V(R),"PrismCompatMul","float a,"..V(R).." b","a*b")
            Emit(V(R),"PrismCompatMul",V(R).." a,float b","a*b")
            Emit("float","PrismCompatMul",V(R).." a,"..V(R).." b",Sum(R,function(I) return "a["..I.."]*b["..I.."]" end))
        end
        for C=2,4 do
            if Used.transpose then
                local Items={}
                for I=0,C-1 do for J=0,R-1 do Items[#Items+1]=E("a",J,I) end end
                Emit(M(C,R),"PrismCompatTranspose",M(R,C).." a",Make(M(C,R),Items))
            end
            if Used.mul then
                Emit(M(R,C),"PrismCompatMul","float a,"..M(R,C).." b","a*b")
                Emit(M(R,C),"PrismCompatMul",M(R,C).." a,float b","a*b")
                local MV,VM={},{}
                for I=0,R-1 do MV[#MV+1]=Sum(C,function(K) return E("a",I,K).."*b["..K.."]" end) end
                for J=0,C-1 do VM[#VM+1]=Sum(R,function(K) return "a["..K.."]*"..E("b",K,J) end) end
                Emit(V(R),"PrismCompatMul",M(R,C).." a,"..V(C).." b",Make(V(R),MV))
                Emit(V(C),"PrismCompatMul",V(R).." a,"..M(R,C).." b",Make(V(C),VM))
                for D=2,4 do
                    local MM={}
                    for I=0,R-1 do for J=0,D-1 do
                        MM[#MM+1]=Sum(C,function(K) return E("a",I,K).."*"..E("b",K,J) end)
                    end end
                    Emit(M(R,D),"PrismCompatMul",M(R,C).." a,"..M(C,D).." b",Make(M(R,D),MM))
                end
            end
        end
    end
    if Used.mul then Emit("float","PrismCompatMul","float a,float b","a*b") end
    return table.concat(Out,"\n")
end

local function NativeLower(Source,MatrixFallback)
    Source = NativeNormalizeTypes(Source)
    local T = NativeLex(Source)
    local Edits,Removed = {},{}
    local Textures = {SceneTexture=true}
    local Samplers,Legacy = {},{}
    local function At(I) return T[I] and T[I].Text or "" end
    local function Edit(A,B,Value,Remove)
        Edits[#Edits+1] = {A=T[A].A,B=T[B].B,Value=Value}
        if Remove then for I = A,B do Removed[I] = true end end
    end
    local function Fail(I,Message) NativeError(T[I],Message) end
    local function IsName(S) return S:match("^[%a_][%w_]*$") ~= nil end
    local function SplitArgs(Open)
        local Depth,First = 0,Open+1
        local Args = {}
        for J = Open+1,#T do
            local V = At(J)
            if V == ")" and Depth == 0 then
                if J > First then Args[#Args+1] = {First,J-1}
                elseif #Args > 0 then Fail(J,"empty argument") end
                return Args,J
            elseif V == "," and Depth == 0 then
                if J == First then Fail(J,"empty argument") end
                Args[#Args+1] = {First,J-1}; First = J+1
            elseif V == "(" or V == "[" or V == "{" then Depth = Depth+1
            elseif V == ")" or V == "]" or V == "}" then Depth = Depth-1 end
        end
        Fail(Open,"unclosed argument list")
    end
    local function Simple(Arg)
        if Arg and Arg[1] == Arg[2] then return At(Arg[1]) end
    end
    local function IsZero(Arg)
        local V = Simple(Arg)
        return V and tonumber((V:gsub("[fFhHuU]$",""))) == 0
    end

    -- Accept only simple global aliases for t0 and s0. All aliases share one scene.
    local Depth,I,TextureCount = 0,1,0
    while I <= #T do
        local V = At(I)
        if Depth == 0 and (V == "Texture2D" or V == "SamplerState" or V == "sampler2D" or V == "sampler") then
            local J = I+1
            if At(J) == "<" then
                if V ~= "Texture2D" or (NativeAliases[At(J+1)] or At(J+1)) ~= "float4" or At(J+2) ~= ">" then
                    Fail(I,"only Texture2D<float4> is supported")
                end
                J = J+3
            end
            local Name = At(J)
            if not IsName(Name) then Fail(I,"expected a resource name") end
            J = J+1
            if At(J) == ":" then
                local Slot = (V == "Texture2D") and "t0" or "s0"
                if At(J+1) ~= "register" or At(J+2) ~= "(" or At(J+3) ~= Slot or At(J+4) ~= ")" then
                    Fail(J,"only the scene resource " .. Slot .. " is available")
                end
                J = J+5
            end
            if At(J) ~= ";" then Fail(J,"resource arrays, state blocks and initializers are unsupported") end
            if V == "Texture2D" or V == "sampler2D" or V == "sampler" then
                TextureCount = TextureCount+1
                if TextureCount > 1 then Fail(I,"only one declared scene texture is supported") end
                Textures[Name] = true
                if V ~= "Texture2D" then Legacy[Name] = true end
            else
                Samplers[Name] = true
            end
            Edit(I,J,Blank(Source:sub(T[I].A,T[J].B)),true)
            I = J+1
        else
            if V == "{" then Depth = Depth+1 elseif V == "}" then Depth = Depth-1 end
            I = I+1
        end
    end

    local Forbidden = {cbuffer=true,tbuffer=true,register=true,discard=true,clip=true,
        RWTexture2D=true,Texture1D=true,Texture3D=true,TextureCube=true,Texture2DArray=true,
        Texture2DMS=true,RWBuffer=true,Buffer=true,StructuredBuffer=true,RWStructuredBuffer=true,
        ByteAddressBuffer=true,RWByteAddressBuffer=true,SamplerComparisonState=true,
        groupshared=true,InterlockedAdd=true,WaveActiveSum=true,WaveReadLaneAt=true,
        numthreads=true,packoffset=true}
    local UsedHelpers = false
    local MatrixUsed = {}
    local MatrixNames = {mul="PrismCompatMul",transpose="PrismCompatTranspose",determinant="PrismCompatDeterminant"}
    for K = 1,#T do
        if not Removed[K] then
            local V = At(K)
            if Forbidden[V] then Fail(K,"unsupported feature: " .. V) end
            if Textures[V] and At(K+1) == "." and At(K+3) == "(" then
                local Method = At(K+2)
                local Args,Close = SplitArgs(K+3)
                local GatherMethods = {Gather=true,GatherRed=true,GatherGreen=true,GatherBlue=true,GatherAlpha=true}
                if Method == "Sample" or Method == "SampleLevel" or Method == "SampleBias" or Method == "SampleGrad" or GatherMethods[Method] then
                    local Expected = (Method == "SampleLevel" or Method == "SampleBias") and 3 or (Method == "SampleGrad" and 4 or 2)
                    if #Args < Expected or #Args > Expected+1 then Fail(K,"unsupported " .. Method .. " argument count") end
                    if not Samplers[Simple(Args[1])] then Fail(K,"declare a simple SamplerState for scene sampling") end
                    local Helper = "PrismCompatSample"
                    if Method == "SampleBias" then Helper = "PrismCompatBias"
                    elseif Method == "SampleGrad" then Helper = "PrismCompatGrad"
                    elseif GatherMethods[Method] then Helper = "PrismCompat" .. Method end
                    if Method == "SampleLevel" then
                        if not IsZero(Args[3]) then Fail(K,"only mip level zero is available") end
                        -- Remove exactly the LOD argument, keeping a possible texel offset.
                        Edit(Args[2][2]+1,Args[3][2],"",true)
                    end
                    -- Keep the existing fast path for the ordinary two-argument sample.
                    if (Method == "Sample" or Method == "SampleLevel") and #Args == Expected then
                        Helper = "PrismSampleScreen"
                    else UsedHelpers = true end
                    Edit(K,Args[2][1]-1,Helper .. "(",true)
                elseif Method == "Load" then
                    if #Args ~= 1 and #Args ~= 2 then Fail(K,"Load requires int3 coordinates and optional int2 offset") end
                    Edit(K,K+2,"PrismCompatLoad",true); UsedHelpers = true
                elseif Method == "GetDimensions" then
                    if #Args ~= 2 and #Args ~= 4 then Fail(K,"GetDimensions requires width/height or mip/width/height/levels") end
                    Edit(K,K+2,"PrismCompatDimensions",true); UsedHelpers = true
                elseif Method == "CalculateLevelOfDetail" or Method == "CalculateLevelOfDetailUnclamped" then
                    if #Args ~= 2 or not Samplers[Simple(Args[1])] then Fail(K,"LOD query requires a declared sampler and UV") end
                    Fail(K,"LOD queries unsupported: the scene exposes no mip chain")
                else
                    Fail(K,"unsupported texture method: " .. Method)
                end
            elseif V == "tex2D" and At(K+1) == "(" then
                local Args = SplitArgs(K+1)
                if #Args ~= 2 or not Legacy[Simple(Args[1])] then Fail(K,"tex2D requires a declared scene sampler and UV") end
                Edit(K,Args[2][1]-1,"PrismSampleScreen(",true)
            elseif Textures[V] or Samplers[V] then
                Fail(K,"resource values may only be used by supported sampling methods")
            elseif MatrixFallback and MatrixNames[V] and At(K+1)=="(" and At(K-1)~="." then
                MatrixUsed[V]=true; Edit(K,K,MatrixNames[V],false)
            elseif NativeAliases[V] and At(K-1) ~= "." then
                Edit(K,K,NativeAliases[V],false)
            elseif V:match("^[%d.][%d.eE+-]*[hH]$") then
                Edit(K,K,V:sub(1,-2) .. "f",false)
            end
        end
    end
    table.sort(Edits,function(A,B) return A.A < B.A end)
    local Parts,Cursor = {},1
    for _,E in ipairs(Edits) do
        assert(E.A >= Cursor,"Overlapping HLSL edits")
        Parts[#Parts+1] = Source:sub(Cursor,E.A-1)
        Parts[#Parts+1] = E.Value
        Cursor = E.B+1
    end
    Parts[#Parts+1] = Source:sub(Cursor)
    return table.concat(Parts),(UsedHelpers and NativeHelpers or "") .. "\n" .. NativeMatrixHelpers(MatrixUsed)
end

local function BuildNative(Source,Coordinates,MatrixFallback)
    local Helpers
    Source,Helpers = NativeLower(Source,MatrixFallback)
    if Coordinates:find("PrismAvatarCoordinates",1,true) and (Source:find("%f[%w_]PrismSampleScreen%s*%(")
        or Source:find("%f[%w_]PrismScene%s*%(")
        or Source:find("%f[%w_]PrismTexelFetch%s*%(")
        or Source:find("%f[%w_]PrismCompatSample%s*%(")
        or Source:find("%f[%w_]PrismCompatLoad%s*%(")
        or Source:find("%f[%w_]PrismCompatGather[%w_]*%s*%(")
        or Source:find("%f[%w_]PrismCompatBias%s*%(")
        or Source:find("%f[%w_]PrismCompatGrad%s*%(")) then
        Coordinates = "PrismScreenCoordinates(uv)"
    end
    if Source:match("float4%s+PrismMain%s*%(") then
        return Source,"PrismMain(" .. Coordinates .. ")",false,Helpers
    end
    if Source:match("void%s+mainImage%s*%(") then
        return Source,"mainImage(color," .. Coordinates .. ")",true,Helpers
    end

    local Start,Finish,Parameters,ReturnSemantic = Source:find(
        "%f[%w_]float4%s+main%s*%(([^()]*)%)%s*:%s*([%w_]+)")
    assert(Start and (ReturnSemantic:upper() == "SV_TARGET" or ReturnSemantic:upper() == "SV_TARGET0" or ReturnSemantic:upper() == "COLOR0" or ReturnSemantic:upper() == "COLOR"),
        "HLSL requires float4 main(...) : SV_Target, float4 PrismMain(float2), or void mainImage(...)")
    local Args,Declarations,Seen = {},{},{}
    local function SemanticValue(Kind,Semantic)
        Semantic = Semantic:upper()
        if Coordinates:find("PrismAvatarCoordinates",1,true) then
            if (Semantic == "TEXCOORD0" or Semantic == "TEXCOORD") and Kind == "float2" then return "PrismAvatarUV(uv,PRISM_PATTERN_SCALE)" end
            if Semantic == "TEXCOORD2" and Kind == "float2" then return "uv" end
            if (Semantic == "SV_POSITION" or Semantic == "POSITION" or Semantic == "VPOS") and Kind == "float4" then return "float4(PrismAvatarUV(uv,PRISM_PATTERN_SCALE)*resolution,0.0,1.0)" end
            if Semantic == "VPOS" and Kind == "float2" then return "PrismAvatarUV(uv,PRISM_PATTERN_SCALE)*resolution" end
        end
        if (Semantic == "TEXCOORD0" or Semantic == "TEXCOORD") and Kind == "float2" then return "uv" end
        if (Semantic == "SV_POSITION" or Semantic == "POSITION" or Semantic == "VPOS") and Kind == "float4" then return "float4(uv*resolution,0.0,1.0)" end
        if Semantic == "VPOS" and Kind == "float2" then return "uv*resolution" end
        error("Unsupported HLSL entry semantic: " .. Kind .. " " .. Semantic,0)
    end
    if Parameters:match("%S") then
        for Param in (Parameters .. ","):gmatch("(.-),") do
            Param = Param:gsub("^%s*in%s+","")
            local Kind,Name,Semantic = Param:match("^%s*([%w_]+)%s+([%w_]+)%s*:%s*([%w_]+)%s*$")
            if Semantic then
                Semantic = Semantic:upper()
                assert(not Seen[Semantic],"Duplicate HLSL entry semantic: " .. Semantic)
                Seen[Semantic] = true
                Args[#Args+1] = SemanticValue(Kind,Semantic)
            else
                Kind,Name = Param:match("^%s*([%w_]+)%s+([%w_]+)%s*$")
                assert(Kind and Name,"Unsupported HLSL entry parameter: " .. Param)
                local Fields = Source:match("%f[%w_]struct%s+" .. Kind .. "%s*{([^{}]*)}%s*;")
                assert(Fields,"Entry parameter requires a semantic or simple input struct: " .. Kind)
                local LocalName = "PrismCompatInput" .. (#Args+1)
                Declarations[#Declarations+1] = Kind .. " " .. LocalName .. ";"
                local Count = 0
                for Field in (Fields .. ";"):gmatch("(.-);") do
                    if Field:match("%S") then
                        local FType,FName,FSemantic = Field:match("^%s*([%w_]+)%s+([%w_]+)%s*:%s*([%w_]+)%s*$")
                        assert(FType,"Unsupported HLSL input struct field: " .. Field)
                        Count = Count+1
                        Declarations[#Declarations+1] = LocalName .. "." .. FName .. " = " .. SemanticValue(FType,FSemantic) .. ";"
                    end
                end
                assert(Count > 0,"Empty HLSL input struct")
                Args[#Args+1] = LocalName
            end
        end
    end
    local Signature = "float4 PrismNativeEntry(" .. Parameters:gsub("%s*:%s*[%w_]+","") .. ")"
    Source = Source:sub(1,Start-1) .. Signature .. Source:sub(Finish+1)
    return Source,"PrismNativeEntry(" .. table.concat(Args,",") .. ")",false,Helpers,table.concat(Declarations,"\n    ")
end

-- Isolate each material's functions and macros.

local function BuildLayer(Source,Target,Language)
    local MatrixFallback = false
    if Language == "hlsl" then
        Source = Source:gsub("^\239\187\191",""):gsub("/%*.-%*/",Blank):gsub("//[^\r\n]*",Blank)
        Source,MatrixFallback = NativePreprocess(Source)
    else
        Source = Preprocess(Source)
    end

    local Coordinates
    if Target == "avatar" then
        Coordinates = "PrismAvatarCoordinates(uv,PRISM_PATTERN_SCALE)"
    else
        Coordinates = "PrismScreenCoordinates(uv)"
    end

    local Body,Prototypes,Functions,Call,OutParameter,Declarations
    if Language == "hlsl" then
        Body,Call,OutParameter,Prototypes,Declarations = BuildNative(Source,Coordinates,MatrixFallback)
        Functions = ""
    else
        assert(Source:match("void%s+mainImage%s*%("), "Missing mainImage()")
        Body,Prototypes,Functions = BuildBuffers(Source)
        Body = Convert(Body)
        if Target == "avatar" and (Body:find("%f[%w_]PrismScene%s*%(")
            or Body:find("%f[%w_]PrismTexelFetch%s*%(")) then
            -- A scene texture is in screen space, not in avatar-local space.
            Coordinates = "PrismScreenCoordinates(uv)"
        end
        Call = "mainImage(color," .. Coordinates .. ")"
        OutParameter = true
    end

    local Derivatives = false
    for _,Token in ipairs({"dFdx","dFdy","fwidth","ddx","ddy","ddx_coarse","ddy_coarse","ddx_fine","ddy_fine","Sample","SampleBias","SampleGrad","CalculateLevelOfDetail","CalculateLevelOfDetailUnclamped"}) do
        if Source:find("%f[%w_]" .. Token .. "%f[^%w_]") or (Language == "hlsl" and Body:find("%f[%w_]" .. Token .. "%f[^%w_]")) then
            Derivatives = true
            break
        end
    end

    local Cleanup = {}
    local Seen = {}

    for Line in Body:gmatch("[^\r\n]+") do
        local Macro = Line:match(
            "^%s*#%s*define%s+([%a_][%w_]*)"
        )

        if Macro and not Seen[Macro] then
            assert(
                not Macro:match("^Prism")
                and not Macro:match("^PRISM_HAS_")
                and Macro ~= "PRISM_DYNAMIC",
                "Reserved macro: " .. Macro
            )

            Seen[Macro] = true

            Cleanup[#Cleanup+1] =
                "#undef " .. Macro
        end
    end

    local Invocation = OutParameter and (Call .. ";") or ("color = " .. Call .. ";")

    local Block = table.concat({
        "namespace " .. Namespaces[Target] .. "\n{",

        Prototypes,
        Body,
        Functions,

        [[
#ifndef PRISM_PATTERN_SCALE
#define PRISM_PATTERN_SCALE 1.0
#endif
]],

        string.format([[
float4 Shade(float2 uv)
{
    float4 color = float4(0,0,0,1);

    %s%s

    return color;
}
]],Declarations and Declarations ~= "" and (Declarations .. "\n    ") or "",Invocation),

        "}",
        table.concat(Cleanup,"\n"),
        "#undef PRISM_PATTERN_SCALE"
    },"\n")

    return {
        Block = Block,
        Derivatives = Derivatives
    }
end

local function BuildProgram(Layers,Metadata)
    local Defines = {}
    local Blocks = {}

    for _, Target in ipairs({"avatar","scene"}) do
        local Layer = Layers[Target]

        if Layer then
            local Upper = Target:upper()

            Defines[#Defines+1] =
                "#define PRISM_HAS_" .. Upper .. " 1"

            if Layer.Derivatives then
                Defines[#Defines+1] =
                    "#define PRISM_" .. Upper
                    .. "_DERIVATIVES 1"
            end

            Blocks[#Blocks+1] = table.concat({
                "// PRISM_LAYER_BEGIN " .. Target,
                Layer.Block,
                "// PRISM_LAYER_END " .. Target
            },"\n")
        end
    end

    if #Blocks == 0 then
        return nil
    end

    return table.concat({
        Metadata or "// PRISM_TARGET composite",
        table.concat(Defines,"\n"),
        Header,
        Compatibility,
        table.concat(Blocks,"\n"),
        Compositor
    },"\n")
end

local function ExtractLayer(Pixel,Target)
    local Begin = "// PRISM_LAYER_BEGIN " .. Target .. "\n"
    local Finish = "\n// PRISM_LAYER_END " .. Target

    local _,A = Pixel:find(Begin,1,true)

    assert(
        A,
        "Shader needs translation with Prism v0.8.2"
    )

    local B = Pixel:find(Finish,A+1,true)

    assert(B,"Missing layer boundary")

    return {
        Block = Pixel:sub(A+1,B-1),

        Derivatives = Pixel:find(
            "#define PRISM_" .. Target:upper()
                .. "_DERIVATIVES 1",
            1,true
        ) ~= nil
    }
end

-- Combine independently translated shaders.

function Translator.Compose(Inputs)
    local Layers = {}

    if Inputs.scene then
        Layers.scene =
            ExtractLayer(Inputs.scene,"scene")
    else
        if Inputs.avatar then
            Layers.avatar =
                ExtractLayer(Inputs.avatar,"avatar")
        end

    end

    return BuildProgram(Layers)
end

function Translator.GetLanguage(Source)
    return ReadLanguage(Source)
end

function Translator.GetTarget(Source)
    return ReadMetadata(Source)
end

function Translator.Translate(Source, OverrideTarget)
    assert(type(Source) == "string","Expected GLSL or HLSL source")
    assert(
        #Source > 0 and #Source <= 1048576,
        "Invalid shader size"
    )

    local Target = ReadMetadata(Source)
    if OverrideTarget then
        assert(Target == "avatar" and OverrideTarget == "avatar",
            "Only material shaders can be retargeted")
        Target = OverrideTarget
    end
    local Language = ReadLanguage(Source)
    local Key = Target .. "\0" .. Language .. "\0" .. Source
    if Cache[Key] then return Cache[Key] end

    local Metadata = "// PRISM_TARGET " .. Target

    local Pixel = BuildProgram({
        [Target] = BuildLayer(Source,Target,Language)
    },Metadata)

    if #CacheOrder >= CacheLimit then
        local Old = table.remove(CacheOrder,1)
        Cache[Old] = nil
    end

    CacheOrder[#CacheOrder+1] = Key
    Cache[Key] = Pixel

    return Pixel
end

function Translator.ClearCache()
    table.clear(Cache)
    table.clear(CacheOrder)
end

function Translator.GetStats()
    return {
        Version = Translator.Version,
        CachedShaders = #CacheOrder,
        CacheLimit = CacheLimit,

        FullResolution = true,
        NativeHLSL = true,
        HLSLCompatibility = true
    }
end

return Translator
