#ifndef INCLUDE_UNIFORMS
#define INCLUDE_UNIFORMS 1

#ifndef DIMENSION
#define DIMENSION 0
#endif

#ifndef LOD_PATH
uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform vec3 cameraPosition;
uniform vec3 sunPosition;
uniform vec3 fogColor;
uniform vec4 entityColor;
uniform float sunAngle;
uniform float rainStrength;
uniform float wetness;
uniform float thunderStrength;
uniform float kLightning;
uniform float uwSky;
uniform float uwExit;
uniform float near;
uniform float far;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;
uniform int isEyeInWater;
#endif

#ifdef STAGE_VERTEX
uniform mat4 modelViewMatrix;
uniform mat4 projectionMatrix;
uniform mat3 normalMatrix;
uniform vec3 chunkOffset;
#endif

#if defined(STAGE_FRAGMENT) && !defined(LOD_PATH)
uniform sampler2D noisetex;
#endif

#ifdef PASS_SCREEN
uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
uniform sampler2D depthtex0;
uniform sampler2D depthtex1;
#endif

#endif
