import bytes
import compression
import errors
import hash
import image
import testing

function t_bytes(xs: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < xs.length() {
        bytes.append(out, xs[i])
        i += 1
    }
    return out
}

function t_u32be(out: Bytes, value: integer) {
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function t_chunk(kind: string, content: Bytes) -> Bytes {
    let out = bytes.new()
    t_u32be(out, bytes.length(content))
    bytes.append_string(out, kind)
    bytes.append_bytes(out, content)
    let crc_in = bytes.new()
    bytes.append_string(crc_in, kind)
    bytes.append_bytes(crc_in, content)
    t_u32be(out, hash.crc32(crc_in))
    return out
}

function t_ihdr(width: integer, height: integer, depth: integer, color_type: integer, interlace: integer) -> Bytes {
    let content = bytes.new()
    t_u32be(content, width)
    t_u32be(content, height)
    bytes.append(content, depth)
    bytes.append(content, color_type)
    bytes.append(content, 0)
    bytes.append(content, 0)
    bytes.append(content, interlace)
    return t_chunk("IHDR", content)
}

function t_signature() -> Bytes {
    return t_bytes([137, 80, 78, 71, 13, 10, 26, 10])
}

function t_finish(width: integer, height: integer, depth: integer, color_type: integer, interlace: integer, before: [Bytes], idat: Bytes, after: [Bytes]) -> Bytes {
    let out = t_signature()
    bytes.append_bytes(out, t_ihdr(width, height, depth, color_type, interlace))
    let mutable i = 0
    while i < before.length() {
        bytes.append_bytes(out, before[i])
        i += 1
    }
    bytes.append_bytes(out, t_chunk("IDAT", idat))
    i = 0
    while i < after.length() {
        bytes.append_bytes(out, after[i])
        i += 1
    }
    bytes.append_bytes(out, t_chunk("IEND", bytes.new()))
    return out
}

function t_build(width: integer, height: integer, depth: integer, color_type: integer, interlace: integer, raw: Bytes, before: [Bytes]) -> Bytes {
    let compressed = compression.zlib_compress(raw, 6)
    let mutable zdata = bytes.new()
    when compressed is {
        Result.ok(value: data) => { zdata = data }
        Result.error(problem: e) => { testing.fail("test zlib compress failed: " + e.message) }
    }
    return t_finish(width, height, depth, color_type, interlace, before, zdata, [])
}

function decode_ok(data: Bytes) -> ImageRGBA {
    when image.png_decode(data) is {
        Result.ok(value: img) => { return img }
        Result.error(problem: e) => {
            testing.fail("unexpected decode error: " + e.message)
            return image.new_rgba(image.rect(0, 0, 0, 0))
        }
    }
}

function decode64_ok(data: Bytes) -> RGBA64ImageData {
    when image.png_decode_rgba64(data) is {
        Result.ok(value: img) => { return img }
        Result.error(problem: e) => {
            testing.fail("unexpected decode64 error: " + e.message)
            return image.rgba64_new(image.rect(0, 0, 0, 0))
        }
    }
}

function expect_error(data: Bytes, label: string) {
    let res = image.png_decode(data)
    testing.is_true(errors.is_error(res), label)
}

function expect_pixel(img: ImageRGBA, x: integer, y: integer, r: integer, g: integer, b: integer, a: integer) {
    let c = image.rgba_at(img, x, y)
    testing.equal(c.r, r)
    testing.equal(c.g, g)
    testing.equal(c.b, b)
    testing.equal(c.a, a)
}

function same_image(a: ImageRGBA, b: ImageRGBA) {
    testing.equal(image.rect_dx(a.rect), image.rect_dx(b.rect))
    testing.equal(image.rect_dy(a.rect), image.rect_dy(b.rect))
    let w = image.rect_dx(a.rect)
    let h = image.rect_dy(a.rect)
    let mutable y = 0
    while y < h {
        let mutable x = 0
        while x < w {
            let ca = image.rgba_at(a, a.rect.min_x + x, a.rect.min_y + y)
            let cb = image.rgba_at(b, b.rect.min_x + x, b.rect.min_y + y)
            testing.equal(cb.r, ca.r)
            testing.equal(cb.g, ca.g)
            testing.equal(cb.b, ca.b)
            testing.equal(cb.a, ca.a)
            x += 1
        }
        y += 1
    }
}

function encode_ok(img: ImageRGBA, opts: PNGEncodeOptions) -> Bytes {
    when image.png_encode_with_options(img, opts) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => {
            testing.fail("unexpected encode error: " + e.message)
            return bytes.new()
        }
    }
}

