// Iris reads buffer directives only one per line inside a multi line block comment. It applies each one to the whole
// dimension. Comments are not preprocessed, so each branch holds a complete block.
/*
const int colortex0Format = RGBA16F;
const bool colortex0Clear = false;
const int colortex1Format = RGBA8;
const int colortex2Format = RGBA8;
const int colortex3Format = RGBA16F;
const int colortex4Format = RG16F;
const int colortex5Format = RGBA16F;
const bool colortex5Clear = false;
const int colortex6Format = RGBA16F;
const int colortex7Format = RGBA16F;
const int colortex8Format = RGBA16F;
const int colortex10Format = RGBA16F;
*/

#if DIMENSION == 0 && (CLOUD_DEV_REPROJECT == 1 || CLOUD_DEV_AMORTIZE == 1)
/*
const int colortex14Format = RG16F;
const bool colortex14Clear = false;
*/
#endif

#if DIMENSION == 0 && CLOUD_DEV_AMORTIZE == 1
/*
const int colortex15Format = RGBA16F;
const bool colortex15Clear = false;
*/
#endif

#if DIMENSION == 0
/*
const int colortex9Format = RGBA16F;
const bool colortex9Clear = false;
const int colortex11Format = RGBA8;
const int colortex12Format = RGBA16F;
const bool colortex12Clear = false;
const int colortex13Format = R16F;
const bool colortex13Clear = false;
*/
#elif DIMENSION == -1
/*
const bool colortex10Clear = false;
*/
#endif
