#version 330 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define PASS_SCREEN
#define BLOOM_PASS 2
/* DRAWBUFFERS:7 */
#include "/program/composite_bloom.glsl"