function test_filters_known_vectors() {
    // 2x2 grayscale, 8-bit, each row filter 0..4.
    // Pixels row0 = 10,40; row1 = 20,80.
    let raw0 = t_bytes([0, 10, 40, 0, 20, 80])
    let raw1 = t_bytes([0, 10, 40, 1, 20, 60])
    let raw2 = t_bytes([0, 10, 40, 2, 10, 40])
    let raw3 = t_bytes([0, 10, 40, 3, 15, 50])
    let raw4 = t_bytes([0, 10, 40, 4, 10, 40])
    let raw_mixed = t_bytes([0, 10, 40, 4, 10, 40])
    let raws = [raw0, raw1, raw2, raw3, raw4, raw_mixed]
    let mutable i = 0
    while i < raws.length() {
        let data = t_build(2, 2, 8, 0, 0, raws[i], [])
        let img = decode_ok(data)
        expect_pixel(img, 0, 0, 10, 10, 10, 255)
        expect_pixel(img, 1, 0, 40, 40, 40, 255)
        expect_pixel(img, 0, 1, 20, 20, 20, 255)
        expect_pixel(img, 1, 1, 80, 80, 80, 255)
        i += 1
    }
}

function test_color_types_and_depths() {
    // Grayscale 8-bit with tRNS.
    let gray_trns = [t_chunk("tRNS", t_bytes([0, 5]))]
    let gray = decode_ok(t_build(2, 1, 8, 0, 0, t_bytes([0, 5, 9]), gray_trns))
    expect_pixel(gray, 0, 0, 5, 5, 5, 0)
    expect_pixel(gray, 1, 0, 9, 9, 9, 255)

    // Grayscale 1/2/4-bit packed samples.
    let g1 = decode_ok(t_build(4, 1, 1, 0, 0, t_bytes([0, 0x50]), []))
    expect_pixel(g1, 0, 0, 0, 0, 0, 255)
    expect_pixel(g1, 1, 0, 255, 255, 255, 255)
    expect_pixel(g1, 2, 0, 0, 0, 0, 255)
    expect_pixel(g1, 3, 0, 255, 255, 255, 255)
    let g2 = decode_ok(t_build(4, 1, 2, 0, 0, t_bytes([0, 0x1B]), []))
    expect_pixel(g2, 0, 0, 0, 0, 0, 255)
    expect_pixel(g2, 1, 0, 85, 85, 85, 255)
    expect_pixel(g2, 2, 0, 170, 170, 170, 255)
    expect_pixel(g2, 3, 0, 255, 255, 255, 255)
    let g4 = decode_ok(t_build(2, 1, 4, 0, 0, t_bytes([0, 0x0F]), []))
    expect_pixel(g4, 0, 0, 0, 0, 0, 255)
    expect_pixel(g4, 1, 0, 255, 255, 255, 255)

    // Truecolour 8-bit with tRNS.
    let rgb_trns = [t_chunk("tRNS", t_bytes([0, 1, 0, 2, 0, 3]))]
    let rgb = decode_ok(t_build(2, 1, 8, 2, 0, t_bytes([0, 1, 2, 3, 4, 5, 6]), rgb_trns))
    expect_pixel(rgb, 0, 0, 1, 2, 3, 0)
    expect_pixel(rgb, 1, 0, 4, 5, 6, 255)

    // Gray+alpha 8-bit.
    let ga = decode_ok(t_build(1, 1, 8, 4, 0, t_bytes([0, 100, 128]), []))
    expect_pixel(ga, 0, 0, 100, 100, 100, 128)

    // RGBA 8-bit.
    let rgba = decode_ok(t_build(1, 1, 8, 6, 0, t_bytes([0, 1, 2, 3, 4]), []))
    expect_pixel(rgba, 0, 0, 1, 2, 3, 4)

    // Palette 8-bit with PLTE and tRNS.
    let plte = t_chunk("PLTE", t_bytes([10, 20, 30, 40, 50, 60, 70, 80, 90]))
    let ptrns = t_chunk("tRNS", t_bytes([10, 255, 128]))
    let pal = decode_ok(t_build(3, 1, 8, 3, 0, t_bytes([0, 0, 1, 2]), [plte, ptrns]))
    expect_pixel(pal, 0, 0, 10, 20, 30, 10)
    expect_pixel(pal, 1, 0, 40, 50, 60, 255)
    expect_pixel(pal, 2, 0, 70, 80, 90, 128)

    // Palette 4-bit packed indices 1,2.
    let plte4 = t_chunk("PLTE", t_bytes([1, 2, 3, 4, 5, 6, 7, 8, 9]))
    let pal4 = decode_ok(t_build(2, 1, 4, 3, 0, t_bytes([0, 0x12]), [plte4]))
    expect_pixel(pal4, 0, 0, 4, 5, 6, 255)
    expect_pixel(pal4, 1, 0, 7, 8, 9, 255)

    // 16-bit RGBA exact preservation in decode_rgba64 and high-byte conversion.
    let raw16 = t_bytes([0, 0x12, 0x34, 0xAB, 0xCD, 0xFF, 0x00, 0x80, 0x01])
    let data16 = t_build(1, 1, 16, 6, 0, raw16, [])
    let img16 = decode_ok(data16)
    expect_pixel(img16, 0, 0, 0x12, 0xAB, 0xFF, 0x80)
    let img64 = decode64_ok(data16)
    let c64 = image.rgba64_image_at(img64, 0, 0)
    testing.equal(image.color_r16(c64), 0x1234)
    testing.equal(image.color_g16(c64), 0xABCD)
    testing.equal(image.color_b16(c64), 0xFF00)
    testing.equal(image.color_a16(c64), 0x8001)

    // 16-bit grayscale with tRNS.
    let g16trns = [t_chunk("tRNS", t_bytes([0x12, 0x34]))]
    let g16 = decode64_ok(t_build(2, 1, 16, 0, 0, t_bytes([0, 0x12, 0x34, 0x56, 0x78]), g16trns))
    let p0 = image.rgba64_image_at(g16, 0, 0)
    let p1 = image.rgba64_image_at(g16, 1, 0)
    testing.equal(image.color_r16(p0), 0x1234)
    testing.equal(image.color_a16(p0), 0)
    testing.equal(image.color_r16(p1), 0x5678)
    testing.equal(image.color_a16(p1), 65535)
}

