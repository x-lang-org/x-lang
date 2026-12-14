// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/ycbcr_test.go
module image

import image.color
import testing

export function test_y_cb_cr(t: &testing::T) {
    let rects: [Rectangle] = [
        rect(0, 0, 16, 16), rect(1, 0, 16, 16), rect(0, 1, 16, 16), rect(1, 1, 16, 16),
        rect(1, 1, 15, 16), rect(1, 1, 16, 15), rect(1, 1, 15, 15), rect(2, 3, 14, 15),
        rect(7, 0, 7, 16), rect(0, 8, 16, 8), rect(0, 0, 10, 11), rect(5, 6, 16, 16),
        rect(7, 7, 8, 8), rect(7, 8, 8, 9), rect(8, 7, 9, 8), rect(8, 8, 9, 9), rect(7, 7, 17, 17),
        rect(8, 8, 17, 17), rect(9, 9, 17, 17), rect(10, 10, 17, 17)
    ]
    let subsample_ratios: [YCbCrSubsampleRatio] = [
        Y_CB_CR_SUBSAMPLE_RATIO444, Y_CB_CR_SUBSAMPLE_RATIO422, Y_CB_CR_SUBSAMPLE_RATIO420,
        Y_CB_CR_SUBSAMPLE_RATIO440, Y_CB_CR_SUBSAMPLE_RATIO411, Y_CB_CR_SUBSAMPLE_RATIO410
    ]
    let deltas: [Point] = [pt(0, 0), pt(1000, 1001), pt(5001, -400), pt(-701, -801)]
    for r in rects {
        for subsample_ratio in subsample_ratios {
            for delta in deltas {
                test_y_cb_cr_inner(t, r, subsample_ratio, delta)
            }
        }
        if testing::short() {
            break
        }
    }
}

function test_y_cb_cr_inner(mutable t: &testing::T, r: Rectangle, subsample_ratio: YCbCrSubsampleRatio, delta: Point) {
    let r1 = r.add(delta)
    let mutable m = new_y_cb_cr(r1, subsample_ratio)
    if m.y.length() > 100 * 100 {
        t.common.errorf("r=%v, subsampleRatio=%v, delta=%v: image buffer is too large", r, subsample_ratio, delta)
        return
    }
    {
        let mutable y = r1.min.y
        while y < r1.max.y {
            {
                let mutable x = r1.min.x
                while x < r1.max.x {
                    let yi = m.y_offset(x, y)
                    let ci = m.c_offset(x, y)
                    m.y[yi] = (16 * y + x) as uint8
                    m.cb[ci] = (y + 16 * x) as uint8
                    m.cr[ci] = (y + 16 * x) as uint8
                    x += 1
                }
            }
            y += 1
        }
    }
    {
        let mutable y0 = delta.y + 3
        while y0 < delta.y + 7 {
            {
                let mutable y1 = delta.y + 8
                while y1 < delta.y + 13 {
                    {
                        let mutable x0 = delta.x + 3
                        while x0 < delta.x + 7 {
                            {
                                let mutable x1 = delta.x + 8
                                while x1 < delta.x + 13 {
                                    let sub_rect = rect(x0, y0, x1, y1)
                                    let mutable sub = assert_as<&YCbCr>(m.sub_image(sub_rect))
                                    {
                                        let mutable y = sub.rect.min.y
                                        while y < sub.rect.max.y {
                                            {
                                                let mutable x = sub.rect.min.x
                                                while x < sub.rect.max.x {
                                                    let color0 = assert_as<color::YCbCr>(m.at(x, y))
                                                    let color1 = assert_as<color::YCbCr>(sub.at(x, y))
                                                    if color0 != color1 {
                                                        t.common.errorf("r=%v, subsampleRatio=%v, delta=%v, x=%d, y=%d, color0=%v, color1=%v", r, subsample_ratio, delta, x, y, color0, color1)
                                                        return
                                                    }
                                                    x += 1
                                                }
                                            }
                                            y += 1
                                        }
                                    }
                                    x1 += 1
                                }
                            }
                            x0 += 1
                        }
                    }
                    y1 += 1
                }
            }
            y0 += 1
        }
    }
}

export function test_y_cb_cr_slices_dont_overlap(mutable t: &testing::T) {
    let m = new_y_cb_cr(rect(0, 0, 8, 8), Y_CB_CR_SUBSAMPLE_RATIO420)
    let names = ["Y", "Cb", "Cr"]
    let slices: [[byte]] = [m.y[..<m.y.capacity()], m.cb[..<m.cb.capacity()], m.cr[..<m.cr.capacity()]]
    for (i, slice) in slices {
        let want = (10 + i) as uint8
        for j in 0..<slice.length() {
            slice[j] = want
        }
    }
    for (i, slice) in slices {
        let want = (10 + i) as uint8
        for (j, got) in slice {
            if got != want {
                t.common.fatalf("m.%s[%d]: got %d, want %d", names[i], j, got, want)
            }
        }
    }
}
