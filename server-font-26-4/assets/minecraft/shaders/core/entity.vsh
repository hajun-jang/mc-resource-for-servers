#version 330
#extension GL_ARB_separate_shader_objects : require

#if defined(PER_FACE_LIGHTING) || !defined(NO_CARDINAL_LIGHTING)
#include <minecraft:light.glsl>
#endif
#include <minecraft:fog.glsl>
#include <minecraft:globals.glsl>
#include <minecraft:dynamictransforms.glsl>
#include <minecraft:projection.glsl>
#include <minecraft:sample_lightmap.glsl>

layout(location = 0) in vec3 Position;
layout(location = 1) in vec4 Color;
layout(location = 2) in vec2 UV0;
layout(location = 3) in ivec2 UV1;
layout(location = 4) in ivec2 UV2;
layout(location = 5) in vec3 Normal;

uniform sampler2D Sampler0;

#if !defined(NO_OVERLAY) && !defined(OIT_ALPHA_ONLY)
uniform sampler2D Sampler1;
#endif

#if !defined(EMISSIVE) && !defined(OIT_ALPHA_ONLY)
uniform sampler2D Sampler2;
#endif

layout(location = 0) out float sphericalVertexDistance;
layout(location = 1) out float cylindricalVertexDistance;

#ifdef PER_FACE_LIGHTING
layout(location = 2) out vec4 vertexPerFaceColorBack;
layout(location = 3) out vec4 vertexPerFaceColorFront;
#else
layout(location = 2) out vec4 vertexColor;
#endif

#ifndef EMISSIVE
layout(location = 4) out vec4 lightMapColor;
#endif

#ifndef NO_OVERLAY
layout(location = 5) out vec4 overlayColor;
#endif

layout(location = 6) out vec2 texCoord0;
#ifdef GLINT
layout(location = 7) out vec2 texCoordGlint;
#endif

layout(location = 8) out vec4 texProj0;
layout(location = 9) out vec3 texCoord2AndTrans;
layout(location = 10) out vec3 objPos;
layout(location = 11) flat out ivec3 objmcFlags;
#ifndef OIT_ALPHA_ONLY
layout(location = 12) out vec4 objmcTint;
#endif

#include <minecraft:objmc_tools.glsl>

void main() {
    vec3 objmcPos = Position;
    vec2 objmcTexCoord0 = UV0;
    vec2 objmcTexCoord2 = UV0;
    float objmcTransition = 0.0;
    int objmcIsCustom = 0;
    int objmcIsGUI = 0;
    int objmcNoShadow = 0;
    vec4 objmcColorTint = vec4(1.0);

    #define OBJMC_ENTITY
    #include <minecraft:objmc_main.glsl>
    #undef OBJMC_ENTITY

    gl_Position = ProjMat * ModelViewMat * vec4(objmcPos, 1.0);

    sphericalVertexDistance = fog_spherical_distance(objmcPos);
    cylindricalVertexDistance = fog_cylindrical_distance(objmcPos);

#ifdef PER_FACE_LIGHTING
    vec2 light = minecraft_compute_light(Light0_Direction, Light1_Direction, Normal);
    vertexPerFaceColorBack = minecraft_mix_light_separate(-light, Color);
    vertexPerFaceColorFront = minecraft_mix_light_separate(light, Color);
#elif defined(NO_CARDINAL_LIGHTING)
    vertexColor = Color;
#else
    vertexColor = minecraft_mix_light(Light0_Direction, Light1_Direction, Normal, Color);
#endif

#if !defined(EMISSIVE) && !defined(OIT_ALPHA_ONLY)
    lightMapColor = sample_lightmap(Sampler2, UV2);
#endif

#if !defined(NO_OVERLAY) && !defined(OIT_ALPHA_ONLY)
    overlayColor = texelFetch(Sampler1, UV1, 0);
#endif

#ifndef OIT_ALPHA_ONLY
    objmcTint = objmcColorTint;
#endif

    texCoord0 = objmcTexCoord0;

#ifdef APPLY_TEXTURE_MATRIX
    if (objmcIsCustom == 0) {
        texCoord0 = (TextureMat * vec4(UV0, 0.0, 1.0)).xy;
    }
#endif

    texCoord2AndTrans = vec3(objmcTexCoord2, objmcTransition);
    objPos = objmcPos;
    objmcFlags = ivec3(objmcIsCustom, objmcIsGUI, objmcNoShadow);

#ifdef GLINT
    texCoordGlint = (TextureMat * vec4(texCoord0, 0.0, 1.0)).xy;
#endif

    texProj0 = projection_from_position(gl_Position);
}