function test_adam7_known_vector() {
    // 4x4 grayscale 8-bit flooded with value x + y*4, interlaced manually.
    let pass1 = [0, 0]
    let pass4 = [0, 2]
    let pass5 = [0, 8, 10]
    let pass6 = [0, 1, 3, 0, 9, 11]
    let pass7 = [0, 4, 5, 6, 7, 0, 12, 13, 14, 15]
    let raw = t_bytes([0, 0, 0, 2, 0, 8, 10, 0, 1, 3, 0, 9, 11, 0, 4, 5, 6, 7, 0, 12, 13, 14, 15])
    let data = t_build(4, 4, 8, 0, 1, raw, [])
    let img = decode_ok(data)
    let mutable y = 0
    while y < 4 {
        let mutable x = 0
        while x < 4 {
            let v = x + y * 4
            expect_pixel(img, x, y, v, v, v, 255)
            x += 1
        }
        y += 1
    }
    let info_res = image.png_info(data)
    when info_res is {
        Result.ok(value: info) => {
            testing.equal(info.width, 4)
            testing.equal(info.height, 4)
            testing.equal(info.bit_depth, 8)
            testing.equal(info.color_type, 0)
            testing.equal(info.interlace, 1)
        }
        Result.error(problem: e) => { testing.fail("info failed: " + e.message) }
    }
}

function make_gradient_rgba(w: integer, h: integer) -> ImageRGBA {
    let img = image.new_rgba(image.rect(0, 0, w, h))
    let mutable y = 0
    while y < h {
        let mutable x = 0
        while x < w {
            image.rgba_set(img, x, y, image.rgba_color((x * 37 + y * 11) & 255, (x * 17 + y * 53) & 255, (x * 71 + y * 7) & 255, (x * 13 + y * 29 + 90) & 255))
            x += 1
        }
        y += 1
    }
    return img
}

