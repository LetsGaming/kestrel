#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/math.glsl"
#include "/include/color.glsl"
#include "/include/space.glsl"
#include "/include/water.glsl"
#include "/include/water_view.glsl"

layout(location = 0) out vec4 out_c3;

// Every LOD translucent pixel takes the water look: Voxy hands no block id that is known to match block.properties.
// Waves are skipped on LODs (no time uniform in the Voxy uniform list); the glint roughness floor stands in for them.
// The near water blends to this exact model (thick, shore, sky) from 120 blocks, see gbuffers_translucent.glsl.
void voxy_emitFragment(VoxyFragmentParameters parameters) {
  vec4 col = parameters.sampledColour * parameters.tinting;
  if (col.a < 0.004) {
    discard;
  }
  vec3 n = lod_face_normal(parameters.face);
  vec2 lm = clamp(parameters.lightMap, 0.0, 1.0);
  if (isEyeInWater == 0 && WATER_QUALITY >= 1) {
    // Water is flat: side faces only double the translucent layer and flicker between LOD levels. LOD sky light is
    // not trusted, open water gets near water brightness.
    if (abs(n.y) < 0.9) {
      discard;
    }
    n = vec3(0.0, 1.0, 0.0);
    lm.y = max(lm.y, 0.92);
  }
  vec3 rel = view_to_world_rel(view_pos_from_depth(gl_FragCoord.xy / vec2(viewWidth, viewHeight), gl_FragCoord.z));
  float dist = length(rel);
  vec3 dir = rel / max(dist, 0.0001);
  if (isEyeInWater == 1) {
    if (abs(n.y) < 0.9 || dir.y < 0.0) {
      discard;
    }
    out_c3 = uw_surface_below(dir, vec3(0.0, 1.0, 0.0), lm.y);
    return;
  }
  vec3 c;
  float a;
#if WATER_QUALITY >= 1
  if (isEyeInWater == 0) {
    float thick = clamp(10.0 / max(-dir.y, 0.15), 2.0, 48.0);
    float sky_w;
    c = water_shade(n, n, rel, dir, thick, 1.0, parameters.tinting.rgb, lm, GB_FLAG_LOD, 0.2, a, sky_w);
  } else
#endif
  {
    c = light_surface(srgb_to_linear(col.rgb), n, lm, 1.0, GB_FLAG_LOD);
    a = col.a;
    if (isEyeInWater == 0) {
      float fres = 0.02 + 0.98 * pow(1.0 - saturate(dot(n, -dir)), 5.0);
      vec3 refl = sky_radiance(reflect(dir, n)) * (0.15 + 0.85 * lm.y);
      c = mix(c, refl, fres);
      a = mix(a, 1.0, fres);
    }
  }
  c = fog_apply(c, rel, dir);
  out_c3 = vec4(hdr_safe(c * a), a);
}
