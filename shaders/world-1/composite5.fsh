#version 430 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define PASS_SCREEN
#include "/program/composite_taa.glsl"
#if TAA_ENABLED
/* DRAWBUFFERS:53 */
#else
/* DRAWBUFFERS:3 */
#endif
