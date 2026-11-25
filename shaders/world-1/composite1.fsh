#version 430 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define PASS_SCREEN
#define BLOOM_PASS 1
/* DRAWBUFFERS:6 */
/*
const int colortex6Format = RGBA16F;
const int colortex7Format = RGBA16F;
const int colortex8Format = RGBA16F;
*/
/* const bool colortex6Clear = false; */
/* const bool colortex7Clear = false; */
/* const bool colortex8Clear = false; */
#include "/program/composite_bloom.glsl"
