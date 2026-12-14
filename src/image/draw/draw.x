// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package draw provides image composition functions.
//
// See "The Go image/draw package" for an introduction to this package:
// https://golang.org/doc/articles/image_draw.html

// Translated from go1.27.5 src/image/draw/draw.go
module draw

import image
import image.color
import image.internal.imageutil

// M is the maximum color value returned by image.Color.RGBA.
const M = (1 << 16) - 1

// Image is an image.Image with a Set method to change a single pixel.
export interface Image extends image::Image {
    function set(x: integer, y: integer, c: color::Color)
}

// RGBA64Image extends both the `Image` and `image::RGBA64Image` interfaces with a
// SetRGBA64 method to change a single pixel. SetRGBA64 is equivalent to
// calling Set, but it can avoid allocations from converting concrete color
// types to the `color::Color` interface type.
export interface RGBA64Image extends image::RGBA64Image {
    function set(x: integer, y: integer, c: color::Color)
    function set_rgba64(x: integer, y: integer, c: color::RGBA64)
}

// Quantizer produces a palette for an image.
export interface Quantizer {
    function quantize(p: color::Palette, m: image::Image) -> color::Palette
}

// Op is a Porter-Duff compositing operator.
export type Op = integer

// OVER specifies ``(src in mask) over dst''.
export const OVER: Op = 0

// SRC specifies ``src in mask''.
export const SRC: Op = 1

// Op.draw implements the `Drawer` interface by calling the Draw function with this
// `Op`.
export function (op: Op).draw(dst: Image, r: image::Rectangle, src: image::Image, sp: image::Point) {
    draw_mask(dst, r, src, sp, nil, image::Point {}, op)
}

// Drawer contains the `draw` method.
export interface Drawer {
    function draw(dst: Image, r: image::Rectangle, src: image::Image, sp: image::Point)
}

// floyd_steinberg is a `Drawer` that is the `SRC` `Op` with Floyd-Steinberg error
// diffusion.
export let floyd_steinberg: Drawer = FloydSteinberg {}

struct FloydSteinberg {}

export function (FloydSteinberg).draw(dst: Image, mutable r: image::Rectangle, src: image::Image, mutable sp: image::Point) {
    clip(dst, &r, src, &sp, nil, nil)
    if r.empty() {
        return
    }
    draw_paletted(dst, r, src, sp, true)
}

// clip clips r against each image's bounds (after translating into the
// destination image's coordinate space) and shifts the points sp and mp by
// the same amount as the change in r.Min.
function clip(dst: Image, mutable r: &image::Rectangle, src: image::Image, mutable sp: &image::Point, mask: image::Image, mutable mp: &image::Point) {
    let orig = r.min
    *r = r.intersect(dst.bounds())
    *r = r.intersect(src.bounds().add(orig.sub(*sp)))
    if mask != nil {
        *r = r.intersect(mask.bounds().add(orig.sub(*mp)))
    }
    let dx = r.min.x - orig.x
    let dy = r.min.y - orig.y
    if dx == 0 and dy == 0 {
        return
    }
    sp.x += dx
    sp.y += dy
    if mp != nil {
        mp.x += dx
        mp.y += dy
    }
}

function process_backward(dst: image::Image, r: image::Rectangle, src: image::Image, sp: image::Point) -> boolean {
    return dst == src and r.overlaps(r.add(sp.sub(r.min))) and (sp.y < r.min.y or (sp.y == r.min.y and sp.x < r.min.x))
}

// draw calls `draw_mask` with a nil mask.
export function draw(dst: Image, r: image::Rectangle, src: image::Image, sp: image::Point, op: Op) {
    draw_mask(dst, r, src, sp, nil, image::Point {}, op)
}

