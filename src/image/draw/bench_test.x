// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/draw/bench_test.go
module draw

import image
import image.color
import reflect
import testing

const DSTW = 640

const DSTH = 480

const SRCW = 400

const SRCH = 300

let palette: color::Palette = [color::black, color::white]

// bench benchmarks drawing src and mask images onto a dst image with the
// given op and the color models to create those images from.
// The created images' pixels are initialized to non-zero values.
function bench(mutable b: &testing::B, dcm: color::Model, scm: color::Model, mcm: color::Model, op: Op) {
    b.stop_timer()
    let mutable dst: Image = nil
    when dcm is {
        color::rgba_model => {
            let mutable dst1 = image::new_rgba(image::rect(0, 0, DSTW, DSTH))
            {
                let mutable y = 0
                while y < DSTH {
                    {
                        let mutable x = 0
                        while x < DSTW {
                            dst1.set_rgba(x, y, color::RGBA { r: (5 * x % 0x100) as uint8, g: (7 * y % 0x100) as uint8, b: ((7 * x + 5 * y) % 0x100) as uint8, a: 0xff })
                            x += 1
                        }
                    }
                    y += 1
                }
            }
            dst = dst1
        }
        color::rgba64_model => {
            let mutable dst1 = image::new_rgba64(image::rect(0, 0, DSTW, DSTH))
            {
                let mutable y = 0
                while y < DSTH {
                    {
                        let mutable x = 0
                        while x < DSTW {
                            dst1.set_rgba64(x, y, color::RGBA64 {
                                r: (53 * x % 0x10000) as uint16,
                                g: (59 * y % 0x10000) as uint16,
                                b: ((59 * x + 53 * y) % 0x10000) as uint16,
                                a: 0xffff,
                            })
                            x += 1
                        }
                    }
                    y += 1
                }
            }
            dst = dst1
        }
        _ => {
            if reflect::deep_equal(dcm, palette) {
                let mutable dst1 = image::new_paletted(image::rect(0, 0, DSTW, DSTH), palette)
                {
                    let mutable y = 0
                    while y < DSTH {
                        {
                            let mutable x = 0
                            while x < DSTW {
                                dst1.set_color_index(x, y, ((x ^ y) as uint8) & 1)
                                x += 1
                            }
                        }
                        y += 1
                    }
                }
                dst = dst1
            } else {
                b.common.fatal("unknown destination color model", dcm)
            }
        }
    }
    let mutable src: image::Image = nil
    when scm is {
        nil => {
            src = &image::Uniform { c: color::RGBA { r: 0x11, g: 0x22, b: 0x33, a: 0x44 } }
        }
        color::cmyk_model => {
            let mutable src1 = image::new_cmyk(image::rect(0, 0, SRCW, SRCH))
            {
                let mutable y = 0
                while y < SRCH {
                    {
                        let mutable x = 0
                        while x < SRCW {
                            src1.set_cmyk(x, y, color::CMYK {
                                c: (13 * x % 0x100) as uint8,
                                m: (11 * y % 0x100) as uint8,
                                y: ((11 * x + 13 * y) % 0x100) as uint8,
                                k: ((31 * x + 37 * y) % 0x100) as uint8,
                            })
                            x += 1
                        }
                    }
                    y += 1
                }
            }
            src = src1
        }
        color::gray_model => {
            let mutable src1 = image::new_gray(image::rect(0, 0, SRCW, SRCH))
            {
                let mutable y = 0
                while y < SRCH {
                    {
                        let mutable x = 0
                        while x < SRCW {
                            src1.set_gray(x, y, color::Gray { y: ((11 * x + 13 * y) % 0x100) as uint8 })
                            x += 1
                        }
                    }
                    y += 1
                }
            }
            src = src1
        }
        color::rgba_model => {
            let mutable src1 = image::new_rgba(image::rect(0, 0, SRCW, SRCH))
            {
                let mutable y = 0
                while y < SRCH {
                    {
                        let mutable x = 0
                        while x < SRCW {
                            src1.set_rgba(x, y, color::RGBA {
                                r: (13 * x % 0x80) as uint8,
                                g: (11 * y % 0x80) as uint8,
                                b: ((11 * x + 13 * y) % 0x80) as uint8,
                                a: 0x7f,
                            })
                            x += 1
                        }
                    }
                    y += 1
                }
            }
            src = src1
        }
        color::rgba64_model => {
            let mutable src1 = image::new_rgba64(image::rect(0, 0, SRCW, SRCH))
            {
                let mutable y = 0
                while y < SRCH {
                    {
                        let mutable x = 0
                        while x < SRCW {
                            src1.set_rgba64(x, y, color::RGBA64 {
                                r: (103 * x % 0x8000) as uint16,
                                g: (101 * y % 0x8000) as uint16,
                                b: ((101 * x + 103 * y) % 0x8000) as uint16,
                                a: 0x7fff,
                            })
                            x += 1
                        }
                    }
                    y += 1
                }
            }
            src = src1
        }
        color::nrgba_model => {
            let mutable src1 = image::new_nrgba(image::rect(0, 0, SRCW, SRCH))
            {
                let mutable y = 0
                while y < SRCH {
                    {
                        let mutable x = 0
                        while x < SRCW {
                            src1.set_nrgba(x, y, color::NRGBA {
                                r: (13 * x % 0x100) as uint8,
                                g: (11 * y % 0x100) as uint8,
                                b: ((11 * x + 13 * y) % 0x100) as uint8,
                                a: 0x7f,
                            })
                            x += 1
                        }
                    }
                    y += 1
                }
            }
            src = src1
        }
        color::y_cb_cr_model => {
            let mutable yy = ([uint8])::with_length(SRCW * SRCH)
            let mutable cb = ([uint8])::with_length(SRCW * SRCH)
            let mutable cr = ([uint8])::with_length(SRCW * SRCH)
            for i in 0..<yy.length() {
                yy[i] = (3 * i % 0x100) as uint8
                cb[i] = (5 * i % 0x100) as uint8
                cr[i] = (7 * i % 0x100) as uint8
            }
            src = &image::YCbCr {
                y: yy,
                cb: cb,
                cr: cr,
                y_stride: SRCW,
                c_stride: SRCW,
                subsample_ratio: image::Y_CB_CR_SUBSAMPLE_RATIO444,
                rect: image::rect(0, 0, SRCW, SRCH),
            }
        }
        _ => {
            b.common.fatal("unknown source color model", scm)
        }
    }
    let mutable mask: image::Image = nil
    when mcm is {
        nil => {
        }
        color::alpha_model => {
            let mutable mask1 = image::new_alpha(image::rect(0, 0, SRCW, SRCH))
            {
                let mutable y = 0
                while y < SRCH {
                    {
                        let mutable x = 0
                        while x < SRCW {
                            let a = ((23 * x + 29 * y) % 0x100) as uint8
                            if a >= 0xc0 {
                                mask1.set_alpha(x, y, color::Alpha { a: a })
                            }
                            x += 1
                        }
                    }
                    y += 1
                }
            }
            mask = mask1
        }
        _ => {
            b.common.fatal("unknown mask color model", mcm)
        }
    }
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            let x = 3 * i % (DSTW - SRCW)
            let y = 7 * i % (DSTH - SRCH)
            draw_mask(dst, dst.bounds().add(image::pt(x, y)), src, image::Point {}, mask, image::Point {}, op)
            i += 1
        }
    }
}

