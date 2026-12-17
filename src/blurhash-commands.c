//
// Project: Rebol/BlurHash extension
// SPDX-License-Identifier: MIT
// ===========================================================================
// Command implementations.
//
// One function per command; the enum, the declarations, the dispatch table
// and the `_init` handler are all generated from blurhash.reb.
//

#include "gen-blurhash.h"
#include "encode.h"
#include "decode.h"
#include <string.h>

// The longest hash has 9x9 components: 4 + 2 * 81 characters.
#define MAX_HASH_LEN   166
#define MAX_IMAGE_SIZE 0xFFFF

static const char *ERR_EMPTY_IMAGE = "Image has no pixels";
static const char *ERR_IMAGE_SIZE  = "Image size must be from 1x1 to 65535x65535";
static const char *ERR_NO_IMAGE    = "Failed to allocate the image";


COMMAND cmd_blurhash_encode(RXIFRM *frm, void *ctx) {
	REBSER *img    = (REBSER *)RXA_IMAGE(frm, 1);
	int     width  = RXA_IMAGE_WIDTH(frm, 1);
	int     height = RXA_IMAGE_HEIGHT(frm, 1);
	const char *hash;
	REBLEN  len;
	REBSER *str;

	// The encoder divides by the number of pixels.
	if (width == 0 || height == 0) RETURN_BAD_ARGS(ERR_EMPTY_IMAGE);

	hash = blurHashForPixels(3, 3, width, height, SERIES_DATA(img), 4 * (size_t)width);
	if (!hash) return RXR_NONE;

	len = (REBLEN)strlen(hash);
	str = (REBSER *)RL_MAKE_STRING(len, FALSE);
	memcpy(SERIES_DATA(str), hash, len + 1);
	SERIES_TAIL(str) = len;

	RXA_TYPE(frm, 1)   = RXT_STRING;
	RXA_SERIES(frm, 1) = str;
	RXA_INDEX(frm, 1)  = 0;
	return RXR_VALUE;
}

COMMAND cmd_blurhash_decode(RXIFRM *frm, void *ctx) {
	REBSER *text  = (REBSER *)RXA_SERIES(frm, 1);
	REBCNT  index = RXA_INDEX(frm, 1);
	REBCNT  tail  = SERIES_TAIL(text);
	REBCNT  len   = index < tail ? tail - index : 0;
	char    hash[MAX_HASH_LEN + 1];
	REBSER *img;
	int     width, height;
	int     punch = 1;

	// The decoder expects a null terminated string, which a series is not
	// always (e.g. when it is a slice), so it gets a terminated copy.
	if (len > MAX_HASH_LEN) return RXR_NONE;
	memcpy(hash, BIN_SKIP(text, index), len);
	hash[len] = 0;
	if (!isValidBlurhash(hash)) return RXR_NONE;

	if (RXA_REF(frm, 3)) {
		punch = (int)MIN(MAX(1, RXA_INT64(frm, 4)), MAX_I32);
	}

	if (RXA_TYPE(frm, 2) == RXT_PAIR) {
		REBXYF size = RXA_PAIR(frm, 2);
		// Tested as floats, because the conversion to int may overflow.
		if (!(size.x >= 1 && size.x <= MAX_IMAGE_SIZE && size.y >= 1 && size.y <= MAX_IMAGE_SIZE))
			RETURN_BAD_ARGS(ERR_IMAGE_SIZE);
		width  = (int)(size.x + 0.5f);
		height = (int)(size.y + 0.5f);
		img = (REBSER *)RL_MAKE_IMAGE(width, height);
		if (!img) RETURN_ERROR(ERR_NO_IMAGE);
	} else {
		width  = RXA_IMAGE_WIDTH(frm, 2);
		height = RXA_IMAGE_HEIGHT(frm, 2);
		img = (REBSER *)RXA_IMAGE(frm, 2);
		if (IS_PROTECT_SERIES(img)) RETURN_ERROR_ID("script", "protected", 0);
	}

	if (decodeToArray(hash, width, height, punch, 4, SERIES_DATA(img)) != 0) return RXR_NONE;

	RXA_TYPE(frm, 1)         = RXT_IMAGE;
	RXA_IMAGE(frm, 1)        = img;
	RXA_IMAGE_WIDTH(frm, 1)  = (u16)width;
	RXA_IMAGE_HEIGHT(frm, 1) = (u16)height;
	RXA_IMAGE_INDEX(frm, 1)  = 0;
	return RXR_VALUE;
}