// draw_mask aligns r.Min in dst with sp in src and mp in mask and then replaces the rectangle r
// in dst with the result of a Porter-Duff composition. A nil mask is treated as opaque.
export function draw_mask(dst: Image, mutable r: image::Rectangle, src: image::Image, mutable sp: image::Point, mask: image::Image, mutable mp: image::Point, op: Op) {
    clip(dst, &r, src, &sp, mask, &mp)
    if r.empty() {
        return
    }
    when dst is {
        &image::RGBA as dst0 => {
            if op == OVER {
                if mask == nil {
                    when src is {
                        &image::Uniform as src0 => {
                            let (sr, sg, sb, sa) = src0.rgba()
                            if sa == 0xffff {
                                draw_fill_src(dst0, r, sr, sg, sb, sa)
                            } else {
                                draw_fill_over(dst0, r, sr, sg, sb, sa)
                            }
                            return
                        }
                        &image::RGBA as src0 => {
                            draw_copy_over(dst0, r, src0, sp)
                            return
                        }
                        &image::NRGBA as src0 => {
                            draw_nrgba_over(dst0, r, src0, sp)
                            return
                        }
                        &image::YCbCr as src0 => {
                            if imageutil::draw_y_cb_cr(dst0, r, src0, sp) {
                                return
                            }
                        }
                        &image::Gray as src0 => {
                            draw_gray(dst0, r, src0, sp)
                            return
                        }
                        &image::CMYK as src0 => {
                            draw_cmyk(dst0, r, src0, sp)
                            return
                        }
                    }
                } else {
                    {
                        let (mask0, ok) = try_as<&image::Alpha>(mask)
                        if ok {
                            when src is {
                                &image::Uniform as src0 => {
                                    draw_glyph_over(dst0, r, src0, mask0, mp)
                                    return
                                }
                                &image::RGBA as src0 => {
                                    draw_rgba_mask_over(dst0, r, src0, sp, mask0, mp)
                                    return
                                }
                                &image::Gray as src0 => {
                                    draw_gray_mask_over(dst0, r, src0, sp, mask0, mp)
                                    return
                                }
                                image::RGBA64Image as src0 => {
                                    draw_rgba64_image_mask_over(dst0, r, src0, sp, mask0, mp)
                                    return
                                }
                            }
                        }
                    }
                }
            } else {
                if mask == nil {
                    when src is {
                        &image::Uniform as src0 => {
                            let (sr, sg, sb, sa) = src0.rgba()
                            draw_fill_src(dst0, r, sr, sg, sb, sa)
                            return
                        }
                        &image::RGBA as src0 => {
                            let d0 = dst0.pix_offset(r.min.x, r.min.y)
                            let s0 = src0.pix_offset(sp.x, sp.y)
                            draw_copy_src(dst0.pix[d0..], dst0.stride, r, src0.pix[s0..], src0.stride, sp, 4 * r.dx())
                            return
                        }
                        &image::NRGBA as src0 => {
                            draw_nrgba_src(dst0, r, src0, sp)
                            return
                        }
                        &image::YCbCr as src0 => {
                            if imageutil::draw_y_cb_cr(dst0, r, src0, sp) {
                                return
                            }
                        }
                        &image::Gray as src0 => {
                            draw_gray(dst0, r, src0, sp)
                            return
                        }
                        &image::CMYK as src0 => {
                            draw_cmyk(dst0, r, src0, sp)
                            return
                        }
                    }
                }
            }
            draw_rgba(dst0, r, src, sp, mask, mp, op)
            return
        }
        &image::Paletted as dst0 => {
            if op == SRC and mask == nil {
                {
                    let (src0, ok) = try_as<&image::Uniform>(src)
                    if ok {
                        let color_index = dst0.palette.index(src0.c) as uint8
                        let mutable i0 = dst0.pix_offset(r.min.x, r.min.y)
                        let mutable i1 = i0 + r.dx()
                        {
                            let mutable i = i0
                            while i < i1 {
                                dst0.pix[i] = color_index
                                i += 1
                            }
                        }
                        let first_row = dst0.pix[i0..<i1]
                        {
                            let mutable y = r.min.y + 1
                            while y < r.max.y {
                                i0 += dst0.stride
                                i1 += dst0.stride
                                dst0.pix[i0..<i1].copy_from(first_row)
                                y += 1
                            }
                        }
                        return
                    } else if not process_backward(dst, r, src, sp) {
                        draw_paletted(dst0, r, src, sp, false)
                        return
                    }
                }
            }
        }
        &image::NRGBA as dst0 => {
            if op == SRC and mask == nil {
                {
                    let (mutable src0, ok) = try_as<&image::NRGBA>(src)
                    if ok {
                        let d0 = dst0.pix_offset(r.min.x, r.min.y)
                        let s0 = src0.pix_offset(sp.x, sp.y)
                        draw_copy_src(dst0.pix[d0..], dst0.stride, r, src0.pix[s0..], src0.stride, sp, 4 * r.dx())
                        return
                    }
                }
            }
        }
        &image::NRGBA64 as dst0 => {
            if op == SRC and mask == nil {
                {
                    let (mutable src0, ok) = try_as<&image::NRGBA64>(src)
                    if ok {
                        let d0 = dst0.pix_offset(r.min.x, r.min.y)
                        let s0 = src0.pix_offset(sp.x, sp.y)
                        draw_copy_src(dst0.pix[d0..], dst0.stride, r, src0.pix[s0..], src0.stride, sp, 8 * r.dx())
                        return
                    }
                }
            }
        }
    }
    let mutable x0 = r.min.x
    let mutable x1 = r.max.x
    let mutable dx = 1
    let mutable y0 = r.min.y
    let mutable y1 = r.max.y
    let mutable dy = 1
    if process_backward(dst, r, src, sp) {
        (x0, x1, dx) = (x1 - 1, x0 - 1, -1)
        (y0, y1, dy) = (y1 - 1, y0 - 1, -1)
    }
    {
        let (dst0, _) = try_as<RGBA64Image>(dst)
        if dst0 != nil {
            {
                let (src0, _) = try_as<image::RGBA64Image>(src)
                if src0 != nil {
                    if mask == nil {
                        let mutable sy = sp.y + y0 - r.min.y
                        let mutable my = mp.y + y0 - r.min.y
                        {
                            let mutable y = y0
                            while y != y1 {
                                let mutable sx = sp.x + x0 - r.min.x
                                let mutable mx = mp.x + x0 - r.min.x
                                {
                                    let mutable x = x0
                                    while x != x1 {
                                        if op == SRC {
                                            dst0.set_rgba64(x, y, src0.rgba64_at(sx, sy))
                                        } else {
                                            let srgba = src0.rgba64_at(sx, sy)
                                            let a = M - (srgba.a as uint32)
                                            let drgba = dst0.rgba64_at(x, y)
                                            dst0.set_rgba64(x, y, color::RGBA64 {
                                                r: (((drgba.r as uint32) * a / M) as uint16) + srgba.r,
                                                g: (((drgba.g as uint32) * a / M) as uint16) + srgba.g,
                                                b: (((drgba.b as uint32) * a / M) as uint16) + srgba.b,
                                                a: (((drgba.a as uint32) * a / M) as uint16) + srgba.a,
                                            })
                                        }
                                        (x, sx, mx) = (x + dx, sx + dx, mx + dx)
                                    }
                                }
                                (y, sy, my) = (y + dy, sy + dy, my + dy)
                            }
                        }
                        return
                    } else {
                        {
                            let (mask0, _) = try_as<image::RGBA64Image>(mask)
                            if mask0 != nil {
                                let mutable sy = sp.y + y0 - r.min.y
                                let mutable my = mp.y + y0 - r.min.y
                                {
                                    let mutable y = y0
                                    while y != y1 {
                                        let mutable sx = sp.x + x0 - r.min.x
                                        let mutable mx = mp.x + x0 - r.min.x
                                        {
                                            let mutable x = x0
                                            while x != x1 {
                                                let ma = mask0.rgba64_at(mx, my).a as uint32
                                                when {
                                                    ma == 0 => {
                                                        if op == OVER {
                                                        } else {
                                                            dst0.set_rgba64(x, y, color::RGBA64 {})
                                                        }
                                                    }
                                                    ma == M and op == SRC => {
                                                        dst0.set_rgba64(x, y, src0.rgba64_at(sx, sy))
                                                    }
                                                    _ => {
                                                        let srgba = src0.rgba64_at(sx, sy)
                                                        if op == OVER {
                                                            let drgba = dst0.rgba64_at(x, y)
                                                            let a = M - (srgba.a as uint32) * ma / M
                                                            dst0.set_rgba64(x, y, color::RGBA64 {
                                                                r: (((drgba.r as uint32) * a + (srgba.r as uint32) * ma) / M) as uint16,
                                                                g: (((drgba.g as uint32) * a + (srgba.g as uint32) * ma) / M) as uint16,
                                                                b: (((drgba.b as uint32) * a + (srgba.b as uint32) * ma) / M) as uint16,
                                                                a: (((drgba.a as uint32) * a + (srgba.a as uint32) * ma) / M) as uint16,
                                                            })
                                                        } else {
                                                            dst0.set_rgba64(x, y, color::RGBA64 {
                                                                r: ((srgba.r as uint32) * ma / M) as uint16,
                                                                g: ((srgba.g as uint32) * ma / M) as uint16,
                                                                b: ((srgba.b as uint32) * ma / M) as uint16,
                                                                a: ((srgba.a as uint32) * ma / M) as uint16,
                                                            })
                                                        }
                                                    }
                                                }
                                                (x, sx, mx) = (x + dx, sx + dx, mx + dx)
                                            }
                                        }
                                        (y, sy, my) = (y + dy, sy + dy, my + dy)
                                    }
                                }
                                return
                            }
                        }
                    }
                }
            }
        }
    }
    let mutable out = color::RGBA64 {}
    let mutable sy = sp.y + y0 - r.min.y
    let mutable my = mp.y + y0 - r.min.y
    {
        let mutable y = y0
        while y != y1 {
            let mutable sx = sp.x + x0 - r.min.x
            let mutable mx = mp.x + x0 - r.min.x
            {
                let mutable x = x0
                while x != x1 {
                    let mutable ma = M as uint32
                    if mask != nil {
                        (_, _, _, ma) = mask.at(mx, my).rgba()
                    }
                    when {
                        ma == 0 => {
                            if op == OVER {
                            } else {
                                dst.set(x, y, color::transparent)
                            }
                        }
                        ma == M and op == SRC => {
                            dst.set(x, y, src.at(sx, sy))
                        }
                        _ => {
                            let (sr, sg, sb, sa) = src.at(sx, sy).rgba()
                            if op == OVER {
                                let (dr, dg, db, da) = dst.at(x, y).rgba()
                                let a = M - sa * ma / M
                                out.r = ((dr * a + sr * ma) / M) as uint16
                                out.g = ((dg * a + sg * ma) / M) as uint16
                                out.b = ((db * a + sb * ma) / M) as uint16
                                out.a = ((da * a + sa * ma) / M) as uint16
                            } else {
                                out.r = (sr * ma / M) as uint16
                                out.g = (sg * ma / M) as uint16
                                out.b = (sb * ma / M) as uint16
                                out.a = (sa * ma / M) as uint16
                            }
                            dst.set(x, y, &out)
                        }
                    }
                    (x, sx, mx) = (x + dx, sx + dx, mx + dx)
                }
            }
            (y, sy, my) = (y + dy, sy + dy, my + dy)
        }
    }
}

