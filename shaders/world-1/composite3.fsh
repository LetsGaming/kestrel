#version 330 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define PASS_SCREEN
#define BLOOM_PASS 3
/* DRAWBUFFERS:8 */
/* const int colortex6Format = R11F_G11F_B10F; */
/* const int colortex7Format = R11F_G11F_B10F; */
/* const int colortex8Format = R11F_G11F_B10F; */
/* const bool colortex6Clear = false; */
/* const bool colortex7Clear = false; */
/* const bool colortex8Clear = false; */
#include "/program/composite_bloom.glsl"
