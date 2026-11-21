#version 330 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define PASS_SCREEN
/* RENDERTARGETS: 10 */
/*
const int colortex10Format = RGBA16F;
const bool colortex10Clear = false;
*/
#include "/program/deferred_nethervol.glsl"
