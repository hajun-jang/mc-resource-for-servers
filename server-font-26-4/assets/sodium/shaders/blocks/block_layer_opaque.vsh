#version 330
#extension GL_ARB_separate_shader_objects : require

#include <sodium:globals.glsl>
#include <sodium:fog.glsl>
#include <sodium:chunk_vertex.glsl>

layout(location = 0) out vec4 v_Color;
layout(location = 1) out vec2 v_TexCoord;

#ifdef USE_FOG
layout(location = 2) out vec2 v_FragDistance;
layout(location = 3) out float fadeFactor;
#endif

layout(location = 4) out vec3 v_TexCoord2AndTrans;
layout(location = 5) out vec3 v_ObjPos;
layout(location = 6) flat out ivec3 v_ObjmcFlags;
#ifndef OIT_ALPHA_ONLY
layout(location = 7) out vec4 v_LightMapColor;
#endif

uniform sampler2D u_BlockTex;
uniform isamplerBuffer u_SectionTimeInfo;

#ifdef VULKAN
layout(push_constant) uniform PC {
    vec3 u_RegionOffset;
    int u_CurrentTime;
    uint u_RegionID;
};
#else
uniform vec3 u_RegionOffset;
uniform int u_CurrentTime;
uniform uint u_RegionID;
#endif

#ifndef OIT_ALPHA_ONLY
uniform sampler2D u_LightTex; // The light map texture sampler
#endif

// Reuse shared objmc_tools.glsl against Sodium's u_BlockTex sampler
#define Sampler0 u_BlockTex
#include <minecraft:objmc_tools.glsl>
#undef Sampler0

uvec3 _get_relative_chunk_coord(uint pos) {
    // Packing scheme is defined by LocalSectionIndex
    return uvec3(pos) >> uvec3(5u, 0u, 2u) & uvec3(7u, 3u, 7u);
}

vec3 _get_draw_translation(uint pos) {
    return _get_relative_chunk_coord(pos) * vec3(16.0);
}

