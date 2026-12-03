#version 430 core
#define DIMENSION 0
#define STAGE_FRAGMENT
#define PASS_SCREEN
#include "/program/deferred_clouds.glsl"
#if CLOUD_DEV_REPROJECT == 1 || CLOUD_DEV_AMORTIZE == 1
/* RENDERTARGETS: 9,14 */
#else
/* DRAWBUFFERS:9 */
#endif