function draw_fill_over(mutable dst: &image::RGBA, r: image::Rectangle, sr: uint32, sg: uint32, sb: uint32, sa: uint32) {
    let a = (M - sa) * 0x101
    let mutable i0 = dst.pix_offset(r.min.x, r.min.y)
    let mutable i1 = i0 + r.dx() * 4
    {
        let mutable y = r.min.y
        while y != r.max.y {
            {
                let mutable i = i0
                while i < i1 {
                    let mutable dr = &dst.pix[i + 0]
                    let mutable dg = &dst.pix[i + 1]
                    let mutable db = &dst.pix[i + 2]
                    let mutable da = &dst.pix[i + 3]
                    *dr = ((((*dr) as uint32) * a / M + sr) >> 8) as uint8
                    *dg = ((((*dg) as uint32) * a / M + sg) >> 8) as uint8
                    *db = ((((*db) as uint32) * a / M + sb) >> 8) as uint8
                    *da = ((((*da) as uint32) * a / M + sa) >> 8) as uint8
                    i += 4
                }
            }
            i0 += dst.stride
            i1 += dst.stride
            y += 1
        }
    }
}

function draw_fill_src(mutable dst: &image::RGBA, r: image::Rectangle, sr: uint32, sg: uint32, sb: uint32, sa: uint32) {
    let sr8 = (sr >> 8) as uint8
    let sg8 = (sg >> 8) as uint8
    let sb8 = (sb >> 8) as uint8
    let sa8 = (sa >> 8) as uint8
    let mutable i0 = dst.pix_offset(r.min.x, r.min.y)
    let mutable i1 = i0 + r.dx() * 4
    {
        let mutable i = i0
        while i < i1 {
            dst.pix[i + 0] = sr8
            dst.pix[i + 1] = sg8
            dst.pix[i + 2] = sb8
            dst.pix[i + 3] = sa8
            i += 4
        }
    }
    let first_row = dst.pix[i0..<i1]
    {
        let mutable y = r.min.y + 1
        while y < r.max.y {
            i0 += dst.stride
            i1 += dst.stride
            dst.pix[i0..<i1].copy_from(first_row)
            y += 1
        }
    }
}

