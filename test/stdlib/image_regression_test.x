import bytes
import draw
import errors
import gif
import image
import jpeg
import lzw
import palette
import testing

function bytes_of(xs: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < xs.length() {
        bytes.append(out, xs[i])
        i += 1
    }
    return out
}

function main() {
    // 1. PNG unknown scanline filter must be rejected.
    let mut_raw = bytes.new()
    bytes.append(mut_raw, 5)
    bytes.append(mut_raw, 0)
    bytes.append(mut_raw, 0)
    bytes.append(mut_raw, 0)
    bytes.append(mut_raw, 0)
    let filt = image.png_unfilter(mut_raw, 1, 1, 4)
    testing.is_true(errors.is_error(filt))
    let ok_raw = bytes.new()
    bytes.append(ok_raw, 0)
    bytes.append(ok_raw, 1)
    bytes.append(ok_raw, 2)
    bytes.append(ok_raw, 3)
    bytes.append(ok_raw, 4)
    let filt_ok = image.png_unfilter(ok_raw, 1, 1, 4)
    when filt_ok is {
        Result.ok(value: out) => { testing.equal(bytes.length(out), 4); testing.equal(_runtime_bytes_get(out, 2), 3) }
        Result.error(problem: e) => { testing.fail("valid filter rejected: " + e.message) }
    }

    // 2. Palette conversion chooses nearest palette entry (squared RGBA distance).
    let bw = [
        image.palette_entry(image.rgba_color(0, 0, 0, 255)),
        image.palette_entry(image.rgba_color(255, 255, 255, 255))
    ]
    let near_white = image.palette_convert(bw, image.rgba_color(240, 240, 240, 255))
    testing.equal(near_white.r, 255)
    testing.equal(near_white.g, 255)
    testing.equal(near_white.b, 255)
    let near_black = image.palette_convert(bw, image.rgba_color(10, 20, 30, 255))
    testing.equal(near_black.r, 0)
    testing.equal(near_black.a, 255)
    let no_exact = image.palette_index(bw, image.rgba_color(240, 240, 240, 255))
    testing.equal(no_exact, -1)

    // 3. Median-cut quantizer actually splits buckets rather than prefix-copying.
    let colors = [
        image.rgba_color(0, 0, 0, 255),
        image.rgba_color(0, 0, 0, 255),
        image.rgba_color(0, 0, 0, 255),
        image.rgba_color(0, 0, 0, 255),
        image.rgba_color(255, 255, 255, 255)
    ]
    let q = draw.quantizer_median_cut()
    let qpal = draw.quantizer_fn(q, colors, 2)
    testing.equal(qpal.length(), 2)
    let mutable has_dark = false
    let mutable has_light = false
    let mutable qi = 0
    while qi < qpal.length() {
        if qpal[qi].r < 32 then { has_dark = true }
        if qpal[qi].r > 220 then { has_light = true }
        qi += 1
    }
    testing.is_true(has_dark)
    testing.is_true(has_light)
    let qnone = draw.quantizer_fn(q, colors, 0)
    testing.equal(qnone.length(), 0)
    let qempty = draw.quantizer_fn(q, [], 4)
    testing.equal(qempty.length(), 0)

    // 4. Plan 9 palette has no duplicate entries after removing duplicate cyan.
    let plan9 = palette.plan9()
    testing.equal(plan9.length(), 15)
    let mutable dup = false
    let mutable i = 0
    while i < plan9.length() {
        let mutable j = i + 1
        while j < plan9.length() {
            let a = plan9[i]
            let b = plan9[j]
            if a.r == b.r and a.g == b.g and a.b == b.b and a.a == b.a then { dup = true }
            j += 1
        }
        i += 1
    }
    testing.is_false(dup)

    // 5. GIF config header validation matches strict GIF87a/GIF89a checks.
    let bad88 = [71, 73, 70, 56, 56, 97, 0, 0, 0, 0, 0, 0, 0]
    let cfg_bad = gif.decode_config(bytes_of(bad88))
    testing.is_true(errors.is_error(cfg_bad))
    let badver = [71, 73, 70, 88, 55, 97, 0, 0, 0, 0, 0, 0, 0]
    testing.is_true(errors.is_error(gif.decode_config(bytes_of(badver))))
    let valid_hdr = [71, 73, 70, 56, 57, 97, 1, 0, 2, 0, 0, 0, 0]
    let cfg_ok = gif.decode_config(bytes_of(valid_hdr))
    when cfg_ok is {
        Result.ok(value: c) => { testing.equal(c.width, 1); testing.equal(c.height, 2) }
        Result.error(problem: e) => { testing.fail("valid gif header rejected: " + e.message) }
    }

    // 6. GIF sub-block reader never returns an offset beyond data length.
    let sub = bytes_of([5, 1, 2])
    let (sub_out, sub_next) = gif.read_subblocks(sub, 0)
    testing.equal(bytes.length(sub_out), 2)
    testing.equal(_runtime_bytes_get(sub_out, 0), 1)
    testing.equal(_runtime_bytes_get(sub_out, 1), 2)
    testing.equal(sub_next, 3)

    // 7. GIF LZW encoder width growth remains decodable across many literals.
    let lzw_raw = bytes.new()
    let mutable li = 0
    while li < 300 {
        bytes.append(lzw_raw, li % 4)
        li += 1
    }
    let lzw_enc = gif.lzw_encode(lzw_raw, 2)
    when lzw.decode_all(lzw_enc, lzw.LSB, 2) is {
        Result.ok(value: dec) => { testing.is_true(bytes.equal(dec, lzw_raw)) }
        Result.error(problem: e) => { testing.fail("gif lzw roundtrip failed: " + e.message) }
    }

    // 8. JPEG config SOF validation rejects short/truncated SOF segments.
    let short_sof = [255, 216, 255, 192, 0, 3, 8, 0, 0]
    testing.is_true(errors.is_error(jpeg.decode_config(bytes_of(short_sof))))
    let trunc_sof = [255, 216, 255, 192, 0, 8, 8, 0, 0]
    testing.is_true(errors.is_error(jpeg.decode_config(bytes_of(trunc_sof))))

    // 9. JPEG quant table scaling bounds: output always 64 entries for short bases.
    let q_short = jpeg.scale_quant([16], 50)
    testing.equal(q_short.length(), 64)
    testing.equal(q_short[0], 16)
    testing.equal(q_short[1], 1)
    let q_empty = jpeg.scale_quant([], 100)
    testing.equal(q_empty.length(), 64)
    testing.equal(q_empty[0], 1)

    // 10. YCbCr -> RGB clamping is consistent between image and JPEG helpers.
    let (ir0, ig0, ib0) = image.ycbcr_to_rgb(0, 0, 0)
    let (jr0, jg0, jb0) = jpeg.rgb_from_ycbcr(0, 0, 0)
    testing.equal(ir0, jr0)
    testing.equal(ig0, jg0)
    testing.equal(ib0, jb0)
    let (ir1, ig1, ib1) = image.ycbcr_to_rgb(255, 255, 255)
    let (jr1, jg1, jb1) = jpeg.rgb_from_ycbcr(255, 255, 255)
    testing.equal(ir1, jr1)
    testing.equal(ig1, jg1)
    testing.equal(ib1, jb1)
    let (ir2, ig2, ib2) = image.ycbcr_to_rgb(200, 50, 220)
    let (jr2, jg2, jb2) = jpeg.rgb_from_ycbcr(200, 50, 220)
    testing.equal(ir2, jr2)
    testing.equal(ig2, jg2)
    testing.equal(ib2, jb2)

    print("image_regression ok")
}
