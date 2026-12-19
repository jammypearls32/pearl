// PRISM_TARGET avatar

float4 main(float4 pos : SV_POSITION, float2 uv : TEXCOORD0) : SV_TARGET
{
    float2 p = uv * 2.0 - 1.0;

    float3 baseColor = float3(0.84, 0.90, 1.0);

    float light = saturate(0.55 + (-p.y * 0.9) + (-p.x * 0.18));

    float band1 = step(0.25, light);
    float band2 = step(0.55, light);
    float band3 = step(0.82, light);

    float shade = 0.28 * band1 + 0.30 * band2 + 0.22 * band3;

    float3 color = baseColor * (0.45 + shade);

    float spec = pow(saturate(1.0 - length(p - float2(-0.16, -0.22)) * 2.8), 18.0);
    color += spec * 0.22;

    float edge = length(p);
    float outline = smoothstep(0.82, 1.0, edge);
    color = lerp(color, color * 0.65, outline);

    return float4(saturate(color), 1.0);
}
