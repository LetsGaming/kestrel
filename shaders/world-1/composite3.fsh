#version 330 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define PASS_SCREEN
#define BLOOM_PASS 3
/* DRAWBUFFERS:8 */
#include "/program/composite_bloom.glsl"