export function benchmark_fill_over(b: &testing::B) {
    bench(b, color::rgba_model, nil, nil, OVER)
}

export function benchmark_fill_src(b: &testing::B) {
    bench(b, color::rgba_model, nil, nil, SRC)
}

export function benchmark_copy_over(b: &testing::B) {
    bench(b, color::rgba_model, color::rgba_model, nil, OVER)
}

export function benchmark_copy_src(b: &testing::B) {
    bench(b, color::rgba_model, color::rgba_model, nil, SRC)
}

export function benchmark_nrgba_over(b: &testing::B) {
    bench(b, color::rgba_model, color::nrgba_model, nil, OVER)
}

export function benchmark_nrgba_src(b: &testing::B) {
    bench(b, color::rgba_model, color::nrgba_model, nil, SRC)
}

export function benchmark_y_cb_cr(b: &testing::B) {
    bench(b, color::rgba_model, color::y_cb_cr_model, nil, OVER)
}

export function benchmark_gray(b: &testing::B) {
    bench(b, color::rgba_model, color::gray_model, nil, OVER)
}

export function benchmark_cmyk(b: &testing::B) {
    bench(b, color::rgba_model, color::cmyk_model, nil, OVER)
}

export function benchmark_glyph_over(b: &testing::B) {
    bench(b, color::rgba_model, nil, color::alpha_model, OVER)
}

export function benchmark_rgba_mask_over(b: &testing::B) {
    bench(b, color::rgba_model, color::rgba_model, color::alpha_model, OVER)
}

export function benchmark_gray_mask_over(b: &testing::B) {
    bench(b, color::rgba_model, color::gray_model, color::alpha_model, OVER)
}

export function benchmark_rgba64_image_mask_over(b: &testing::B) {
    bench(b, color::rgba_model, color::rgba64_model, color::alpha_model, OVER)
}

export function benchmark_rgba(b: &testing::B) {
    bench(b, color::rgba_model, color::rgba64_model, nil, SRC)
}

export function benchmark_paletted_fill(b: &testing::B) {
    bench(b, palette, nil, nil, SRC)
}

export function benchmark_paletted_rgba(b: &testing::B) {
    bench(b, palette, color::rgba_model, nil, SRC)
}

export function benchmark_generic_over(b: &testing::B) {
    bench(b, color::rgba64_model, color::rgba64_model, nil, OVER)
}

export function benchmark_generic_mask_over(b: &testing::B) {
    bench(b, color::rgba64_model, color::rgba64_model, color::alpha_model, OVER)
}

export function benchmark_generic_src(b: &testing::B) {
    bench(b, color::rgba64_model, color::rgba64_model, nil, SRC)
}

export function benchmark_generic_mask_src(b: &testing::B) {
    bench(b, color::rgba64_model, color::rgba64_model, color::alpha_model, SRC)
}