void main() {
    _vert_init();

    // Transform the chunk-local vertex position into world model space
    vec3 translation = u_RegionOffset + _get_draw_translation(_draw_id);
    vec3 position = _vert_position + translation;

    vec2 baseUv = (_vert_tex_diffuse_coord_bias * u_TexCoordShrink) + _vert_tex_diffuse_coord;
    vec2 outUv0 = baseUv;
    vec2 outUv2 = baseUv;
    float outTransition = 0.0;
    int isCustom = 0;
    int noshadow = 0;

    // objmc decoding for Sodium 0.9.2+mc26.4
    {
        int corner = gl_VertexIndex % 4;
        ivec2 atlasSize = textureSize(u_BlockTex, 0);
        vec2 onepixel = 1.0 / vec2(atlasSize);
        ivec2 uv = clamp(ivec2(baseUv * vec2(atlasSize)), ivec2(0), atlasSize - ivec2(1));

        ivec4 t0 = ivec4(round(texelFetch(u_BlockTex, uv, 0) * 255.0));
        ivec2 uvoffset = ivec2(t0.r * 256 + t0.g, t0.b * 256 + t0.a);
        ivec2 topleft = uv - uvoffset;

        if (topleft.x >= 0 && topleft.y >= 0 && topleft.x + 7 < atlasSize.x && topleft.y < atlasSize.y) {
            ivec4 marker = ivec4(round(texelFetch(u_BlockTex, topleft, 0) * 255.0));
            if (marker == ivec4(12, 34, 56, 78) || marker == ivec4(12, 34, 56, 79)) {
                bool compression = (marker.a == 79);
                isCustom = 1;

                ivec4 t[7];
                for (int i = 1; i < 7; i++) {
                    t[i] = objmc_getmeta(topleft, i);
                }

                ivec2 size = ivec2(t[1].r * 256 + t[1].g, t[1].b * 256 + t[1].a);
                int nvertices = t[2].r * 16777216 + t[2].g * 65536 + t[2].b * 256 + t[2].a;
                int nframes = max(t[3].r * 65536 + t[3].g * 256 + t[3].b, 1);
                int ntextures = max(t[3].a, 1);
                float duration = max(float(t[4].r * 65536 + t[4].g * 256 + t[4].b), 1.0);
                bool autoplay = objmc_getb(t[4].a, 6);
                ivec2 easing = ivec2(objmc_getb(t[4].a, 4, 2), objmc_getb(t[4].a, 2, 2));
                int vph = t[5].r * 256 + t[5].g;
                int vth = t[5].b * 256 + t[5].a;
                noshadow = objmc_getb(t[6].r, 7, 1);
                bool visibleWorld = objmc_getb(t[6].r, 4);

                if (!visibleWorld) {
                    position = vec3(0.0);
                    outUv0 = vec2(0.0);
                    outUv2 = vec2(0.0);
                } else {
                    // u_CurrentTime is in milliseconds -> 0.02 ticks/ms (20 TPS), wrapped to 24000 ticks
                    float time = autoplay ? float(uint(u_CurrentTime) % 1200000u) * 0.02 : 0.0;
                    int frame = int(time * float(nframes) / duration) % nframes;

                    int id = (((uvoffset.y - 1) * size.x) + uvoffset.x) * 4 + corner;
                    id += frame * nvertices;

                    int headerheight = 1 + int(ceil(float(nvertices) * 0.25 / float(size.x)));
                    int height = headerheight + (size.y * ntextures);

                    ivec2 index = objmc_getvert(topleft, size.x, height + vph + vth, id, compression);
                    vec3 posoffset = objmc_getpos(topleft, size.x, height, index.x);

                    if (nframes > 1) {
                        int nids = nframes * nvertices;
                        id = (id + nvertices) % nids;
                        index = objmc_getvert(topleft, size.x, height + vph + vth, id, compression);
                        vec3 posoffset2 = objmc_getpos(topleft, size.x, height, index.x);

                        float animT = fract(time * float(nframes) / duration);
                        switch (easing.x) {
                            case 1:
                                posoffset = mix(posoffset, posoffset2, animT);
                                break;
                            case 2:
                                animT = animT < 0.5
                                    ? 4.0 * animT * animT * animT
                                    : 1.0 - pow(-2.0 * animT + 2.0, 3.0) * 0.5;
                                posoffset = mix(posoffset, posoffset2, animT);
                                break;
                            case 3:
                                id = (id + nvertices) % nids;
                                index = objmc_getvert(topleft, size.x, height + vph + vth, id, compression);
                                vec3 posoffset3 = objmc_getpos(topleft, size.x, height, index.x);
                                id = (id + nvertices) % nids;
                                index = objmc_getvert(topleft, size.x, height + vph + vth, id, compression);
                                vec3 posoffset4 = objmc_getpos(topleft, size.x, height, index.x);
                                posoffset = objmc_bezier(posoffset, posoffset2, posoffset3, posoffset4, animT);
                                break;
                        }
                    }

                    vec2 modelUv = objmc_getuv(topleft, size.x, height + vph, index.y);
                    position += posoffset;

                    int texFrame = int(time * float(ntextures) / duration) % ntextures;
                    int texFrame2 = (texFrame + 1) % ntextures;
                    outTransition = (ntextures > 1 && easing.y == 1)
                        ? fract(time * float(ntextures) / duration)
                        : 0.0;
                    vec2 cornerEps = vec2(onepixel.x * 0.0001 * float(corner), onepixel.y * 0.0001 * float((corner + 1) % 4));
                    outUv0 = (vec2(topleft.x, topleft.y + headerheight + texFrame * size.y) + modelUv * vec2(size)) / vec2(atlasSize) + cornerEps;
                    outUv2 = (vec2(topleft.x, topleft.y + headerheight + texFrame2 * size.y) + modelUv * vec2(size)) / vec2(atlasSize) + cornerEps;
                }
            }
        }
    }

#ifdef USE_FOG
    v_FragDistance = getFragDistance(position);

    int chunkId = int(_draw_id);
    int chunkFade = texelFetch(u_SectionTimeInfo, int((u_RegionID * 256u) + uint(chunkId))).r;
    int fadeTime = u_CurrentTime - chunkFade;
    float fade = clamp(float(fadeTime) * u_FadePeriodInv, 0.0, 1.0);
    fadeFactor = (chunkFade < 0) ? 1.0 : fade;
#endif

    // Transform the vertex position into model-view-projection space
    gl_Position = u_ProjectionMatrix * u_ModelViewMatrix * vec4(position, 1.0);

    // Add the light color to the vertex color, and pass the texture coordinates to the fragment shader
#ifndef OIT_ALPHA_ONLY
    v_LightMapColor = texture(u_LightTex, _vert_tex_light_coord);
    v_Color = _vert_color * v_LightMapColor;
#else
    v_Color = _vert_color;
#endif

    v_TexCoord = outUv0;
    v_TexCoord2AndTrans = vec3(outUv2, outTransition);
    v_ObjPos = position;
    v_ObjmcFlags = ivec3(isCustom, 0, noshadow);
}
