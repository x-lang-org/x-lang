import bytes
import errors
import gif
import image
import lzw
import testing


function gif_bytes(xs: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < xs.length() {
        bytes.append(out, xs[i])
        i += 1
    }
    return out
}

function gif_test_u16(out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
}

function gif_test_subblocks(out: Bytes, data: Bytes) {
    let total = bytes.length(data)
    let mutable pos = 0
    while pos < total {
        let mutable n = total - pos
        if n > 255 then { n = 255 }
        bytes.append(out, n)
        let mutable j = 0
        while j < n {
            bytes.append(out, _runtime_bytes_get(data, pos + j))
            j += 1
        }
        pos += n
    }
    bytes.append(out, 0)
}

function gif_test_gce(out: Bytes, disposal: integer, delay: integer, trans_index: integer) {
    bytes.append(out, 0x21)
    bytes.append(out, 0xF9)
    bytes.append(out, 0x04)
    let mutable packed = (disposal & 7) << 2
    if trans_index >= 0 then { packed = packed | 1 }
    bytes.append(out, packed)
    gif_test_u16(out, delay)
    if trans_index >= 0 then { bytes.append(out, trans_index & 255) } else { bytes.append(out, 0) }
    bytes.append(out, 0)
}

function gif_test_frame(out: Bytes, left: integer, top: integer, w: integer, h: integer, indices: Bytes) {
    bytes.append(out, 0x2C)
    gif_test_u16(out, left)
    gif_test_u16(out, top)
    gif_test_u16(out, w)
    gif_test_u16(out, h)
    bytes.append(out, 0)
    let compressed = gif.lzw_encode(indices, 2)
    bytes.append(out, 2)
    gif_test_subblocks(out, compressed)
}

function test_gif_animation_encode_decode() {
    let f0 = image.new_rgba(image.rect(0, 0, 4, 3))
    let f1 = image.new_rgba(image.rect(0, 0, 4, 3))
    let f2 = image.new_rgba(image.rect(0, 0, 4, 3))
    let mutable y = 0
    while y < 3 {
        let mutable x = 0
        while x < 4 {
            if x < 2 then { image.rgba_set(f0, x, y, image.rgba_color(255, 0, 0, 255)) } else { image.rgba_set(f0, x, y, image.rgba_color(0, 255, 0, 255)) }
            if y < 2 then { image.rgba_set(f1, x, y, image.rgba_color(0, 0, 255, 255)) } else { image.rgba_set(f1, x, y, image.rgba_color(255, 255, 0, 255)) }
            image.rgba_set(f2, x, y, image.rgba_color((x * 60) & 255, (y * 80) & 255, 128, 255))
            x += 1
        }
        y += 1
    }
    let frames = [f0, f1, f2]
    let delays = [10, 20, 30]
    let disposals = [0, 1, 2]
    let encoded = gif.encode_animation(frames, delays, disposals, 3)
    let mutable data = bytes.new()
    when encoded is {
        Result.ok(value: raw) => { data = raw }
        Result.error(problem: e) => { testing.fail("animation encode failed: " + e.message) }
    }
    let decoded = gif.decode_frames(data)
    when decoded is {
        Result.ok(value: list) => {
            testing.equal(list.length(), 3)
            let mutable i = 0
            while i < 3 {
                testing.equal(list[i].delay, delays[i])
                testing.equal(list[i].disposal, disposals[i])
                testing.equal(list[i].loop_count, 3)
                testing.equal(list[i].background_index, 0)
                testing.equal(list[i].config.width, 4)
                testing.equal(list[i].config.height, 3)
                i += 1
            }
        }
        Result.error(problem: e) => { testing.fail("animation decode_frames failed: " + e.message) }
    }
    let all = gif.decode_all(data)
    when all is {
        Result.ok(value: list) => {
            testing.equal(list.length(), 3)
            let mutable i = 0
            while i < list.length() {
                let src = frames[i]
                let mutable mut_y = 0
                while mut_y < 3 {
                    let mutable mut_x = 0
                    while mut_x < 4 {
                        let a = image.rgba_at(src, mut_x, mut_y)
                        let b = image.rgba_at(list[i], mut_x, mut_y)
                        testing.equal(b.r, a.r)
                        testing.equal(b.g, a.g)
                        testing.equal(b.b, a.b)
                        mut_x += 1
                    }
                    mut_y += 1
                }
                i += 1
            }
        }
        Result.error(problem: e) => { testing.fail("animation decode_all failed: " + e.message) }
    }
}

