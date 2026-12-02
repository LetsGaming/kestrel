#ifndef INCLUDE_CLOUDS_WEATHER
#define INCLUDE_CLOUDS_WEATHER 1

// Cloud base height, weather state, the weather map and the flat plane thickness. Shared by the volume, the water
// reflection, the light shafts and the ground shadows.

#include "/include/math.glsl"
#include "/include/sky/sky.glsl"
#include "/include/sky/cloud_wind.glsl"
#include "/include/sky/clouds/config.glsl"

uniform float cloudHeight;
#if CLOUD_EVOLUTION > 0
uniform float cloudBuild;
#endif

// Lightning flash: kLightning (0 to 1) gives a blue white gain on the cloud and sky colour. It is applied where the cloud
// result is read, not in the march, so the cloud history never holds the flash. The option scales the peak.
#if LIGHTNING_FLASH > 0
vec3 lightning_gain(float k) {
  return vec3(0.8, 0.92, 1.0) * (k * float(LIGHTNING_FLASH));
}
#endif

// Shared cloud base height in world Y, used by the sky march, the water reflection, the light shafts and the ground
// shadows. CLOUDS_HEIGHT 0 follows the game value (192.33 if the uniform is unusable).
float cloud_base_y() {
#if CLOUDS_HEIGHT > 0
  float base = float(CLOUDS_HEIGHT);
#else
  float base = cloudHeight > 1.0 ? cloudHeight : 192.33;
#endif
  return base;
}

float cloud_hash2(vec2 p) {
  p = fract(p * vec2(0.1031, 0.1030));
  p += dot(p, p.yx + 33.33);
  return fract((p.x + p.y) * p.x);
}