function draw_copy_over(mutable dst: &image::RGBA, r: image::Rectangle, mutable src: &image::RGBA, sp: image::Point) {
    let dx = r.dx()
    let mutable dy = r.dy()
    let mutable d0 = dst.pix_offset(r.min.x, r.min.y)
    let mutable s0 = src.pix_offset(sp.x, sp.y)
    let mutable ddelta: integer = 0
    let mutable sdelta: integer = 0
    let mutable i0: integer = 0
    let mutable i1: integer = 0
    let mutable idelta: integer = 0
    if r.min.y < sp.y or (r.min.y == sp.y and r.min.x <= sp.x) {
        ddelta = dst.stride
        sdelta = src.stride
        (i0, i1, idelta) = (0, dx * 4, +4)
    } else {
        d0 += (dy - 1) * dst.stride
        s0 += (dy - 1) * src.stride
        ddelta = -dst.stride
        sdelta = -src.stride
        (i0, i1, idelta) = ((dx - 1) * 4, -4, -4)
    }
    while dy > 0 {
        let dpix = dst.pix[d0..]
        let spix = src.pix[s0..]
        {
            let mutable i = i0
            while i != i1 {
                let s = spix[i..<i + 4].clip()
                let sr = (s[0] as uint32) * 0x101
                let sg = (s[1] as uint32) * 0x101
                let sb = (s[2] as uint32) * 0x101
                let sa = (s[3] as uint32) * 0x101
                let a = (M - sa) * 0x101
                let mutable d = dpix[i..<i + 4].clip()
                d[0] = (((d[0] as uint32) * a / M + sr) >> 8) as uint8
                d[1] = (((d[1] as uint32) * a / M + sg) >> 8) as uint8
                d[2] = (((d[2] as uint32) * a / M + sb) >> 8) as uint8
                d[3] = (((d[3] as uint32) * a / M + sa) >> 8) as uint8
                i += idelta
            }
        }
        d0 += ddelta
        s0 += sdelta
        dy -= 1
    }
}

// draw_copy_src copies bytes to dstPix from srcPix. These arguments roughly
// correspond to the Pix fields of the image package's concrete image.Image
// implementations, but are offset (dstPix is dst.Pix[dpOffset:] not dst.Pix).
function draw_copy_src(dst_pix: [byte], dst_stride: integer, r: image::Rectangle, src_pix: [byte], src_stride: integer, sp: image::Point, bytes_per_row: integer) {
    let mutable d0 = 0
    let mutable s0 = 0
    let mutable ddelta = dst_stride
    let mutable sdelta = src_stride
    let mutable dy = r.dy()
    if r.min.y > sp.y {
        d0 = (dy - 1) * dst_stride
        s0 = (dy - 1) * src_stride
        ddelta = -dst_stride
        sdelta = -src_stride
    }
    while dy > 0 {
        dst_pix[d0..<d0 + bytes_per_row].copy_from(src_pix[s0..<s0 + bytes_per_row])
        d0 += ddelta
        s0 += sdelta
        dy -= 1
    }
}

function draw_nrgba_over(dst: &image::RGBA, r: image::Rectangle, src: &image::NRGBA, sp: image::Point) {
    let i0 = (r.min.x - dst.rect.min.x) * 4
    let i1 = (r.max.x - dst.rect.min.x) * 4
    let si0 = (sp.x - src.rect.min.x) * 4
    let y_max = r.max.y - dst.rect.min.y
    let mutable y = r.min.y - dst.rect.min.y
    let mutable sy = sp.y - src.rect.min.y
    while y != y_max {
        let dpix = dst.pix[y * dst.stride..]
        let spix = src.pix[sy * src.stride..]
        {
            let mutable i = i0
            let mutable si = si0
            while i < i1 {
                let s = spix[si..<si + 4].clip()
                let sa = (s[3] as uint32) * 0x101
                let sr = (s[0] as uint32) * sa / 0xff
                let sg = (s[1] as uint32) * sa / 0xff
                let sb = (s[2] as uint32) * sa / 0xff
                let mutable d = dpix[i..<i + 4].clip()
                let dr = d[0] as uint32
                let dg = d[1] as uint32
                let db = d[2] as uint32
                let da = d[3] as uint32
                let a = (M - sa) * 0x101
                d[0] = ((dr * a / M + sr) >> 8) as uint8
                d[1] = ((dg * a / M + sg) >> 8) as uint8
                d[2] = ((db * a / M + sb) >> 8) as uint8
                d[3] = ((da * a / M + sa) >> 8) as uint8
                (i, si) = (i + 4, si + 4)
            }
        }
        (y, sy) = (y + 1, sy + 1)
    }
}

function draw_nrgba_src(dst: &image::RGBA, r: image::Rectangle, src: &image::NRGBA, sp: image::Point) {
    let i0 = (r.min.x - dst.rect.min.x) * 4
    let i1 = (r.max.x - dst.rect.min.x) * 4
    let si0 = (sp.x - src.rect.min.x) * 4
    let y_max = r.max.y - dst.rect.min.y
    let mutable y = r.min.y - dst.rect.min.y
    let mutable sy = sp.y - src.rect.min.y
    while y != y_max {
        let dpix = dst.pix[y * dst.stride..]
        let spix = src.pix[sy * src.stride..]
        {
            let mutable i = i0
            let mutable si = si0
            while i < i1 {
                let s = spix[si..<si + 4].clip()
                let sa = (s[3] as uint32) * 0x101
                let sr = (s[0] as uint32) * sa / 0xff
                let sg = (s[1] as uint32) * sa / 0xff
                let sb = (s[2] as uint32) * sa / 0xff
                let mutable d = dpix[i..<i + 4].clip()
                d[0] = (sr >> 8) as uint8
                d[1] = (sg >> 8) as uint8
                d[2] = (sb >> 8) as uint8
                d[3] = (sa >> 8) as uint8
                (i, si) = (i + 4, si + 4)
            }
        }
        (y, sy) = (y + 1, sy + 1)
    }
}

