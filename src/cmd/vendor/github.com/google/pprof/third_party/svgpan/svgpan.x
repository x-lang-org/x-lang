// SVG pan and zoom library.
// See copyright notice in string constant below.

// X 0.0.1 — src/cmd/vendor/github.com/google/pprof/third_party/svgpan/svgpan.x
module svgpan

import embed as _

//x:embed svgpan.js
export let mutable js_source: string
