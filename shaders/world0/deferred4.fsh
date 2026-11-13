#version 430 core
#define DIMENSION 0
#define STAGE_FRAGMENT
#define PASS_SCREEN
/* RENDERTARGETS: 12 */
/* const int colortex12Format = RGBA16F; */
/* const bool colortex12Clear = false; */
#include "/program/deferred_skymap.glsl"
