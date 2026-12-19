// Prism - Aurora Borealis
// @prism target sky
// @prism skyboxfiles PrismSkyBake_Aurora

#define SPEED 0.18
#define INTENSITY 1.8
#define WAVE_SCALE 6.0
#define STAR_DENSITY 160.0

#define TAU 6.28318530718
#define PI 3.14159265359

#define GREEN vec3(0.015,0.95,0.42)
#define CYAN vec3(0.02,0.58,1.0)
#define VIOLET vec3(0.42,0.035,0.90)

float hash31(vec3 p)
{
    p = fract(p*0.3183099+0.1);
    p *= 17.0;

    return fract(
        p.x*p.y*p.z*(p.x+p.y+p.z)
    );
}

vec3 directionFromUV(vec2 uv)
{
    float a = (uv.x-0.5)*TAU;
    float b = (uv.y-0.5)*PI;

    return vec3(
        cos(b)*cos(a),
        sin(b),
        cos(b)*sin(a)
    );
}

float stars(vec3 d)
{
    vec3 p = d*STAR_DENSITY;

    float randomValue = hash31(floor(p));

    vec3 f = fract(p)-0.5;

    return step(0.96,randomValue)
        *exp(-dot(f,f)*120.0);
}

void mainImage(out vec4 fragColor,in vec2 fragCoord)
{
    vec2 uv = fragCoord/iResolution.xy;

    vec3 d = directionFromUV(uv);

    float t = iTime*SPEED;

    vec3 color = mix(
        vec3(0.018,0.035,0.065),
        vec3(0.002,0.005,0.018),
        smoothstep(0.0,0.8,d.y)
    );

    for(int i=0;i<4;i++)
    {
        float k = float(i);

        float wave =
            sin(d.x*WAVE_SCALE+t+k*1.7)*0.13
            +cos(d.z*8.0-t+k)*0.08;

        float center = 0.18+k*0.13+wave;

        float ribbon = exp(
            -abs(d.y-center)*18.0
        );

        float curtains =
            0.5+0.5*sin(
                d.x*70.0
                +sin(d.z*20.0+t)*3.0
                +k*2.0
            );

        vec3 tint = mix(
            GREEN,
            CYAN,
            k/3.0
        );

        tint = mix(
            tint,
            VIOLET,
            smoothstep(0.45,0.85,d.y)
        );

        color += tint
            *ribbon
            *(0.4+curtains*0.6)
            *INTENSITY*0.6;
    }

    color += vec3(0.8,0.9,1.0)*stars(d);

    color = 1.0-exp(-color*1.4);

    fragColor = vec4(color,1.0);
}
