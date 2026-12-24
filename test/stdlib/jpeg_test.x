import bytes
import errors
import image
import jpeg
import testing


function jpeg_test_u16(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function jpeg_test_compare(a: ImageRGBA, b: ImageRGBA) {
    testing.equal(image.rect_dx(a.rect), image.rect_dx(b.rect))
    testing.equal(image.rect_dy(a.rect), image.rect_dy(b.rect))
    let w = image.rect_dx(a.rect)
    let h = image.rect_dy(a.rect)
    let mutable y = 0
    while y < h {
        let mutable x = 0
        while x < w {
            let ca = image.rgba_at(a, x, y)
            let cb = image.rgba_at(b, x, y)
            testing.equal(cb.r, ca.r)
            testing.equal(cb.g, ca.g)
            testing.equal(cb.b, ca.b)
            x += 1
        }
        y += 1
    }
}

function jpeg_test_decode(data: Bytes, label: string) -> ImageRGBA {
    when jpeg.decode(data) is {
        Result.ok(value: img) => { return img }
        Result.error(problem: e) => {
            testing.fail(label + ": " + e.message)
            return image.new_rgba(image.rect(0, 0, 0, 0))
        }
    }
}

function jpeg_test_find(data: Bytes, b0: integer, b1: integer) -> integer {
    let total = bytes.length(data)
    let mutable i = 0
    while i + 1 < total {
        if (_runtime_bytes_get(data, i) & 255) == b0 and (_runtime_bytes_get(data, i + 1) & 255) == b1 then {
            return i
        }
        i += 1
    }
    return -1
}

function test_jpeg_restart_and_malformed() {
    let src = image.new_rgba(image.rect(0, 0, 32, 24))
    let mutable y = 0
    while y < 24 {
        let mutable x = 0
        while x < 32 {
            image.rgba_set(src, x, y, image.rgba_color((x * 7 + y * 3) & 255, (x * 2 + y * 9) & 255, (x * 11 + y * 5) & 255, 255))
            x += 1
        }
        y += 1
    }
    let base = jpeg.encode(src, 85)
    let mutable base_data = bytes.new()
    when base is {
        Result.ok(value: d) => { base_data = d }
        Result.error(problem: e) => { testing.fail("jpeg baseline encode failed: " + e.message) }
    }
    let base_img = jpeg_test_decode(base_data, "baseline decode")
    let intervals = [1, 2, 3, 7, 25]
    let mutable ii = 0
    while ii < intervals.length() {
        let interval = intervals[ii]
        let encoded = jpeg.encode_with_restart(src, 85, interval)
        let mutable data = bytes.new()
        when encoded is {
            Result.ok(value: d) => { data = d }
            Result.error(problem: e) => { testing.fail("jpeg restart encode failed: " + e.message) }
        }
        testing.is_true(jpeg_test_find(data, 0xFF, 0xDD) >= 0)
        let img = jpeg_test_decode(data, "restart decode")
        jpeg_test_compare(base_img, img)
        ii += 1
    }
    // Options wrapper.
    let opts = JPEGEncodeOptions(quality: 80, restart_interval: 4)
    let enc_opts = jpeg.encode_with_options(src, opts)
    testing.is_true(errors.is_ok(enc_opts))
    // Malformed streams must return errors rather than crash.
    let bad_sof = bytes.new()
    bytes.append(bad_sof, 0xFF); bytes.append(bad_sof, 0xD8)
    bytes.append(bad_sof, 0xFF); bytes.append(bad_sof, 0xC0)
    jpeg_test_u16(bad_sof, 3)
    bytes.append(bad_sof, 8)
    testing.is_true(errors.is_error(jpeg.decode(bad_sof)))
    let bad_dht = bytes.new()
    bytes.append(bad_dht, 0xFF); bytes.append(bad_dht, 0xD8)
    bytes.append(bad_dht, 0xFF); bytes.append(bad_dht, 0xC4)
    jpeg_test_u16(bad_dht, 1)
    testing.is_true(errors.is_error(jpeg.decode(bad_dht)))
    let bad_dqt = bytes.new()
    bytes.append(bad_dqt, 0xFF); bytes.append(bad_dqt, 0xD8)
    bytes.append(bad_dqt, 0xFF); bytes.append(bad_dqt, 0xDB)
    jpeg_test_u16(bad_dqt, 200)
    testing.is_true(errors.is_error(jpeg.decode(bad_dqt)))
    // Unknown scan component id.
    let bad_comp = bytes.new()
    bytes.append(bad_comp, 0xFF); bytes.append(bad_comp, 0xD8)
    bytes.append(bad_comp, 0xFF); bytes.append(bad_comp, 0xC0)
    jpeg_test_u16(bad_comp, 17)
    bytes.append(bad_comp, 8)
    jpeg_test_u16(bad_comp, 8)
    jpeg_test_u16(bad_comp, 8)
    bytes.append(bad_comp, 3)
    bytes.append(bad_comp, 1); bytes.append(bad_comp, 0x11); bytes.append(bad_comp, 0)
    bytes.append(bad_comp, 2); bytes.append(bad_comp, 0x11); bytes.append(bad_comp, 0)
    bytes.append(bad_comp, 3); bytes.append(bad_comp, 0x11); bytes.append(bad_comp, 0)
    bytes.append(bad_comp, 0xFF); bytes.append(bad_comp, 0xDA)
    jpeg_test_u16(bad_comp, 12)
    bytes.append(bad_comp, 3)
    bytes.append(bad_comp, 9); bytes.append(bad_comp, 0)
    bytes.append(bad_comp, 2); bytes.append(bad_comp, 0x11)
    bytes.append(bad_comp, 3); bytes.append(bad_comp, 0x11)
    bytes.append(bad_comp, 0); bytes.append(bad_comp, 63); bytes.append(bad_comp, 0)
    testing.is_true(errors.is_error(jpeg.decode(bad_comp)))
    // Truncated entropy data.
    let truncated = bytes.slice(base_data, 0, bytes.length(base_data) / 2)
    testing.is_true(errors.is_error(jpeg.decode(truncated)))
    // Bad SOS Huffman table selector.
    let sos_pos = jpeg_test_find(base_data, 0xFF, 0xDA)
    testing.is_true(sos_pos >= 0)
    let bad_selector = bytes.copy(base_data)
    _runtime_bytes_set(bad_selector, sos_pos + 2 + 5, 0xEE)
    testing.is_true(errors.is_error(jpeg.decode(bad_selector)))
    // Invalid image dimensions for encode.
    let empty = image.new_rgba(image.rect(0, 0, 0, 0))
    testing.is_true(errors.is_error(jpeg.encode(empty, 75)))
}

function main() {
    let src = image.new_rgba(image.rect(0, 0, 16, 16))
    let mutable y = 0
    while y < 16 {
        let mutable x = 0
        while x < 16 {
            if x < 8 and y < 8 then {
                image.rgba_set(src, x, y, image.rgba_color(255, 0, 0, 255))
            } else if x >= 8 and y < 8 then {
                image.rgba_set(src, x, y, image.rgba_color(0, 255, 0, 255))
            } else {
                image.rgba_set(src, x, y, image.rgba_color(0, 0, 255, 255))
            }
            x += 1
        }
        y += 1
    }
    let encoded = jpeg.encode(src, 90)
    let mutable data = bytes.new()
    when encoded is {
        Result.ok(value: raw) => { data = raw }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(_runtime_bytes_get(data, 0), 255)
    testing.equal(_runtime_bytes_get(data, 1), 216)
    let decoded = jpeg.decode(data)
    when decoded is {
        Result.ok(value: img) => {
            testing.equal(image.rect_dx(img.rect), 16)
            testing.equal(image.rect_dy(img.rect), 16)
            let red = image.rgba_at(img, 2, 2)
            let green = image.rgba_at(img, 12, 2)
            let blue = image.rgba_at(img, 2, 12)
            testing.is_true(red.r > 150 and red.g < 80)
            testing.is_true(green.g > 150 and green.r < 80)
            testing.is_true(blue.b > 150 and blue.r < 80)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let cfg = jpeg.decode_config(data)
    when cfg is {
        Result.ok(value: c) => { testing.equal(c.width, 16); testing.equal(c.height, 16) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad = jpeg.decode(bytes.from_string("not jpeg"))
    when bad is {
        Result.ok(value: _) => { testing.fail("expected error") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    test_jpeg_restart_and_malformed()
    print("jpeg ok")
}