function test_encoder_roundtrips() {
    let img = make_gradient_rgba(7, 5)
    // Default adaptive encoder.
    when image.png_encode_rgba(img) is {
        Result.ok(value: data) => {
            let back = decode_ok(data)
            same_image(img, back)
        }
        Result.error(problem: e) => { testing.fail("rgba encode failed: " + e.message) }
    }
    // Every filter mode, both non-interlaced and Adam7 interlaced, + 16-bit.
    let mutable f = -1
    while f <= 4 {
        let mutable mode = 0
        while mode < 2 {
            let opts = image.png_encode_options_new(6, 8, mode, f, 6)
            let data = encode_ok(img, opts)
            let back = decode_ok(data)
            same_image(img, back)
            mode += 1
        }
        f += 1
    }
    // Opaque RGB 8 and 16-bit.
    let rgb = image.new_rgba(image.rect(0, 0, 5, 3))
    let mutable y = 0
    while y < 3 {
        let mutable x = 0
        while x < 5 {
            image.rgba_set(rgb, x, y, image.rgba_color(x * 40, y * 70, (x + y) * 30, 255))
            x += 1
        }
        y += 1
    }
    let rgb8 = decode_ok(encode_ok(rgb, image.png_encode_options_new(2, 8, 0, -1)))
    same_image(rgb, rgb8)
    let rgb16 = decode_ok(encode_ok(rgb, image.png_encode_options_new(2, 16, 1, 2)))
    same_image(rgb, rgb16)
    // Gray+alpha 8 and 16-bit.
    let ga = image.new_rgba(image.rect(0, 0, 4, 2))
    y = 0
    while y < 2 {
        let mutable x = 0
        while x < 4 {
            let v = x * 60 + y * 20
            image.rgba_set(ga, x, y, image.rgba_color(v, v, v, 255 - x * 40))
            x += 1
        }
        y += 1
    }
    same_image(ga, decode_ok(encode_ok(ga, image.png_encode_options_new(4, 8, 0, -1))))
    same_image(ga, decode_ok(encode_ok(ga, image.png_encode_options_new(4, 16, 1, 3))))
    // Grayscale encodings via conversion.
    let gray = image.new_rgba(image.rect(0, 0, 4, 1))
    image.rgba_set(gray, 0, 0, image.rgba_color(0, 0, 0, 255))
    image.rgba_set(gray, 1, 0, image.rgba_color(85, 85, 85, 255))
    image.rgba_set(gray, 2, 0, image.rgba_color(170, 170, 170, 255))
    image.rgba_set(gray, 3, 0, image.rgba_color(255, 255, 255, 255))
    same_image(gray, decode_ok(encode_ok(gray, image.png_encode_options_new(0, 8, 0, -1))))
    same_image(gray, decode_ok(encode_ok(gray, image.png_encode_options_new(0, 16, 1, 4))))
    same_image(gray, decode_ok(encode_ok(gray, image.png_encode_options_new(0, 2, 0, -1))))
    same_image(gray, decode_ok(encode_ok(gray, image.png_encode_options_new(0, 4, 0, -1))))
    let bw = image.new_rgba(image.rect(0, 0, 2, 1))
    image.rgba_set(bw, 0, 0, image.rgba_color(0, 0, 0, 255))
    image.rgba_set(bw, 1, 0, image.rgba_color(255, 255, 255, 255))
    same_image(bw, decode_ok(encode_ok(bw, image.png_encode_options_new(0, 1, 0, -1))))
    when image.png_encode_gray(gray) is {
        Result.ok(value: data) => { same_image(gray, decode_ok(data)) }
        Result.error(problem: e) => { testing.fail("gray encode failed: " + e.message) }
    }
    // Palette encodings with alpha and bit depths 1,2,4,8.
    let pal_img = image.new_rgba(image.rect(0, 0, 4, 2))
    y = 0
    while y < 2 {
        let mutable x = 0
        while x < 4 {
            let idx = (x + y) % 4
            if idx == 0 then { image.rgba_set(pal_img, x, y, image.rgba_color(255, 0, 0, 255)) }
            else if idx == 1 then { image.rgba_set(pal_img, x, y, image.rgba_color(0, 255, 0, 128)) }
            else if idx == 2 then { image.rgba_set(pal_img, x, y, image.rgba_color(0, 0, 255, 0)) }
            else { image.rgba_set(pal_img, x, y, image.rgba_color(255, 255, 0, 255)) }
            x += 1
        }
        y += 1
    }
    let mutable mut_depth = 2
    while mut_depth <= 8 {
        let data = encode_ok(pal_img, image.png_encode_options_new(3, mut_depth, 0, -1))
        same_image(pal_img, decode_ok(data))
        let info_res = image.png_info(data)
        when info_res is {
            Result.ok(value: info) => {
                testing.equal(info.color_type, 3)
                testing.equal(info.bit_depth, mut_depth)
                testing.is_true(info.has_plte)
                testing.is_true(info.has_trns)
            }
            Result.error(problem: e) => { testing.fail("palette info failed: " + e.message) }
        }
        if mut_depth == 2 then { mut_depth = 4 } else if mut_depth == 4 then { mut_depth = 8 } else { mut_depth = 9 }
    }
    let pal_interlaced = decode_ok(encode_ok(pal_img, image.png_encode_options_new(3, 4, 1, -1)))
    same_image(pal_img, pal_interlaced)
    // RGBA64 encode/decode exact roundtrip.
    let img64 = image.rgba64_new(image.rect(0, 0, 3, 2))
    y = 0
    while y < 2 {
        let mutable x = 0
        while x < 3 {
            image.rgba64_set_rgba64(img64, x, y, image.rgba64_color(x * 0x1234 + 0x0401, y * 0x2345 + 0x1001, x * 0x3456 + 0x2001, 0x8000 + x * 100 + y))
            x += 1
        }
        y += 1
    }
    when image.png_encode_rgba64(img64) is {
        Result.ok(value: data) => {
            let back = decode64_ok(data)
            testing.equal(image.rect_dx(back.rect), 3)
            testing.equal(image.rect_dy(back.rect), 2)
            y = 0
            while y < 2 {
                let mutable x = 0
                while x < 3 {
                    let a = image.rgba64_image_at(img64, x, y)
                    let b = image.rgba64_image_at(back, x, y)
                    testing.equal(image.color_r16(b), image.color_r16(a))
                    testing.equal(image.color_g16(b), image.color_g16(a))
                    testing.equal(image.color_b16(b), image.color_b16(a))
                    testing.equal(image.color_a16(b), image.color_a16(a))
                    x += 1
                }
                y += 1
            }
        }
        Result.error(problem: e) => { testing.fail("rgba64 encode failed: " + e.message) }
    }
}