function draw_gray(dst: &image::RGBA, r: image::Rectangle, src: &image::Gray, sp: image::Point) {
    let i0 = (r.min.x - dst.rect.min.x) * 4
    let i1 = (r.max.x - dst.rect.min.x) * 4
    let si0 = (sp.x - src.rect.min.x) * 1
    let y_max = r.max.y - dst.rect.min.y
    let mutable y = r.min.y - dst.rect.min.y
    let mutable sy = sp.y - src.rect.min.y
    while y != y_max {
        let dpix = dst.pix[y * dst.stride..]
        let spix = src.pix[sy * src.stride..]
        {
            let mutable i = i0
            let mutable si = si0
            while i < i1 {
                let p = spix[si]
                let mutable d = dpix[i..<i + 4].clip()
                d[0] = p
                d[1] = p
                d[2] = p
                d[3] = 255
                (i, si) = (i + 4, si + 1)
            }
        }
        (y, sy) = (y + 1, sy + 1)
    }
}

function draw_cmyk(dst: &image::RGBA, r: image::Rectangle, src: &image::CMYK, sp: image::Point) {
    let i0 = (r.min.x - dst.rect.min.x) * 4
    let i1 = (r.max.x - dst.rect.min.x) * 4
    let si0 = (sp.x - src.rect.min.x) * 4
    let y_max = r.max.y - dst.rect.min.y
    let mutable y = r.min.y - dst.rect.min.y
    let mutable sy = sp.y - src.rect.min.y
    while y != y_max {
        let dpix = dst.pix[y * dst.stride..]
        let spix = src.pix[sy * src.stride..]
        {
            let mutable i = i0
            let mutable si = si0
            while i < i1 {
                let s = spix[si..<si + 4].clip()
                let mutable d = dpix[i..<i + 4].clip()
                (d[0], d[1], d[2]) = color::cmyk_to_rgb(s[0], s[1], s[2], s[3])
                d[3] = 255
                (i, si) = (i + 4, si + 4)
            }
        }
        (y, sy) = (y + 1, sy + 1)
    }
}

function draw_glyph_over(mutable dst: &image::RGBA, r: image::Rectangle, mutable src: &image::Uniform, mutable mask: &image::Alpha, mp: image::Point) {
    let mutable i0 = dst.pix_offset(r.min.x, r.min.y)
    let mutable i1 = i0 + r.dx() * 4
    let mutable mi0 = mask.pix_offset(mp.x, mp.y)
    let (sr, sg, sb, sa) = src.rgba()
    {
        let mutable y = r.min.y
        let mutable my = mp.y
        while y != r.max.y {
            {
                let mutable i = i0
                let mutable mi = mi0
                while i < i1 {
                    let mutable ma = mask.pix[mi] as uint32
                    if ma == 0 {
                        (i, mi) = (i + 4, mi + 1)
                        continue
                    }
                    ma |= ma << 8
                    let a = (M - sa * ma / M) * 0x101
                    let mutable d = dst.pix[i..<i + 4].clip()
                    d[0] = ((((d[0] as uint32) * a + sr * ma) / M) >> 8) as uint8
                    d[1] = ((((d[1] as uint32) * a + sg * ma) / M) >> 8) as uint8
                    d[2] = ((((d[2] as uint32) * a + sb * ma) / M) >> 8) as uint8
                    d[3] = ((((d[3] as uint32) * a + sa * ma) / M) >> 8) as uint8
                    (i, mi) = (i + 4, mi + 1)
                }
            }
            i0 += dst.stride
            i1 += dst.stride
            mi0 += mask.stride
            (y, my) = (y + 1, my + 1)
        }
    }
}

function draw_gray_mask_over(mutable dst: &image::RGBA, r: image::Rectangle, mutable src: &image::Gray, sp: image::Point, mutable mask: &image::Alpha, mp: image::Point) {
    let mutable x0 = r.min.x
    let mutable x1 = r.max.x
    let mutable dx = 1
    let mutable y0 = r.min.y
    let mutable y1 = r.max.y
    let mutable dy = 1
    if r.overlaps(r.add(sp.sub(r.min))) {
        if sp.y < r.min.y or (sp.y == r.min.y and sp.x < r.min.x) {
            (x0, x1, dx) = (x1 - 1, x0 - 1, -1)
            (y0, y1, dy) = (y1 - 1, y0 - 1, -1)
        }
    }
    let mutable sy = sp.y + y0 - r.min.y
    let mutable my = mp.y + y0 - r.min.y
    let sx0 = sp.x + x0 - r.min.x
    let mx0 = mp.x + x0 - r.min.x
    let sx1 = sx0 + x1 - x0
    let mutable i0 = dst.pix_offset(x0, y0)
    let di = dx * 4
    {
        let mutable y = y0
        while y != y1 {
            {
                let mutable i = i0
                let mutable sx = sx0
                let mutable mx = mx0
                while sx != sx1 {
                    let mi = mask.pix_offset(mx, my)
                    let mutable ma = mask.pix[mi] as uint32
                    ma |= ma << 8
                    let si = src.pix_offset(sx, sy)
                    let mutable sy = src.pix[si] as uint32
                    sy |= sy << 8
                    let sa = 0xffff as uint32
                    let mutable d = dst.pix[i..<i + 4].clip()
                    let dr = d[0] as uint32
                    let dg = d[1] as uint32
                    let db = d[2] as uint32
                    let da = d[3] as uint32
                    let a = (M - sa * ma / M) * 0x101
                    d[0] = (((dr * a + sy * ma) / M) >> 8) as uint8
                    d[1] = (((dg * a + sy * ma) / M) >> 8) as uint8
                    d[2] = (((db * a + sy * ma) / M) >> 8) as uint8
                    d[3] = (((da * a + sa * ma) / M) >> 8) as uint8
                    (i, sx, mx) = (i + di, sx + dx, mx + dx)
                }
            }
            i0 += dy * dst.stride
            (y, sy, my) = (y + dy, sy + dy, my + dy)
        }
    }
}

