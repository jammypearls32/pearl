// PRISM_TARGET avatar

float4 main(float4 pos : SV_POSITION, float2 uv : TEXCOORD0) : SV_TARGET
{
    float2 p = uv * 2.0 - 1.0;

    float dist = length(p);
    float body = saturate(1.0 - dist * 0.9);

    float3 darkTone = float3(0.34, 0.18, 0.52);
    float3 midTone  = float3(0.66, 0.44, 0.92);
    float3 lightTone = float3(0.86, 0.74, 1.0);

    float light = saturate(0.55 + (-p.y * 0.65) + (-p.x * 0.12));
    float3 color = lerp(darkTone, midTone, light);
    color = lerp(color, lightTone, pow(light, 2.0) * 0.4);

    float spec = pow(saturate(1.0 - length(p - float2(-0.18, -0.24)) * 2.4), 10.0);
    color += spec * float3(0.35, 0.28, 0.42);

    float bottomShade = saturate((p.y + 0.1) * 0.6 + 0.5);
    color *= lerp(0.85, 1.05, 1.0 - bottomShade);

    return float4(saturate(color), 1.0);
}
