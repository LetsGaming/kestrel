#version 430 core
#define DIMENSION 0
#define STAGE_FRAGMENT
#define PASS_SCREEN
/* RENDERTARGETS: 14,15 */
/*
const int colortex14Format = RGBA16F;
const int colortex15Format = R16F;
const bool colortex14Clear = false;
const bool colortex15Clear = false;
*/
#include "/program/deferred_uwmap.glsl"
