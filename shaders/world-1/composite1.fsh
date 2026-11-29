#version 430 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define PASS_SCREEN
#define BLOOM_PASS 1
/* DRAWBUFFERS:6 */
#include "/program/composite_bloom.glsl"
