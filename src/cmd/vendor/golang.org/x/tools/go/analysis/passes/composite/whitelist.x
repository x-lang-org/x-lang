// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/composite/whitelist.x
module composite

// unkeyed_literal is a white list of types in the standard packages
// that are used with unkeyed literals we deem to be acceptable.
let unkeyed_literal: {string: boolean} = {
    "image/color.Alpha16": true,
    "image/color.Alpha": true,
    "image/color.CMYK": true,
    "image/color.Gray16": true,
    "image/color.Gray": true,
    "image/color.NRGBA64": true,
    "image/color.NRGBA": true,
    "image/color.NYCbCrA": true,
    "image/color.RGBA64": true,
    "image/color.RGBA": true,
    "image/color.YCbCr": true,
    "image.Point": true,
    "image.Rectangle": true,
    "image.Uniform": true,
    "unicode.Range16": true,
    "unicode.Range32": true,
    "testing.InternalBenchmark": true,
    "testing.InternalExample": true,
    "testing.InternalTest": true,
    "testing.InternalFuzzTarget": true,
}