function test_chunks_metadata_and_malformed() {
    let raw = t_bytes([0, 1, 2, 3, 4])
    let gama = t_chunk("gAMA", t_bytes([0, 0, 0xB1, 0x8F]))
    let srgb = t_chunk("sRGB", t_bytes([0]))
    let text = t_chunk("tEXt", t_bytes([107, 101, 121, 0, 118, 97, 108]))
    let data = t_build(1, 1, 8, 6, 0, raw, [gama, srgb, text])
    let img = decode_ok(data)
    expect_pixel(img, 0, 0, 1, 2, 3, 4)
    let info_res = image.png_info(data)
    when info_res is {
        Result.ok(value: info) => {
            testing.equal(info.gamma, 45455)
            testing.is_true(info.has_gamma)
            testing.equal(info.srgb_intent, 0)
            testing.is_true(info.has_srgb)
            testing.is_false(info.has_plte)
            testing.is_false(info.has_trns)
        }
        Result.error(problem: e) => { testing.fail("metadata info failed: " + e.message) }
    }

    // Two IDAT chunks concatenate.
    let compressed = compression.zlib_compress(raw, 6)
    let mutable z = bytes.new()
    when compressed is {
        Result.ok(value: d) => { z = d }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mid = bytes.length(z) / 2
    let split = t_signature()
    bytes.append_bytes(split, t_ihdr(1, 1, 8, 6, 0))
    bytes.append_bytes(split, t_chunk("IDAT", bytes.slice(z, 0, mid)))
    bytes.append_bytes(split, t_chunk("IDAT", bytes.slice(z, mid, bytes.length(z))))
    bytes.append_bytes(split, t_chunk("IEND", bytes.new()))
    expect_pixel(decode_ok(split), 0, 0, 1, 2, 3, 4)

    // Config validation.
    when image.png_decode_config(data) is {
        Result.ok(value: cfg) => {
            testing.equal(cfg.width, 1)
            testing.equal(cfg.height, 1)
            testing.equal(cfg.color_type, 6)
        }
        Result.error(problem: e) => { testing.fail("config failed: " + e.message) }
    }

    // Bad signature.
    let bad_sig = bytes.copy(data)
    _runtime_bytes_set(bad_sig, 7, 0)
    expect_error(bad_sig, "bad signature byte")
    testing.is_true(errors.is_error(image.png_decode_config(bad_sig)))

    // CRC corruption in IHDR and IDAT.
    let bad_ihdr_crc = bytes.copy(data)
    _runtime_bytes_set(bad_ihdr_crc, 16, 2)
    expect_error(bad_ihdr_crc, "bad IHDR crc")
    testing.is_true(errors.is_error(image.png_decode_config(bad_ihdr_crc)))
    let bad_idat = t_signature()
    bytes.append_bytes(bad_idat, t_ihdr(1, 1, 8, 6, 0))
    let idat_chunk = t_chunk("IDAT", z)
    _runtime_bytes_set(idat_chunk, bytes.length(idat_chunk) - 1, (_runtime_bytes_get(idat_chunk, bytes.length(idat_chunk) - 1) & 255) ^ 1)
    bytes.append_bytes(bad_idat, idat_chunk)
    bytes.append_bytes(bad_idat, t_chunk("IEND", bytes.new()))
    expect_error(bad_idat, "bad IDAT crc")

    // Truncated chunk / missing IEND / missing IDAT.
    let truncated = bytes.slice(data, 0, bytes.length(data) - 4)
    expect_error(truncated, "truncated IEND")
    let no_iend = t_signature()
    bytes.append_bytes(no_iend, t_ihdr(1, 1, 8, 6, 0))
    bytes.append_bytes(no_iend, t_chunk("IDAT", z))
    expect_error(no_iend, "missing IEND")
    let no_idat = t_signature()
    bytes.append_bytes(no_idat, t_ihdr(1, 1, 8, 6, 0))
    bytes.append_bytes(no_idat, t_chunk("IEND", bytes.new()))
    expect_error(no_idat, "missing IDAT")

    // Unknown critical chunk rejected; unknown ancillary accepted.
    expect_error(t_build(1, 1, 8, 6, 0, raw, [t_chunk("ABCD", bytes.new())]), "unknown critical chunk")
    let ancillary = decode_ok(t_build(1, 1, 8, 6, 0, raw, [t_chunk("abCd", t_bytes([1, 2]))]))
    expect_pixel(ancillary, 0, 0, 1, 2, 3, 4)

    // Invalid IHDR variants.
    let bad_depth = t_signature()
    bytes.append_bytes(bad_depth, t_ihdr(1, 1, 4, 2, 0))
    bytes.append_bytes(bad_depth, t_chunk("IDAT", z))
    bytes.append_bytes(bad_depth, t_chunk("IEND", bytes.new()))
    expect_error(bad_depth, "invalid RGB bit depth")
    let bad_color = t_signature()
    bytes.append_bytes(bad_color, t_ihdr(1, 1, 8, 5, 0))
    bytes.append_bytes(bad_color, t_chunk("IDAT", z))
    bytes.append_bytes(bad_color, t_chunk("IEND", bytes.new()))
    expect_error(bad_color, "invalid color type")
    let bad_interlace = t_signature()
    bytes.append_bytes(bad_interlace, t_ihdr(1, 1, 8, 6, 2))
    bytes.append_bytes(bad_interlace, t_chunk("IDAT", z))
    bytes.append_bytes(bad_interlace, t_chunk("IEND", bytes.new()))
    expect_error(bad_interlace, "invalid interlace method")
    let zero_w = t_signature()
    bytes.append_bytes(zero_w, t_ihdr(0, 1, 8, 6, 0))
    bytes.append_bytes(zero_w, t_chunk("IDAT", z))
    bytes.append_bytes(zero_w, t_chunk("IEND", bytes.new()))
    expect_error(zero_w, "zero width")
    // Non-first IHDR.
    let late_ihdr = t_signature()
    bytes.append_bytes(late_ihdr, t_chunk("tEXt", t_bytes([1])))
    bytes.append_bytes(late_ihdr, t_ihdr(1, 1, 8, 6, 0))
    bytes.append_bytes(late_ihdr, t_chunk("IDAT", z))
    bytes.append_bytes(late_ihdr, t_chunk("IEND", bytes.new()))
    expect_error(late_ihdr, "IHDR not first")

    // Invalid PLTE / tRNS combinations.
    let no_plte = t_signature()
    bytes.append_bytes(no_plte, t_ihdr(1, 1, 8, 3, 0))
    bytes.append_bytes(no_plte, t_chunk("IDAT", compression_ok(t_bytes([0, 0]))))
    bytes.append_bytes(no_plte, t_chunk("IEND", bytes.new()))
    // IDAT is allowed before PLTE check? palette requires PLTE before IDAT; this must fail.
    expect_error(no_plte, "palette missing PLTE")
    let bad_plte_len = t_build(1, 1, 8, 3, 0, t_bytes([0, 0]), [t_chunk("PLTE", t_bytes([1, 2]))])
    expect_error(bad_plte_len, "bad PLTE length")
    let gray_plte = t_build(1, 1, 8, 0, 0, t_bytes([0, 1]), [t_chunk("PLTE", t_bytes([1, 2, 3]))])
    expect_error(gray_plte, "PLTE on grayscale")
    let bad_trns = t_build(1, 1, 8, 0, 0, t_bytes([0, 1]), [t_chunk("tRNS", t_bytes([0]))])
    expect_error(bad_trns, "bad tRNS length")
    let rgba_trns = t_build(1, 1, 8, 6, 0, t_bytes([0, 1, 2, 3, 4]), [t_chunk("tRNS", t_bytes([0, 1, 0, 1, 0, 1]))])
    expect_error(rgba_trns, "tRNS forbidden with alpha")
    let bad_gama = t_build(1, 1, 8, 6, 0, raw, [t_chunk("gAMA", t_bytes([0, 1]))])
    expect_error(bad_gama, "bad gAMA length")
    let zero_gama = t_build(1, 1, 8, 6, 0, raw, [t_chunk("gAMA", t_bytes([0, 0, 0, 0]))])
    expect_error(zero_gama, "zero gAMA value")
    let bad_srgb = t_build(1, 1, 8, 6, 0, raw, [t_chunk("sRGB", t_bytes([4]))])
    expect_error(bad_srgb, "bad sRGB intent")
    let empty_pal_trns = t_build(1, 1, 8, 3, 0, t_bytes([0, 0]), [t_chunk("PLTE", t_bytes([1, 2, 3])), t_chunk("tRNS", bytes.new())])
    expect_error(empty_pal_trns, "empty palette tRNS")
    // Palette index out of range.
    let plte_one = t_chunk("PLTE", t_bytes([1, 2, 3]))
    let pal_oob = t_build(1, 1, 8, 3, 0, t_bytes([0, 5]), [plte_one])
    expect_error(pal_oob, "palette index out of range")

    // Corrupt zlib data / truncated raw pixels / unknown filter.
    let bad_zlib = t_finish(1, 1, 8, 6, 0, [], t_bytes([1, 2, 3, 4]), [])
    expect_error(bad_zlib, "corrupt zlib")
    let short_raw = t_build(2, 2, 8, 6, 0, t_bytes([0, 1, 2, 3, 4]), [])
    expect_error(short_raw, "truncated scanlines")
    let bad_filter = t_build(1, 1, 8, 6, 0, t_bytes([5, 1, 2, 3, 4]), [])
    expect_error(bad_filter, "unknown filter byte")
    // Non-consecutive IDAT chunks.
    let nonconsec = t_signature()
    bytes.append_bytes(nonconsec, t_ihdr(1, 1, 8, 6, 0))
    bytes.append_bytes(nonconsec, t_chunk("IDAT", bytes.slice(z, 0, mid)))
    bytes.append_bytes(nonconsec, t_chunk("tEXt", t_bytes([1])))
    bytes.append_bytes(nonconsec, t_chunk("IDAT", bytes.slice(z, mid, bytes.length(z))))
    bytes.append_bytes(nonconsec, t_chunk("IEND", bytes.new()))
    expect_error(nonconsec, "non-consecutive IDAT")
    // Nonzero IEND length.
    let bad_iend = t_signature()
    bytes.append_bytes(bad_iend, t_ihdr(1, 1, 8, 6, 0))
    bytes.append_bytes(bad_iend, t_chunk("IDAT", z))
    bytes.append_bytes(bad_iend, t_chunk("IEND", t_bytes([1])))
    expect_error(bad_iend, "nonzero IEND length")
}

function compression_ok(data: Bytes) -> Bytes {
    let compressed = compression.zlib_compress(data, 6)
    when compressed is {
        Result.ok(value: z) => { return z }
        Result.error(problem: e) => {
            testing.fail("zlib compress failed: " + e.message)
            return bytes.new()
        }
    }
    return bytes.new()
}

function main() {
    test_filters_known_vectors()
    test_color_types_and_depths()
    test_adam7_known_vector()
    test_encoder_roundtrips()
    test_chunks_metadata_and_malformed()
    print("image_png_full ok")
}
