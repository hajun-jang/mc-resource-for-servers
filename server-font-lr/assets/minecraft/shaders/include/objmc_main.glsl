// objmc - ported to Minecraft 26.3 (RenderPearl Vulkan/OpenGL)
// Original: https://github.com/Godlander/objmc
//
// Expected variables in enclosing vertex shader main():
//   vec3 objmcPos           (initialized to local/world position before include)
//   vec2 objmcTexCoord0     (initialized to UV0 before include)
//   vec2 objmcTexCoord2     (initialized to UV0 before include)
//   float objmcTransition   (initialized to 0.0 before include)
//   int objmcIsCustom       (initialized to 0 before include)
//   int objmcIsGUI          (initialized to 0 before include)
//   int objmcNoShadow       (initialized to 0 before include)
//   vec4 objmcColorTint     (initialized to vec4(1.0) before include, when ENTITY)

{
    int corner = gl_VertexIndex % 4;
    ivec2 atlasSize = textureSize(Sampler0, 0);
    vec2 onepixel = 1.0 / vec2(atlasSize);
    ivec2 uv = ivec2(UV0 * vec2(atlasSize));
    vec3 posoffset = vec3(0.0);
    float scale = 1.0;
    vec3 rotation = vec3(0.0);
    int headerheight = 0;
    bool compression = false;
    ivec4 t[8];

    // Read UV offset pointing back to the top-left header pixel
    t[0] = ivec4(round(texelFetch(Sampler0, uv, 0) * 255.0));
    ivec2 uvoffset = ivec2(t[0].r * 256 + t[0].g, t[0].b * 256 + t[0].a);
    ivec2 topleft = uv - uvoffset;

    // Validate topleft pixel is inside atlas bounds before fetching marker
    if (topleft.x >= 0 && topleft.y >= 0 && topleft.x + 7 < atlasSize.x && topleft.y < atlasSize.y) {
        ivec4 marker = ivec4(round(texelFetch(Sampler0, topleft, 0) * 255.0));
        if (marker == ivec4(12, 34, 56, 78) || marker == ivec4(12, 34, 56, 79)) {
            compression = (marker.a == 79);
            objmcIsCustom = 1;

            for (int i = 1; i < 7; i++) {
                t[i] = objmc_getmeta(topleft, i);
            }

            // 1: texture size
            ivec2 size = ivec2(t[1].r * 256 + t[1].g, t[1].b * 256 + t[1].a);
            // 2: nvertices
            int nvertices = t[2].r * 16777216 + t[2].g * 65536 + t[2].b * 256 + t[2].a;
            // 3: nframes, ntextures
            int nframes = max(t[3].r * 65536 + t[3].g * 256 + t[3].b, 1);
            int ntextures = max(t[3].a, 1);
            // 4: duration, autoplay, easing, texture interpolation
            float duration = max(float(t[4].r * 65536 + t[4].g * 256 + t[4].b), 1.0);
            bool autoplay = objmc_getb(t[4].a, 6);
            ivec2 easing = ivec2(objmc_getb(t[4].a, 4, 2), objmc_getb(t[4].a, 2, 2));
            // 5: data heights
            int vph = t[5].r * 256 + t[5].g;
            int vth = t[5].b * 256 + t[5].a;
            // 6: noshadow, autorotate, visibility, colorbehavior
            objmcNoShadow = objmc_getb(t[6].r, 7, 1);
            vec2 autorotate = vec2(float(objmc_getb(t[6].r, 6, 1)), float(objmc_getb(t[6].r, 5, 1)));
            bvec3 visibility = bvec3(objmc_getb(t[6].r, 4), objmc_getb(t[6].r, 3), objmc_getb(t[6].r, 2));
            int colorbehavior = objmc_getb(t[6].r, 0, 1) * 256 + t[6].g;

            // Time in ticks
            float time = GameTime * 24000.0;
            int tcolor = 0;

            bool shouldRender = true;
            #ifdef OBJMC_BLOCK
            if (!visibility.x) {
                objmcPos = vec3(0.0);
                posoffset = vec3(0.0);
                shouldRender = false;
            }
            #endif

            #ifdef OBJMC_ENTITY
            objmcIsGUI = int(objmc_isgui(ProjMat));
            int isHand = int(objmc_ishand(ProjMat));
            shouldRender = (((objmcIsGUI + isHand == 0) && visibility.x)
                         || (bool(isHand) && visibility.y)
                         || (bool(objmcIsGUI) && visibility.z));
            if (shouldRender) {
                ivec3 colByte = ivec3(round(Color.rgb * 255.0));
                if (colorbehavior == 219) {
                    // Animation frames 0..8388607; >= 8388608 pauses on specified frame
                    tcolor = (colByte.r * 65536) % 32768 + colByte.g * 256 + colByte.b;
                    autoplay = (Color.r <= 0.5);
                } else if (colorbehavior == 292) {
                    // 24-bit dynamic scale mode ("scale scale scale"):
                    // custom_model_data.colors:[N] -> scale = N / 100.0 (100=1.0x, 250=2.5x, 50=0.5x)
                    // default white (16777215) or 0 -> 1.0x
                    int rawScale = colByte.r * 65536 + colByte.g * 256 + colByte.b;
                    if (rawScale > 0 && rawScale < 16777215) {
                        scale = float(rawScale) / 100.0;
                    }
                } else {
                    vec3 accuracy = vec3(255.0 / 256.0);
                    vec2 tscale = vec2(0.0, 255.0 / 256.0);
                    vec2 thue = vec2(0.0, 255.0 / 256.0);

                    switch ((colorbehavior >> 6) & 7) {
                        case 0: rotation.x += float(colByte.r); accuracy.r *= 256.0; break;
                        case 1: rotation.y += float(colByte.r); accuracy.g *= 256.0; break;
                        case 2: rotation.z += float(colByte.r); accuracy.b *= 256.0; break;
                        case 3: tcolor = tcolor * 256 + colByte.r; break;
                        case 4: tscale.x = float(colByte.r); tscale.y *= 256.0; break;
                        case 5: thue.x = float(colByte.r); thue.y *= 256.0; break;
                        case 6: if (colByte.r != 0) objmcColorTint = vec4(1.0, 0.7, 0.7, 1.0); break;
                    }
                    switch ((colorbehavior >> 3) & 7) {
                        case 0: rotation.x = rotation.x * 256.0 + float(colByte.g); accuracy.r *= 256.0; break;
                        case 1: rotation.y = rotation.y * 256.0 + float(colByte.g); accuracy.g *= 256.0; break;
                        case 2: rotation.z = rotation.z * 256.0 + float(colByte.g); accuracy.b *= 256.0; break;
                        case 3: tcolor = tcolor * 256 + colByte.g; break;
                        case 4: tscale.x = tscale.x * 256.0 + float(colByte.g); tscale.y *= 256.0; break;
                        case 5: thue.x = thue.x * 256.0 + float(colByte.g); thue.y *= 256.0; break;
                        case 6: if (colByte.g != 0) objmcColorTint = vec4(1.0, 0.7, 0.7, 1.0); break;
                    }
                    switch (colorbehavior & 7) {
                        case 0: rotation.x = rotation.x * 256.0 + float(colByte.b); accuracy.r *= 256.0; break;
                        case 1: rotation.y = rotation.y * 256.0 + float(colByte.b); accuracy.g *= 256.0; break;
                        case 2: rotation.z = rotation.z * 256.0 + float(colByte.b); accuracy.b *= 256.0; break;
                        case 3: tcolor = tcolor * 256 + colByte.b; break;
                        case 4: tscale.x = tscale.x * 256.0 + float(colByte.b); tscale.y *= 256.0; break;
                        case 5: thue.x = thue.x * 256.0 + float(colByte.b); thue.y *= 256.0; break;
                        case 6: if (colByte.b != 0) objmcColorTint = vec4(1.0, 0.7, 0.7, 1.0); break;
                    }

                    rotation = rotation / accuracy * 2.0 * OBJMC_PI;
                    if (tscale.x > 0.0) scale = tscale.x / tscale.y;
                    if (thue.x > 0.0) objmcColorTint = vec4(objmc_hrgb(thue.x / thue.y), 1.0);
                }
            }
            #endif

            if (shouldRender) {
                time = autoplay ? time + duration - mod(float(tcolor), duration) : float(tcolor);
                int frame = int(time * float(nframes) / duration) % nframes;

                // Relative vertex id from unique face UV
                int id = (((uvoffset.y - 1) * size.x) + uvoffset.x) * 4 + corner;
                id += frame * nvertices;

                // Calculate data section offsets
                headerheight = 1 + int(ceil(float(nvertices) * 0.25 / float(size.x)));
                int height = headerheight + (size.y * ntextures);

                // Read vertex position and UV
                ivec2 index = objmc_getvert(topleft, size.x, height + vph + vth, id, compression);
                posoffset = objmc_getpos(topleft, size.x, height, index.x);

                if (nframes > 1) {
                    int nids = nframes * nvertices;
                    id = (id + nvertices) % nids;
                    index = objmc_getvert(topleft, size.x, height + vph + vth, id, compression);
                    vec3 posoffset2 = objmc_getpos(topleft, size.x, height, index.x);

                    float animT = fract(time * float(nframes) / duration);
                    switch (easing.x) {
                        case 1: // linear
                            posoffset = mix(posoffset, posoffset2, animT);
                            break;
                        case 2: // in-out cubic
                            animT = animT < 0.5
                                ? 4.0 * animT * animT * animT
                                : 1.0 - pow(-2.0 * animT + 2.0, 3.0) * 0.5;
                            posoffset = mix(posoffset, posoffset2, animT);
                            break;
                        case 3: // 4-point bezier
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

                #ifdef OBJMC_ENTITY
                if (objmcIsGUI == 1) {
                    // Minecraft 26.3 GuiItemAtlas renders each slot at slotTextureSize = 16 * guiScale
                    // with poseStack.scale(S, -S, S) and orthoInvertY=true (+X right, -Y up, +Z near).
                    // Models with display.gui.translation = [0, 8, 16] place Position at slot center
                    // with Position.z == slotTextureSize; otherwise fall back to Auto guiScale from ScreenSize.
                    float guiSlot;
                    if (abs(objmcPos.z) > 1.0) {
                        guiSlot = abs(objmcPos.z);
                        objmcPos.z = 0.0;
                    } else {
                        float autoGuiScale = max(1.0, floor(min(ScreenSize.x / 320.0, ScreenSize.y / 240.0)));
                        guiSlot = 16.0 * autoGuiScale;
                        objmcPos.y -= guiSlot * 0.5;
                    }

                    // Header pixel (6,0) b/a store auto-fit scale & vertical center (255 = legacy fallback)
                    float guiFit = (t[6].b > 0 && t[6].b < 255) ? (float(t[6].b) / 64.0) : 0.75;
                    if (t[6].a > 0 && t[6].a < 255) {
                        float cyNorm = float(t[6].a) / 100.0 - 1.0;
                        float yCenter = cyNorm * (0.88 / max(guiFit, 0.001));
                        posoffset.y -= yCenter;
                    }

                    posoffset = objmc_rotate(rotation + vec3(0.15, 0.30, 0.0)) * posoffset;
                    posoffset *= guiSlot * guiFit;
                    // Flip Y only (matches GuiItemAtlas scale(S, -S, S) + invertY ortho: +Y up, +Z front, CCW winding)
                    posoffset.y *= -1.0;
                } else if (isHand == 1) {
                    posoffset *= scale;
                    posoffset.zx *= -1.0;
                    posoffset = (vec4(posoffset, 0.0) * ModelViewMat).xyz;
                } else {
                    posoffset *= scale;
                    if (any(greaterThan(autorotate, vec2(0.0)))) {
                        // Normal-estimated rotation (pure GLSL 330, Vulkan & OpenGL safe)
                        float horiz = length(Normal.xz);
                        float yaw = horiz > 0.0001 ? -atan(Normal.x, Normal.z) : 0.0;
                        float pitch = -atan(Normal.y, horiz);
                        posoffset = objmc_rotate(vec3(vec2(pitch, yaw) * autorotate, 0.0) + rotation) * posoffset;
                    } else {
                        posoffset = objmc_rotate(rotation) * posoffset;
                    }
                }
                #endif

                // Final vertex position and texture UVs
                objmcPos += posoffset;

                int texFrame = int(time * float(ntextures) / duration) % ntextures;
                int texFrame2 = (texFrame + 1) % ntextures;
                objmcTransition = (ntextures > 1 && easing.y == 1)
                    ? fract(time * float(ntextures) / duration)
                    : 0.0;
                vec2 cornerEps = vec2(onepixel.x * 0.0001 * float(corner), onepixel.y * 0.0001 * float((corner + 1) % 4));
                objmcTexCoord0 = (vec2(topleft.x, topleft.y + headerheight + texFrame * size.y) + modelUv * vec2(size)) / vec2(atlasSize) + cornerEps;
                objmcTexCoord2 = (vec2(topleft.x, topleft.y + headerheight + texFrame2 * size.y) + modelUv * vec2(size)) / vec2(atlasSize) + cornerEps;
            } else {
                objmcPos = vec3(0.0);
                objmcTexCoord0 = vec2(0.0);
                objmcTexCoord2 = vec2(0.0);
            }
        }
    }
}
