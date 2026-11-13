#version 330 core
#define DIMENSION 0
#define STAGE_FRAGMENT
#define TRANS_REFLECT
#define TRANS_TINT
#define TRANS_SLOPE
/* RENDERTARGETS: 3,0,11 */
/* const int colortex11Format = RGBA8; */
#include "/program/gbuffers_translucent.glsl"
