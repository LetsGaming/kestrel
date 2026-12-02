#ifndef INCLUDE_POST_UNIFORMS
#define INCLUDE_POST_UNIFORMS 1

#if defined(STAGE_FRAGMENT) && defined(PASS_SCREEN)
uniform sampler2D colortex5;
uniform vec3 previousCameraPosition;
uniform ivec3 cameraPositionInt;
uniform ivec3 previousCameraPositionInt;
uniform vec3 cameraPositionFract;
uniform vec3 previousCameraPositionFract;
uniform mat4 gbufferPreviousModelView;
uniform mat4 gbufferPreviousProjection;
uniform float frameTime;
uniform ivec2 eyeBrightnessSmooth;
#endif

#endif