function draw_rgba_mask_over(mutable dst: &image::RGBA, r: image::Rectangle, mutable src: &image::RGBA, sp: image::Point, mutable mask: &image::Alpha, mp: image::Point) {
    let mutable x0 = r.min.x
    let mutable x1 = r.max.x
    let mutable dx = 1
    let mutable y0 = r.min.y
    let mutable y1 = r.max.y
    let mutable dy = 1
    if dst == src and r.overlaps(r.add(sp.sub(r.min))) {
        if sp.y < r.min.y or (sp.y == r.min.y and sp.x < r.min.x) {
            (x0, x1, dx) = (x1 - 1, x0 - 1, -1)
            (y0, y1, dy) = (y1 - 1, y0 - 1, -1)
        }
    }
    let mutable sy = sp.y + y0 - r.min.y
    let mutable my = mp.y + y0 - r.min.y
    let sx0 = sp.x + x0 - r.min.x
    let mx0 = mp.x + x0 - r.min.x
    let sx1 = sx0 + x1 - x0
    let mutable i0 = dst.pix_offset(x0, y0)
    let di = dx * 4
    {
        let mutable y = y0
        while y != y1 {
            {
                let mutable i = i0
                let mutable sx = sx0
                let mutable mx = mx0
                while sx != sx1 {
                    let mi = mask.pix_offset(mx, my)
                    let mutable ma = mask.pix[mi] as uint32
                    ma |= ma << 8
                    let si = src.pix_offset(sx, sy)
                    let mutable sr = src.pix[si + 0] as uint32
                    let mutable sg = src.pix[si + 1] as uint32
                    let mutable sb = src.pix[si + 2] as uint32
                    let mutable sa = src.pix[si + 3] as uint32
                    sr |= sr << 8
                    sg |= sg << 8
                    sb |= sb << 8
                    sa |= sa << 8
                    let mutable d = dst.pix[i..<i + 4].clip()
                    let dr = d[0] as uint32
                    let dg = d[1] as uint32
                    let db = d[2] as uint32
                    let da = d[3] as uint32
                    let a = (M - sa * ma / M) * 0x101
                    d[0] = (((dr * a + sr * ma) / M) >> 8) as uint8
                    d[1] = (((dg * a + sg * ma) / M) >> 8) as uint8
                    d[2] = (((db * a + sb * ma) / M) >> 8) as uint8
                    d[3] = (((da * a + sa * ma) / M) >> 8) as uint8
                    (i, sx, mx) = (i + di, sx + dx, mx + dx)
                }
            }
            i0 += dy * dst.stride
            (y, sy, my) = (y + dy, sy + dy, my + dy)
        }
    }
}

function draw_rgba64_image_mask_over(mutable dst: &image::RGBA, r: image::Rectangle, src: image::RGBA64Image, sp: image::Point, mutable mask: &image::Alpha, mp: image::Point) {
    let mutable x0 = r.min.x
    let mutable x1 = r.max.x
    let mutable dx = 1
    let mutable y0 = r.min.y
    let mutable y1 = r.max.y
    let mutable dy = 1
    if dst as image::Image == src and r.overlaps(r.add(sp.sub(r.min))) {
        if sp.y < r.min.y or (sp.y == r.min.y and sp.x < r.min.x) {
            (x0, x1, dx) = (x1 - 1, x0 - 1, -1)
            (y0, y1, dy) = (y1 - 1, y0 - 1, -1)
        }
    }
    let mutable sy = sp.y + y0 - r.min.y
    let mutable my = mp.y + y0 - r.min.y
    let sx0 = sp.x + x0 - r.min.x
    let mx0 = mp.x + x0 - r.min.x
    let sx1 = sx0 + x1 - x0
    let mutable i0 = dst.pix_offset(x0, y0)
    let di = dx * 4
    {
        let mutable y = y0
        while y != y1 {
            {
                let mutable i = i0
                let mutable sx = sx0
                let mutable mx = mx0
                while sx != sx1 {
                    let mi = mask.pix_offset(mx, my)
                    let mutable ma = mask.pix[mi] as uint32
                    ma |= ma << 8
                    let srgba = src.rgba64_at(sx, sy)
                    let mutable d = dst.pix[i..<i + 4].clip()
                    let dr = d[0] as uint32
                    let dg = d[1] as uint32
                    let db = d[2] as uint32
                    let da = d[3] as uint32
                    let a = (M - (srgba.a as uint32) * ma / M) * 0x101
                    d[0] = (((dr * a + (srgba.r as uint32) * ma) / M) >> 8) as uint8
                    d[1] = (((dg * a + (srgba.g as uint32) * ma) / M) >> 8) as uint8
                    d[2] = (((db * a + (srgba.b as uint32) * ma) / M) >> 8) as uint8
                    d[3] = (((da * a + (srgba.a as uint32) * ma) / M) >> 8) as uint8
                    (i, sx, mx) = (i + di, sx + dx, mx + dx)
                }
            }
            i0 += dy * dst.stride
            (y, sy, my) = (y + dy, sy + dy, my + dy)
        }
    }
}

