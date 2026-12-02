#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/math.glsl"
#include "/include/color.glsl"
#include "/include/space.glsl"
#include "/include/water/surface.glsl"

layout(location = 0) out vec4 out_c3;

// Every LOD translucent pixel takes the water look: Voxy hands no block id that is known to match block.properties.
// No animated waves on LODs (no time uniform in the Voxy uniform list): WATER_FAR_TEXTURE adds a fixed swell, and the
// glint roughness floor stands in for the rest.
// The near water blends to this exact model (thick, shore, sky) from 70 blocks (fully from 170), see gbuffers_translucent.glsl.
void voxy_emitFragment(VoxyFragmentParameters parameters) {
  vec4 col = parameters.sampledColour * parameters.tinting;
  if (col.a < 0.004) {
    discard;
  }
  vec3 n = lod_face_normal(parameters.face);
  vec2 lm = clamp(parameters.lightMap, 0.0, 1.0);
  if (isEyeInWater == 0 && WATER_QUALITY >= 1) {
    // Water is flat: side faces only double the translucent layer and flicker between LOD levels. LOD sky light is
    // not trusted, open water gets the sky light of vanilla open water.
    if (abs(n.y) < 0.9) {
      discard;
    }
    n = vec3(0.0, 1.0, 0.0);
    lm.y = 1.0;
  }
  vec3 rel = view_to_world_rel(view_pos_from_depth(gl_FragCoord.xy / vec2(viewWidth, viewHeight), gl_FragCoord.z));
  float dist = length(rel);
  vec3 dir = rel / max(dist, 0.0001);
  if (isEyeInWater == 1) {
    if (abs(n.y) < 0.9 || dir.y < 0.0) {
      discard;
    }
    out_c3 = vec4(0.0);
    return;
  }
  vec3 c;
  float a;
#if WATER_QUALITY >= 1
  if (isEyeInWater == 0) {
    vec2 wxz = rel.xz + cameraPosition.xz;
    // View bobbing moves the matrices of this pass against the picture, so the ray rebuilt from the depth is off by degrees and the
    // reflection at a grazing angle flips between blue and pale. A flat water pixel has its elevation from the distance and the
    // camera height above the sea instead, and neither changes with the bob.
    // Water away from sea level keeps the ray from the depth. The weight is soft so that no seam shows on a raised lake.
    float off_sea = abs(cameraPosition.y + rel.y - SEA_SURFACE_Y);
    float tol = 4.0 + 0.08 * dist;
    float sea_k = 1.0 - smoothstep(0.75 * tol, tol, off_sea);
    float cam_h = max(cameraPosition.y - SEA_SURFACE_Y, 2.0);
    float sy = clamp(cam_h / max(dist, 1.0), 0.0, 0.6);
    vec2 hz = normalize(dir.xz + vec2(1e-6)) * sqrt(max(1.0 - sy * sy, 0.0));
    dir = normalize(mix(dir, vec3(hz.x, -sy, hz.y), sea_k));
    float thick = water_lod_thick(dir, wxz);
    vec3 nw = n;
    float rough_floor = LOD_WATER_ROUGHNESS;
#if WATER_FAR_TEXTURE
    if (n.y > 0.9) {
      float lost;
      vec2 sl = water_static_slope(wxz, water_footprint(dist, dir.y), lost) * water_static_fade(dist, dir.y) * water_lod_swell_in(dist);
      sl *= water_swell_keep(dist);
      nw = normalize(vec3(-sl.x, 1.0, -sl.y));
      rough_floor += 2.0 * lost * water_static_fade(dist, dir.y);
    }
#endif
    float sky_w;
    vec3 tint_in = parameters.tinting.rgb;
    c = water_shade(nw, n, rel, dir, thick, 1.0, tint_in, lm, GB_FLAG_LOD, rough_floor, a, sky_w);
    c = water_far_grade(c, 1.0);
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
