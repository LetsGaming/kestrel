#version 430 core
#define DIMENSION 0
#define STAGE_FRAGMENT
#define PASS_SCREEN
/* DRAWBUFFERS:9 */
/* const int colortex9Format = RGBA16F; */
/* const bool colortex9Clear = false; */
#include "/program/deferred_clouds.glsl"
