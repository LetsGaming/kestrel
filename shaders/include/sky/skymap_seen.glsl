#ifndef INCLUDE_SKYMAP_SEEN
#define INCLUDE_SKYMAP_SEEN 1

// The "water was on screen" flag of SKYMAP_DEV_IDLE. composite1 sets it to SKYMAP_SEEN_FRAMES where it finds water in
// colortex11, deferred4 counts it down once per frame, and at 0 the sky map only gets a slow refresh. It lives in the b
// channel of the 1x1 image exposurestate, which persists across frames. composite5 keeps b when it writes the exposure.
// Include after settings.glsl, in a program of #version 430 or higher.

const int SKYMAP_SEEN_FRAMES = 60;
// Idle: every texel is still updated once in this many frames, so the map is never older than that when water appears.
const int SKYMAP_IDLE_PERIOD = 64;
const int SKYMAP_IDLE_JITTER_SHIFT = 4;

#if !(EXPOSURE_MODE == 1 && defined(EXPOSURE_STATE_IMAGE))
layout(rgba8) uniform image2D exposurestate;
#endif

// Every invocation that calls this in a frame stores the same texel: r, g and a do not change in composite1.
void skymap_seen_mark() {
  vec4 s = imageLoad(exposurestate, ivec2(0));
  s.b = float(SKYMAP_SEEN_FRAMES) / 255.0;
  imageStore(exposurestate, ivec2(0), s);
}

// Call from every fragment of the map pass. The fragment at texel 0 counts down, the others only read. A fragment that
// reads after the store sees a value one frame ahead, which matters only in the frame where the flag reaches 0.
bool skymap_seen_idle(ivec2 px) {
  vec4 s = imageLoad(exposurestate, ivec2(0));
  bool idle = s.b < 0.5 / 255.0;
  if (px == ivec2(0) && !idle) {
    s.b -= 1.0 / 255.0;
    imageStore(exposurestate, ivec2(0), s);
  }
  return idle;
}

#endif
