#include "src/dec/vp8i_dec.h"
#include "src/enc/vp8i_enc.h"
#include "src/mux/muxi.h"

#define WEBP_VERSION_CODE(P) (((P##_MAJ_VERSION) << 16) | ((P##_MIN_VERSION) << 8) | (P##_REV_VERSION))

// Fails the build when third_party/libwebp is not the release pinned in lib/src/libwebp_source.dart.
typedef char webp_dec_version_check[WEBP_VERSION_CODE(DEC) == LIBWEBP_EXPECTED_VERSION ? 1 : -1];
typedef char webp_enc_version_check[WEBP_VERSION_CODE(ENC) == LIBWEBP_EXPECTED_VERSION ? 1 : -1];
typedef char webp_mux_version_check[WEBP_VERSION_CODE(MUX) == LIBWEBP_EXPECTED_VERSION ? 1 : -1];
