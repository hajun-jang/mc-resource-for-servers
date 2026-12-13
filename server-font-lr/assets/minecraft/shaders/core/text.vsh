// animated unicodes
// https://github.com/JNNGL/vanilla-shaders

#version 330
#extension GL_ARB_separate_shader_objects : require

#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
#include <minecraft:fog.glsl>
#include <minecraft:sample_lightmap.glsl>
#endif

#include <minecraft:dynamictransforms.glsl>
#include <minecraft:projection.glsl>
#ifndef IS_GRAYSCALE
#include <minecraft:globals.glsl>
#endif

layout(location = 0) in vec3 Position;
layout(location = 1) in vec4 Color;
layout(location = 2) in vec2 UV0;
#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
layout(location = 3) in ivec2 UV2;
#endif

#ifndef IS_GRAYSCALE
uniform sampler2D Sampler0;
#endif

#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
uniform sampler2D Sampler2;
layout(location = 0) out float sphericalVertexDistance;
layout(location = 1) out float cylindricalVertexDistance;
#endif

layout(location = 2) out vec4 vertexColor;
layout(location = 3) out vec2 texCoord0;
#ifndef IS_GRAYSCALE
layout(location = 4) out vec2 texCoord1;
layout(location = 5) out float isAnimated;

bool validateProperty2(vec4 data) {
    return ivec2(round(data.zw * 255.0)) == ivec2(75, 1);
}

bool decodeProperties0(in ivec2 coord, out ivec2 dim, out int frame_dim,
                       out int nframes, out float time) {
    vec4 magic = texelFetch(Sampler0, coord, 0);
    if (ivec4(round(magic * 255.0)) != ivec4(149, 213, 75, 1)) {
        return false;
    }

    vec4 dim_in = texelFetch(Sampler0, coord + ivec2(1, 0), 0);
    if (!validateProperty2(dim_in)) {
        return false;
    }

    dim = ivec2(round(dim_in.xy * 255.0));

    vec4 frame_data = texelFetch(Sampler0, coord + ivec2(2, 0), 0);
    if (!validateProperty2(frame_data)) {
        return false;
    }

    frame_dim = int(round(frame_data.x * 255.0));
    nframes = int(round(frame_data.y * 255.0));

    vec4 packed_time = texelFetch(Sampler0, coord + ivec2(3, 0), 0);
    if (!validateProperty2(packed_time)) {
        return false;
    }

    time = packed_time.x * 255.0 + packed_time.y;
    return true;
}

bool decodeProperties(in vec2 uv, out ivec2 dim, out int frame_dim, out int nframes,
                      out float time, out ivec2 size, out vec2 origin) {
    vec2 texSize = vec2(textureSize(Sampler0, 0));
    size = ivec2(texSize);

    ivec2 coord = ivec2(uv * texSize);
    if (decodeProperties0(coord, dim, frame_dim, nframes, time)) {
        origin = uv;
        return true;
    }

    vec4 uv_offset = texelFetch(Sampler0, coord, 0);
    if (!validateProperty2(uv_offset)) {
        return false;
    }

    ivec2 pointing = coord - ivec2(round(uv_offset.xy * 255.0));
    origin = vec2(pointing) / texSize;

    return decodeProperties0(pointing, dim, frame_dim, nframes, time);
}
#endif

void main() {
    gl_Position = ProjMat * ModelViewMat * vec4(Position, 1.0);

#ifndef IS_GRAYSCALE
    isAnimated = 0.0;
    vec2 uv = UV0;

    ivec2 dim;
    int frame_dim;
    int nframes;
    float loop_time;
    ivec2 size;
    vec2 origin;
    if (decodeProperties(UV0, dim, frame_dim, nframes, loop_time, size, origin)) {
        isAnimated = 1.0;
        float time = fract(GameTime * 1200.0 / loop_time);
        int frame = int(time * float(nframes));
        int uframes = (dim.x - 2) / frame_dim;
        int u = frame % uframes;
        int v = frame / uframes;
        uv = vec2((uv.x - origin.x) / float(dim.x) * float(frame_dim) + origin.x, (uv.y - origin.y) / float(dim.y) * float(frame_dim) + origin.y);
        uv += (vec2(u, v) * vec2(frame_dim) + 1.0) / vec2(size);
    }
    texCoord1 = uv;
#endif

#if !defined(IS_GUI) && !defined(IS_SEE_THROUGH)
    sphericalVertexDistance = fog_spherical_distance(Position);
    cylindricalVertexDistance = fog_cylindrical_distance(Position);
    vertexColor = Color * sample_lightmap(Sampler2, UV2);
#else
    vertexColor = Color;
#endif
    texCoord0 = UV0;
}
