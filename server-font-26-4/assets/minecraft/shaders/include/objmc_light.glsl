// objmc - ported to Minecraft 26.4 (RenderPearl Vulkan/OpenGL)
// Original: https://github.com/Godlander/objmc

#ifndef OBJMC_LIGHT_GLSL
#define OBJMC_LIGHT_GLSL

vec3 objmc_face_normal(vec3 pos) {
    vec3 n = cross(dFdx(pos), dFdy(pos));
    float len = length(n);
    return len > 0.000001 ? n / len : vec3(0.0, 1.0, 0.0);
}

vec4 objmc_sample_custom(sampler2D samplerTex, vec2 uv0, vec2 uv2, float transition) {
    ivec2 texSize = textureSize(samplerTex, 0);
    vec4 c0 = texelFetch(samplerTex, clamp(ivec2(uv0 * vec2(texSize)), ivec2(0), texSize - ivec2(1)), 0);
    if (transition > 0.0) {
        vec4 c1 = texelFetch(samplerTex, clamp(ivec2(uv2 * vec2(texSize)), ivec2(0), texSize - ivec2(1)), 0);
        return mix(c0, c1, transition);
    }
    return c0;
}

float objmc_block_brightness(vec3 normal) {
    float vertical = sign(normal.y) * 0.3 + 0.7;
    float horizontal = abs(normal.z) * 0.25 + 0.5;
    return mix(horizontal, vertical, abs(normal.y));
}

#endif
