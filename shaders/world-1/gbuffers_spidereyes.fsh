#version 330 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define GBUF_ENTITY
#define GBUF_FLAGS 5
#include "/program/gbuffers_opaque.glsl"
#if EYES_ARM == 2 || (EYES_ARM == 0 && EYES_GLOW == 1)
/* DRAWBUFFERS:123 */
#else
/* DRAWBUFFERS:12 */
#endif
