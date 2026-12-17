REBOL [
	Title:   "Rebol BlurHash Extension"
	Name:    blurhash
	Version: 1.1.0
	Needs:   3.22.5
	Author:  @Oldes
	License: MIT
	Options: [delay]
	Url:     https://github.com/Siskin-framework/Rebol-BlurHash
	Purpose: {
		Wolt's BlurHash - a compact text representation of a placeholder
		for an image.

		Data only - never evaluated. The C header (gen-blurhash.h) and the
		command table (gen-blurhash.c) are generated from this file by
		make-extension.r3.
	}
]

;; ---------------------------------------------------------------------------
;; Commands. Order is significant - it fixes the command indices.
;; The `_init` command is injected as the first one by the generator.
commands: [
	encode: [
		"Encode an image using BlurHash algorithm"
		img [image!] "Source image"
	]
	decode: [
		"Decode BlurHash string to an image (none if the hash is not valid)"
		text  [any-string! binary!] "Textual image representation"
		image [image! pair!]        "Output image or size of the new image"
		/contrast
		 punch [integer!] "The factor to improve the contrast, default = 1"
	]
]
