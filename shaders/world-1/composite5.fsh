#version 330 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define PASS_SCREEN
/* DRAWBUFFERS:53 */
/* const int colortex0Format = R11F_G11F_B10F; */
/* const int colortex1Format = RGBA8; */
/* const int colortex2Format = RGBA8; */
/* const int colortex3Format = RGBA16F; */
/* const bool colortex1Clear = false; */
/* const bool colortex2Clear = false; */
/* const bool colortex5Clear = false; */
/* const vec4 colortex3ClearColor = vec4(0.0, 0.0, 0.0, 0.0); */
#include "/program/composite_taa.glsl"
