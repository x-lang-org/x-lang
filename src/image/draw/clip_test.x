// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/draw/clip_test.go
module draw

import image
import testing

struct ClipTest {
    desc: string,
    r: image::Rectangle,
    dr: image::Rectangle,
    sr: image::Rectangle,
    mr: image::Rectangle,
    sp: image::Point,
    mp: image::Point,
    nil_mask: boolean,
    r0: image::Rectangle,
    sp0: image::Point,
    mp0: image::Point,
}

let clip_tests: [ClipTest] = [ClipTest {
    desc: "basic",
    r: image::rect(0, 0, 100, 100),
    dr: image::rect(0, 0, 100, 100),
    sr: image::rect(0, 0, 100, 100),
    mr: image::Rectangle {},
    sp: image::Point {},
    mp: image::Point {},
    nil_mask: true,
    r0: image::rect(0, 0, 100, 100),
    sp0: image::Point {},
    mp0: image::Point {},
}, ClipTest {
    desc: "clip dr",
    r: image::rect(0, 0, 100, 100),
    dr: image::rect(40, 40, 60, 60),
    sr: image::rect(0, 0, 100, 100),
    mr: image::Rectangle {},
    sp: image::Point {},
    mp: image::Point {},
    nil_mask: true,
    r0: image::rect(40, 40, 60, 60),
    sp0: image::pt(40, 40),
    mp0: image::Point {},
}, ClipTest {
    desc: "clip sr",
    r: image::rect(0, 0, 100, 100),
    dr: image::rect(0, 0, 100, 100),
    sr: image::rect(20, 20, 80, 80),
    mr: image::Rectangle {},
    sp: image::Point {},
    mp: image::Point {},
    nil_mask: true,
    r0: image::rect(20, 20, 80, 80),
    sp0: image::pt(20, 20),
    mp0: image::Point {},
}, ClipTest {
    desc: "clip dr and sr",
    r: image::rect(0, 0, 100, 100),
    dr: image::rect(0, 0, 50, 100),
    sr: image::rect(20, 20, 80, 80),
    mr: image::Rectangle {},
    sp: image::Point {},
    mp: image::Point {},
    nil_mask: true,
    r0: image::rect(20, 20, 50, 80),
    sp0: image::pt(20, 20),
    mp0: image::Point {},
}, ClipTest {
    desc: "clip dr and sr, sp outside sr (top-left)",
    r: image::rect(0, 0, 100, 100),
    dr: image::rect(0, 0, 50, 100),
    sr: image::rect(20, 20, 80, 80),
    mr: image::Rectangle {},
    sp: image::pt(15, 8),
    mp: image::Point {},
    nil_mask: true,
    r0: image::rect(5, 12, 50, 72),
    sp0: image::pt(20, 20),
    mp0: image::Point {},
}, ClipTest {
    desc: "clip dr and sr, sp outside sr (middle-left)",
    r: image::rect(0, 0, 100, 100),
    dr: image::rect(0, 0, 50, 100),
    sr: image::rect(20, 20, 80, 80),
    mr: image::Rectangle {},
    sp: image::pt(15, 66),
    mp: image::Point {},
    nil_mask: true,
    r0: image::rect(5, 0, 50, 14),
    sp0: image::pt(20, 66),
    mp0: image::Point {},
}, ClipTest {
    desc: "clip dr and sr, sp outside sr (bottom-left)",
    r: image::rect(0, 0, 100, 100),
    dr: image::rect(0, 0, 50, 100),
    sr: image::rect(20, 20, 80, 80),
    mr: image::Rectangle {},
    sp: image::pt(15, 91),
    mp: image::Point {},
    nil_mask: true,
    r0: image::Rectangle {},
    sp0: image::pt(15, 91),
    mp0: image::Point {},
}, ClipTest {
    desc: "clip dr and sr, sp inside sr",
    r: image::rect(0, 0, 100, 100),
    dr: image::rect(0, 0, 50, 100),
    sr: image::rect(20, 20, 80, 80),
    mr: image::Rectangle {},
    sp: image::pt(44, 33),
    mp: image::Point {},
    nil_mask: true,
    r0: image::rect(0, 0, 36, 47),
    sp0: image::pt(44, 33),
    mp0: image::Point {},
}, ClipTest {
    desc: "basic mask",
    r: image::rect(0, 0, 80, 80),
    dr: image::rect(20, 0, 100, 80),
    sr: image::rect(0, 0, 50, 49),
    mr: image::rect(0, 0, 46, 47),
    sp: image::Point {},
    mp: image::Point {},
    nil_mask: false,
    r0: image::rect(20, 0, 46, 47),
    sp0: image::pt(20, 0),
    mp0: image::pt(20, 0),
}, ClipTest {
    desc: "clip sr and mr",
    r: image::rect(0, 0, 100, 100),
    dr: image::rect(0, 0, 100, 100),
    sr: image::rect(23, 23, 55, 86),
    mr: image::rect(44, 44, 87, 58),
    sp: image::pt(10, 10),
    mp: image::pt(11, 11),
    nil_mask: false,
    r0: image::rect(33, 33, 45, 47),
    sp0: image::pt(43, 43),
    mp0: image::pt(44, 44),
}]

export function test_clip(mutable t: &testing::T) {
    let mutable dst0 = image::new_rgba(image::rect(0, 0, 100, 100))
    let mutable src0 = image::new_rgba(image::rect(0, 0, 100, 100))
    let mutable mask0 = image::new_rgba(image::rect(0, 0, 100, 100))
    for c in clip_tests {
        let dst = assert_as<&image::RGBA>(dst0.sub_image(c.dr))
        let src = assert_as<&image::RGBA>(src0.sub_image(c.sr))
        let mutable r = c.r
        let mutable sp = c.sp
        let mutable mp = c.mp
        if c.nil_mask {
            clip(dst, &r, src, &sp, nil, nil)
        } else {
            clip(dst, &r, src, &sp, mask0.sub_image(c.mr), &mp)
        }
        if not c.r0.eq(r) {
            t.common.errorf("%s: clip rectangle want %v got %v", c.desc, c.r0, r)
            continue
        }
        if not c.sp0.eq(sp) {
            t.common.errorf("%s: sp want %v got %v", c.desc, c.sp0, sp)
            continue
        }
        if not c.nil_mask {
            if not c.mp0.eq(mp) {
                t.common.errorf("%s: mp want %v got %v", c.desc, c.mp0, mp)
                continue
            }
        }
        if not r.in(c.dr) {
            t.common.errorf("%s: c.dr %v does not contain r %v", c.desc, c.dr, r)
        }
        let sr = r.add(c.sp.sub(c.dr.min))
        if not sr.in(c.sr) {
            t.common.errorf("%s: c.sr %v does not contain sr %v", c.desc, c.sr, sr)
        }
        if not c.nil_mask {
            let mr = r.add(c.mp.sub(c.dr.min))
            if not mr.in(c.mr) {
                t.common.errorf("%s: c.mr %v does not contain mr %v", c.desc, c.mr, mr)
            }
        }
    }
}