float cloud_vnoise2(vec2 p) {
  vec2 i = floor(p);
  vec2 f = p - i;
  vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  float a = cloud_hash2(i);
  float b = cloud_hash2(i + vec2(1.0, 0.0));
  float c = cloud_hash2(i + vec2(0.0, 1.0));
  float d = cloud_hash2(i + vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Wind frame turned 15 degrees, and a 37 degree turn for the detail octaves, so nothing lines up with the world axes.
const mat2 CLOUD_R15 = mat2(0.96593, -0.25882, 0.25882, 0.96593);
const mat2 CLOUD_ROT = mat2(0.8, -0.6, 0.6, 0.8);

// Weather state for the clouds. wetness is rainStrength smoothed by Iris (half lives in shaders.properties), so coverage
// builds and clears over tens of seconds. rainStrength only leads slightly at the start of rain.
float cloud_rain() {
  return saturate(max(wetness * 1.25, rainStrength * 0.3));
}

float cloud_rain_k() {
  return saturate(cloud_rain() * 1.7);
}

// Thunder never leads the rain deck: thunderStrength is not smoothed, wetness is.
float cloud_storm() {
  return min(thunderStrength, cloud_rain());
}

// Everything the cloud code reads from the weather: rain and rain_k (rain scaled for the deck), storm (thunder inside
// the rain deck) and day (0 at night, 1 in daylight, from the sun height).
struct CloudState {
  float rain;
  float rain_k;
  float storm;
  float day;
};

CloudState cloud_state() {
  CloudState cs;
  cs.rain = cloud_rain();
  cs.rain_k = cloud_rain_k();
  cs.storm = cloud_storm();
  cs.day = smoothstep(DAY_RAMP_LO, DAY_RAMP_HI, sun_dir_world().y);
  return cs;
}

// Dim factor of the sky light on the cloud and of the sun through it. Storm darkens both further.
float cloud_amb_dim(CloudState cs) {
  return mix(1.0, 0.55 - CLOUD_STORM_DARK * cs.storm, cs.rain);
}

float cloud_sun_block(CloudState cs) {
  return 1.0 - cs.rain * (0.9 + CLOUD_STORM_SUN * cs.storm);
}

// Smooth absolute value: round lobes with a soft crease instead of a sharp one.
float cloud_sabs(float x) {
  return sqrt(x * x + 0.012);
}

// Slab of the cloud layer: x is the base height, y the full thickness.
vec2 cloud_slab() {
  CloudState cs = cloud_state();
  return vec2(cloud_base_y() - 22.0 * cs.rain - CLOUD_STORM_LOWER * cs.storm, mix(360.0, 200.0, cs.rain) + CLOUD_STORM_THICK * cs.storm);
}

// The weather map before any threshold, at the wind advected position p (world xz plus cloud_wind), in two halves.
// Nothing in it depends on the rain, so it can be baked (sky/clouds/bake.glsl). a is the warped position.
void cloud_fields_large(vec2 p, float t, bool fine, out vec2 a, out float reg, out float n1, out float n2, out vec2 e3, out vec2 e4) {
  vec2 q = CLOUD_R15 * p;
  a = q + CLOUD_WEATHER_WARP * vec2(sin(q.y * (1.0 / 410.0) + 1.3), sin(q.x * (1.0 / 530.0) + 4.1));
  if (fine) {
    a += 0.2 * CLOUD_WEATHER_WARP * vec2(sin(q.y * (1.0 / 157.0)), sin(q.x * (1.0 / 191.0) + 2.0));
  }
  reg = cloud_vnoise2(a * (1.0 / 6000.0) + vec2(3.0, 5.0));
#if CLOUD_EVOLUTION > 0
  float evp = 6.2831853 * t / CLOUD_EVO_P;
  float eh = 6.2831853 * CLOUD_EVO_K * cloud_vnoise2(a * (1.0 / CLOUD_EVO_S) + vec2(2.3, 7.1));
  vec4 eph = evp + eh + vec4(0.0, 1.57, 3.14, 4.71);
  vec4 emag = (1.0 + 0.6 * cloudBuild) * CLOUD_EVO_D / CLOUD_COV_L;
  vec4 ecos = emag * cos(eph);
  vec4 esin = emag * sin(eph);
  vec2 e1 = vec2(ecos.x, esin.x);
  vec2 e2 = vec2(ecos.y, esin.y);
  e3 = vec2(ecos.z, esin.z);
  e4 = vec2(ecos.w, esin.w);
#else
  vec2 e1 = vec2(0.0);
  vec2 e2 = vec2(0.0);
  e3 = vec2(0.0);
  e4 = vec2(0.0);
#endif
  n1 = cloud_vnoise2(a * (1.0 / CLOUD_COV_L.x) + vec2(11.3, 4.7) + e1);
  n2 = cloud_vnoise2(a * (1.0 / CLOUD_COV_L.y) + vec2(9.1, 2.7) + e2);
}

// Returns the coverage sum. scatter_add is the part of it that the finer scatter noise added.
float cloud_fields_small(vec2 a, float reg, float n1, float n2, vec2 e3, vec2 e4, int lod, out float scat, out float scatter_add) {
  bool fine = lod > 1;
#if CLOUD_EVOLUTION > 0
  float n3 = cloud_vnoise2(a * (1.0 / CLOUD_COV_L.z) + vec2(1.9, 6.3) + e3);
#else
  float n3 = cloud_vnoise2(a * (1.0 / CLOUD_COV_L.z) + vec2(1.9, 6.3));
#endif
  float n4 = 0.5;
  float s2 = 0.5;
  // The fine noise counts only where the regional noise scatters the cover.
  if (lod > 0 && reg > 0.45) {
    s2 = cloud_vnoise2(CLOUD_ROT * a * (1.0 / 160.0) + vec2(2.2, 8.8));
  }
  if (fine) {
#if CLOUD_EVOLUTION > 0
    n4 = cloud_vnoise2(CLOUD_ROT * a * (1.0 / CLOUD_COV_L.w) + vec2(7.4, 3.6) + e4);
#else
    n4 = cloud_vnoise2(CLOUD_ROT * a * (1.0 / CLOUD_COV_L.w) + vec2(7.4, 3.6));
#endif
  }
  float s = dot(vec4(n1, n2, n3, n4), CLOUD_COV_W);
  scat = smoothstep(0.45, 0.75, reg);
  scatter_add = CLOUD_SCATTER * scat * (s2 - 0.5);
  s += scatter_add;
  return s;
}

// Local rain amount at world xz. The front is fixed to the ground, not to the wind, so it is never baked.
float cloud_front_rain(vec2 xz, CloudState cs) {
  float rk = 0.0;
  if (cs.rain > 0.0) {
    vec2 wp = vec2(-CLOUD_WIND_DIR.y, CLOUD_WIND_DIR.x);
    float fr = cloud_vnoise2(vec2(dot(xz, CLOUD_WIND_DIR) * (1.0 / 3200.0), dot(xz, wp) * (1.0 / 7000.0)) + vec2(4.2, 1.7));
    float g = smoothstep(0.15, 0.85, fr);
    rk = saturate(cs.rain_k * 2.2 - 1.2 * g);
  }
  return rk;
}

// Returns the cloud mask. k is the core measure.
float cloud_cover(float s, float reg, float n2, float rk, out float k) {
  float thr0 = CLOUDS_AMOUNT == 1 ? CLOUD_COV_THR.x : (CLOUDS_AMOUNT == 2 ? CLOUD_COV_THR.y : CLOUD_COV_THR.z);
  thr0 -= (reg - 0.5) * CLOUD_COV_REGION;
#if CLOUD_EVOLUTION > 0
  thr0 -= 0.04 * cloudBuild;
#endif
  // Rain and overcast: the deck is lifted by large patches, so thick and thin parts alternate.
  float deck = 0.2 * rk * mix(1.0 - CLOUD_DECK_PATCH * 0.65, 1.0 + CLOUD_DECK_PATCH * 0.3, saturate(n2 * 0.7 + reg * 0.5 + 0.1));
  float thr = thr0 - 0.12 * rk;
  float c = smoothstep(thr, thr + CLOUD_COV_SOFT, s + deck);
  c = saturate(c + rk * 0.6);
  k = saturate((s + deck - thr) * (1.0 / CLOUD_COV_CORE));
  return c;
}

float cloud_type_noise(vec2 a) {
  return cloud_vnoise2(a * (1.0 / 3000.0) + vec2(5.5, 2.2));
}

float cloud_type(float n2, float tyr, float scat, float k, CloudState cs) {
  float tb = saturate(0.5 + (mix(n2, tyr, CLOUD_TYPE_REGION) - 0.5) * 1.5 + 0.35 * (k - 0.5) + CLOUD_STORM_TOWER * cs.storm * (k - 0.3));
  return mix(tb, 0.3, scat * (1.0 - k));
}

// Weather map at world xz. x is the cloud mask 0 to 1 (0 is clear sky), y is the cloud type: low is thin flat stratus,
// mid is cumulus, high is towering. z is the local rain amount, w is the core measure (0 at the rim of a cloud, 1 well inside).
// Four octaves of smooth noise (CLOUD_COV_L) after a domain warp give organic masses of every size with
// clear lanes between them; the sum is compared with a threshold that depends on CLOUDS_AMOUNT. A regional noise (6000
// blocks) lifts or lowers the threshold and, where it is high, a finer noise breaks the cover into scattered low puffs.
// Rain moves in as a front: the local amount leads in places that sit early along a ragged line across the wind and lags
// elsewhere, so at 0 and 1 the amount is uniform. lod 2 is the full map, 1 the coarse map (no finest octave), 0 the cheap
// map for the light taps and the ground shadow (the two large octaves only). Shared by the volume, the flat tier, the water
// reflection and the shadows.
vec4 cloud_weather_lod_t(vec2 xz, float t, int lod) {
  bool fine = lod > 1;
  vec2 a;
  vec2 e3;
  vec2 e4;
  float reg;
  float n1;
  float n2;
  cloud_fields_large(xz + cloud_wind(t), t, fine, a, reg, n1, n2, e3, e4);
  CloudState cs = cloud_state();
  float rk = cloud_front_rain(xz, cs);
  float scat;
  float scatter_add;
  float sum = cloud_fields_small(a, reg, n1, n2, e3, e4, lod, scat, scatter_add);
  float k;
  float c = cloud_cover(sum, reg, n2, rk, k);
  float tyr = lod > 0 && c > 0.0 ? cloud_type_noise(a) : 0.5;
  return vec4(c, cloud_type(n2, tyr, scat, k, cs), rk, k);
}

#ifdef CLOUD_BAKE_READ
#include "/include/sky/clouds/bake.glsl"
#endif

// frameTimeCounter wraps at 3600 s, which would move the whole field by one hour of wind at once. For CLOUD_WRAP_FADE seconds
// after the wrap the field is blended from the old time base (t + 3600) to the new one. The evolution periods divide 3600 s,
// so their phase does not jump. The blend uses a loop so the field function is compiled once.
const float CLOUD_WRAP_FADE = 6.0;
vec4 cloud_weather_lod(vec2 xz, float t, int lod) {
  float k = smoothstep(0.0, CLOUD_WRAP_FADE, t);
  if (k >= 1.0) {
#ifdef CLOUD_BAKE_READ
    // The images hold the current time base only. During the wrap fade the callers also pass t + 3600.
    if (frameTimeCounter >= CLOUD_WRAP_FADE && cloud_bake_covers(xz)) {
      return cloud_weather_baked(xz, t, lod);
    }
#endif
    return cloud_weather_lod_t(xz, t, lod);
  }
  vec4 acc = vec4(0.0);
  for (int i = 0; i < 2; i++) {
    acc += wrap_weight(k, i) * cloud_weather_lod_t(xz, wrap_time(t, i), lod);
  }
  return acc;
}

vec4 cloud_weather4(vec2 xz, float t, bool fine) {
  return cloud_weather_lod(xz, t, fine ? 2 : 1);
}

vec3 cloud_weather(vec2 xz, float t, bool fine) {
  return cloud_weather4(xz, t, fine).xyz;
}

// Thickness 0 to 1 of the flat cloud plane at world xz: the weather map with a 2D billow erosion. Used by tier 0 and by
// the water reflection.
float cloud_plane_thick_t(vec2 xz, float t) {
  vec3 cw = cloud_weather(xz, t, true);
  if (cw.x <= 0.002) {
    return 0.0;
  }
  vec2 q = CLOUD_ROT * (CLOUD_R15 * (xz + cloud_wind(t)));
  float n = 0.5 * cloud_sabs(2.0 * cloud_vnoise2(q * (1.0 / 90.0) + vec2(6.6, 1.1)) - 1.0) +
            0.3 * cloud_vnoise2(vec2(q.y, -q.x) * (1.0 / 40.0) + vec2(1.7, 0.3)) +
            0.2 * cloud_vnoise2(q * (1.0 / 18.0) + vec2(4.1, 2.3));
  float d = saturate(cw.x * 1.5 - 0.1 + (n - 0.4) * 0.9 * (1.0 - cloud_state().rain * 0.6));
  return d * d * (3.0 - 2.0 * d);
}

float cloud_plane_thick(vec2 xz, float t) {
  float k = smoothstep(0.0, CLOUD_WRAP_FADE, t);
  if (k >= 1.0) {
    return cloud_plane_thick_t(xz, t);
  }
  float d = 0.0;
  for (int i = 0; i < 2; i++) {
    d += wrap_weight(k, i) * cloud_plane_thick_t(xz, wrap_time(t, i));
  }
  return d;
}

// Opacity of the plane approximation for the water reflection.
float cloud_reflect_alpha(vec2 xz) {
  return 1.0 - exp(-6.0 * cloud_plane_thick(xz, frameTimeCounter));
}

#endif
