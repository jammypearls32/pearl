// Prism - Ferrofluid
// @prism target avatar

#define SPEED 0.24
#define SCALE 12.0
#define SPIKE_STRENGTH 2.5
#define SHININESS 70.0
#define METALLIC 1.8

vec3 ferroSurface(vec2 p,float t)
{
    float a = p.x+sin(p.y*0.8+t);
    float b = p.y+cos(p.x*0.8-t);

    float wave = cos(a)*cos(b);

    float base = 0.5+0.5*wave;

    float height = pow(base,6.0);

    float ax = 1.0;
    float ay = cos(p.y*0.8+t)*0.8;

    float bx = -sin(p.x*0.8-t)*0.8;
    float by = 1.0;

    float dx = -sin(a)*cos(b)*ax
        -cos(a)*sin(b)*bx;

    float dy = -sin(a)*cos(b)*ay
        -cos(a)*sin(b)*by;

    float gradient = 3.0*pow(base,5.0);

    return vec3(
        height,
        dx*gradient,
        dy*gradient
    );
}

void mainImage(out vec4 fragColor,in vec2 fragCoord)
{
    vec2 p = (fragCoord-iResolution.xy*0.5)
        /iResolution.y*SCALE;

    float t = iTime*SPEED;

    vec3 surface = ferroSurface(p,t);

    vec3 normal = normalize(vec3(
        -surface.y*SPIKE_STRENGTH,
        -surface.z*SPIKE_STRENGTH,
        1.0
    ));

    vec3 view = vec3(0.0,0.0,1.0);

    vec3 light = normalize(
        vec3(-0.7,0.8,1.0)
    );

    vec3 halfVector = normalize(light+view);

    float specular = pow(
        max(dot(normal,halfVector),0.0),
        SHININESS
    );

    vec3 reflected = reflect(-view,normal);

    float stripe = pow(
        0.5+0.5*cos(
            reflected.x*12.0+reflected.y*3.0
        ),
        12.0
    );

    float fresnel = pow(
        1.0-max(dot(normal,view),0.0),
        3.0
    );

    vec3 color = vec3(0.008,0.01,0.015);

    color += vec3(0.65,0.75,0.95)
        *stripe*METALLIC*0.45;

    color += specular*1.4;

    color += fresnel*0.16;

    fragColor = vec4(clamp(color,0.0,1.0),1.0);
}
