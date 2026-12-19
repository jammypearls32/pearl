// Prism - White Core / Purple Outline
// @prism target avatar

#define PRISM_PATTERN_SCALE 1.0

#define EDGE_WIDTH 2.0
#define GLOW_WIDTH 7.0
#define GLOW_POWER 1.65
#define GLOW_INTENSITY 2.0

#define INTERIOR_BRIGHTNESS 0.0
#define PULSE_SPEED 1.4
#define PULSE_STRENGTH 0.18

#define CORE_COLOR vec3(1.0, 1.0, 1.0)
#define EDGE_COLOR vec3(0.62, 0.20, 1.0)
#define GLOW_COLOR vec3(0.36, 0.00, 0.75)

float sampleMask(vec2 p)
{
    vec3 c = texture(
        iChannel0,
        p / iResolution.xy
    ).rgb;

    float low = min(c.r, c.b);
    float high = max(c.r, c.b);

    float purity =
        (low - c.g) / max(high, 0.0001);

    float balance =
        low / max(high, 0.0001);

    return smoothstep(0.08, 0.65, low - c.g)
        * smoothstep(0.12, 0.55, purity)
        * smoothstep(0.45, 0.8, balance);
}

float edgeRing(vec2 p, float radius)
{
    float result = 0.0;

    result += sampleMask(
        p + vec2(radius, 0.0)
    );

    result += sampleMask(
        p - vec2(radius, 0.0)
    );

    result += sampleMask(
        p + vec2(0.0, radius)
    );

    result += sampleMask(
        p - vec2(0.0, radius)
    );

    float diagonal = radius * 0.70710678;

    result += sampleMask(
        p + vec2(diagonal, diagonal)
    );

    result += sampleMask(
        p + vec2(-diagonal, diagonal)
    );

    result += sampleMask(
        p + vec2(diagonal, -diagonal)
    );

    result += sampleMask(
        p - vec2(diagonal, diagonal)
    );

    return clamp(
        1.0 - result * 0.125,
        0.0,
        1.0
    );
}

void mainImage(
    out vec4 fragColor,
    in vec2 fragCoord
)
{
    float edge = edgeRing(
        fragCoord,
        EDGE_WIDTH
    );

    float glow = edgeRing(
        fragCoord,
        GLOW_WIDTH
    );

    float fresnel = pow(
        clamp(glow * 1.8, 0.0, 1.0),
        GLOW_POWER
    );

    float core = smoothstep(
        0.04, 0.55, edge
    );

    float pulse =
        1.0 + sin(
            iTime * PULSE_SPEED
        ) * PULSE_STRENGTH;

    vec3 color = vec3(0.0);

    // white inside
    color += CORE_COLOR
        * core
        * 1.7;

    // purple edge
    color += EDGE_COLOR
        * pow(glow, 0.8)
        * 1.2
        * pulse;

    // softer outer purple glow
    color += GLOW_COLOR
        * fresnel
        * GLOW_INTENSITY
        * pulse;

    color = 1.0 - exp(
        -color * 1.35
    );

    fragColor = vec4(
        clamp(color, 0.0, 1.0),
        1.0
    );
}
