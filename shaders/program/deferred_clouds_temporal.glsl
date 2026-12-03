// Fragment stage of deferred1 with CLOUD_DEV_REPROJECT or CLOUD_DEV_AMORTIZE. Included by deferred_clouds.glsl only.
// Outputs: colortex9 as without the switches, colortex14 the cloud distance (r) and wind multiple (g) of each texel.
// Writer: deferred1. Readers: deferred1 (history) and, for colortex9, deferred2.

layout(location = 0) out vec4 out_cloud;
layout(location = 1) out vec4 out_aux;

#ifdef CLOUD_BUFFERED
#include "/include/sky/clouds/texel.glsl"
#include "/include/sky/clouds/temporal.glsl"

#if CLOUD_DEV_AMORTIZE == 0

// One march per texel and frame, with the history weights of cloud_accumulate. Only the history read differs.
void cloud_resolve(CloudRay ray, vec2 screen_uv) {
  vec4 cl = vec4(0.0, 0.0, 0.0, 1.0);
  vec2 aux = vec2(ray.tmid, 1.0);
  if (cloud_ray_marches(ray)) {
    if (cloud_texel_hidden(screen_uv, ray.front)) {
      out_cloud = vec4(0.0, 0.0, 0.0, CLOUD_SKIPPED_A);
      out_aux = vec4(aux, 0.0, 0.0);
      return;
    }
    cl = cloud_texel_trace(ray, aux);
  }
  vec2 puv;
  vec4 h;
  vec2 haux;
  if (cloud_prev_uv(ray.dir, aux, puv) && cloud_history(puv, h, haux)) {
    float shift_px = cloud_shift_px(puv);
    float turn_k = mix(1.0, 0.55, smoothstep(3.0, 24.0, shift_px)) * (1.0 - smoothstep(24.0, 60.0, shift_px));
    float k = CLOUD_HIST_W * turn_k * (1.0 - cloud_near_cut(ray.tcloud)) * cloud_transmittance_guard(cl.a, h.a);
    aux = cloud_aux_blend(aux, cl.a, haux, h.a, k);
    cl = mix(cl, h, k);
  }
  out_cloud = vec4(hdr_safe(cl.rgb), cl.a);
  out_aux = vec4(aux, 0.0, 0.0);
}

#else

#include "/include/sky/clouds/schedule.glsl"

// Written by deferred1_a.csh: per block the colour at the block position and the aux value one half further right.
uniform sampler2D colortex15;

// A texel gets a new sample every 4th frame. The square keeps the response time between that of the weight per sample
// and that of the weight per frame.
const float CLOUD_AMORT_HIST_W = CLOUD_HIST_W * CLOUD_HIST_W;

// The marched samples around a texel: color and aux are the bilinear blend on the marched lattice, lo and hi the range
// of the 3 by 3 samples around it. Samples that were not marched do not count.
struct CloudNear {
  vec4 color;
  vec4 lo;
  vec4 hi;
  vec2 aux;
  float opacity;
};

CloudNear cloud_near_samples(ivec2 q, ivec2 size) {
  ivec2 blocks = cloud_block_count(size);
  vec2 g = (vec2(q) - vec2(cloud_phase_offset(frameCounter))) * 0.5;
  ivec2 i0 = ivec2(floor(g));
  vec2 f = g - vec2(i0);
  ivec2 centre = ivec2(floor(g + 0.5));
  CloudNear n = CloudNear(vec4(0.0), vec4(65000.0), vec4(-65000.0), vec2(0.0), 0.0);
  vec4 mean = vec4(0.0);
  float count = 0.0;
  float wsum = 0.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      ivec2 b = centre + ivec2(i, j);
      ivec2 bc = clamp(b, ivec2(0), blocks - 1);
      vec4 t = texelFetch(colortex15, bc, 0);
      if (cloud_is_marker(t.a)) {
        continue;
      }
      n.lo = min(n.lo, t);
      n.hi = max(n.hi, t);
      mean += t;
      count += 1.0;
      // Only the 2 by 2 lattice cell of the texel takes part in the bilinear blend.
      ivec2 d = b - i0;
      if (all(greaterThanEqual(d, ivec2(0))) && all(lessThanEqual(d, ivec2(1)))) {
        float w = (d.x == 0 ? 1.0 - f.x : f.x) * (d.y == 0 ? 1.0 - f.y : f.y);
        float o = w * saturate(1.0 - t.a);
        n.color += t * w;
        wsum += w;
        n.aux += texelFetch(colortex15, bc + ivec2(blocks.x, 0), 0).rg * o;
        n.opacity += o;
      }
    }
  }
  if (wsum > 0.0001) {
    n.color /= wsum;
  } else {
    n.color = count > 0.0 ? mean / count : vec4(0.0, 0.0, 0.0, 1.0);
  }
  if (count == 0.0) {
    n.lo = n.color;
    n.hi = n.color;
  }
  if (n.opacity > 0.0001) {
    n.aux /= n.opacity;
  }
  return n;
}

