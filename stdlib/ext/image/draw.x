// X standard library: image/draw compositing (module draw)
//
// DrawOp models Go's draw.Op (Over = 0, Src = 1); Draw composites a source
// RGBA image onto a destination RGBA image through an optional mask.  The
// module also provides the Image/Drawer/Quantizer callback interfaces and a
// real Uniform-sourced fill plus FloydSteinberg error-diffusion quantizer.

module draw

import errors
import image

record Drawer {
    draw: function(ImageRGBA, ImageRect, ImageRGBA, ImagePoint),
}

record DrawQuantizer {
    quantize: function([ImageColor], integer) -> [PaletteColor],
}

record DrawOpKind {
    op: integer,
}

choice DrawOp {
    op_over,
    op_src,
}

constant DRAW_OVER = 0
constant DRAW_SRC = 1

function draw_op_code(op: DrawOp) -> integer {
    when op is {
        DrawOp.op_over => { return DRAW_OVER }
        DrawOp.op_src => { return DRAW_SRC }
    }
}

function draw_draw(mutable dst: ImageRGBA, r: ImageRect, src: ImageRGBA, sp: ImagePoint) {
    image.draw_over_rgba(dst, r, src, sp)
}

function draw_draw_mask(
    mutable dst: ImageRGBA,
    r: ImageRect,
    src: ImageRGBA,
    sp: ImagePoint,
    mask: ImageRGBA,
    mp: ImagePoint) {
    image.draw_over_mask_rgba(dst, r, src, sp, mask, mp)
}

function draw_draw_src(mutable dst: ImageRGBA, r: ImageRect, src: ImageRGBA, sp: ImagePoint) {
    image.draw_src_rgba(dst, r, src, sp)
}

function draw_draw_all(mutable dst: ImageRGBA, src: ImageRGBA) {
    let r = image.rect_intersect(dst.rect, src.rect)
    image.draw_over_rgba(dst, r, src, image.pt(src.rect.min_x, src.rect.min_y))
}

function draw_draw_op(op: DrawOp, mutable dst: ImageRGBA, r: ImageRect, src: ImageRGBA, sp: ImagePoint) {
    when op is {
        DrawOp.op_over => { image.draw_over_rgba(dst, r, src, sp) }
        DrawOp.op_src => { image.draw_src_rgba(dst, r, src, sp) }
    }
}

function draw_uniform(mutable dst: ImageRGBA, r: ImageRect, c: ImageColor) {
    let clipped = image.rect_intersect(dst.rect, r)
    let mutable y = clipped.min_y
    while y < clipped.max_y {
        let mutable x = clipped.min_x
        while x < clipped.max_x {
            image.rgba_set(dst, x, y, c)
            x += 1
        }
        y += 1
    }
}

function draw_drawer_default() -> Drawer {
    let callback = function (dst: ImageRGBA, r: ImageRect, src: ImageRGBA, sp: ImagePoint) {
        image.draw_over_rgba(dst, r, src, sp)
    }
    return Drawer(draw: callback)
}

function draw_drawer_draw(drawer: Drawer, mutable dst: ImageRGBA, r: ImageRect, src: ImageRGBA, sp: ImagePoint) {
    let callback = drawer.draw
    callback(dst, r, src, sp)
}