function draw_rgba(mutable dst: &image::RGBA, r: image::Rectangle, src: image::Image, sp: image::Point, mask: image::Image, mp: image::Point, op: Op) {
    let mutable x0 = r.min.x
    let mutable x1 = r.max.x
    let mutable dx = 1
    let mutable y0 = r.min.y
    let mutable y1 = r.max.y
    let mutable dy = 1
    if dst as image::Image == src and r.overlaps(r.add(sp.sub(r.min))) {
        if sp.y < r.min.y or (sp.y == r.min.y and sp.x < r.min.x) {
            (x0, x1, dx) = (x1 - 1, x0 - 1, -1)
            (y0, y1, dy) = (y1 - 1, y0 - 1, -1)
        }
    }
    let mutable sy = sp.y + y0 - r.min.y
    let mutable my = mp.y + y0 - r.min.y
    let sx0 = sp.x + x0 - r.min.x
    let mx0 = mp.x + x0 - r.min.x
    let sx1 = sx0 + x1 - x0
    let mutable i0 = dst.pix_offset(x0, y0)
    let di = dx * 4
    {
        let (src0, _) = try_as<image::RGBA64Image>(src)
        if src0 != nil {
            if mask == nil {
                if op == OVER {
                    {
                        let mutable y = y0
                        while y != y1 {
                            {
                                let mutable i = i0
                                let mutable sx = sx0
                                let mutable mx = mx0
                                while sx != sx1 {
                                    let srgba = src0.rgba64_at(sx, sy)
                                    let mutable d = dst.pix[i..<i + 4].clip()
                                    let dr = d[0] as uint32
                                    let dg = d[1] as uint32
                                    let db = d[2] as uint32
                                    let da = d[3] as uint32
                                    let a = (M - (srgba.a as uint32)) * 0x101
                                    d[0] = ((dr * a / M + (srgba.r as uint32)) >> 8) as uint8
                                    d[1] = ((dg * a / M + (srgba.g as uint32)) >> 8) as uint8
                                    d[2] = ((db * a / M + (srgba.b as uint32)) >> 8) as uint8
                                    d[3] = ((da * a / M + (srgba.a as uint32)) >> 8) as uint8
                                    (i, sx, mx) = (i + di, sx + dx, mx + dx)
                                }
                            }
                            i0 += dy * dst.stride
                            (y, sy, my) = (y + dy, sy + dy, my + dy)
                        }
                    }
                } else {
                    {
                        let mutable y = y0
                        while y != y1 {
                            {
                                let mutable i = i0
                                let mutable sx = sx0
                                let mutable mx = mx0
                                while sx != sx1 {
                                    let srgba = src0.rgba64_at(sx, sy)
                                    let mutable d = dst.pix[i..<i + 4].clip()
                                    d[0] = (srgba.r >> 8) as uint8
                                    d[1] = (srgba.g >> 8) as uint8
                                    d[2] = (srgba.b >> 8) as uint8
                                    d[3] = (srgba.a >> 8) as uint8
                                    (i, sx, mx) = (i + di, sx + dx, mx + dx)
                                }
                            }
                            i0 += dy * dst.stride
                            (y, sy, my) = (y + dy, sy + dy, my + dy)
                        }
                    }
                }
                return
            } else {
                {
                    let (mask0, _) = try_as<image::RGBA64Image>(mask)
                    if mask0 != nil {
                        if op == OVER {
                            {
                                let mutable y = y0
                                while y != y1 {
                                    {
                                        let mutable i = i0
                                        let mutable sx = sx0
                                        let mutable mx = mx0
                                        while sx != sx1 {
                                            let ma = mask0.rgba64_at(mx, my).a as uint32
                                            let srgba = src0.rgba64_at(sx, sy)
                                            let mutable d = dst.pix[i..<i + 4].clip()
                                            let dr = d[0] as uint32
                                            let dg = d[1] as uint32
                                            let db = d[2] as uint32
                                            let da = d[3] as uint32
                                            let a = (M - (srgba.a as uint32) * ma / M) * 0x101
                                            d[0] = (((dr * a + (srgba.r as uint32) * ma) / M) >> 8) as uint8
                                            d[1] = (((dg * a + (srgba.g as uint32) * ma) / M) >> 8) as uint8
                                            d[2] = (((db * a + (srgba.b as uint32) * ma) / M) >> 8) as uint8
                                            d[3] = (((da * a + (srgba.a as uint32) * ma) / M) >> 8) as uint8
                                            (i, sx, mx) = (i + di, sx + dx, mx + dx)
                                        }
                                    }
                                    i0 += dy * dst.stride
                                    (y, sy, my) = (y + dy, sy + dy, my + dy)
                                }
                            }
                        } else {
                            {
                                let mutable y = y0
                                while y != y1 {
                                    {
                                        let mutable i = i0
                                        let mutable sx = sx0
                                        let mutable mx = mx0
                                        while sx != sx1 {
                                            let ma = mask0.rgba64_at(mx, my).a as uint32
                                            let srgba = src0.rgba64_at(sx, sy)
                                            let mutable d = dst.pix[i..<i + 4].clip()
                                            d[0] = (((srgba.r as uint32) * ma / M) >> 8) as uint8
                                            d[1] = (((srgba.g as uint32) * ma / M) >> 8) as uint8
                                            d[2] = (((srgba.b as uint32) * ma / M) >> 8) as uint8
                                            d[3] = (((srgba.a as uint32) * ma / M) >> 8) as uint8
                                            (i, sx, mx) = (i + di, sx + dx, mx + dx)
                                        }
                                    }
                                    i0 += dy * dst.stride
                                    (y, sy, my) = (y + dy, sy + dy, my + dy)
                                }
                            }
                        }
                        return
                    }
                }
            }
        }
    }
    {
        let mutable y = y0
        while y != y1 {
            {
                let mutable i = i0
                let mutable sx = sx0
                let mutable mx = mx0
                while sx != sx1 {
                    let mutable ma = M as uint32
                    if mask != nil {
                        (_, _, _, ma) = mask.at(mx, my).rgba()
                    }
                    let (sr, sg, sb, sa) = src.at(sx, sy).rgba()
                    let mutable d = dst.pix[i..<i + 4].clip()
                    if op == OVER {
                        let dr = d[0] as uint32
                        let dg = d[1] as uint32
                        let db = d[2] as uint32
                        let da = d[3] as uint32
                        let a = (M - sa * ma / M) * 0x101
                        d[0] = (((dr * a + sr * ma) / M) >> 8) as uint8
                        d[1] = (((dg * a + sg * ma) / M) >> 8) as uint8
                        d[2] = (((db * a + sb * ma) / M) >> 8) as uint8
                        d[3] = (((da * a + sa * ma) / M) >> 8) as uint8
                    } else {
                        d[0] = ((sr * ma / M) >> 8) as uint8
                        d[1] = ((sg * ma / M) >> 8) as uint8
                        d[2] = ((sb * ma / M) >> 8) as uint8
                        d[3] = ((sa * ma / M) >> 8) as uint8
                    }
                    (i, sx, mx) = (i + di, sx + dx, mx + dx)
                }
            }
            i0 += dy * dst.stride
            (y, sy, my) = (y + dy, sy + dy, my + dy)
        }
    }
}

