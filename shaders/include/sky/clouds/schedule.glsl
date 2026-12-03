#ifndef INCLUDE_CLOUDS_SCHEDULE
#define INCLUDE_CLOUDS_SCHEDULE 1

// Which texel of each 2 by 2 block of the cloud buffer is marched in a frame (CLOUD_DEV_AMORTIZE).

// The diagonal comes first, so two frames already cover both rows and both columns.
ivec2 cloud_phase_offset(int frame) {
  int p = frame % 4;
  return ivec2(p == 1 || p == 2 ? 1 : 0, p == 1 || p == 3 ? 1 : 0);
}

ivec2 cloud_block_count(ivec2 size) {
  return (size + 1) / 2;
}

// An odd buffer has a last block of one column or row. The clamp marches that texel in every phase of the axis.
ivec2 cloud_marched_texel(ivec2 block, ivec2 size, int frame) {
  return min(2 * block + cloud_phase_offset(frame), size - 1);
}

#endif