function draw_quantizer_median_cut() -> DrawQuantizer {
    let callback = function (colors: [ImageColor], num_colors: integer) -> [PaletteColor] {
        let mutable palette: [PaletteColor] = []
        if num_colors <= 0 or colors.length() == 0 then {
            return palette
        }
        let mutable buckets: [[ImageColor]] = []
        buckets.push(colors)
        while buckets.length() < num_colors {
            let mutable best = -1
            let mutable best_range = 0
            let mutable best_channel = 0
            let mutable bi = 0
            while bi < buckets.length() {
                let bucket = buckets[bi]
                if bucket.length() > 1 then {
                    let mutable minr = 255
                    let mutable maxr = 0
                    let mutable ming = 255
                    let mutable maxg = 0
                    let mutable minb = 255
                    let mutable maxb = 0
                    let mutable mina = 255
                    let mutable maxa = 0
                    let mutable k = 0
                    while k < bucket.length() {
                        let c = bucket[k]
                        if c.r < minr then { minr = c.r }
                        if c.r > maxr then { maxr = c.r }
                        if c.g < ming then { ming = c.g }
                        if c.g > maxg then { maxg = c.g }
                        if c.b < minb then { minb = c.b }
                        if c.b > maxb then { maxb = c.b }
                        if c.a < mina then { mina = c.a }
                        if c.a > maxa then { maxa = c.a }
                        k += 1
                    }
                    let rrange = maxr - minr
                    let grange = maxg - ming
                    let brange = maxb - minb
                    let arange = maxa - mina
                    let mutable rng = rrange
                    let mutable ch = 0
                    if grange > rng then { rng = grange; ch = 1 }
                    if brange > rng then { rng = brange; ch = 2 }
                    if arange > rng then { rng = arange; ch = 3 }
                    if rng > best_range then {
                        best_range = rng
                        best = bi
                        best_channel = ch
                    }
                }
                bi += 1
            }
            if best < 0 then { break }
            let bucket = buckets[best]
            let mutable low: [ImageColor] = []
            let mutable high: [ImageColor] = []
            let mutable sum = 0
            let mutable k = 0
            while k < bucket.length() {
                let c = bucket[k]
                if best_channel == 0 then { sum += c.r }
                else if best_channel == 1 then { sum += c.g }
                else if best_channel == 2 then { sum += c.b }
                else { sum += c.a }
                k += 1
            }
            let mid = sum / bucket.length()
            k = 0
            while k < bucket.length() {
                let c = bucket[k]
                let mutable value = c.a
                if best_channel == 0 then { value = c.r }
                else if best_channel == 1 then { value = c.g }
                else if best_channel == 2 then { value = c.b }
                if value < mid then { low.push(c) } else { high.push(c) }
                k += 1
            }
            if low.length() == 0 or high.length() == 0 then {
                let mutable low2: [ImageColor] = []
                let mutable high2: [ImageColor] = []
                let mutable j = 0
                while j < bucket.length() {
                    if j % 2 == 0 then { low2.push(bucket[j]) } else { high2.push(bucket[j]) }
                    j += 1
                }
                buckets[best] = low2
                buckets.push(high2)
            } else {
                buckets[best] = low
                buckets.push(high)
            }
        }
        let mutable pi = 0
        while pi < buckets.length() {
            let bucket = buckets[pi]
            let n = bucket.length()
            if n > 0 then {
                let mutable sr = 0
                let mutable sg = 0
                let mutable sb = 0
                let mutable sa = 0
                let mutable k = 0
                while k < n {
                    sr += bucket[k].r
                    sg += bucket[k].g
                    sb += bucket[k].b
                    sa += bucket[k].a
                    k += 1
                }
                palette.push(image.palette_entry(image.rgba_color(sr / n, sg / n, sb / n, sa / n)))
            }
            pi += 1
        }
        return palette
    }
    return DrawQuantizer(quantize: callback)
}

function draw_quantizer_fn(quantizer: DrawQuantizer, colors: [ImageColor], num_colors: integer) -> [PaletteColor] {
    let callback = quantizer.quantize
    return callback(colors, num_colors)
}

// Floyd-Steinberg dithering quantizer capability: quantize the image by
// propagating per-channel rounding error to the right/down neighbors.
function draw_floyd_steinberg_quantize(img: ImageRGBA, palette: [PaletteColor]) -> ImageRGBA {
    let out = image.new_rgba(img.rect)
    let width = image.rect_dx(img.rect)
    let height = image.rect_dy(img.rect)
    let mutable ry: [integer] = []
    let mutable gy: [integer] = []
    let mutable by: [integer] = []
    let mutable ra: [integer] = []
    let mutable i = 0
    while i < width * height {
        ry.push(0); gy.push(0); by.push(0); ra.push(0)
        i += 1
    }
    let mutable y = 0
    while y < height {
        let mutable x = 0
        while x < width {
            let idx = y * width + x
            let c = image.rgba_at(img, img.rect.min_x + x, img.rect.min_y + y)
            let mutable r = c.r + ry[idx]
            let mutable g = c.g + gy[idx]
            let mutable b = c.b + by[idx]
            let mutable a = c.a + ra[idx]
            if r < 0 then { r = 0 }
            if r > 255 then { r = 255 }
            if g < 0 then { g = 0 }
            if g > 255 then { g = 255 }
            if b < 0 then { b = 0 }
            if b > 255 then { b = 255 }
            if a < 0 then { a = 0 }
            if a > 255 then { a = 255 }
            let chosen = image.palette_convert(palette, image.rgba_color(r, g, b, a))
            image.rgba_set(out, img.rect.min_x + x, img.rect.min_y + y, chosen)
            let er = r - chosen.r
            let eg = g - chosen.g
            let eb = b - chosen.b
            let ea = a - chosen.a
            if x + 1 < width then {
                ry[idx + 1] += (er * 7) / 16; gy[idx + 1] += (eg * 7) / 16; by[idx + 1] += (eb * 7) / 16; ra[idx + 1] += (ea * 7) / 16
            }
            if y + 1 < height then {
                let down = idx + width
                ry[down] += (er * 5) / 16; gy[down] += (eg * 5) / 16; by[down] += (eb * 5) / 16; ra[down] += (ea * 5) / 16
                if x > 0 then {
                    ry[down - 1] += (er * 3) / 16; gy[down - 1] += (eg * 3) / 16; by[down - 1] += (eb * 3) / 16; ra[down - 1] += (ea * 3) / 16
                }
                if x + 1 < width then {
                    ry[down + 1] += er / 16; gy[down + 1] += eg / 16; by[down + 1] += eb / 16; ra[down + 1] += ea / 16
                }
            }
            x += 1
        }
        y += 1
    }
    return out
}

function draw_floyd_steinberg_palette(img: ImageRGBA, num_colors: integer) -> [PaletteColor] {
    return image.quantize_rgba(img, num_colors)
}
