// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/decode_test.go
module image_test

import bufio
import fmt
import image
import image.color
import os
import testing
import image.gif as _
import image.jpeg as _
import image.png as _

struct ImageTest {
    golden_filename: string,
    filename: string,
    tolerance: integer,
}

let image_tests: [ImageTest] = [
    ImageTest { golden_filename: "testdata/video-001.png", filename: "testdata/video-001.png", tolerance: 0 },
    ImageTest { golden_filename: "testdata/video-001.png", filename: "testdata/video-001.gif", tolerance: 64 << 8 },
    ImageTest { golden_filename: "testdata/video-001.png", filename: "testdata/video-001.interlaced.gif", tolerance: 64 << 8 },
    ImageTest { golden_filename: "testdata/video-001.png", filename: "testdata/video-001.5bpp.gif", tolerance: 128 << 8 },
    ImageTest { golden_filename: "testdata/video-001.png", filename: "testdata/video-001.jpeg", tolerance: 8 << 8 },
    ImageTest { golden_filename: "testdata/video-001.png", filename: "testdata/video-001.progressive.jpeg", tolerance: 8 << 8 },
    ImageTest { golden_filename: "testdata/video-001.221212.png", filename: "testdata/video-001.221212.jpeg", tolerance: 8 << 8 },
    ImageTest { golden_filename: "testdata/video-001.cmyk.png", filename: "testdata/video-001.cmyk.jpeg", tolerance: 8 << 8 },
    ImageTest { golden_filename: "testdata/video-001.rgb.png", filename: "testdata/video-001.rgb.jpeg", tolerance: 8 << 8 },
    ImageTest { golden_filename: "testdata/video-001.progressive.truncated.png", filename: "testdata/video-001.progressive.truncated.jpeg", tolerance: 8 << 8 },
    ImageTest { golden_filename: "testdata/video-005.gray.png", filename: "testdata/video-005.gray.jpeg", tolerance: 8 << 8 },
    ImageTest { golden_filename: "testdata/video-005.gray.png", filename: "testdata/video-005.gray.png", tolerance: 0 }
]

function decode(filename: string) -> (image::Image, string, Error) {
    let (mutable f, err) = os::open(filename)
    if err != nil {
        return (nil, "", err)
    }
    defer f.close()
    return image::decode(bufio::new_reader(f))
}

function decode_config(filename: string) -> (image::Config, string, Error) {
    let (mutable f, err) = os::open(filename)
    if err != nil {
        return (image::Config {}, "", err)
    }
    defer f.close()
    return image::decode_config(bufio::new_reader(f))
}

function delta(u0: uint32, u1: uint32) -> integer {
    let d = (u0 as integer) - (u1 as integer)
    if d < 0 {
        return -d
    }
    return d
}

function within_tolerance(c0: color::Color, c1: color::Color, tolerance: integer) -> boolean {
    let (r0, g0, b0, a0) = c0.rgba()
    let (r1, g1, b1, a1) = c1.rgba()
    let r = delta(r0, r1)
    let g = delta(g0, g1)
    let b = delta(b0, b1)
    let a = delta(a0, a1)
    return r <= tolerance and g <= tolerance and b <= tolerance and a <= tolerance
}

export function test_decode(mutable t: &testing::T) {
    let rgba = function(c: color::Color) -> string {
        let (r, g, b, a) = c.rgba()
        return fmt::sprintf("rgba = 0x%04x, 0x%04x, 0x%04x, 0x%04x for %T%v", r, g, b, a, c, c)
    }
    let mutable golden = ({string: image::Image})::new()
    label 'loop:
    for it in image_tests {
        let mutable g = golden[it.golden_filename]
        if g == nil {
            let mutable err: Error = nil
            (g, _, err) = decode(it.golden_filename)
            if err != nil {
                t.common.errorf("%s: %v", it.golden_filename, err)
                continue 'loop
            }
            golden[it.golden_filename] = g
        }
        let (m, image_format, mutable err) = decode(it.filename)
        if err != nil {
            t.common.errorf("%s: %v", it.filename, err)
            continue 'loop
        }
        let b = g.bounds()
        if not b.eq(m.bounds()) {
            t.common.errorf("%s: got bounds %v want %v", it.filename, m.bounds(), b)
            continue 'loop
        }
        {
            let mutable y = b.min.y
            while y < b.max.y {
                {
                    let mutable x = b.min.x
                    while x < b.max.x {
                        if not within_tolerance(g.at(x, y), m.at(x, y), it.tolerance) {
                            t.common.errorf("%s: at (%d, %d):\ngot  %v\nwant %v", it.filename, x, y, rgba(m.at(x, y)), rgba(g.at(x, y)))
                            continue 'loop
                        }
                        x += 1
                    }
                }
                y += 1
            }
        }
        if image_format == "gif" {
            continue
        }
        let mutable c = image::Config {}
        (c, _, err) = decode_config(it.filename)
        if err != nil {
            t.common.errorf("%s: %v", it.filename, err)
            continue 'loop
        }
        if m.color_model() != c.color_model {
            t.common.errorf("%s: color models differ", it.filename)
            continue 'loop
        }
    }
}
