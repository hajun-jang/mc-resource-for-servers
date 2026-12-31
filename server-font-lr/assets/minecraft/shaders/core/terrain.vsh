#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:fog.glsl>
#include <minecraft:globals.glsl>
#include <minecraft:projection.glsl>
#include <minecraft:sample_lightmap.glsl>
#include <minecraft:terrainglobals.glsl>
#ifndef MULTIDRAW_TERRAIN
    #include <minecraft:chunksection.glsl>
#endif

layout(location = 0) in vec3 Position;
layout(location = 1) in vec4 Color;
layout(location = 2) in vec2 UV0;
layout(location = 3) in ivec2 UV2;
#ifdef MULTIDRAW_TERRAIN
layout(location = 4) in ivec3 ChunkPosition;
layout(location = 5) in float ChunkVisibility;
#endif

uniform sampler2D Sampler0;
#ifndef OIT_ALPHA_ONLY
uniform sampler2D Sampler2;
#endif

layout(location = 0) out float sphericalVertexDistance;
layout(location = 1) out float cylindricalVertexDistance;
layout(location = 2) out vec4 vertexColor;
layout(location = 3) out vec2 texCoord0;
layout(location = 4) out float chunkVisibility;
layout(location = 5) out vec3 texCoord2AndTrans;
layout(location = 6) out vec3 objPos;
layout(location = 7) flat out ivec3 objmcFlags;
#ifndef OIT_ALPHA_ONLY
layout(location = 8) out vec4 lightMapColor;
#endif

#include <minecraft:objmc_tools.glsl>

void main() {
    vec3 objmcPos = Position + (ChunkPosition - CameraBlockPos) + CameraOffset;
    vec2 objmcTexCoord0 = UV0;
    vec2 objmcTexCoord2 = UV0;
    float objmcTransition = 0.0;
    int objmcIsCustom = 0;
    int objmcIsGUI = 0;
    int objmcNoShadow = 0;

    #define OBJMC_BLOCK
    #include <minecraft:objmc_main.glsl>
    #undef OBJMC_BLOCK

    gl_Position = ProjMat * ModelViewMat * vec4(objmcPos, 1.0);

    sphericalVertexDistance = fog_spherical_distance(objmcPos);
    cylindricalVertexDistance = fog_cylindrical_distance(objmcPos);
    #ifndef OIT_ALPHA_ONLY
    lightMapColor = sample_lightmap(Sampler2, UV2);
    vertexColor = Color * lightMapColor;
    #else
    vertexColor = Color;
    #endif
    texCoord0 = objmcTexCoord0;
    texCoord2AndTrans = vec3(objmcTexCoord2, objmcTransition);
    objPos = objmcPos;
    objmcFlags = ivec3(objmcIsCustom, objmcIsGUI, objmcNoShadow);

    const float chunkFullyVisibleRange = 16.0;
    float dist = length(objmcPos);
    chunkVisibility = mix(1.0, ChunkVisibility, clamp((dist - chunkFullyVisibleRange) / chunkFullyVisibleRange, 0.0, 1.0));
}
