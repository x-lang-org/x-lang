// SVG pan and zoom library.
// See copyright notice in string constant below.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/third_party/svgpan/svgpan.go
module svgpan

import embed as _

//go:embed svgpan.js
export let mutable js_source: string = ""
