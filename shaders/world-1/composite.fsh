#version 330 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define PASS_SCREEN
/* DRAWBUFFERS:0 */
/*
const int colortex0Format = RGBA16F;
const int colortex1Format = RGBA8;
const int colortex2Format = RGBA8;
const int colortex3Format = RGBA16F;
const int colortex10Format = RGBA16F;
const bool colortex10Clear = false;
*/
/* const bool colortex1Clear = false; */
/* const bool colortex2Clear = false; */
/* const vec4 colortex3ClearColor = vec4(0.0, 0.0, 0.0, 0.0); */
#include "/program/composite_blend.glsl"
