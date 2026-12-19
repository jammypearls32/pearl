// Prism Liquid Mercury
// @prism target avatar

#define SPEED 0.18
#define SCALE 6.5
#define FLOW 1.35

#define METALLIC 1.8
#define ROUGHNESS 0.12
#define CONTRAST 1.25
#define BRIGHTNESS 1.15

#define PRISM_SURFACE_LIGHTING 0.0

#define TAU 6.28318530718

vec3 liquidSurface(vec2 p,float t)
{
    float a = p.y*2.4+t*0.9;
    float b = p.x*1.8-t*0.7;

    float u = p.x*2.1+sin(a)*FLOW;
    float v = p.y*2.7+cos(b)*FLOW;

    float w = (p.x+p.y)*1.6
        +sin(u-v+t)*0.85;

    float h =
        sin(u)*0.48
        +cos(v)*0.36
        +sin(w)*0.16;

    float du_dx = 2.1;
    float du_dy = cos(a)*2.4*FLOW;

    float dv_dx = -sin(b)*1.8*FLOW;
    float dv_dy = 2.7;

    float dw_dx = 1.6
        +cos(u-v+t)*0.85
        *(du_dx-dv_dx);

    float dw_dy = 1.6
        +cos(u-v+t)*0.85
        *(du_dy-dv_dy);

    float dx =
        cos(u)*du_dx*0.48
        -sin(v)*dv_dx*0.36
        +cos(w)*dw_dx*0.16;

    float dy =
        cos(u)*du_dy*0.48
        -sin(v)*dv_dy*0.36
        +cos(w)*dw_dy*0.16;

    return vec3(h,dx,dy);
}

vec3 mercuryEnvironment(vec3 direction)
{
    float elevation = direction.y;

    float angle = atan(
        direction.z,
        direction.x
    );

    float upper = smoothstep(
        -0.25,
        0.85,
        elevation
    );

    vec3 dark = vec3(
        0.018,
        0.022,
        0.030
    );

    vec3 silver = vec3(
        0.72,
        0.76,
        0.82
    );

    vec3 environment = mix(
        dark,
        silver,
        upper
    );

    float softboxA = pow(
        max(
            cos(angle*2.0+0.65),
            0.0
        ),
        mix(64.0,8.0,ROUGHNESS)
    );

    float softboxB = pow(
        max(
            cos(angle*3.0-1.25),
            0.0
        ),
        mix(120.0,16.0,ROUGHNESS)
    );

    float horizontal = exp(
        -abs(elevation-0.25)
        *mix(28.0,8.0,ROUGHNESS)
    );

    float darkBand = smoothstep(
        0.05,
        0.30,
        abs(elevation+0.18)
    );

    environment *= mix(
        0.18,
        1.0,
        darkBand
    );

    environment += softboxA
        *vec3(1.0,0.98,0.94)
        *1.8;

    environment += softboxB
        *vec3(0.78,0.88,1.0)
        *0.85;

    environment += horizontal
        *vec3(0.86,0.91,1.0)
        *0.7;

    return environment;
}

void mainImage(
    out vec4 fragColor,
    in vec2 fragCoord
)
{
    vec2 uv = (
        fragCoord-iResolution.xy*0.5
    )/max(iResolution.y,1.0);

    float t = iTime*SPEED;

    vec2 p = uv*SCALE;

    vec3 surface = liquidSurface(p,t);

    float height = surface.x;

    vec3 normal = normalize(
        vec3(
            -surface.y*0.85,
            -surface.z*0.85,
            1.0
        )
    );

    vec3 view = vec3(
        0.0,
        0.0,
        1.0
    );

    vec3 reflection = reflect(
        -view,
        normal
    );

    vec3 environment =
        mercuryEnvironment(reflection);

    float NoV = max(
        dot(normal,view),
        0.0
    );

    float fresnel = pow(
        1.0-NoV,
        5.0
    );

    vec3 F0 = vec3(
        0.91,
        0.92,
        0.94
    );

    vec3 reflectance = F0
        +(vec3(1.0)-F0)*fresnel;

    vec3 light = normalize(
        vec3(
            -0.45,
            0.65,
            1.2
        )
    );

    vec3 halfVector = normalize(
        light+view
    );

    float specular = pow(
        max(
            dot(normal,halfVector),
            0.0
        ),
        mix(180.0,12.0,ROUGHNESS)
    );

    float sharp = pow(
        max(
            dot(normal,halfVector),
            0.0
        ),
        mix(420.0,48.0,ROUGHNESS)
    );

    vec3 color =
        environment
        *reflectance
        *METALLIC;

    color += vec3(
        0.95,
        0.97,
        1.0
    )*specular*0.65;

    color += sharp*0.9;

    float cavity = smoothstep(
        -0.85,
        0.25,
        height
    );

    color *= mix(
        0.70,
        1.0,
        cavity
    );

    color *= BRIGHTNESS;

    color = 1.0-exp(
        -max(color,vec3(0.0))
        *CONTRAST
    );

    color = pow(
        clamp(color,0.0,1.0),
        vec3(0.85)
    );

    fragColor = vec4(color,1.0);
}