function images_ok_width(f: GIFImage) -> integer {
    let _ = f
    return image.rect_dx(f.image.rect)
}

function test_gif_disposal_and_transparency() {
    // Global palette: 0 red, 1 green, 2 blue, 3 yellow. Background index = 1 (green).
    let data = bytes.new()
    bytes.append_string(data, "GIF89a")
    gif_test_u16(data, 4)
    gif_test_u16(data, 4)
    bytes.append(data, 0x80 | (1 << 4) | 1)
    bytes.append(data, 1)
    bytes.append(data, 0)
    let pal = [255, 0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 0]
    let mutable pi = 0
    while pi < pal.length() { bytes.append(data, pal[pi]); pi += 1 }
    // Frame 1: full red with disposal background (3), delay 5.
    gif_test_gce(data, 3, 5, -1)
    gif_test_frame(data, 0, 0, 4, 4, gif_bytes([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))
    // Frame 2: 1 blue pixel at (1,1), disposal previous (2), delay 7.
    gif_test_gce(data, 2, 7, -1)
    gif_test_frame(data, 1, 1, 1, 1, gif_bytes([2]))
    // Frame 3: 1 yellow pixel at (2,2), disposal none.
    gif_test_gce(data, 0, 0, -1)
    gif_test_frame(data, 2, 2, 1, 1, gif_bytes([3]))
    bytes.append(data, 0x3B)
    let frames_res = gif.decode_frames(data)
    when frames_res is {
        Result.ok(value: list) => {
            testing.equal(list.length(), 3)
            testing.equal(list[0].delay, 5)
            testing.equal(list[0].disposal, 3)
            testing.equal(list[1].delay, 7)
            testing.equal(list[1].disposal, 2)
            testing.equal(list[2].disposal, 0)
            testing.equal(list[0].background_index, 1)
            // Frame 0 is all red.
            testing.equal(image.rgba_at(list[0].image, 0, 0).r, 255)
            // Frame 1: previous background disposal cleared to logical bg green, then blue at (1,1).
            let f1p = image.rgba_at(list[1].image, 0, 0)
            testing.equal(f1p.r, 0)
            testing.equal(f1p.g, 255)
            testing.equal(f1p.b, 0)
            testing.equal(f1p.a, 255)
            let f1c = image.rgba_at(list[1].image, 1, 1)
            testing.equal(f1c.b, 255)
            testing.equal(f1c.a, 255)
            // Frame 2: previous disposal restored pre-frame-2 canvas (green) then yellow at (2,2).
            let f2p = image.rgba_at(list[2].image, 0, 0)
            testing.equal(f2p.g, 255)
            testing.equal(f2p.b, 0)
            let f2c = image.rgba_at(list[2].image, 2, 2)
            testing.equal(f2c.r, 255)
            testing.equal(f2c.g, 255)
            testing.equal(f2c.b, 0)
            let restored = image.rgba_at(list[2].image, 1, 1)
            testing.equal(restored.r, 0)
            testing.equal(restored.g, 255)
            testing.equal(restored.b, 0)
        }
        Result.error(problem: e) => { testing.fail("disposal decode failed: " + e.message) }
    }
    // Transparency: frame 1 red full, frame 2 2x2 at (1,1) with transparent index 3.
    let tdata = bytes.new()
    bytes.append_string(tdata, "GIF89a")
    gif_test_u16(tdata, 4)
    gif_test_u16(tdata, 4)
    bytes.append(tdata, 0x80 | (1 << 4) | 1)
    bytes.append(tdata, 0)
    bytes.append(tdata, 0)
    pi = 0
    while pi < pal.length() { bytes.append(tdata, pal[pi]); pi += 1 }
    gif_test_gce(tdata, 0, 0, -1)
    gif_test_frame(tdata, 0, 0, 4, 4, gif_bytes([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))
    gif_test_gce(tdata, 0, 0, 3)
    gif_test_frame(tdata, 1, 1, 2, 2, gif_bytes([3, 2, 2, 3]))
    bytes.append(tdata, 0x3B)
    let timgs = gif.decode_all(tdata)
    when timgs is {
        Result.ok(value: list) => {
            testing.equal(list.length(), 2)
            let base = image.rgba_at(list[1], 1, 1)
            testing.equal(base.r, 255)
            let blue = image.rgba_at(list[1], 2, 1)
            testing.equal(blue.b, 255)
            testing.equal(blue.r, 0)
            let blue2 = image.rgba_at(list[1], 1, 2)
            testing.equal(blue2.b, 255)
            let base2 = image.rgba_at(list[1], 2, 2)
            testing.equal(base2.r, 255)
            let outside = image.rgba_at(list[1], 3, 3)
            testing.equal(outside.r, 255)
        }
        Result.error(problem: e) => { testing.fail("transparency decode failed: " + e.message) }
    }
}

function test_gif_lzw_compression_integration() {
    let raw = bytes.new()
    let mutable i = 0
    while i < 500 {
        bytes.append(raw, i % 4)
        i += 1
    }
    let enc = gif.lzw_encode(raw, 2)
    testing.is_true(bytes.length(enc) > 0)
    testing.is_true(bytes.length(enc) < bytes.length(raw))
    let dec = lzw.decode_all(enc, lzw.LSB, 2)
    when dec is {
        Result.ok(value: back) => { testing.is_true(bytes.equal(back, raw)) }
        Result.error(problem: e) => { testing.fail("lzw integration failed: " + e.message) }
    }
}

function main() {
    let src = image.new_rgba(image.rect(0, 0, 8, 6))
    let mutable y = 0
    while y < 6 {
        let mutable x = 0
        while x < 8 {
            if x < 4 then {
                image.rgba_set(src, x, y, image.rgba_color(255, 0, 0, 255))
            } else {
                image.rgba_set(src, x, y, image.rgba_color(0, 0, 255, 255))
            }
            x += 1
        }
        y += 1
    }
    let encoded = gif.encode(src, GIFOptions(num_colors: 4, quantizer: 0))
    let mutable data = bytes.new()
    when encoded is {
        Result.ok(value: raw) => { data = raw }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(_runtime_bytes_get(data, 0), 71)
    testing.equal(_runtime_bytes_get(data, 1), 73)
    testing.equal(_runtime_bytes_get(data, 2), 70)
    let decoded = gif.decode(data)
    when decoded is {
        Result.ok(value: img) => {
            testing.equal(image.rect_dx(img.rect), 8)
            testing.equal(image.rect_dy(img.rect), 6)
            let left = image.rgba_at(img, 1, 1)
            let right = image.rgba_at(img, 6, 1)
            testing.is_true(left.r > right.r)
            testing.is_true(right.b > left.b)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let cfg = gif.decode_config(data)
    when cfg is {
        Result.ok(value: c) => { testing.equal(c.width, 8); testing.equal(c.height, 6) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad = gif.decode(bytes.from_string("not a gif"))
    testing.is_true(errors.is_error(bad))
    let frames = [src, src]
    let all = gif.encode_all_rgba(frames)
    testing.is_true(errors.is_ok(all))
    test_gif_animation_encode_decode()
    test_gif_disposal_and_transparency()
    test_gif_lzw_compression_integration()
    print("gif ok")
}
