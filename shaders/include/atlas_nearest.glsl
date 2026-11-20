#ifndef INCLUDE_ATLAS_NEAREST
#define INCLUDE_ATLAS_NEAREST 1

// Litematica binds the block atlas with a linear sampler and expects its own shader to pick the nearest texel.
// Here the sample is snapped to the texel centre, but only while the footprint is at most one texel (magnification).
// There a nearest sampler already returns exactly that texel, so Sodium terrain keeps its pixels. The footprint test
// uses the largest derivative, which is never smaller than the one the sampler uses, so the snap never applies where
// the sampler would pick a mip level above 0. The test is the same for the four pixels of a quad.
vec4 atlas_sample_nearest(sampler2D atlas, vec2 uv) {
  vec2 size = vec2(textureSize(atlas, 0));
  vec2 texel_uv = uv * size;
  vec2 dx = dFdx(texel_uv);
  vec2 dy = dFdy(texel_uv);
  if (max(dot(dx, dx), dot(dy, dy)) < 1.0) {
    return textureLod(atlas, (floor(texel_uv) + 0.5) / size, 0.0);
  }
  return texture(atlas, uv);
}

#endif