// clamp clamps i to the interval [0, 0xffff].
function clamp(i: int32) -> int32 {
    if i < 0 {
        return 0
    }
    if i > 0xffff {
        return 0xffff
    }
    return i
}

// sq_diff returns the squared-difference of x and y, shifted by 2 so that
// adding four of those won't overflow a uint32.
// x and y are both assumed to be in the range [0, 0xffff].
function sq_diff(x: int32, y: int32) -> uint32 {
    let d = (x - y) as uint32
    return (d * d) >> 2
}

function draw_paletted(dst: Image, r: image::Rectangle, src: image::Image, sp: image::Point, floyd_steinberg: boolean) {
    let mutable palette = nil as [[int32; 4]]
    let mutable pix = nil as [byte]
    let mutable stride = 0
    {
        let (mutable p, ok) = try_as<&image::Paletted>(dst)
        if ok {
            palette = ([[int32; 4]])::with_length(p.palette.length())
            for (i, col) in p.palette {
                let (r, g, b, a) = col.rgba()
                palette[i][0] = r as int32
                palette[i][1] = g as int32
                palette[i][2] = b as int32
                palette[i][3] = a as int32
            }
            (pix, stride) = (p.pix[p.pix_offset(r.min.x, r.min.y)..], p.stride)
        }
    }
    let mutable quant_error_curr: [[int32; 4]] = nil
    let mutable quant_error_next: [[int32; 4]] = nil
    if floyd_steinberg {
        quant_error_curr = ([[int32; 4]])::with_length(r.dx() + 2)
        quant_error_next = ([[int32; 4]])::with_length(r.dx() + 2)
    }
    let mutable px_rgba = function(x: integer, y: integer) -> (uint32, uint32, uint32, uint32) {
        return src.at(x, y).rgba()
    }
    when src is {
        &image::RGBA as src0 => {
            px_rgba = function(x: integer, y: integer) -> (uint32, uint32, uint32, uint32) {
                return src0.rgba_at(x, y).rgba()
            }
        }
        &image::NRGBA as src0 => {
            px_rgba = function(x: integer, y: integer) -> (uint32, uint32, uint32, uint32) {
                return src0.nrgba_at(x, y).rgba()
            }
        }
        &image::YCbCr as src0 => {
            px_rgba = function(x: integer, y: integer) -> (uint32, uint32, uint32, uint32) {
                return src0.y_cb_cr_at(x, y).rgba()
            }
        }
    }
    let mutable out = color::RGBA64 { a: 0xffff }
    {
        let mutable y = 0
        while y != r.dy() {
            {
                let mutable x = 0
                while x != r.dx() {
                    let (mutable sr, mutable sg, mutable sb, mutable sa) = px_rgba(sp.x + x, sp.y + y)
                    let mutable er = sr as int32
                    let mutable eg = sg as int32
                    let mutable eb = sb as int32
                    let mutable ea = sa as int32
                    if floyd_steinberg {
                        er = clamp(er + quant_error_curr[x + 1][0] / 16)
                        eg = clamp(eg + quant_error_curr[x + 1][1] / 16)
                        eb = clamp(eb + quant_error_curr[x + 1][2] / 16)
                        ea = clamp(ea + quant_error_curr[x + 1][3] / 16)
                    }
                    if palette != nil {
                        let mutable best_index = 0
                        let mutable best_sum = ((1 << 32) - 1) as uint32
                        for (index, p) in palette {
                            let sum = sq_diff(er, p[0]) + sq_diff(eg, p[1]) + sq_diff(eb, p[2]) + sq_diff(ea, p[3])
                            if sum < best_sum {
                                (best_index, best_sum) = (index, sum)
                                if sum == 0 {
                                    break
                                }
                            }
                        }
                        pix[y * stride + x] = best_index as byte
                        if not floyd_steinberg {
                            x += 1
                            continue
                        }
                        er -= palette[best_index][0]
                        eg -= palette[best_index][1]
                        eb -= palette[best_index][2]
                        ea -= palette[best_index][3]
                    } else {
                        out.r = er as uint16
                        out.g = eg as uint16
                        out.b = eb as uint16
                        out.a = ea as uint16
                        dst.set(r.min.x + x, r.min.y + y, &out)
                        if not floyd_steinberg {
                            x += 1
                            continue
                        }
                        (sr, sg, sb, sa) = dst.at(r.min.x + x, r.min.y + y).rgba()
                        er -= sr as int32
                        eg -= sg as int32
                        eb -= sb as int32
                        ea -= sa as int32
                    }
                    quant_error_next[x + 0][0] += er * 3
                    quant_error_next[x + 0][1] += eg * 3
                    quant_error_next[x + 0][2] += eb * 3
                    quant_error_next[x + 0][3] += ea * 3
                    quant_error_next[x + 1][0] += er * 5
                    quant_error_next[x + 1][1] += eg * 5
                    quant_error_next[x + 1][2] += eb * 5
                    quant_error_next[x + 1][3] += ea * 5
                    quant_error_next[x + 2][0] += er * 1
                    quant_error_next[x + 2][1] += eg * 1
                    quant_error_next[x + 2][2] += eb * 1
                    quant_error_next[x + 2][3] += ea * 1
                    quant_error_curr[x + 2][0] += er * 7
                    quant_error_curr[x + 2][1] += eg * 7
                    quant_error_curr[x + 2][2] += eb * 7
                    quant_error_curr[x + 2][3] += ea * 7
                    x += 1
                }
            }
            if floyd_steinberg {
                (quant_error_curr, quant_error_next) = (quant_error_next, quant_error_curr)
                quant_error_next.clear()
            }
            y += 1
        }
    }
}
