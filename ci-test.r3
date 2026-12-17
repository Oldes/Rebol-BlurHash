Rebol [
	Title:   "Rebol/BlurHash extension CI test"
	Needs:   3.22.5
	Purpose: {
		Exercises both commands and every way they can refuse a call. The
		expected hashes and pixels were produced by another implementation
		(Python's `blurhash`), because swapped color channels survive a round
		trip unnoticed.

		Usage:
			r3 ci-test.r3            ;; full run
			r3 ci-test.r3 --quick    ;; skips the recycle loop

		When the host has the JPEG and PNG codecs, it also writes
		%test/koule-blur-1.png and %test/koule-blur-2.png, to be checked
		visually.

		Exits with 1 if any assertion failed, so it can gate CI.
	}
]

print ["Running test on Rebol build:" mold to-block system/build]
system/options/quiet: false
system/options/log/rebol: 4

if CI?: any [
	"true" = get-env "CI"
	"true" = get-env "GITHUB_ACTIONS"
	"true" = get-env "TRAVIS"
	"true" = get-env "CIRCLECI"
	"true" = get-env "GITLAB_CI"
][
	;; configure modules location for the CI test
	system/options/modules: dirize to-rebol-file any [
		get-env 'REBOL_MODULES_DIR
		what-dir
	]
]

;; Honour an explicit directory outside CI as well, so a local run can be
;; pointed at the build output without pretending to be a CI runner.
if all [not CI?  modules-dir: get-env 'REBOL_MODULES_DIR][
	system/options/modules: dirize to-rebol-file modules-dir
]

blurhash: import blurhash

print as-yellow "Content of the module..."
? blurhash

;;=============================================================================
;; Minimal self-contained harness
;;=============================================================================

test-count: 0
fail-count: 0
skip-count: 0
failed: copy []

group: func ["Starts a named group of tests" name [string!]][
	print ajoin [lf as-yellow "== " as-yellow name]
]

;; NOTE: plain `func` with explicit locals - `function` would collect the
;; counter set-words as locals and the totals would never move.
;;
;; A test block must EVALUATE to true; anything else counts as a failure and
;; is printed as the detail, so a check can hand back a string saying what
;; went wrong. Never use `return` inside one - it would return from
;; `--test--` itself and the result would never be counted.
--test--: func [
	"Passes when the code block evaluates to true"
	name [string!]
	code [block!]
	/local result
][
	test-count: test-count + 1
	result: try code
	case [
		error? :result [
			fail-count: fail-count + 1
			append failed name
			print [as-red "[FAIL]" name]
			print [as-red "      " mold/flat :result]
		]
		:result = true [
			print [as-green "[ ok ]" name]
		]
		true [
			fail-count: fail-count + 1
			append failed name
			print [as-red "[FAIL]" name "=>" mold/flat/part :result 60]
		]
	]
	:result
]

--skip--: func ["Counts a test which cannot run here" name [string!]][
	skip-count: skip-count + 1
	print [as-purple "[skip]" name]
]

--rejects--: func [
	"Checks that the code is refused with an error"
	label [string!]
	code  [block!]
][
	--test-- ajoin [label " is refused"] compose/only [error? try (code)]
]

;; Compares a result with what it should be and hands back the actual value
;; when they differ, so the failure line shows it.
is?: func ["Compares a value with the expected one" value expected][
	any [value == expected  ajoin ["got " mold/flat value]]
]

summary: does [
	print ajoin [lf as-yellow "-----------------------------------------------------------------------------"]
	print [
		"tests:" test-count
		as-green ajoin ["passed: " test-count - fail-count - skip-count]
		either fail-count > 0 [as-red ajoin ["failed: " fail-count]][ajoin ["failed: " fail-count]]
		as-purple ajoin ["skipped: " skip-count]
	]
	if fail-count > 0 [
		print as-red ajoin ["^/Failed tests:^/  " mold/flat failed]
	]
	print ""
	quit/return either fail-count > 0 [1][0]
]

;;=============================================================================
;; Options and fixtures
;;=============================================================================

quick?: did find system/options/args "--quick" ;; skip the recycle loop

;; A 40x24 gradient.
img: make image! 40x24
repeat y 24 [
	repeat x 40 [
		poke img (y - 1 * 40) + x as-color (x * 6) (y * 10) 128
	]
]
orig: copy img
hash: "KtGu?j2swxl}WWjtgJfjfQ"

;; 8x8 images of a single color.
hash-red:  "KfTI:j|cfQ|csUfQfQfQfQ"
hash-blue: "Kf0036fZfQfZfTfQfQfQfQ"

;; Compares colors with a tolerance, because the decoder uses floats.
near?: func [a [tuple! none!] b [tuple!]][
	unless a [return false]
	repeat i 4 [if 2 < abs a/:i - b/:i [return false]]
	true
]

;;=============================================================================
group "Module surface"
;;=============================================================================

--test-- "module imported"     [module? blurhash]
--test-- "encode is a command" [command? :blurhash/encode]
--test-- "decode is a command" [command? :blurhash/decode]
--test-- "the generated _init command is hidden" [none? in blurhash '_init]

;;=============================================================================
group "Encode"
;;=============================================================================

--test-- "an image is encoded"              [hash == blurhash/encode img]
--test-- "a red image is encoded"           [hash-red  == blurhash/encode make image! [8x8 255.0.0]]
--test-- "a blue image is encoded"          [hash-blue == blurhash/encode make image! [8x8 0.0.255]]
--test-- "the source image is not modified" [orig = img]
--test-- "the whole image is encoded, whatever its index is" [
	hash == blurhash/encode skip img 100
]
--test-- "the result is a new string each time" [
	a: blurhash/encode img
	b: blurhash/encode make image! 8x8
	all [hash == a  a <> b]
]
--test-- "one pixel image is encoded" [22 = length? blurhash/encode make image! 1x1]
--rejects-- "an image with no pixels"  [blurhash/encode make image! 0x0]
--rejects-- "an image with no width"   [blurhash/encode make image! 0x5]

;;=============================================================================
group "Decode"
;;=============================================================================

--test-- "decoded to a new image" [
	out: blurhash/decode hash 32x16
	all [image? out  32x16 = out/size  head? out  512 = length? out]
]
--test-- "decoded pixels" [
	all [
		near? pick out 1   35.55.137.255
		near? pick out 32  221.14.128.255
		near? pick out 481 23.219.128.255
		near? pick out 512 210.212.119.255
	]
]
--test-- "a red hash is decoded to red"   [near? first blurhash/decode hash-red  8x8 255.0.0.255]
--test-- "a blue hash is decoded to blue" [near? first blurhash/decode hash-blue 8x8 0.0.255.255]
--test-- "decoded into an existing image" [
	target: make image! 32x16
	all [
		same? target blurhash/decode hash target
		out = target
	]
]
--test-- "decoded into the whole image, whatever its index is" [
	target: make image! 32x16
	result: blurhash/decode hash skip target 10
	all [head? result  out = target]
]
--test-- "the hash may be any string or binary" [
	all [
		out = blurhash/decode to binary! hash 32x16
		out = blurhash/decode to file!   hash 32x16
		out = blurhash/decode as ref!    hash 32x16
	]
]
--test-- "the hash is used from its index" [
	out = blurhash/decode skip join "xxx" hash 3 32x16
]
--test-- "the hash may be a slice" [
	out = blurhash/decode slice join hash "xxx" length? hash 32x16
]
--test-- "fractional size is rounded" [
	out = blurhash/decode hash 31.6x16.4
]
--test-- "/contrast changes the result" [
	out <> blurhash/decode/contrast hash 32x16 3
]
--test-- "/contrast 1 is the default" [
	out = blurhash/decode/contrast hash 32x16 1
]
--test-- "/contrast lower than 1 is taken as 1" [
	all [
		out = blurhash/decode/contrast hash 32x16 0
		out = blurhash/decode/contrast hash 32x16 -5
	]
]
--test-- "the longest hash (9x9 components)" [
	image? blurhash/decode append/dup copy "|" #"0" 165 8x8
]

;;=============================================================================
group "Invalid input"
;;=============================================================================

foreach [label text] reduce [
	"an empty hash"                  ""
	"a hash at its tail"             tail hash
	"a too short hash"               "KRG"
	"a truncated hash"               copy/part hash 21
	"a hash with an extra character" join hash "x"
	"a hash with an invalid size"    join {"} next hash
	"a hash with an invalid character" join copy/part hash 21 {"}
	"a too long text"                append/dup copy "" #"0" 5000
][
	--test-- ajoin [label " gives none"] compose [none? blurhash/decode (text) 8x8]
]
--test-- "an invalid hash leaves the target image alone" [
	target: copy img
	all [none? blurhash/decode join copy/part hash 21 {"} target  orig = target]
]

--rejects-- "zero size"            [blurhash/decode hash 0x0]
--rejects-- "zero height"          [blurhash/decode hash 8x0]
--rejects-- "negative size"        [blurhash/decode hash -8x8]
--rejects-- "too big size"         [blurhash/decode hash 65536x1]
--test-- "a refused size is an invalid-arg error" [
	e: try [blurhash/decode hash 0x0]
	all [error? e  e/id = 'invalid-arg]
]
--test-- "a protected image is not modified" [
	target: protect copy img
	e: try [blurhash/decode hash target]
	all [error? e  e/id = 'protected  orig = target]
]

;;=============================================================================
group "Repeated use and recycling"
;;=============================================================================

either quick? [
	--skip-- "100 round trips with a recycle between them (--quick)"
][
	--test-- "100 round trips with a recycle between them" [
		ok: true
		loop 100 [
			unless all [
				hash == h: blurhash/encode img
				out = blurhash/decode h 32x16
			][ ok: false ]
			recycle
		]
		ok
	]
]

;;=============================================================================
group "Images for a visual check"
;;=============================================================================

either all [select system/codecs 'jpeg  select system/codecs 'png][
	image: load %test/koule.jpg
	print ["Encoding image of size" as-green image/size]
	time: dt [h: blurhash/encode image]
	print ["Result:" as-green mold h "in time:" as-yellow time]
	--test-- "the hash of %test/koule.jpg" [22 = length? h]

	time: dt [blured: blurhash/decode h 512x512]
	print ["Decoded to 512x512 in time:" as-yellow time]
	save %test/koule-blur-1.png blured

	time: dt [blured: resize blurhash/decode h 32x32 512x512]
	print ["Decoded to 32x32 and resized to 512x512 in time:" as-yellow time]
	save %test/koule-blur-2.png blured
][
	--skip-- "encoding of %test/koule.jpg (no JPEG or PNG codec in this host)"
]

summary
