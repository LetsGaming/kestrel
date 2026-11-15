#ifndef INCLUDE_CLOUD_MODE
#define INCLUDE_CLOUD_MODE

// 1 renders the volume tiers with the height-field decks (clouds v11), 0 with the old ray march. Included before anything that
// tests it, because the history and the upsample of the cloud buffer depend on it (the height field output has no noise).
#define CLOUD_HF 1

#endif
