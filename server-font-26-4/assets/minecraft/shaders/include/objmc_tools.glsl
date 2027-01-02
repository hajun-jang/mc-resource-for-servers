// objmc - ported to Minecraft 26.4 (RenderPearl Vulkan/OpenGL)
// Original: https://github.com/Godlander/objmc

#ifndef OBJMC_TOOLS_GLSL
#define OBJMC_TOOLS_GLSL

#define OBJMC_PI 3.1415926535897932

ivec4 objmc_getmeta(ivec2 topleft, int offset) {
    return ivec4(round(texelFetch(Sampler0, topleft + ivec2(offset, 0), 0) * 255.0));
}

vec3 objmc_getpos(ivec2 topleft, int w, int h, int index) {
    int i = index * 3;
    vec4 x = texelFetch(Sampler0, topleft + ivec2((i    ) % w, h + ((i    ) / w)), 0);
    vec4 y = texelFetch(Sampler0, topleft + ivec2((i + 1) % w, h + ((i + 1) / w)), 0);
    vec4 z = texelFetch(Sampler0, topleft + ivec2((i + 2) % w, h + ((i + 2) / w)), 0);
    return vec3(
        (x.r * 256.0) + x.g + (x.b / 256.0),
        (y.r * 256.0) + y.g + (y.b / 256.0),
        (z.r * 256.0) + z.g + (z.b / 256.0)
    ) * (255.0 / 256.0) - vec3(128.0);
}

vec2 objmc_getuv(ivec2 topleft, int w, int h, int index) {
    int i = index * 2;
    vec4 x = texelFetch(Sampler0, topleft + ivec2((i    ) % w, h + ((i    ) / w)), 0);
    vec4 y = texelFetch(Sampler0, topleft + ivec2((i + 1) % w, h + ((i + 1) / w)), 0);
    return vec2(
        ((x.g * 65280.0) + (x.b * 255.0)) / 65535.0,
        ((y.g * 65280.0) + (y.b * 255.0)) / 65535.0
    );
}

ivec2 objmc_getvert(ivec2 topleft, int w, int h, int index, bool compressionEnabled) {
    if (!compressionEnabled) {
        int i = index * 2;
        ivec4 a = ivec4(round(texelFetch(Sampler0, topleft + ivec2((i    ) % w, h + ((i    ) / w)), 0) * 255.0));
        ivec4 b = ivec4(round(texelFetch(Sampler0, topleft + ivec2((i + 1) % w, h + ((i + 1) / w)), 0) * 255.0));
        return ivec2(
            (a.r * 65536) + (a.g * 256) + a.b,
            (b.r * 65536) + (b.g * 256) + b.b
        );
    } else {
        ivec4 a = ivec4(round(texelFetch(Sampler0, topleft + ivec2(index % w, h + (index / w)), 0) * 255.0));
        return ivec2(
            (a.r * 65536) + (a.g * 256) + a.b,
            a.a - 1
        );
    }
}

bool objmc_getb(int i, int b) {
    return bool((i >> b) & 1);
}

int objmc_getb(int i, int b, int s) {
    return (i >> b) & ((1 << s) - 1);
}

// 3D rotation matrix from Barf Creations
mat3 objmc_rotate(vec3 angles) {
    float sx = sin(angles.x);
    float cx = cos(angles.x);
    float sy = sin(-angles.y);
    float cy = cos(-angles.y);
    float sz = sin(-angles.z);
    float cz = cos(-angles.z);
    return mat3(
        -sx * sy * sz + cy * cz, -cx * sz, -sx * cy * sz - sy * cz,
         sx * sy * cz + cy * sz,  cx * cz, -sy * sz + sx * cy * cz,
         cx * sy,                -sx,       cx * cy
    );
}

// GUI item model detection (orthographic projection has ProjMat[2][3] == 0.0)
bool objmc_isgui(mat4 projMat) {
    return projMat[2][3] == 0.0;
}

// In Minecraft 26.4, hudProjection (first-person hand) uses the same zNear (0.05)
// and zFar (depthFar) as the world camera with reversed-Z, so ProjMat[3][2] cannot
// distinguish hand from world without false-positiving on world items.
// First-person hand models still orient naturally via Normal autorotation.
bool objmc_ishand(mat4 projMat) {
    return false;
}

// Hue to RGB
vec3 objmc_hrgb(float h) {
    vec3 K = vec3(1.0, 2.0 / 3.0, 1.0 / 3.0);
    vec3 p = abs(fract(K.xyz + h) * 6.0 - 3.0);
    return clamp(p - K.xxx, 0.0, 1.0);
}

// 4-point bezier formula from Dominexis
vec3 objmc_bezb(vec3 a, vec3 b, vec3 c, vec3 d, float t) {
    float t2 = t * t;
    float t3 = t2 * t;
    return (d - 3.0 * c + 3.0 * b - a) * t3 + (3.0 * c - 6.0 * b + 3.0 * a) * t2 + (3.0 * b - 3.0 * a) * t + a;
}

vec3 objmc_bezier(vec3 a, vec3 b, vec3 c, vec3 d, float t) {
    return objmc_bezb(b, b + (c - a) / 6.0, c - (d - b) / 6.0, c, t);
}

#endif
