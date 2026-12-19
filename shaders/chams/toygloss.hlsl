// PRISM_TARGET avatar

float4 main(float4 pos : SV_POSITION, float2 uv : TEXCOORD0) : SV_TARGET
{
    float2 p = uv * 2.0 - 1.0;

    float dist = length(p);
    float mask = saturate(1.0 - dist * 0.85);

    float3 baseColor = float3(0.96, 0.96, 0.98);
    float3 shadowColor = float3(0.78, 0.84, 0.94);

    float fakeLight = saturate(0.5 + (-p.y * 0.55) + (-p.x * 0.18));
    float3 color = lerp(shadowColor, baseColor, fakeLight);

    float highlight = pow(saturate(1.0 - length(p - float2(-0.22, -0.28)) * 2.2), 12.0);
    color += highlight * float3(0.45, 0.47, 0.50);

    float rim = pow(1.0 - mask, 1.8);
    color -= rim * 0.12;

    return float4(saturate(color), 1.0);
}
