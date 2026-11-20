#version 330 core
#define DIMENSION -1
#define STAGE_FRAGMENT
#define GBUF_NOTEX
#define GBUF_BASIC
#define GBUF_FLAGS 0
#include "/program/gbuffers_opaque.glsl"
#if LITEMATICA_FIX
/* DRAWBUFFERS:3 */
#else
/* DRAWBUFFERS:12 */
#endif
