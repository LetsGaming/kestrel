#version 430 core
#define DIMENSION 0
#define LF_PHASE 0
const ivec3 workGroups = ivec3(8, 8, 16);
#include "/program/shadowcomp_light.glsl"