// 0 while the history can be trusted, 1 when the parallax of one frame reaches a cloud texel.
float cloud_clamp_gate(float dist) {
  float angle = length(cameraPosition - previousCameraPosition) / max(dist, 1.0);
  float texel = 2.0 * CLOUD_BUF_DIV / (viewHeight * gbufferProjection[1][1]);
  return smoothstep(0.1, 1.0, angle / texel);
}

// The texel that was marched this frame blends its sample into the history. The other 3 keep the reprojected history.
// Without a usable history (first frame, screen edge, disocclusion, camera jump) a texel takes the marched samples.
void cloud_resolve(CloudRay ray, vec2 screen_uv) {
  vec4 clear_sky = vec4(0.0, 0.0, 0.0, 1.0);
  if (!cloud_ray_marches(ray)) {
    out_cloud = clear_sky;
    out_aux = vec4(ray.tmid, 1.0, 0.0, 0.0);
    return;
  }
  if (cloud_texel_hidden(screen_uv, ray.front)) {
    out_cloud = vec4(0.0, 0.0, 0.0, CLOUD_SKIPPED_A);
    out_aux = vec4(ray.tmid, 1.0, 0.0, 0.0);
    return;
  }
  ivec2 q = ivec2(gl_FragCoord.xy);
  ivec2 size = textureSize(colortex9, 0);
  ivec2 block = q / 2;
  CloudNear n = cloud_near_samples(q, size);
  vec4 cur = clear_sky;
  vec2 cur_aux = vec2(0.0);
  bool own = q == cloud_marched_texel(block, size, frameCounter);
  if (own) {
    cur = texelFetch(colortex15, block, 0);
    cur_aux = texelFetch(colortex15, block + ivec2(cloud_block_count(size).x, 0), 0).rg;
    own = !cloud_is_marker(cur.a);
  }
  // The reprojection distance: the own sample, else the cloud of the neighbours, else the last one of this texel.
  vec2 aux = cur_aux;
  if (!own) {
    aux = n.aux;
    if (n.opacity <= 0.0001) {
      aux = texelFetch(colortex14, q, 0).rg;
      if (aux.x <= 0.0) {
        aux = vec2(ray.tmid, 1.0);
      }
    }
  }
  vec4 cl = own ? cur : n.color;
  vec2 puv;
  vec4 h;
  vec2 haux;
  if (cloud_prev_uv(ray.dir, aux, puv) && cloud_history(puv, h, haux)) {
    h = mix(h, clamp(h, n.lo, n.hi), cloud_clamp_gate(aux.x));
    float cut = cloud_near_cut(ray.tcloud);
    if (own) {
      // A turn lowers the weight but never to 0: the other texels of the block have only their history.
      float turn_k = mix(1.0, 0.55, smoothstep(3.0, 24.0, cloud_shift_px(puv)));
      float k = CLOUD_AMORT_HIST_W * turn_k * (1.0 - cut) * cloud_transmittance_guard(cur.a, h.a);
      aux = cloud_aux_blend(aux, cur.a, haux, h.a, k);
      cl = mix(cur, h, k);
    } else {
      aux = cloud_aux_blend(aux, n.color.a, haux, h.a, 1.0 - cut);
      cl = mix(h, n.color, cut);
    }
  }
  out_cloud = vec4(hdr_safe(cl.rgb), cl.a);
  out_aux = vec4(aux, 0.0, 0.0);
}

#endif
#endif

void main() {
#ifdef CLOUD_BUFFERED
  vec2 screen_uv = gl_FragCoord.xy * CLOUD_BUF_DIV / vec2(viewWidth, viewHeight);
  cloud_resolve(cloud_texel_ray(screen_uv), screen_uv);
#else
  out_cloud = vec4(0.0, 0.0, 0.0, 1.0);
  out_aux = vec4(0.0);
#endif
}
