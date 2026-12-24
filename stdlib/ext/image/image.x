// Image primitives and PNG codec (Go image / image/png capability):
// Point, Rectangle, RGBA color/alpha types, RGBA image buffers and a genuine
// non-interlaced 8-bit PNG decoder/encoder using compression.zlib.

module image

import bytes
import compression
import errors
import hash

record ImageColor {
    r: integer,
    g: integer,
    b: integer,
    a: integer,
    r16: integer,
    g16: integer,
    b16: integer,
    a16: integer,
}

record ImagePoint {
    x: integer,
    y: integer,
}

record ImageRect {
    min_x: integer,
    min_y: integer,
    max_x: integer,
    max_y: integer,
}

record ImageRGBA {
    pix: Bytes,
    stride: integer,
    rect: ImageRect,
}

record ImageConfig {
    width: integer,
    height: integer,
    color_type: integer,
}

record ImageFormatError {
    message: string,
}

function image_color_black() -> ImageColor { return image_rgba_color(0, 0, 0, 255) }
function image_color_white() -> ImageColor { return image_rgba_color(255, 255, 255, 255) }
function image_color_transparent() -> ImageColor { return image_rgba_color(0, 0, 0, 0) }
function image_color_opaque() -> ImageColor { return image_rgba_color(0, 0, 0, 255) }

function image_color_is_opaque(c: ImageColor) -> boolean { return c.a == 255 }

function image_rgba_color(r: integer, g: integer, b: integer, a: integer) -> ImageColor {
    return ImageColor(
        r: r, g: g, b: b, a: a,
        r16: (r * 257) & 65535,
        g16: (g * 257) & 65535,
        b16: (b * 257) & 65535,
        a16: (a * 257) & 65535)
}

function image_rgba64_color(r: integer, g: integer, b: integer, a: integer) -> ImageColor {
    return ImageColor(
        r: (r >> 8) & 255, g: (g >> 8) & 255, b: (b >> 8) & 255, a: (a >> 8) & 255,
        r16: r & 65535, g16: g & 65535, b16: b & 65535, a16: a & 65535)
}

function image_color_r16(c: ImageColor) -> integer {
    if c.r16 != 0 or c.r != 0 then { return c.r16 }
    return (c.r * 257) & 65535
}
function image_color_g16(c: ImageColor) -> integer {
    if c.g16 != 0 or c.g != 0 then { return c.g16 }
    return (c.g * 257) & 65535
}
function image_color_b16(c: ImageColor) -> integer {
    if c.b16 != 0 or c.b != 0 then { return c.b16 }
    return (c.b * 257) & 65535
}
function image_color_a16(c: ImageColor) -> integer {
    if c.a16 != 0 or c.a != 0 then { return c.a16 }
    return (c.a * 257) & 65535
}

function image_color_rgba(c: ImageColor) -> (integer, integer, integer, integer) {
    return (c.r, c.g, c.b, c.a)
}


function image_pt(x: integer, y: integer) -> ImagePoint {
    return ImagePoint(x: x, y: y)
}

function image_point_add(p: ImagePoint, q: ImagePoint) -> ImagePoint {
    return ImagePoint(x: p.x + q.x, y: p.y + q.y)
}

function image_point_sub(p: ImagePoint, q: ImagePoint) -> ImagePoint {
    return ImagePoint(x: p.x - q.x, y: p.y - q.y)
}

function image_point_mul(p: ImagePoint, k: integer) -> ImagePoint {
    return ImagePoint(x: p.x * k, y: p.y * k)
}

function image_point_div(p: ImagePoint, k: integer) -> ImagePoint {
    return ImagePoint(x: p.x / k, y: p.y / k)
}

function image_point_mod(p: ImagePoint, q: ImagePoint) -> ImagePoint {
    return ImagePoint(x: p.x % q.x, y: p.y % q.y)
}

function image_point_eq(p: ImagePoint, q: ImagePoint) -> boolean {
    return p.x == q.x and p.y == q.y
}

function image_point_in(p: ImagePoint, r: ImageRect) -> boolean {
    return p.x >= r.min_x and p.y >= r.min_y and p.x < r.max_x and p.y < r.max_y
}

function image_point_string(p: ImagePoint) -> string {
    return "(" + string(p.x) + "," + string(p.y) + ")"
}

function image_rect(min_x: integer, min_y: integer, max_x: integer, max_y: integer) -> ImageRect {
    return ImageRect(min_x: min_x, min_y: min_y, max_x: max_x, max_y: max_y)
}

function image_rect_zero() -> ImageRect {
    return ImageRect(min_x: 0, min_y: 0, max_x: 0, max_y: 0)
}

function image_point_zero() -> ImagePoint {
    return ImagePoint(x: 0, y: 0)
}

function image_rect_dx(r: ImageRect) -> integer { return r.max_x - r.min_x }
function image_rect_dy(r: ImageRect) -> integer { return r.max_y - r.min_y }
function image_rect_empty(r: ImageRect) -> boolean { return r.max_x <= r.min_x or r.max_y <= r.min_y }
function image_rect_size(r: ImageRect) -> ImagePoint { return ImagePoint(x: r.max_x - r.min_x, y: r.max_y - r.min_y) }

function image_rect_eq(a: ImageRect, b: ImageRect) -> boolean {
    return a.min_x == b.min_x and a.min_y == b.min_y and a.max_x == b.max_x and a.max_y == b.max_y
}

function image_rect_in(r: ImageRect, s: ImageRect) -> boolean {
    return r.min_x >= s.min_x and r.min_y >= s.min_y and r.max_x <= s.max_x and r.max_y <= s.max_y
}

function image_rect_intersect(a: ImageRect, b: ImageRect) -> ImageRect {
    let mutable min_x = a.min_x
    if b.min_x > min_x then { min_x = b.min_x }
    let mutable min_y = a.min_y
    if b.min_y > min_y then { min_y = b.min_y }
    let mutable max_x = a.max_x
    if b.max_x < max_x then { max_x = b.max_x }
    let mutable max_y = a.max_y
    if b.max_y < max_y then { max_y = b.max_y }
    if max_x < min_x then { max_x = min_x }
    if max_y < min_y then { max_y = min_y }
    return ImageRect(min_x: min_x, min_y: min_y, max_x: max_x, max_y: max_y)
}

function image_rect_union(a: ImageRect, b: ImageRect) -> ImageRect {
    if image_rect_empty(a) then { return b }
    if image_rect_empty(b) then { return a }
    let mutable min_x = a.min_x
    if b.min_x < min_x then { min_x = b.min_x }
    let mutable min_y = a.min_y
    if b.min_y < min_y then { min_y = b.min_y }
    let mutable max_x = a.max_x
    if b.max_x > max_x then { max_x = b.max_x }
    let mutable max_y = a.max_y
    if b.max_y > max_y then { max_y = b.max_y }
    return ImageRect(min_x: min_x, min_y: min_y, max_x: max_x, max_y: max_y)
}

function image_rect_inset(r: ImageRect, n: integer) -> ImageRect {
    let mutable min_x = r.min_x + n
    let mutable min_y = r.min_y + n
    let mutable max_x = r.max_x - n
    let mutable max_y = r.max_y - n
    if max_x < min_x then { max_x = min_x }
    if max_y < min_y then { max_y = min_y }
    return ImageRect(min_x: min_x, min_y: min_y, max_x: max_x, max_y: max_y)
}

function image_rect_overlaps(a: ImageRect, b: ImageRect) -> boolean {
    return not image_rect_empty(image_rect_intersect(a, b))
}

function image_rect_add(a: ImageRect, p: ImagePoint) -> ImageRect {
    return ImageRect(min_x: a.min_x + p.x, min_y: a.min_y + p.y, max_x: a.max_x + p.x, max_y: a.max_y + p.y)
}

function image_rect_sub(a: ImageRect, p: ImagePoint) -> ImageRect {
    return ImageRect(min_x: a.min_x - p.x, min_y: a.min_y - p.y, max_x: a.max_x - p.x, max_y: a.max_y - p.y)
}

function image_rect_contains_point(r: ImageRect, p: ImagePoint) -> boolean {
    return image_point_in(p, r)
}

function image_rect_at(r: ImageRect, x: integer, y: integer) -> ImageColor {
    if x >= r.min_x and y >= r.min_y and x < r.max_x and y < r.max_y then { return image_color_black() }
    return image_color_transparent()
}

function image_rect_color_model(r: ImageRect) -> string { return "RGBAModel" }

function image_rect_rgba64_at(r: ImageRect, x: integer, y: integer) -> ImageColor {
    return image_rect_at(r, x, y)
}

function image_rect_bounds(r: ImageRect) -> ImageRect { return r }

function image_new_rgba(r: ImageRect) -> ImageRGBA {
    let mutable w = image_rect_dx(r)
    if w < 0 then { w = 0 }
    let mutable h = image_rect_dy(r)
    if h < 0 then { h = 0 }
    let stride = w * 4
    let mutable pix = bytes.new()
    let mutable total = stride * h
    let mutable i = 0
    while i < total {
        bytes.append(pix, 0)
        i += 1
    }
    return ImageRGBA(pix: pix, stride: stride, rect: r)
}

function image_rgba_pix_offset(img: ImageRGBA, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.stride + (x - img.rect.min_x) * 4
}

function image_rgba_at(img: ImageRGBA, x: integer, y: integer) -> ImageColor {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then {
        return image_color_transparent()
    }
    let off = image_rgba_pix_offset(img, x, y)
    if off < 0 or off + 3 >= bytes.length(img.pix) then { return image_color_transparent() }
    let rv = _runtime_bytes_get(img.pix, off) & 255
    let gv = _runtime_bytes_get(img.pix, off + 1) & 255
    let bv = _runtime_bytes_get(img.pix, off + 2) & 255
    let av = _runtime_bytes_get(img.pix, off + 3) & 255
    return image_rgba_color(rv, gv, bv, av)
}

function image_rgba_set(mutable img: ImageRGBA, x: integer, y: integer, c: ImageColor) {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return }
    let off = image_rgba_pix_offset(img, x, y)
    if off < 0 or off + 3 >= bytes.length(img.pix) then { return }
    _runtime_bytes_set(img.pix, off, c.r & 255)
    _runtime_bytes_set(img.pix, off + 1, c.g & 255)
    _runtime_bytes_set(img.pix, off + 2, c.b & 255)
    _runtime_bytes_set(img.pix, off + 3, c.a & 255)
}

function image_rgba_set_rgba(mutable img: ImageRGBA, x: integer, y: integer, r: integer, g: integer, b: integer, a: integer) {
    image_rgba_set(img, x, y, image_rgba_color(r, g, b, a))
}

function image_rgba_set_rgba64(mutable img: ImageRGBA, x: integer, y: integer, c: ImageColor) {
    let r = image_color_r16(c) >> 8
    let g = image_color_g16(c) >> 8
    let b = image_color_b16(c) >> 8
    let a = image_color_a16(c) >> 8
    image_rgba_set(img, x, y, image_rgba_color(r, g, b, a))
}

function image_rgba_rgba_at(img: ImageRGBA, x: integer, y: integer) -> ColorRGBA {
    let c = image_rgba_at(img, x, y)
    return ColorRGBA(r: c.r, g: c.g, b: c.b, a: c.a)
}


function image_rgba_bounds(img: ImageRGBA) -> ImageRect { return img.rect }
function image_rgba_color_model(img: ImageRGBA) -> string { return "RGBAModel" }
function image_rgba_opaque(img: ImageRGBA) -> boolean {
    let mutable i = 3
    while i < bytes.length(img.pix) {
        if (_runtime_bytes_get(img.pix, i) & 255) != 255 then { return false }
        i += 4
    }
    return true
}

function image_rgba_sub_image(img: ImageRGBA, r: ImageRect) -> ImageRGBA {
    let clipped = image_rect_intersect(img.rect, r)
    return ImageRGBA(pix: img.pix, stride: img.stride, rect: clipped)
}

function image_rgba64_at(img: ImageRGBA, x: integer, y: integer) -> ImageColor {
    return image_rgba_at(img, x, y)
}

function image_uniform_at(bounds: ImageRect, c: ImageColor) -> ImageColor { return c }
function image_uniform_bounds(img: ImageRect) -> ImageRect { return img }

function image_png_crc(data: Bytes, offset: integer, length: integer) -> integer {
    let mutable chunk = bytes.new()
    if length > 0 then { chunk = bytes.slice(data, offset, offset + length) }
    return hash.crc32(chunk)
}

function image_png_u32be(data: Bytes, offset: integer) -> integer {
    return ((_runtime_bytes_get(data, offset) & 255) << 24) | ((_runtime_bytes_get(data, offset + 1) & 255) << 16) | ((_runtime_bytes_get(data, offset + 2) & 255) << 8) | (_runtime_bytes_get(data, offset + 3) & 255)
}

function image_png_append_u32be(out: Bytes, value: integer) {
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function image_png_paeth(a: integer, b: integer, c: integer) -> integer {
    let p = a + b - c
    let pa = p - a
    let mutable abs_pa = pa
    if abs_pa < 0 then { abs_pa = -abs_pa }
    let pb = p - b
    let mutable abs_pb = pb
    if abs_pb < 0 then { abs_pb = -abs_pb }
    let pc = p - c
    let mutable abs_pc = pc
    if abs_pc < 0 then { abs_pc = -abs_pc }
    if abs_pa <= abs_pb and abs_pa <= abs_pc then { return a }
    if abs_pb <= abs_pc then { return b }
    return c
}

function image_png_signature_ok(data: Bytes) -> boolean {
    if bytes.length(data) < 8 then { return false }
    let sig = [137, 80, 78, 71, 13, 10, 26, 10]
    let mutable i = 0
    while i < 8 {
        if (_runtime_bytes_get(data, i) & 255) != sig[i] then { return false }
        i += 1
    }
    return true
}

function image_png_channels(color_type: integer) -> integer {
    if color_type == 0 then { return 1 }
    if color_type == 2 then { return 3 }
    if color_type == 3 then { return 1 }
    if color_type == 4 then { return 2 }
    if color_type == 6 then { return 4 }
    return 0
}

function image_png_bit_depth_valid(color_type: integer, bit_depth: integer) -> boolean {
    if color_type == 0 then {
        return bit_depth == 1 or bit_depth == 2 or bit_depth == 4 or bit_depth == 8 or bit_depth == 16
    }
    if color_type == 2 then { return bit_depth == 8 or bit_depth == 16 }
    if color_type == 3 then {
        return bit_depth == 1 or bit_depth == 2 or bit_depth == 4 or bit_depth == 8
    }
    if color_type == 4 then { return bit_depth == 8 or bit_depth == 16 }
    if color_type == 6 then { return bit_depth == 8 or bit_depth == 16 }
    return false
}

function image_png_scale16(sample: integer, bit_depth: integer) -> integer {
    if bit_depth == 16 then { return sample & 65535 }
    if bit_depth == 8 then { return (sample & 255) * 257 }
    if bit_depth == 4 then { return (sample & 15) * 4369 }
    if bit_depth == 2 then { return (sample & 3) * 21845 }
    if bit_depth == 1 then { return (sample & 1) * 65535 }
    return 0
}

function image_png_pass_dim(length: integer, start: integer, step: integer) -> integer {
    if length <= start then { return 0 }
    return (length - start + step - 1) / step
}

function image_png_row_bytes(pixels: integer, bit_depth: integer, channels: integer) -> integer {
    return (pixels * bit_depth * channels + 7) / 8
}

function image_png_read_sample(row: Bytes, row_off: integer, px: integer, channel: integer, channels: integer, bit_depth: integer) -> integer {
    if bit_depth < 8 then {
        let bitpos = px * bit_depth
        let b = _runtime_bytes_get(row, row_off + bitpos / 8) & 255
        let shift = 8 - bit_depth - (bitpos % 8)
        return (b >> shift) & ((1 << bit_depth) - 1)
    }
    if bit_depth == 8 then {
        return _runtime_bytes_get(row, row_off + px * channels + channel) & 255
    }
    let off = row_off + (px * channels + channel) * 2
    return (((_runtime_bytes_get(row, off) & 255) << 8) | (_runtime_bytes_get(row, off + 1) & 255)) & 65535
}

function image_png_gray_byte(c: ImageColor) -> integer {
    return ((19595 * c.r + 38470 * c.g + 7471 * c.b + 32768) >> 16) & 255
}

function image_png_filter_predictor(filter: integer, left: integer, up: integer, upleft: integer) -> integer {
    if filter == 0 then { return 0 }
    if filter == 1 then { return left }
    if filter == 2 then { return up }
    if filter == 3 then { return (left + up) / 2 }
    if filter == 4 then { return image_png_paeth(left, up, upleft) }
    return 0
}

function image_png_filter_cost(row: Bytes, prev: Bytes, bpp: integer, filter: integer) -> integer {
    let n = bytes.length(row)
    let mutable cost = 0
    let mutable x = 0
    while x < n {
        let value = _runtime_bytes_get(row, x) & 255
        let mutable left = 0
        if x >= bpp then { left = _runtime_bytes_get(row, x - bpp) & 255 }
        let mutable up = 0
        if bytes.length(prev) > x then { up = _runtime_bytes_get(prev, x) & 255 }
        let mutable upleft = 0
        if bytes.length(prev) > x and x >= bpp then { upleft = _runtime_bytes_get(prev, x - bpp) & 255 }
        let pred = image_png_filter_predictor(filter, left, up, upleft)
        let residual = (value - pred) & 255
        if residual < 128 then { cost += residual } else { cost += 256 - residual }
        x += 1
    }
    return cost
}

function image_png_append_filtered_row(out: Bytes, row: Bytes, prev: Bytes, bpp: integer, filter_mode: integer) {
    let n = bytes.length(row)
    let mutable chosen = filter_mode
    if chosen < 0 or chosen > 4 then {
        chosen = 0
        let mutable best_cost = image_png_filter_cost(row, prev, bpp, 0)
        let mutable f = 1
        while f <= 4 {
            let c = image_png_filter_cost(row, prev, bpp, f)
            if c < best_cost then {
                best_cost = c
                chosen = f
            }
            f += 1
        }
    }
    bytes.append(out, chosen & 255)
    let mutable x = 0
    while x < n {
        let value = _runtime_bytes_get(row, x) & 255
        let mutable left = 0
        if x >= bpp then { left = _runtime_bytes_get(row, x - bpp) & 255 }
        let mutable up = 0
        if bytes.length(prev) > x then { up = _runtime_bytes_get(prev, x) & 255 }
        let mutable upleft = 0
        if bytes.length(prev) > x and x >= bpp then { upleft = _runtime_bytes_get(prev, x - bpp) & 255 }
        let pred = image_png_filter_predictor(chosen, left, up, upleft)
        bytes.append(out, (value - pred) & 255)
        x += 1
    }
}

function image_png_unfilter_rows(raw: Bytes, offset: integer, row_bytes: integer, height: integer, bpp: integer) -> Result<Bytes, Error> {
    let total = bytes.length(raw)
    let needed = (row_bytes + 1) * height
    if offset < 0 or row_bytes < 0 or height < 0 or needed < 0 or offset + needed > total then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: truncated pixel data"))
    }
    let out = bytes.new()
    let mutable y = 0
    while y < height {
        let row_start = offset + y * (row_bytes + 1)
        let filter = _runtime_bytes_get(raw, row_start) & 255
        if filter < 0 or filter > 4 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: unknown filter type"))
        }
        let mutable x = 0
        while x < row_bytes {
            let value = _runtime_bytes_get(raw, row_start + 1 + x) & 255
            let mutable left = 0
            if x >= bpp then { left = _runtime_bytes_get(out, y * row_bytes + x - bpp) & 255 }
            let mutable up = 0
            if y > 0 then { up = _runtime_bytes_get(out, (y - 1) * row_bytes + x) & 255 }
            let mutable upleft = 0
            if y > 0 and x >= bpp then { upleft = _runtime_bytes_get(out, (y - 1) * row_bytes + x - bpp) & 255 }
            let mutable reconstructed = value
            if filter == 0 then { reconstructed = value }
            else if filter == 1 then { reconstructed = (value + left) & 255 }
            else if filter == 2 then { reconstructed = (value + up) & 255 }
            else if filter == 3 then { reconstructed = (value + ((left + up) / 2)) & 255 }
            else if filter == 4 then { reconstructed = (value + image_png_paeth(left, up, upleft)) & 255 }
            bytes.append(out, reconstructed)
            x += 1
        }
        y += 1
    }
    return Result.ok(value: out)
}

function image_png_unfilter(raw: Bytes, width: integer, height: integer, bpp: integer) -> Result<Bytes, Error> {
    return image_png_unfilter_rows(raw, 0, width * bpp, height, bpp)
}

function image_png_ihdr_full(width: integer, height: integer, color_type: integer, bit_depth: integer, interlace: integer) -> Bytes {
    let out = bytes.new()
    image_png_append_u32be(out, 13)
    bytes.append_string(out, "IHDR")
    image_png_append_u32be(out, width)
    image_png_append_u32be(out, height)
    bytes.append(out, bit_depth & 255)
    bytes.append(out, color_type & 255)
    bytes.append(out, 0)
    bytes.append(out, 0)
    bytes.append(out, interlace & 255)
    image_png_append_u32be(out, image_png_crc(out, 4, 17))
    return out
}

function image_png_ihdr(width: integer, height: integer, color_type: integer) -> Bytes {
    return image_png_ihdr_full(width, height, color_type, 8, 0)
}

function image_png_chunk(kind: string, content: Bytes) -> Bytes {
    let out = bytes.new()
    image_png_append_u32be(out, bytes.length(content))
    bytes.append_bytes(out, bytes.from_string(kind))
    bytes.append_bytes(out, content)
    let crc_input = bytes.new()
    bytes.append_bytes(crc_input, bytes.from_string(kind))
    bytes.append_bytes(crc_input, content)
    image_png_append_u32be(out, hash.crc32(crc_input))
    return out
}

record PNGParsed {
    width: integer,
    height: integer,
    color_type: integer,
    bit_depth: integer,
    interlace: integer,
    gamma: integer,
    has_gamma: boolean,
    srgb_intent: integer,
    has_srgb: boolean,
    plte: Bytes,
    trns: Bytes,
    idat: Bytes,
    has_plte: boolean,
    has_trns: boolean,
}

record PNGInfo {
    width: integer,
    height: integer,
    color_type: integer,
    bit_depth: integer,
    interlace: integer,
    gamma: integer,
    has_gamma: boolean,
    srgb_intent: integer,
    has_srgb: boolean,
    has_plte: boolean,
    has_trns: boolean,
}

function image_png_parse(data: Bytes) -> Result<PNGParsed, Error> {
    let total = bytes.length(data)
    if not image_png_signature_ok(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: not a PNG file"))
    }
    let mutable pos = 8
    let mutable width = 0
    let mutable height = 0
    let mutable color_type = 6
    let mutable bit_depth = 8
    let mutable interlace = 0
    let mutable have_ihdr = false
    let mutable have_plte = false
    let mutable have_trns = false
    let mutable have_idat = false
    let mutable have_iend = false
    let mutable idat_ended = false
    let mutable gamma = 0
    let mutable has_gamma = false
    let mutable srgb_intent = -1
    let mutable has_srgb = false
    let mutable plte = bytes.new()
    let mutable trns = bytes.new()
    let mutable idat = bytes.new()
    let mutable chunk_index = 0
    let mutable running = true
    while running and pos < total {
        if pos + 12 > total then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: truncated chunk"))
        }
        let length = image_png_u32be(data, pos)
        if length < 0 or pos + 12 + length > total then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: truncated chunk"))
        }
        let mutable kind_builder = new_string_builder()
        let mutable ki = 4
        while ki < 8 {
            kind_builder.append_char((_runtime_bytes_get(data, pos + ki) & 255) as character)
            ki += 1
        }
        let kind = kind_builder.to_string()
        let expected_crc = image_png_u32be(data, pos + 8 + length)
        let actual_crc = image_png_crc(data, pos + 4, length + 4)
        if expected_crc != actual_crc then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid chunk checksum for " + kind))
        }
        if chunk_index == 0 and kind != "IHDR" then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: missing IHDR"))
        }
        if kind == "IHDR" then {
            if have_ihdr then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: duplicate IHDR"))
            }
            if length != 13 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid IHDR length"))
            }
            width = image_png_u32be(data, pos + 8)
            height = image_png_u32be(data, pos + 12)
            bit_depth = _runtime_bytes_get(data, pos + 16) & 255
            color_type = _runtime_bytes_get(data, pos + 17) & 255
            let compression = _runtime_bytes_get(data, pos + 18) & 255
            let filter_method = _runtime_bytes_get(data, pos + 19) & 255
            interlace = _runtime_bytes_get(data, pos + 20) & 255
            if width <= 0 or height <= 0 or width > 16777216 or height > 16777216 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid IHDR dimensions"))
            }
            if compression != 0 or filter_method != 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "png: unsupported compression or filter method"))
            }
            if interlace != 0 and interlace != 1 then {
                return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "png: unsupported interlace method"))
            }
            if not image_png_bit_depth_valid(color_type, bit_depth) then {
                return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "png: unsupported color type or bit depth"))
            }
            have_ihdr = true
        } else if kind == "PLTE" then {
            if not have_ihdr or have_idat or have_plte then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: misplaced PLTE chunk"))
            }
            if color_type == 0 or color_type == 4 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: PLTE not allowed for grayscale"))
            }
            if length <= 0 or length % 3 != 0 or length > 768 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid PLTE length"))
            }
            if color_type == 3 and length / 3 > (1 << bit_depth) then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: PLTE has too many entries"))
            }
            plte = bytes.slice(data, pos + 8, pos + 8 + length)
            have_plte = true
        } else if kind == "tRNS" then {
            if not have_ihdr or have_idat or have_trns then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: misplaced tRNS chunk"))
            }
            if color_type == 0 then {
                if length != 2 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid tRNS length"))
                }
            } else if color_type == 2 then {
                if length != 6 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid tRNS length"))
                }
            } else if color_type == 3 then {
                if not have_plte or length <= 0 or length > bytes.length(plte) / 3 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid tRNS chunk"))
                }
            } else {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: tRNS not allowed with alpha channel"))
            }
            trns = bytes.slice(data, pos + 8, pos + 8 + length)
            have_trns = true
        } else if kind == "IDAT" then {
            if not have_ihdr then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: missing IHDR"))
            }
            if idat_ended then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: IDAT chunks are not consecutive"))
            }
            if color_type == 3 and not have_plte then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: missing PLTE"))
            }
            if length > 0 then {
                bytes.append_bytes(idat, bytes.slice(data, pos + 8, pos + 8 + length))
            }
            have_idat = true
        } else if kind == "IEND" then {
            if length != 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid IEND length"))
            }
            have_iend = true
            running = false
        } else {
            let first = _runtime_bytes_get(data, pos + 4) & 255
            if (first & 32) == 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "png: unknown critical chunk " + kind))
            }
            if have_idat then {
                idat_ended = true
            }
            if kind == "gAMA" then {
                if length != 4 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid gAMA length"))
                }
                gamma = image_png_u32be(data, pos + 8)
                if gamma == 0 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid gAMA value"))
                }
                has_gamma = true
            } else if kind == "sRGB" then {
                if length != 1 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid sRGB length"))
                }
                srgb_intent = _runtime_bytes_get(data, pos + 8) & 255
                if srgb_intent < 0 or srgb_intent > 3 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid sRGB intent"))
                }
                has_srgb = true
            }
        }
        pos += 12 + length
        chunk_index += 1
    }
    if not have_ihdr or width <= 0 or height <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: missing IHDR"))
    }
    if not have_iend then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: missing IEND"))
    }
    if not have_idat then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: missing IDAT"))
    }
    if color_type == 3 and not have_plte then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: missing PLTE"))
    }
    return Result.ok(value: PNGParsed(
        width: width, height: height, color_type: color_type, bit_depth: bit_depth,
        interlace: interlace, gamma: gamma, has_gamma: has_gamma,
        srgb_intent: srgb_intent, has_srgb: has_srgb,
        plte: plte, trns: trns, idat: idat, has_plte: have_plte, has_trns: have_trns))
}

function image_png_info(data: Bytes) -> Result<PNGInfo, Error> {
    let cached = image_png_parse(data)
    let mutable parsed = PNGParsed(width: 0, height: 0, color_type: 0, bit_depth: 0, interlace: 0, gamma: 0, has_gamma: false, srgb_intent: -1, has_srgb: false, plte: bytes.new(), trns: bytes.new(), idat: bytes.new(), has_plte: false, has_trns: false)
    when cached is {
        Result.ok(value: p) => { parsed = p }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: PNGInfo(
        width: parsed.width, height: parsed.height, color_type: parsed.color_type,
        bit_depth: parsed.bit_depth, interlace: parsed.interlace,
        gamma: parsed.gamma, has_gamma: parsed.has_gamma,
        srgb_intent: parsed.srgb_intent, has_srgb: parsed.has_srgb,
        has_plte: parsed.has_plte, has_trns: parsed.has_trns))
}

function image_png_expected_raw(width: integer, height: integer, color_type: integer, bit_depth: integer, interlace: integer) -> integer {
    let channels = image_png_channels(color_type)
    let mutable total = 0
    if interlace == 0 then {
        let rb = image_png_row_bytes(width, bit_depth, channels)
        total = (rb + 1) * height
    } else {
        let sx = [0, 4, 0, 2, 0, 1, 0]
        let sy = [0, 0, 4, 0, 2, 0, 1]
        let stx = [8, 8, 4, 4, 2, 2, 1]
        let sty = [8, 8, 8, 4, 4, 2, 2]
        let mutable i = 0
        while i < 7 {
            let pw = image_png_pass_dim(width, sx[i], stx[i])
            let ph = image_png_pass_dim(height, sy[i], sty[i])
            if pw > 0 and ph > 0 then {
                let rb = image_png_row_bytes(pw, bit_depth, channels)
                total += (rb + 1) * ph
            }
            i += 1
        }
    }
    return total
}

function image_png_pixel64(row: Bytes, row_off: integer, px: integer, color_type: integer, bit_depth: integer, plte: Bytes, trns: Bytes) -> Result<(integer, integer, integer, integer), Error> {
    if color_type == 0 then {
        let s = image_png_read_sample(row, row_off, px, 0, 1, bit_depth)
        let g16 = image_png_scale16(s, bit_depth)
        let mutable a16 = 65535
        if bytes.length(trns) == 2 then {
            let tv = ((_runtime_bytes_get(trns, 0) & 255) << 8) | (_runtime_bytes_get(trns, 1) & 255)
            if s == tv then { a16 = 0 }
        }
        return Result.ok(value: (g16, g16, g16, a16))
    }
    if color_type == 2 then {
        let sr = image_png_read_sample(row, row_off, px, 0, 3, bit_depth)
        let sg = image_png_read_sample(row, row_off, px, 1, 3, bit_depth)
        let sb = image_png_read_sample(row, row_off, px, 2, 3, bit_depth)
        let mutable a16 = 65535
        if bytes.length(trns) == 6 then {
            let tr = ((_runtime_bytes_get(trns, 0) & 255) << 8) | (_runtime_bytes_get(trns, 1) & 255)
            let tg = ((_runtime_bytes_get(trns, 2) & 255) << 8) | (_runtime_bytes_get(trns, 3) & 255)
            let tb = ((_runtime_bytes_get(trns, 4) & 255) << 8) | (_runtime_bytes_get(trns, 5) & 255)
            if sr == tr and sg == tg and sb == tb then { a16 = 0 }
        }
        return Result.ok(value: (image_png_scale16(sr, bit_depth), image_png_scale16(sg, bit_depth), image_png_scale16(sb, bit_depth), a16))
    }
    if color_type == 3 then {
        let idx = image_png_read_sample(row, row_off, px, 0, 1, bit_depth)
        let entries = bytes.length(plte) / 3
        if idx < 0 or idx >= entries then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: palette index out of range"))
        }
        let off = idx * 3
        let r = _runtime_bytes_get(plte, off) & 255
        let g = _runtime_bytes_get(plte, off + 1) & 255
        let b = _runtime_bytes_get(plte, off + 2) & 255
        let mutable a = 255
        if idx < bytes.length(trns) then { a = _runtime_bytes_get(trns, idx) & 255 }
        return Result.ok(value: (r * 257, g * 257, b * 257, a * 257))
    }
    if color_type == 4 then {
        let sy = image_png_read_sample(row, row_off, px, 0, 2, bit_depth)
        let sa = image_png_read_sample(row, row_off, px, 1, 2, bit_depth)
        let g16 = image_png_scale16(sy, bit_depth)
        let a16 = image_png_scale16(sa, bit_depth)
        return Result.ok(value: (g16, g16, g16, a16))
    }
    if color_type == 6 then {
        let sr = image_png_read_sample(row, row_off, px, 0, 4, bit_depth)
        let sg = image_png_read_sample(row, row_off, px, 1, 4, bit_depth)
        let sb = image_png_read_sample(row, row_off, px, 2, 4, bit_depth)
        let sa = image_png_read_sample(row, row_off, px, 3, 4, bit_depth)
        return Result.ok(value: (image_png_scale16(sr, bit_depth), image_png_scale16(sg, bit_depth), image_png_scale16(sb, bit_depth), image_png_scale16(sa, bit_depth)))
    }
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "png: unsupported color type"))
}

function image_png_decode_rgba64(data: Bytes) -> Result<RGBA64ImageData, Error> {
    let cached = image_png_parse(data)
    let mutable parsed = PNGParsed(width: 0, height: 0, color_type: 0, bit_depth: 0, interlace: 0, gamma: 0, has_gamma: false, srgb_intent: -1, has_srgb: false, plte: bytes.new(), trns: bytes.new(), idat: bytes.new(), has_plte: false, has_trns: false)
    when cached is {
        Result.ok(value: p) => { parsed = p }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let width = parsed.width
    let height = parsed.height
    let color_type = parsed.color_type
    let bit_depth = parsed.bit_depth
    let channels = image_png_channels(color_type)
    let bits_per_pixel = channels * bit_depth
    let mutable bpp = (bits_per_pixel + 7) / 8
    if bpp < 1 then { bpp = 1 }
    let expected = image_png_expected_raw(width, height, color_type, bit_depth, parsed.interlace)
    if expected < 0 or expected > 268435456 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "png: image is too large"))
    }
    let inflated = compression.zlib_decompress(parsed.idat, expected)
    let mutable raw = bytes.new()
    when inflated is {
        Result.ok(value: out) => { raw = out }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: corrupt image data"))
        }
    }
    if bytes.length(raw) < expected then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: truncated pixel data"))
    }
    let out = image_rgba64_new(image_rect(0, 0, width, height))
    let sx = [0, 4, 0, 2, 0, 1, 0]
    let sy = [0, 0, 4, 0, 2, 0, 1]
    let stx = [8, 8, 4, 4, 2, 2, 1]
    let sty = [8, 8, 8, 4, 4, 2, 2]
    let mutable pass_count = 1
    if parsed.interlace != 0 then { pass_count = 7 }
    let mutable raw_offset = 0
    let mutable pass = 0
    while pass < pass_count {
        let mutable start_x = 0
        let mutable start_y = 0
        let mutable step_x = 1
        let mutable step_y = 1
        if parsed.interlace != 0 then {
            start_x = sx[pass]
            start_y = sy[pass]
            step_x = stx[pass]
            step_y = sty[pass]
        }
        let mutable pw = width
        let mutable ph = height
        if parsed.interlace != 0 then {
            pw = image_png_pass_dim(width, start_x, step_x)
            ph = image_png_pass_dim(height, start_y, step_y)
        }
        if pw > 0 and ph > 0 then {
            let rb = image_png_row_bytes(pw, bit_depth, channels)
            let unfiltered = image_png_unfilter_rows(raw, raw_offset, rb, ph, bpp)
            let mutable pass_pixels = bytes.new()
            when unfiltered is {
                Result.ok(value: out_pixels) => { pass_pixels = out_pixels }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            raw_offset += (rb + 1) * ph
            let mutable py = 0
            while py < ph {
                let ty = start_y + py * step_y
                let row_off = py * rb
                let mutable px = 0
                while px < pw {
                    let tx = start_x + px * step_x
                    let pix = image_png_pixel64(pass_pixels, row_off, px, color_type, bit_depth, parsed.plte, parsed.trns)
                    let mutable r16 = 0
                    let mutable g16 = 0
                    let mutable b16 = 0
                    let mutable a16 = 0
                    when pix is {
                        Result.ok(value: v) => {
                            let (rv, gv, bv, av) = v
                            r16 = rv
                            g16 = gv
                            b16 = bv
                            a16 = av
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                    let off = (ty * width + tx) * 8
                    _runtime_bytes_set(out.pix, off, (r16 >> 8) & 255)
                    _runtime_bytes_set(out.pix, off + 1, r16 & 255)
                    _runtime_bytes_set(out.pix, off + 2, (g16 >> 8) & 255)
                    _runtime_bytes_set(out.pix, off + 3, g16 & 255)
                    _runtime_bytes_set(out.pix, off + 4, (b16 >> 8) & 255)
                    _runtime_bytes_set(out.pix, off + 5, b16 & 255)
                    _runtime_bytes_set(out.pix, off + 6, (a16 >> 8) & 255)
                    _runtime_bytes_set(out.pix, off + 7, a16 & 255)
                    px += 1
                }
                py += 1
            }
        }
        pass += 1
    }
    return Result.ok(value: out)
}

function image_png_decode(data: Bytes) -> Result<ImageRGBA, Error> {
    let decoded = image_png_decode_rgba64(data)
    let mutable src = RGBA64ImageData(pix: bytes.new(), stride: 0, rect: image_rect_zero())
    when decoded is {
        Result.ok(value: img64) => { src = img64 }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let width = image_rect_dx(src.rect)
    let height = image_rect_dy(src.rect)
    let img = image_new_rgba(image_rect(0, 0, width, height))
    let mutable y = 0
    while y < height {
        let mutable x = 0
        while x < width {
            let off = (y * width + x) * 8
            let r = _runtime_bytes_get(src.pix, off) & 255
            let g = _runtime_bytes_get(src.pix, off + 2) & 255
            let b = _runtime_bytes_get(src.pix, off + 4) & 255
            let a = _runtime_bytes_get(src.pix, off + 6) & 255
            image_rgba_set(img, x, y, image_rgba_color(r, g, b, a))
            x += 1
        }
        y += 1
    }
    return Result.ok(value: img)
}

constant IMAGE_PNG_FILTER_NONE = 0
constant IMAGE_PNG_FILTER_SUB = 1
constant IMAGE_PNG_FILTER_UP = 2
constant IMAGE_PNG_FILTER_AVERAGE = 3
constant IMAGE_PNG_FILTER_PAETH = 4
constant IMAGE_PNG_FILTER_ADAPTIVE = -1

record PNGEncodeOptions {
    compression_level: integer,
    color_type: integer,
    bit_depth: integer,
    interlace: integer,
    filter: integer,
}

function image_png_encode_options_default() -> PNGEncodeOptions {
    return PNGEncodeOptions(compression_level: -1, color_type: 6, bit_depth: 8, interlace: 0, filter: -1)
}

function image_png_encode_options_new(color_type: integer = 6, bit_depth: integer = 8, interlace: integer = 0, filter: integer = -1, compression_level: integer = -1) -> PNGEncodeOptions {
    return PNGEncodeOptions(compression_level: compression_level, color_type: color_type, bit_depth: bit_depth, interlace: interlace, filter: filter)
}

function image_png_palette_nearest(palette: [PaletteColor], c: ImageColor) -> integer {
    let mutable i = 0
    while i < palette.length() {
        let p = palette[i]
        if p.r == c.r and p.g == c.g and p.b == c.b and p.a == c.a then { return i }
        i += 1
    }
    if palette.length() == 0 then { return -1 }
    let mutable best = 0
    let mutable best_dist = 0
    i = 0
    while i < palette.length() {
        let p = palette[i]
        let dr = p.r - c.r
        let dg = p.g - c.g
        let db = p.b - c.b
        let da = p.a - c.a
        let dist = dr * dr + dg * dg + db * db + da * da
        if i == 0 or dist < best_dist then {
            best = i
            best_dist = dist
        }
        i += 1
    }
    return best
}

function image_png_collect_palette(img: ImageRGBA, max_colors: integer) -> [PaletteColor] {
    let mutable palette: [PaletteColor] = []
    let width = image_rect_dx(img.rect)
    let height = image_rect_dy(img.rect)
    let mutable too_many = false
    let mutable y = 0
    while y < height {
        let mutable x = 0
        while x < width {
            let c = image_rgba_at(img, img.rect.min_x + x, img.rect.min_y + y)
            let mutable found = -1
            let mutable j = 0
            while j < palette.length() {
                let p = palette[j]
                if p.r == c.r and p.g == c.g and p.b == c.b and p.a == c.a then {
                    found = j
                    j = palette.length()
                } else {
                    j += 1
                }
            }
            if found < 0 then {
                if palette.length() < max_colors then {
                    palette.push(PaletteColor(r: c.r, g: c.g, b: c.b, a: c.a, r16: c.r * 257, g16: c.g * 257, b16: c.b * 257, a16: c.a * 257))
                } else {
                    too_many = true
                }
            }
            x += 1
        }
        y += 1
    }
    if too_many then {
        return image_quantize_rgba(img, max_colors)
    }
    if palette.length() == 0 then {
        palette.push(PaletteColor(r: 0, g: 0, b: 0, a: 255, r16: 0, g16: 0, b16: 0, a16: 65535))
    }
    return palette
}

function image_png_make_row(img: ImageRGBA, palette: [PaletteColor], y: integer, start_x: integer, step_x: integer, count: integer, color_type: integer, bit_depth: integer) -> Bytes {
    let row = bytes.new()
    if bit_depth < 8 then {
        let nbytes = image_png_row_bytes(count, bit_depth, 1)
        let mutable z = 0
        while z < nbytes { bytes.append(row, 0); z += 1 }
        let maxv = (1 << bit_depth) - 1
        let mutable px = 0
        while px < count {
            let c = image_rgba_at(img, img.rect.min_x + start_x + px * step_x, img.rect.min_y + y)
            let mutable sample = 0
            if color_type == 0 then {
                let g = image_png_gray_byte(c)
                sample = (g * maxv + 127) / 255
            } else {
                let idx = image_png_palette_nearest(palette, c)
                if idx >= 0 then { sample = idx }
            }
            if sample > maxv then { sample = maxv }
            let bitpos = px * bit_depth
            let bi = bitpos / 8
            let shift = 8 - bit_depth - (bitpos % 8)
            _runtime_bytes_set(row, bi, ((_runtime_bytes_get(row, bi) & 255) | (sample << shift)) & 255)
            px += 1
        }
        return row
    }
    let mutable px2 = 0
    while px2 < count {
        let c = image_rgba_at(img, img.rect.min_x + start_x + px2 * step_x, img.rect.min_y + y)
        if color_type == 3 then {
            let idx = image_png_palette_nearest(palette, c)
            bytes.append(row, idx & 255)
        } else if color_type == 0 then {
            let g = image_png_gray_byte(c)
            bytes.append(row, g)
            if bit_depth == 16 then { bytes.append(row, g) }
        } else if color_type == 4 then {
            let g = image_png_gray_byte(c)
            bytes.append(row, g)
            if bit_depth == 16 then { bytes.append(row, g) }
            bytes.append(row, c.a & 255)
            if bit_depth == 16 then { bytes.append(row, c.a & 255) }
        } else if color_type == 2 then {
            bytes.append(row, c.r & 255)
            if bit_depth == 16 then { bytes.append(row, c.r & 255) }
            bytes.append(row, c.g & 255)
            if bit_depth == 16 then { bytes.append(row, c.g & 255) }
            bytes.append(row, c.b & 255)
            if bit_depth == 16 then { bytes.append(row, c.b & 255) }
        } else {
            bytes.append(row, c.r & 255)
            if bit_depth == 16 then { bytes.append(row, c.r & 255) }
            bytes.append(row, c.g & 255)
            if bit_depth == 16 then { bytes.append(row, c.g & 255) }
            bytes.append(row, c.b & 255)
            if bit_depth == 16 then { bytes.append(row, c.b & 255) }
            bytes.append(row, c.a & 255)
            if bit_depth == 16 then { bytes.append(row, c.a & 255) }
        }
        px2 += 1
    }
    return row
}

function image_png_encode_impl(img: ImageRGBA, options: PNGEncodeOptions) -> Result<Bytes, Error> {
    let width = image_rect_dx(img.rect)
    let height = image_rect_dy(img.rect)
    if width <= 0 or height <= 0 or width > 16777216 or height > 16777216 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "png: invalid image dimensions"))
    }
    let color_type = options.color_type
    let bit_depth = options.bit_depth
    if not image_png_bit_depth_valid(color_type, bit_depth) then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "png: unsupported color type or bit depth"))
    }
    if options.interlace != 0 and options.interlace != 1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "png: invalid interlace option"))
    }
    if options.filter < -1 or options.filter > 4 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "png: invalid filter option"))
    }
    let channels = image_png_channels(color_type)
    let bits_per_pixel = channels * bit_depth
    let mutable bpp = (bits_per_pixel + 7) / 8
    if bpp < 1 then { bpp = 1 }
    let mutable palette: [PaletteColor] = []
    let plte = bytes.new()
    let trns = bytes.new()
    let mutable has_trns = false
    if color_type == 3 then {
        palette = image_png_collect_palette(img, 1 << bit_depth)
        if palette.length() == 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "png: empty palette"))
        }
        let mutable pi = 0
        while pi < palette.length() {
            let p = palette[pi]
            bytes.append(plte, p.r & 255)
            bytes.append(plte, p.g & 255)
            bytes.append(plte, p.b & 255)
            if p.a != 255 then { has_trns = true }
            bytes.append(trns, p.a & 255)
            pi += 1
        }
    }
    let raw = bytes.new()
    let sx = [0, 4, 0, 2, 0, 1, 0]
    let sy = [0, 0, 4, 0, 2, 0, 1]
    let stx = [8, 8, 4, 4, 2, 2, 1]
    let sty = [8, 8, 8, 4, 4, 2, 2]
    let mutable pass_count = 1
    if options.interlace != 0 then { pass_count = 7 }
    let mutable pass = 0
    while pass < pass_count {
        let mutable start_x = 0
        let mutable start_y = 0
        let mutable step_x = 1
        let mutable step_y = 1
        if options.interlace != 0 then {
            start_x = sx[pass]
            start_y = sy[pass]
            step_x = stx[pass]
            step_y = sty[pass]
        }
        let mutable pw = width
        let mutable ph = height
        if options.interlace != 0 then {
            pw = image_png_pass_dim(width, start_x, step_x)
            ph = image_png_pass_dim(height, start_y, step_y)
        }
        if pw > 0 and ph > 0 then {
            let rb = image_png_row_bytes(pw, bit_depth, channels)
            let mutable prev = bytes.new()
            let mutable zi = 0
            while zi < rb { bytes.append(prev, 0); zi += 1 }
            let mutable py = 0
            while py < ph {
                let ay = start_y + py * step_y
                let row = image_png_make_row(img, palette, ay, start_x, step_x, pw, color_type, bit_depth)
                image_png_append_filtered_row(raw, row, prev, bpp, options.filter)
                prev = row
                py += 1
            }
        }
        pass += 1
    }
    let mutable zlevel = options.compression_level
    if zlevel < 0 then { zlevel = 6 }
    if zlevel > 9 then { zlevel = 9 }
    let compressed = compression.zlib_compress(raw, zlevel)
    let mutable zdata = bytes.new()
    when compressed is {
        Result.ok(value: data) => { zdata = data }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let out = bytes.new()
    let signature = [137, 80, 78, 71, 13, 10, 26, 10]
    let mutable si = 0
    while si < 8 { bytes.append(out, signature[si]); si += 1 }
    bytes.append_bytes(out, image_png_ihdr_full(width, height, color_type, bit_depth, options.interlace))
    if color_type == 3 then {
        bytes.append_bytes(out, image_png_chunk("PLTE", plte))
        if has_trns then {
            bytes.append_bytes(out, image_png_chunk("tRNS", trns))
        }
    }
    bytes.append_bytes(out, image_png_chunk("IDAT", zdata))
    bytes.append_bytes(out, image_png_chunk("IEND", bytes.new()))
    return Result.ok(value: out)
}

function image_png_encode_with_options(img: ImageRGBA, options: PNGEncodeOptions) -> Result<Bytes, Error> {
    return image_png_encode_impl(img, options)
}

function image_png_encode_rgba(img: ImageRGBA) -> Result<Bytes, Error> {
    return image_png_encode_impl(img, image_png_encode_options_default())
}

function image_png_encode_gray(img: ImageRGBA) -> Result<Bytes, Error> {
    let options = PNGEncodeOptions(compression_level: -1, color_type: 0, bit_depth: 8, interlace: 0, filter: -1)
    return image_png_encode_impl(img, options)
}

function image_png_encode_rgba64(img: RGBA64ImageData) -> Result<Bytes, Error> {
    let width = image_rect_dx(img.rect)
    let height = image_rect_dy(img.rect)
    if width <= 0 or height <= 0 or width > 16777216 or height > 16777216 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "png: invalid image dimensions"))
    }
    let raw = bytes.new()
    let rb = width * 8
    let mutable prev = bytes.new()
    let mutable zi = 0
    while zi < rb { bytes.append(prev, 0); zi += 1 }
    let mutable y = 0
    while y < height {
        let row = bytes.new()
        let mutable x = 0
        while x < width {
            let c = image_rgba64_image_at(img, img.rect.min_x + x, img.rect.min_y + y)
            let r16 = image_color_r16(c)
            let g16 = image_color_g16(c)
            let b16 = image_color_b16(c)
            let a16 = image_color_a16(c)
            bytes.append(row, (r16 >> 8) & 255); bytes.append(row, r16 & 255)
            bytes.append(row, (g16 >> 8) & 255); bytes.append(row, g16 & 255)
            bytes.append(row, (b16 >> 8) & 255); bytes.append(row, b16 & 255)
            bytes.append(row, (a16 >> 8) & 255); bytes.append(row, a16 & 255)
            x += 1
        }
        image_png_append_filtered_row(raw, row, prev, 8, -1)
        prev = row
        y += 1
    }
    let compressed = compression.zlib_compress(raw, 6)
    let mutable zdata = bytes.new()
    when compressed is {
        Result.ok(value: data) => { zdata = data }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let out = bytes.new()
    let signature = [137, 80, 78, 71, 13, 10, 26, 10]
    let mutable si = 0
    while si < 8 { bytes.append(out, signature[si]); si += 1 }
    bytes.append_bytes(out, image_png_ihdr_full(width, height, 6, 16, 0))
    bytes.append_bytes(out, image_png_chunk("IDAT", zdata))
    bytes.append_bytes(out, image_png_chunk("IEND", bytes.new()))
    return Result.ok(value: out)
}

// ---- Additional Go image color models and image types ----
//
// Go broadcasts Alpha/Gray/Alpha16/Gray16/Paletted/NRGBA64/CMYK/RGBA64/YCbCr
// through type-specific records.  Here the associated image types are global
// records (X type names are module-global) and their methods live in the image
// module with descriptive names (e.g. image.nrgba64_at, image.cmyk_set);
// fields keep the Go names in lower case (pix, stride, rect, ...).

record ColorRGBA { r: integer, g: integer, b: integer, a: integer }
record ColorAlpha { a: integer }
record ColorAlpha16 { a: integer }
record ColorGray { y: integer }
record ColorGray16 { y: integer }
record ColorNRGBA { r: integer, g: integer, b: integer, a: integer }
record ColorNRGBA64 { r: integer, g: integer, b: integer, a: integer }
record ColorCMYK { c: integer, m: integer, y: integer, k: integer }
record ColorYCbCr { y: integer, cb: integer, cr: integer }
record ColorNYCbCrA { ycbcr: ColorYCbCr, a: integer }

function image_rgba_from_rgba(c: ColorRGBA) -> ImageColor { return image_rgba64_color((c.r * 257) & 65535, (c.g * 257) & 65535, (c.b * 257) & 65535, (c.a * 257) & 65535) }
function image_rgba_from_alpha(c: ColorAlpha) -> ImageColor {
    let a = (c.a * 257) & 65535
    return image_rgba64_color(a, a, a, a)
}
function image_rgba_from_alpha16(c: ColorAlpha16) -> ImageColor {
    let a = c.a & 65535
    return image_rgba64_color(a, a, a, a)
}
function image_rgba_from_gray(c: ColorGray) -> ImageColor {
    let y = c.y & 255
    return image_rgba_color(y, y, y, 255)
}
function image_rgba_from_gray16(c: ColorGray16) -> ImageColor {
    let y = c.y & 65535
    return image_rgba64_color(y, y, y, 65535)
}
function image_rgba_from_nrgba(c: ColorNRGBA) -> ImageColor { return image_rgba_color(c.r, c.g, c.b, c.a) }
function image_rgba_from_nrgba64(c: ColorNRGBA64) -> ImageColor { return image_rgba64_color(c.r, c.g, c.b, c.a) }
function image_rgba_from_cmyk(c: ColorCMYK) -> ImageColor {
    let w = 255 - c.k
    return image_rgba_color((((255 - c.c) * w + 127) / 255) & 255, (((255 - c.m) * w + 127) / 255) & 255, (((255 - c.y) * w + 127) / 255) & 255, 255)
}
function image_rgba_from_nycbcra(c: ColorNYCbCrA) -> ImageColor {
    let (r, g, b) = image_ycbcr_to_rgb(c.ycbcr.y, c.ycbcr.cb, c.ycbcr.cr)
    let a = c.a & 255
    return image_rgba_color((r * a) / 255, (g * a) / 255, (b * a) / 255, a)
}
function image_rgba_from_ycbcr(c: ColorYCbCr) -> ImageColor {
    let (r, g, b) = image_ycbcr_to_rgb(c.y, c.cb, c.cr)
    return image_rgba_color(r, g, b, 255)
}
function image_color_rgba_of(c: ColorRGBA) -> (integer, integer, integer, integer) { return (c.r, c.g, c.b, c.a) }

function image_cmyk_to_rgb(c: ColorCMYK) -> (integer, integer, integer) {
    let w = 255 - c.k
    return (((255 - c.c) * w + 127) / 255, ((255 - c.m) * w + 127) / 255, ((255 - c.y) * w + 127) / 255)
}
function image_rgb_to_cmyk(r: integer, g: integer, b: integer) -> ColorCMYK {
    let mutable maxc = r
    if g > maxc then { maxc = g }
    if b > maxc then { maxc = b }
    if maxc == 0 then { return ColorCMYK(c: 0, m: 0, y: 0, k: 255) }
    let cc = ((maxc - r) * 255) / maxc
    let mm = ((maxc - g) * 255) / maxc
    let yy = ((maxc - b) * 255) / maxc
    return ColorCMYK(c: cc & 255, m: mm & 255, y: yy & 255, k: (255 - maxc) & 255)
}
function image_rgb_to_ycbcr(r: integer, g: integer, b: integer) -> ColorYCbCr {
    let yy = ((19595 * r + 38470 * g + 7471 * b + 32768) >> 16) & 255
    let cb = ((-11056 * r - 21712 * g + 32768 * b + 8421376) >> 16) & 255
    let cr = ((32768 * r - 27440 * g - 5328 * b + 8421376) >> 16) & 255
    return ColorYCbCr(y: yy, cb: cb, cr: cr)
}
function image_ycbcr_to_rgb(y: integer, cb: integer, cr: integer) -> (integer, integer, integer) {
    let yy = y & 255
    let cbb = (cb & 255) - 128
    let crr = (cr & 255) - 128
    let mutable r = yy + ((91881 * crr) >> 16)
    let mutable g = yy - ((22554 * cbb + 46802 * crr) >> 16)
    let mutable b = yy + ((116130 * cbb) >> 16)
    if r < 0 then { r = 0 }
    if r > 255 then { r = 255 }
    if g < 0 then { g = 0 }
    if g > 255 then { g = 255 }
    if b < 0 then { b = 0 }
    if b > 255 then { b = 255 }
    return (r, g, b)
}

// Color-model markers used as Model.Convert capability identifiers.
constant IMAGE_MODEL_RGBA = 0
constant IMAGE_MODEL_RGBA64 = 1
constant IMAGE_MODEL_NRGBA = 2
constant IMAGE_MODEL_NRGBA64 = 3
constant IMAGE_MODEL_ALPHA = 4
constant IMAGE_MODEL_ALPHA16 = 5
constant IMAGE_MODEL_GRAY = 6
constant IMAGE_MODEL_GRAY16 = 7
constant IMAGE_MODEL_CMYK = 8
constant IMAGE_MODEL_YCBCR = 9
constant IMAGE_MODEL_UNIFORM = 10

function image_model_convert(model: integer, c: ImageColor) -> ImageColor {
    if model == IMAGE_MODEL_RGBA then {
        return image_rgba_color(c.r, c.g, c.b, c.a)
    } else if model == IMAGE_MODEL_RGBA64 then {
        return image_rgba64_color(image_color_r16(c), image_color_g16(c), image_color_b16(c), image_color_a16(c))
    } else if model == IMAGE_MODEL_NRGBA then {
        if c.a == 0 then { return image_rgba_color(0, 0, 0, 0) }
        if c.a == 255 then { return image_rgba_color(c.r, c.g, c.b, c.a) }
        return image_rgba_color((c.r * 255) / c.a, (c.g * 255) / c.a, (c.b * 255) / c.a, c.a)
    } else if model == IMAGE_MODEL_NRGBA64 then {
        let a16 = image_color_a16(c)
        if a16 == 0 then { return image_rgba64_color(0, 0, 0, 0) }
        if a16 == 65535 then { return image_rgba64_color(image_color_r16(c), image_color_g16(c), image_color_b16(c), a16) }
        return image_rgba64_color((image_color_r16(c) * 65535) / a16, (image_color_g16(c) * 65535) / a16, (image_color_b16(c) * 65535) / a16, a16)
    } else if model == IMAGE_MODEL_ALPHA then {
        return image_rgba64_color(c.a * 257, c.a * 257, c.a * 257, c.a * 257)
    } else if model == IMAGE_MODEL_ALPHA16 then {
        let a16 = image_color_a16(c)
        return image_rgba64_color(a16, a16, a16, a16)
    } else if model == IMAGE_MODEL_GRAY then {
        let y = ((19595 * c.r + 38470 * c.g + 7471 * c.b + 32768) >> 16) & 255
        return image_rgba_color(y, y, y, 255)
    } else if model == IMAGE_MODEL_GRAY16 then {
        let y16 = ((19595 * image_color_r16(c) + 38470 * image_color_g16(c) + 7471 * image_color_b16(c) + 32768) >> 16) & 65535
        return image_rgba64_color(y16, y16, y16, 65535)
    } else if model == IMAGE_MODEL_CMYK then {
        return image_rgba_from_cmyk(image_rgb_to_cmyk(c.r, c.g, c.b))
    } else if model == IMAGE_MODEL_YCBCR then {
        return image_rgba_from_ycbcr(image_rgb_to_ycbcr(c.r, c.g, c.b))
    }
    return c
}

// ---- Color models (Model capability identifiers) ----

function image_rgba_model() -> integer { return IMAGE_MODEL_RGBA }
function image_rgba64_model() -> integer { return IMAGE_MODEL_RGBA64 }
function image_nrgba_model() -> integer { return IMAGE_MODEL_NRGBA }
function image_nrgba64_model() -> integer { return IMAGE_MODEL_NRGBA64 }
function image_alpha_model() -> integer { return IMAGE_MODEL_ALPHA }
function image_alpha16_model() -> integer { return IMAGE_MODEL_ALPHA16 }
function image_gray_model() -> integer { return IMAGE_MODEL_GRAY }
function image_gray16_model() -> integer { return IMAGE_MODEL_GRAY16 }
function image_cmyk_model() -> integer { return IMAGE_MODEL_CMYK }
function image_ycbcr_model() -> integer { return IMAGE_MODEL_YCBCR }
function image_nycbcr_model() -> integer { return -2 }

// ---- ModelFunc: callback-based conversion model capability ----

record ModelFuncModel {
    convert: function(ImageColor) -> ImageColor,
}

function image_model_func(convert: function(ImageColor) -> ImageColor) -> ModelFuncModel {
    return ModelFuncModel(convert: convert)
}

function image_model_func_convert(model: ModelFuncModel, c: ImageColor) -> ImageColor {
    let convert = model.convert
    return convert(c)
}

function image_model_func_dummy() -> ModelFuncModel {
    return ModelFuncModel(convert: function (c: ImageColor) -> ImageColor { return c })
}

// ---- Alpha / Alpha16 images ----

record AlphaImage {
    pix: Bytes,
    stride: integer,
    rect: ImageRect,
}

function image_alpha_new(r: ImageRect) -> AlphaImage {
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let pix = bytes.new()
    let mutable i = 0
    while i < width * height { bytes.append(pix, 0); i += 1 }
    return AlphaImage(pix: pix, stride: width, rect: r)
}

function image_alpha_pix_offset(img: AlphaImage, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.stride + (x - img.rect.min_x)
}

function image_alpha_at(img: AlphaImage, x: integer, y: integer) -> ColorAlpha {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return ColorAlpha(a: 0) }
    let off = image_alpha_pix_offset(img, x, y)
    let len = bytes.length(img.pix)
    if off < 0 or off >= len then { return ColorAlpha(a: 0) }
    return ColorAlpha(a: _runtime_bytes_get(img.pix, off) & 255)
}
function image_alpha_set_alpha(mutable img: AlphaImage, x: integer, y: integer, value: integer) {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return }
    let off = image_alpha_pix_offset(img, x, y)
    if off >= 0 and off < bytes.length(img.pix) then { _runtime_bytes_set(img.pix, off, value & 255) }
}
function image_alpha_set(mutable img: AlphaImage, x: integer, y: integer, c: ImageColor) {
    image_alpha_set_alpha(img, x, y, c.a)
}
function image_alpha_set_rgba64(mutable img: AlphaImage, x: integer, y: integer, c: ImageColor) {
    image_alpha_set_alpha(img, x, y, image_color_a16(c) >> 8)
}
function image_alpha_rgba64_at(img: AlphaImage, x: integer, y: integer) -> ImageColor {
    let a = image_alpha_at(img, x, y).a
    let a16 = (a * 257) & 65535
    return image_rgba64_color(a16, a16, a16, a16)
}
function image_alpha_alpha_at(img: AlphaImage, x: integer, y: integer) -> ColorAlpha { return image_alpha_at(img, x, y) }
function image_alpha_bounds(img: AlphaImage) -> ImageRect { return img.rect }
function image_alpha_color_model(img: AlphaImage) -> integer { return IMAGE_MODEL_ALPHA }
function image_alpha_opaque(img: AlphaImage) -> boolean {
    let mutable i = 0
    while i < bytes.length(img.pix) {
        if (_runtime_bytes_get(img.pix, i) & 255) != 255 then { return false }
        i += 1
    }
    return true
}
function image_alpha_sub_image(img: AlphaImage, r: ImageRect) -> AlphaImage {
    return AlphaImage(pix: img.pix, stride: img.stride, rect: image_rect_intersect(img.rect, r))
}

record Alpha16Image {
    pix: Bytes,
    stride: integer,
    rect: ImageRect,
}

function image_alpha16_new(r: ImageRect) -> Alpha16Image {
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let pix = bytes.new()
    let mutable i = 0
    while i < width * height * 2 { bytes.append(pix, 0); i += 1 }
    return Alpha16Image(pix: pix, stride: width * 2, rect: r)
}
function image_alpha16_pix_offset(img: Alpha16Image, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.stride + (x - img.rect.min_x) * 2
}
function image_alpha16_at(img: Alpha16Image, x: integer, y: integer) -> ColorAlpha16 {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return ColorAlpha16(a: 0) }
    let off = image_alpha16_pix_offset(img, x, y)
    if off < 0 or off + 1 >= bytes.length(img.pix) then { return ColorAlpha16(a: 0) }
    return ColorAlpha16(a: ((_runtime_bytes_get(img.pix, off) & 255) << 8) | (_runtime_bytes_get(img.pix, off + 1) & 255))
}
function image_alpha16_set_alpha16(mutable img: Alpha16Image, x: integer, y: integer, value: integer) {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return }
    let off = image_alpha16_pix_offset(img, x, y)
    if off >= 0 and off + 1 < bytes.length(img.pix) then {
        _runtime_bytes_set(img.pix, off, (value >> 8) & 255)
        _runtime_bytes_set(img.pix, off + 1, value & 255)
    }
}
function image_alpha16_set(mutable img: Alpha16Image, x: integer, y: integer, c: ImageColor) {
    image_alpha16_set_alpha16(img, x, y, image_color_a16(c))
}
function image_alpha16_set_rgba64(mutable img: Alpha16Image, x: integer, y: integer, c: ImageColor) {
    image_alpha16_set_alpha16(img, x, y, image_color_a16(c))
}
function image_alpha16_rgba64_at(img: Alpha16Image, x: integer, y: integer) -> ImageColor {
    let a16 = image_alpha16_at(img, x, y).a
    return image_rgba64_color(a16, a16, a16, a16)
}
function image_alpha16_alpha16_at(img: Alpha16Image, x: integer, y: integer) -> ColorAlpha16 { return image_alpha16_at(img, x, y) }
function image_alpha16_bounds(img: Alpha16Image) -> ImageRect { return img.rect }
function image_alpha16_color_model(img: Alpha16Image) -> integer { return IMAGE_MODEL_ALPHA16 }
function image_alpha16_opaque(img: Alpha16Image) -> boolean {
    let mutable i = 0
    while i + 1 < bytes.length(img.pix) {
        if (((_runtime_bytes_get(img.pix, i) & 255) << 8) | (_runtime_bytes_get(img.pix, i + 1) & 255)) != 65535 then { return false }
        i += 2
    }
    return true
}
function image_alpha16_sub_image(img: Alpha16Image, r: ImageRect) -> Alpha16Image {
    return Alpha16Image(pix: img.pix, stride: img.stride, rect: image_rect_intersect(img.rect, r))
}

// ---- Gray / Gray16 images ----

record GrayImage {
    pix: Bytes,
    stride: integer,
    rect: ImageRect,
}

function image_gray_new(r: ImageRect) -> GrayImage {
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let pix = bytes.new()
    let mutable i = 0
    while i < width * height { bytes.append(pix, 0); i += 1 }
    return GrayImage(pix: pix, stride: width, rect: r)
}
function image_gray_pix_offset(img: GrayImage, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.stride + (x - img.rect.min_x)
}
function image_gray_at(img: GrayImage, x: integer, y: integer) -> ColorGray {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return ColorGray(y: 0) }
    let off = image_gray_pix_offset(img, x, y)
    if off < 0 or off >= bytes.length(img.pix) then { return ColorGray(y: 0) }
    return ColorGray(y: _runtime_bytes_get(img.pix, off) & 255)
}
function image_gray_set_gray(mutable img: GrayImage, x: integer, y: integer, value: integer) {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return }
    let off = image_gray_pix_offset(img, x, y)
    if off >= 0 and off < bytes.length(img.pix) then { _runtime_bytes_set(img.pix, off, value & 255) }
}
function image_gray_set(mutable img: GrayImage, x: integer, y: integer, c: ImageColor) {
    let y = ((19595 * c.r + 38470 * c.g + 7471 * c.b + 32768) >> 16) & 255
    image_gray_set_gray(img, x, y, y)
}
function image_gray_set_rgba64(mutable img: GrayImage, x: integer, y: integer, c: ImageColor) {
    image_gray_set_gray(img, x, y, image_color_r16(c) >> 8)
}
function image_gray_rgba64_at(img: GrayImage, x: integer, y: integer) -> ImageColor {
    let yy = image_gray_at(img, x, y).y
    let y16 = (yy * 257) & 65535
    return image_rgba64_color(y16, y16, y16, 65535)
}
function image_gray_gray_at(img: GrayImage, x: integer, y: integer) -> ColorGray { return image_gray_at(img, x, y) }
function image_gray_bounds(img: GrayImage) -> ImageRect { return img.rect }
function image_gray_color_model(img: GrayImage) -> integer { return IMAGE_MODEL_GRAY }
function image_gray_opaque(img: GrayImage) -> boolean { return true }
function image_gray_sub_image(img: GrayImage, r: ImageRect) -> GrayImage {
    return GrayImage(pix: img.pix, stride: img.stride, rect: image_rect_intersect(img.rect, r))
}

record Gray16Image {
    pix: Bytes,
    stride: integer,
    rect: ImageRect,
}

function image_gray16_new(r: ImageRect) -> Gray16Image {
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let pix = bytes.new()
    let mutable i = 0
    while i < width * height * 2 { bytes.append(pix, 0); i += 1 }
    return Gray16Image(pix: pix, stride: width * 2, rect: r)
}
function image_gray16_pix_offset(img: Gray16Image, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.stride + (x - img.rect.min_x) * 2
}
function image_gray16_at(img: Gray16Image, x: integer, y: integer) -> ColorGray16 {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return ColorGray16(y: 0) }
    let off = image_gray16_pix_offset(img, x, y)
    if off < 0 or off + 1 >= bytes.length(img.pix) then { return ColorGray16(y: 0) }
    return ColorGray16(y: ((_runtime_bytes_get(img.pix, off) & 255) << 8) | (_runtime_bytes_get(img.pix, off + 1) & 255))
}
function image_gray16_set_gray16(mutable img: Gray16Image, x: integer, y: integer, value: integer) {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return }
    let off = image_gray16_pix_offset(img, x, y)
    if off >= 0 and off + 1 < bytes.length(img.pix) then {
        _runtime_bytes_set(img.pix, off, (value >> 8) & 255)
        _runtime_bytes_set(img.pix, off + 1, value & 255)
    }
}
function image_gray16_set(mutable img: Gray16Image, x: integer, y: integer, c: ImageColor) {
    image_gray16_set_gray16(img, x, y, image_color_r16(c))
}
function image_gray16_set_rgba64(mutable img: Gray16Image, x: integer, y: integer, c: ImageColor) {
    image_gray16_set_gray16(img, x, y, image_color_r16(c))
}
function image_gray16_rgba64_at(img: Gray16Image, x: integer, y: integer) -> ImageColor {
    let y16 = image_gray16_at(img, x, y).y
    return image_rgba64_color(y16, y16, y16, 65535)
}
function image_gray16_gray16_at(img: Gray16Image, x: integer, y: integer) -> ColorGray16 { return image_gray16_at(img, x, y) }
function image_gray16_bounds(img: Gray16Image) -> ImageRect { return img.rect }
function image_gray16_color_model(img: Gray16Image) -> integer { return IMAGE_MODEL_GRAY16 }
function image_gray16_opaque(img: Gray16Image) -> boolean { return true }
function image_gray16_sub_image(img: Gray16Image, r: ImageRect) -> Gray16Image {
    return Gray16Image(pix: img.pix, stride: img.stride, rect: image_rect_intersect(img.rect, r))
}

// ---- NRGBA / NRGBA64 images ----

record NRGBAImage {
    pix: Bytes,
    stride: integer,
    rect: ImageRect,
}

function image_nrgba_new(r: ImageRect) -> NRGBAImage {
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let pix = bytes.new()
    let mutable i = 0
    while i < width * height * 4 { bytes.append(pix, 0); i += 1 }
    return NRGBAImage(pix: pix, stride: width * 4, rect: r)
}
function image_nrgba_pix_offset(img: NRGBAImage, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.stride + (x - img.rect.min_x) * 4
}
function image_nrgba_at_raw(img: NRGBAImage, x: integer, y: integer) -> ColorNRGBA {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return ColorNRGBA(r: 0, g: 0, b: 0, a: 0) }
    let off = image_nrgba_pix_offset(img, x, y)
    if off < 0 or off + 3 >= bytes.length(img.pix) then { return ColorNRGBA(r: 0, g: 0, b: 0, a: 0) }
    return ColorNRGBA(
        r: _runtime_bytes_get(img.pix, off) & 255,
        g: _runtime_bytes_get(img.pix, off + 1) & 255,
        b: _runtime_bytes_get(img.pix, off + 2) & 255,
        a: _runtime_bytes_get(img.pix, off + 3) & 255)
}
function image_nrgba_at(img: NRGBAImage, x: integer, y: integer) -> ImageColor {
    let c = image_nrgba_at_raw(img, x, y)
    if c.a == 0 then { return image_rgba_color(0, 0, 0, 0) }
    if c.a == 255 then { return image_rgba_color(c.r, c.g, c.b, 255) }
    return image_rgba_color(((c.r * c.a) / 255) & 255, ((c.g * c.a) / 255) & 255, ((c.b * c.a) / 255) & 255, c.a)
}
function image_nrgba_set_nrgba(mutable img: NRGBAImage, x: integer, y: integer, c: ColorNRGBA) {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return }
    let off = image_nrgba_pix_offset(img, x, y)
    if off < 0 or off + 3 >= bytes.length(img.pix) then { return }
    _runtime_bytes_set(img.pix, off, c.r & 255)
    _runtime_bytes_set(img.pix, off + 1, c.g & 255)
    _runtime_bytes_set(img.pix, off + 2, c.b & 255)
    _runtime_bytes_set(img.pix, off + 3, c.a & 255)
}
function image_nrgba_set(mutable img: NRGBAImage, x: integer, y: integer, c: ImageColor) {
    let r = (c.r * c.a) / 255
    let g = (c.g * c.a) / 255
    let b = (c.b * c.a) / 255
    image_nrgba_set_nrgba(img, x, y, ColorNRGBA(r: r & 255, g: g & 255, b: b & 255, a: c.a))
}
function image_nrgba_set_rgba64(mutable img: NRGBAImage, x: integer, y: integer, c: ImageColor) {
    let a16 = image_color_a16(c)
    let r16 = (image_color_r16(c) * a16) / 65535
    let g16 = (image_color_g16(c) * a16) / 65535
    let b16 = (image_color_b16(c) * a16) / 65535
    image_nrgba_set_nrgba(img, x, y, ColorNRGBA(r: r16 >> 8, g: g16 >> 8, b: b16 >> 8, a: a16 >> 8))
}
function image_nrgba_rgba64_at(img: NRGBAImage, x: integer, y: integer) -> ImageColor {
    let c = image_nrgba_at_raw(img, x, y)
    return image_rgba64_color(
        ((c.r * c.a * 257) / 255) & 65535,
        ((c.g * c.a * 257) / 255) & 65535,
        ((c.b * c.a * 257) / 255) & 65535,
        (c.a * 257) & 65535)
}
function image_nrgba_bounds(img: NRGBAImage) -> ImageRect { return img.rect }
function image_nrgba_color_model(img: NRGBAImage) -> integer { return IMAGE_MODEL_NRGBA }
function image_nrgba_opaque(img: NRGBAImage) -> boolean {
    let mutable i = 3
    while i < bytes.length(img.pix) {
        if (_runtime_bytes_get(img.pix, i) & 255) != 255 then { return false }
        i += 4
    }
    return true
}
function image_nrgba_sub_image(img: NRGBAImage, r: ImageRect) -> NRGBAImage {
    return NRGBAImage(pix: img.pix, stride: img.stride, rect: image_rect_intersect(img.rect, r))
}

record NRGBA64ImageData {
    pix: Bytes,
    stride: integer,
    rect: ImageRect,
}

function image_nrgba64_new(r: ImageRect) -> NRGBA64ImageData {
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let pix = bytes.new()
    let mutable i = 0
    while i < width * height * 8 { bytes.append(pix, 0); i += 1 }
    return NRGBA64ImageData(pix: pix, stride: width * 8, rect: r)
}
function image_nrgba64_pix_offset(img: NRGBA64ImageData, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.stride + (x - img.rect.min_x) * 8
}
function image_nrgba64_u16(img: NRGBA64ImageData, off: integer) -> integer {
    return ((_runtime_bytes_get(img.pix, off) & 255) << 8) | (_runtime_bytes_get(img.pix, off + 1) & 255)
}
function image_nrgba64_at_raw(img: NRGBA64ImageData, x: integer, y: integer) -> ColorNRGBA64 {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return ColorNRGBA64(r: 0, g: 0, b: 0, a: 0) }
    let off = image_nrgba64_pix_offset(img, x, y)
    if off < 0 or off + 7 >= bytes.length(img.pix) then { return ColorNRGBA64(r: 0, g: 0, b: 0, a: 0) }
    return ColorNRGBA64(r: image_nrgba64_u16(img, off), g: image_nrgba64_u16(img, off + 2), b: image_nrgba64_u16(img, off + 4), a: image_nrgba64_u16(img, off + 6))
}
function image_nrgba64_at(img: NRGBA64ImageData, x: integer, y: integer) -> ImageColor {
    let c = image_nrgba64_at_raw(img, x, y)
    if c.a == 0 then { return image_rgba64_color(0, 0, 0, 0) }
    if c.a == 65535 then { return image_rgba64_color(c.r, c.g, c.b, 65535) }
    return image_rgba64_color(((c.r * c.a) / 65535) & 65535, ((c.g * c.a) / 65535) & 65535, ((c.b * c.a) / 65535) & 65535, c.a)
}
function image_nrgba64_set_nrgba64(mutable img: NRGBA64ImageData, x: integer, y: integer, c: ColorNRGBA64) {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return }
    let off = image_nrgba64_pix_offset(img, x, y)
    if off < 0 or off + 7 >= bytes.length(img.pix) then { return }
    _runtime_bytes_set(img.pix, off, (c.r >> 8) & 255)
    _runtime_bytes_set(img.pix, off + 1, c.r & 255)
    _runtime_bytes_set(img.pix, off + 2, (c.g >> 8) & 255)
    _runtime_bytes_set(img.pix, off + 3, c.g & 255)
    _runtime_bytes_set(img.pix, off + 4, (c.b >> 8) & 255)
    _runtime_bytes_set(img.pix, off + 5, c.b & 255)
    _runtime_bytes_set(img.pix, off + 6, (c.a >> 8) & 255)
    _runtime_bytes_set(img.pix, off + 7, c.a & 255)
}
function image_nrgba64_set(mutable img: NRGBA64ImageData, x: integer, y: integer, c: ImageColor) {
    let r16 = (c.r * 257) & 65535
    let g16 = (c.g * 257) & 65535
    let b16 = (c.b * 257) & 65535
    let a16 = (c.a * 257) & 65535
    image_nrgba64_set_nrgba64(img, x, y, ColorNRGBA64(r: (r16 * a16) / 65535, g: (g16 * a16) / 65535, b: (b16 * a16) / 65535, a: a16))
}
function image_nrgba64_set_rgba64(mutable img: NRGBA64ImageData, x: integer, y: integer, c: ImageColor) {
    let r16 = image_color_r16(c)
    let g16 = image_color_g16(c)
    let b16 = image_color_b16(c)
    let a16 = image_color_a16(c)
    if a16 == 0 then {
        image_nrgba64_set_nrgba64(img, x, y, ColorNRGBA64(r: 0, g: 0, b: 0, a: 0))
    } else if a16 == 65535 then {
        image_nrgba64_set_nrgba64(img, x, y, ColorNRGBA64(r: r16, g: g16, b: b16, a: 65535))
    } else {
        image_nrgba64_set_nrgba64(img, x, y, ColorNRGBA64(r: (r16 * 65535) / a16, g: (g16 * 65535) / a16, b: (b16 * 65535) / a16, a: a16))
    }
}
function image_nrgba64_rgba64_at(img: NRGBA64ImageData, x: integer, y: integer) -> ImageColor {
    let c = image_nrgba64_at_raw(img, x, y)
    return image_rgba64_color(((c.r * c.a) / 65535) & 65535, ((c.g * c.a) / 65535) & 65535, ((c.b * c.a) / 65535) & 65535, c.a)
}
function image_nrgba64_bounds(img: NRGBA64ImageData) -> ImageRect { return img.rect }
function image_nrgba64_color_model(img: NRGBA64ImageData) -> integer { return IMAGE_MODEL_NRGBA64 }
function image_nrgba64_opaque(img: NRGBA64ImageData) -> boolean {
    let mutable i = 6
    while i + 1 < bytes.length(img.pix) {
        if image_nrgba64_u16(img, i) != 65535 then { return false }
        i += 8
    }
    return true
}
function image_nrgba64_sub_image(img: NRGBA64ImageData, r: ImageRect) -> NRGBA64ImageData {
    return NRGBA64ImageData(pix: img.pix, stride: img.stride, rect: image_rect_intersect(img.rect, r))
}

// ---- RGBA64 image ----

record RGBA64ImageData {
    pix: Bytes,
    stride: integer,
    rect: ImageRect,
}

function image_rgba64_new(r: ImageRect) -> RGBA64ImageData {
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let pix = bytes.new()
    let mutable i = 0
    while i < width * height * 8 { bytes.append(pix, 0); i += 1 }
    return RGBA64ImageData(pix: pix, stride: width * 8, rect: r)
}
function image_rgba64_pix_offset(img: RGBA64ImageData, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.stride + (x - img.rect.min_x) * 8
}
function image_rgba64_u16(img: RGBA64ImageData, off: integer) -> integer {
    return ((_runtime_bytes_get(img.pix, off) & 255) << 8) | (_runtime_bytes_get(img.pix, off + 1) & 255)
}
function image_rgba64_image_at(img: RGBA64ImageData, x: integer, y: integer) -> ImageColor {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return image_rgba64_color(0, 0, 0, 0) }
    let off = image_rgba64_pix_offset(img, x, y)
    if off < 0 or off + 7 >= bytes.length(img.pix) then { return image_rgba64_color(0, 0, 0, 0) }
    return image_rgba64_color(image_rgba64_u16(img, off), image_rgba64_u16(img, off + 2), image_rgba64_u16(img, off + 4), image_rgba64_u16(img, off + 6))
}
function image_rgba64_set_rgba64(mutable img: RGBA64ImageData, x: integer, y: integer, c: ImageColor) {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return }
    let off = image_rgba64_pix_offset(img, x, y)
    if off < 0 or off + 7 >= bytes.length(img.pix) then { return }
    let r16 = image_color_r16(c)
    let g16 = image_color_g16(c)
    let b16 = image_color_b16(c)
    let a16 = image_color_a16(c)
    _runtime_bytes_set(img.pix, off, (r16 >> 8) & 255)
    _runtime_bytes_set(img.pix, off + 1, r16 & 255)
    _runtime_bytes_set(img.pix, off + 2, (g16 >> 8) & 255)
    _runtime_bytes_set(img.pix, off + 3, g16 & 255)
    _runtime_bytes_set(img.pix, off + 4, (b16 >> 8) & 255)
    _runtime_bytes_set(img.pix, off + 5, b16 & 255)
    _runtime_bytes_set(img.pix, off + 6, (a16 >> 8) & 255)
    _runtime_bytes_set(img.pix, off + 7, a16 & 255)
}
function image_rgba64_set(mutable img: RGBA64ImageData, x: integer, y: integer, c: ImageColor) {
    image_rgba64_set_rgba64(img, x, y, c)
}
function image_rgba64_bounds(img: RGBA64ImageData) -> ImageRect { return img.rect }
function image_rgba64_color_model(img: RGBA64ImageData) -> integer { return IMAGE_MODEL_RGBA64 }
function image_rgba64_opaque(img: RGBA64ImageData) -> boolean {
    let mutable i = 6
    while i + 1 < bytes.length(img.pix) {
        if image_rgba64_u16(img, i) != 65535 then { return false }
        i += 8
    }
    return true
}
function image_rgba64_sub_image(img: RGBA64ImageData, r: ImageRect) -> RGBA64ImageData {
    return RGBA64ImageData(pix: img.pix, stride: img.stride, rect: image_rect_intersect(img.rect, r))
}

// ---- CMYK image ----

record CMYKImage {
    pix: Bytes,
    stride: integer,
    rect: ImageRect,
}

function image_cmyk_new(r: ImageRect) -> CMYKImage {
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let pix = bytes.new()
    let mutable i = 0
    while i < width * height * 4 { bytes.append(pix, 0); i += 1 }
    return CMYKImage(pix: pix, stride: width * 4, rect: r)
}
function image_cmyk_pix_offset(img: CMYKImage, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.stride + (x - img.rect.min_x) * 4
}
function image_cmyk_at_raw(img: CMYKImage, x: integer, y: integer) -> ColorCMYK {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return ColorCMYK(c: 0, m: 0, y: 0, k: 0) }
    let off = image_cmyk_pix_offset(img, x, y)
    if off < 0 or off + 3 >= bytes.length(img.pix) then { return ColorCMYK(c: 0, m: 0, y: 0, k: 0) }
    return ColorCMYK(
        c: _runtime_bytes_get(img.pix, off) & 255,
        m: _runtime_bytes_get(img.pix, off + 1) & 255,
        y: _runtime_bytes_get(img.pix, off + 2) & 255,
        k: _runtime_bytes_get(img.pix, off + 3) & 255)
}
function image_cmyk_at(img: CMYKImage, x: integer, y: integer) -> ImageColor {
    let c = image_cmyk_at_raw(img, x, y)
    return ImageColor(
        r: c.c, g: c.m, b: c.y, a: c.k,
        r16: c.c, g16: c.m, b16: c.y, a16: c.k)
}
function image_cmyk_set_cmyk(mutable img: CMYKImage, x: integer, y: integer, c: ColorCMYK) {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return }
    let off = image_cmyk_pix_offset(img, x, y)
    if off < 0 or off + 3 >= bytes.length(img.pix) then { return }
    _runtime_bytes_set(img.pix, off, c.c & 255)
    _runtime_bytes_set(img.pix, off + 1, c.m & 255)
    _runtime_bytes_set(img.pix, off + 2, c.y & 255)
    _runtime_bytes_set(img.pix, off + 3, c.k & 255)
}
function image_cmyk_set(mutable img: CMYKImage, x: integer, y: integer, c: ImageColor) {
    image_cmyk_set_cmyk(img, x, y, image_rgb_to_cmyk(c.r, c.g, c.b))
}
function image_cmyk_set_rgba64(mutable img: CMYKImage, x: integer, y: integer, c: ImageColor) {
    image_cmyk_set_cmyk(img, x, y, image_rgb_to_cmyk(image_color_r16(c) >> 8, image_color_g16(c) >> 8, image_color_b16(c) >> 8))
}
function image_cmyk_rgba64_at(img: CMYKImage, x: integer, y: integer) -> ImageColor {
    let c = image_cmyk_at_raw(img, x, y)
    let w = 255 - c.k
    let r = ((255 - c.c) * w + 127) / 255
    let g = ((255 - c.m) * w + 127) / 255
    let b = ((255 - c.y) * w + 127) / 255
    return image_rgba64_color((r * 257) & 65535, (g * 257) & 65535, (b * 257) & 65535, 65535)
}
function image_cmyk_bounds(img: CMYKImage) -> ImageRect { return img.rect }
function image_cmyk_color_model(img: CMYKImage) -> integer { return IMAGE_MODEL_CMYK }
function image_cmyk_opaque(img: CMYKImage) -> boolean { return true }
function image_cmyk_sub_image(img: CMYKImage, r: ImageRect) -> CMYKImage {
    return CMYKImage(pix: img.pix, stride: img.stride, rect: image_rect_intersect(img.rect, r))
}

// ---- YCbCr subsample ratios ----

constant IMAGE_YCBCR_SUBSAMPLE_444 = 0
constant IMAGE_YCBCR_SUBSAMPLE_422 = 1
constant IMAGE_YCBCR_SUBSAMPLE_420 = 2
constant IMAGE_YCBCR_SUBSAMPLE_440 = 3
constant IMAGE_YCBCR_SUBSAMPLE_411 = 4
constant IMAGE_YCBCR_SUBSAMPLE_410 = 5

function image_ycbcr_subsample_ratio_string(ratio: integer) -> string {
    if ratio == IMAGE_YCBCR_SUBSAMPLE_444 then { return "YCbCrSubsampleRatio444" }
    if ratio == IMAGE_YCBCR_SUBSAMPLE_422 then { return "YCbCrSubsampleRatio422" }
    if ratio == IMAGE_YCBCR_SUBSAMPLE_420 then { return "YCbCrSubsampleRatio420" }
    if ratio == IMAGE_YCBCR_SUBSAMPLE_440 then { return "YCbCrSubsampleRatio440" }
    if ratio == IMAGE_YCBCR_SUBSAMPLE_411 then { return "YCbCrSubsampleRatio411" }
    if ratio == IMAGE_YCBCR_SUBSAMPLE_410 then { return "YCbCrSubsampleRatio410" }
    return "YCbCrSubsampleRatio(unknown)"
}
function image_ycbcr_ratio_shift(ratio: integer) -> (integer, integer) {
    if ratio == IMAGE_YCBCR_SUBSAMPLE_422 then { return (1, 0) }
    if ratio == IMAGE_YCBCR_SUBSAMPLE_420 then { return (1, 1) }
    if ratio == IMAGE_YCBCR_SUBSAMPLE_440 then { return (0, 1) }
    if ratio == IMAGE_YCBCR_SUBSAMPLE_411 then { return (2, 0) }
    if ratio == IMAGE_YCBCR_SUBSAMPLE_410 then { return (2, 1) }
    return (0, 0)
}

record YCbCrImage {
    y: Bytes,
    cb: Bytes,
    cr: Bytes,
    y_stride: integer,
    c_stride: integer,
    subsample_ratio: integer,
    rect: ImageRect,
}

function image_ycbcr_new(r: ImageRect, ratio: integer = IMAGE_YCBCR_SUBSAMPLE_444) -> YCbCrImage {
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let (hshift, vshift) = image_ycbcr_ratio_shift(ratio)
    let cw = ((width + (1 << hshift) - 1) >> hshift)
    let ch = ((height + (1 << vshift) - 1) >> vshift)
    let y = bytes.new()
    let cb = bytes.new()
    let cr = bytes.new()
    let mutable i = 0
    while i < width * height { bytes.append(y, 0); i += 1 }
    let mutable j = 0
    while j < cw * ch { bytes.append(cb, 0); bytes.append(cr, 0); j += 1 }
    return YCbCrImage(y: y, cb: cb, cr: cr, y_stride: width, c_stride: cw, subsample_ratio: ratio, rect: r)
}
function image_ycbcr_y_offset(img: YCbCrImage, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.y_stride + (x - img.rect.min_x)
}
function image_ycbcr_c_offset(img: YCbCrImage, x: integer, y: integer) -> integer {
    let (hshift, vshift) = image_ycbcr_ratio_shift(img.subsample_ratio)
    let cx = ((x - img.rect.min_x) >> hshift)
    let cy = ((y - img.rect.min_y) >> vshift)
    return cy * img.c_stride + cx
}
function image_ycbcr_at_raw(img: YCbCrImage, x: integer, y: integer) -> ColorYCbCr {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return ColorYCbCr(y: 0, cb: 0, cr: 0) }
    let yo = image_ycbcr_y_offset(img, x, y)
    let co = image_ycbcr_c_offset(img, x, y)
    if yo < 0 or yo >= bytes.length(img.y) then { return ColorYCbCr(y: 0, cb: 0, cr: 0) }
    let mutable cb = 0
    let mutable cr = 0
    if co >= 0 and co < bytes.length(img.cb) then { cb = _runtime_bytes_get(img.cb, co) & 255 }
    if co >= 0 and co < bytes.length(img.cr) then { cr = _runtime_bytes_get(img.cr, co) & 255 }
    return ColorYCbCr(y: _runtime_bytes_get(img.y, yo) & 255, cb: cb, cr: cr)
}
function image_ycbcr_at(img: YCbCrImage, x: integer, y: integer) -> ImageColor {
    let c = image_ycbcr_at_raw(img, x, y)
    let (r, g, b) = image_ycbcr_to_rgb(c.y, c.cb, c.cr)
    return image_rgba_color(r, g, b, 255)
}
function image_ycbcr_rgba64_at(img: YCbCrImage, x: integer, y: integer) -> ImageColor {
    let c = image_ycbcr_at(img, x, y)
    return image_rgba64_color((c.r * 257) & 65535, (c.g * 257) & 65535, (c.b * 257) & 65535, 65535)
}
function image_ycbcr_ycbcr_at(img: YCbCrImage, x: integer, y: integer) -> ColorYCbCr { return image_ycbcr_at_raw(img, x, y) }
function image_ycbcr_bounds(img: YCbCrImage) -> ImageRect { return img.rect }
function image_ycbcr_color_model(img: YCbCrImage) -> integer { return IMAGE_MODEL_YCBCR }
function image_ycbcr_opaque(img: YCbCrImage) -> boolean { return true }
function image_ycbcr_sub_image(img: YCbCrImage, r: ImageRect) -> YCbCrImage {
    return YCbCrImage(y: img.y, cb: img.cb, cr: img.cr, y_stride: img.y_stride, c_stride: img.c_stride, subsample_ratio: img.subsample_ratio, rect: image_rect_intersect(img.rect, r))
}

// ---- Paletted image ----

record PaletteColor {
    r: integer,
    g: integer,
    b: integer,
    a: integer,
    r16: integer,
    g16: integer,
    b16: integer,
    a16: integer,
}

record PalettedImage {
    pix: Bytes,
    stride: integer,
    rect: ImageRect,
    palette: [PaletteColor],
}

function image_paletted_new(r: ImageRect, palette: [PaletteColor]) -> PalettedImage {
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let pix = bytes.new()
    let mutable i = 0
    while i < width * height { bytes.append(pix, 0); i += 1 }
    return PalettedImage(pix: pix, stride: width, rect: r, palette: palette)
}
function image_paletted_pix_offset(img: PalettedImage, x: integer, y: integer) -> integer {
    return (y - img.rect.min_y) * img.stride + (x - img.rect.min_x)
}
function image_paletted_color_index_at(img: PalettedImage, x: integer, y: integer) -> integer {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return 0 }
    let off = image_paletted_pix_offset(img, x, y)
    if off < 0 or off >= bytes.length(img.pix) then { return 0 }
    return _runtime_bytes_get(img.pix, off) & 255
}
function image_paletted_at(img: PalettedImage, x: integer, y: integer) -> ImageColor {
    let idx = image_paletted_color_index_at(img, x, y)
    if idx < 0 or idx >= img.palette.length() then { return image_rgba_color(0, 0, 0, 0) }
    let c = img.palette[idx]
    return ImageColor(r: c.r, g: c.g, b: c.b, a: c.a, r16: c.r16, g16: c.g16, b16: c.b16, a16: c.a16)
}
function image_paletted_set_color_index(mutable img: PalettedImage, x: integer, y: integer, index: integer) {
    if x < img.rect.min_x or x >= img.rect.max_x or y < img.rect.min_y or y >= img.rect.max_y then { return }
    let off = image_paletted_pix_offset(img, x, y)
    if off >= 0 and off < bytes.length(img.pix) then { _runtime_bytes_set(img.pix, off, index & 255) }
}
function image_paletted_set(mutable img: PalettedImage, x: integer, y: integer, c: ImageColor) {
    let idx = image_palette_index(img.palette, c)
    image_paletted_set_color_index(img, x, y, idx)
}
function image_paletted_set_rgba64(mutable img: PalettedImage, x: integer, y: integer, c: ImageColor) {
    image_paletted_set(img, x, y, c)
}
function image_palette_index(palette: [PaletteColor], c: ImageColor) -> integer {
    let mutable i = 0
    while i < palette.length() {
        let p = palette[i]
        if p.r == c.r and p.g == c.g and p.b == c.b and p.a == c.a then {
            return i
        }
        i += 1
    }
    return -1
}
function image_palette_convert(palette: [PaletteColor], c: ImageColor) -> ImageColor {
    let idx = image_palette_index(palette, c)
    if idx >= 0 and idx < palette.length() then {
        let p = palette[idx]
        return ImageColor(r: p.r, g: p.g, b: p.b, a: p.a, r16: p.r16, g16: p.g16, b16: p.b16, a16: p.a16)
    }
    if palette.length() == 0 then { return c }
    // No exact match: choose the nearest palette entry in squared RGBA distance.
    let mutable best = 0
    let mutable best_dist = 0
    let mutable i = 0
    while i < palette.length() {
        let p = palette[i]
        let dr = p.r - c.r
        let dg = p.g - c.g
        let db = p.b - c.b
        let da = p.a - c.a
        let dist = dr * dr + dg * dg + db * db + da * da
        if i == 0 or dist < best_dist then {
            best = i
            best_dist = dist
        }
        i += 1
    }
    let p = palette[best]
    return ImageColor(r: p.r, g: p.g, b: p.b, a: p.a, r16: p.r16, g16: p.g16, b16: p.b16, a16: p.a16)
}
function image_palette_entry(c: ImageColor) -> PaletteColor {
    return PaletteColor(r: c.r, g: c.g, b: c.b, a: c.a, r16: image_color_r16(c), g16: image_color_g16(c), b16: image_color_b16(c), a16: image_color_a16(c))
}
function image_paletted_rgba64_at(img: PalettedImage, x: integer, y: integer) -> ImageColor {
    let c = image_paletted_at(img, x, y)
    return image_rgba64_color((c.r * 257) & 65535, (c.g * 257) & 65535, (c.b * 257) & 65535, (c.a * 257) & 65535)
}
function image_paletted_bounds(img: PalettedImage) -> ImageRect { return img.rect }
function image_paletted_color_model(img: PalettedImage) -> integer { return -1 }
function image_paletted_opaque(img: PalettedImage) -> boolean {
    let mutable i = 0
    while i < img.palette.length() {
        if img.palette[i].a != 255 then { return false }
        i += 1
    }
    return true
}
function image_paletted_sub_image(img: PalettedImage, r: ImageRect) -> PalettedImage {
    return PalettedImage(pix: img.pix, stride: img.stride, rect: image_rect_intersect(img.rect, r), palette: img.palette)
}

// ---- YCbCr with alpha (NYCbCrA) ----

record NYCbCrAImage {
    ycbcr: YCbCrImage,
    a: Bytes,
    a_stride: integer,
}

function image_nycbcra_new(r: ImageRect, ratio: integer = IMAGE_YCBCR_SUBSAMPLE_444) -> NYCbCrAImage {
    let ycc = image_ycbcr_new(r, ratio)
    let mutable width = image_rect_dx(r)
    if width < 0 then { width = 0 }
    let mutable height = image_rect_dy(r)
    if height < 0 then { height = 0 }
    let a = bytes.new()
    let mutable i = 0
    while i < width * height { bytes.append(a, 0); i += 1 }
    return NYCbCrAImage(ycbcr: ycc, a: a, a_stride: width)
}
function image_nycbcra_y_offset(img: NYCbCrAImage, x: integer, y: integer) -> integer {
    return image_ycbcr_y_offset(img.ycbcr, x, y)
}
function image_nycbcra_c_offset(img: NYCbCrAImage, x: integer, y: integer) -> integer {
    return image_ycbcr_c_offset(img.ycbcr, x, y)
}
function image_nycbcra_a_offset(img: NYCbCrAImage, x: integer, y: integer) -> integer {
    return (y - img.ycbcr.rect.min_y) * img.a_stride + (x - img.ycbcr.rect.min_x)
}
function image_nycbcra_ycbcr_at(img: NYCbCrAImage, x: integer, y: integer) -> ColorYCbCr {
    return image_ycbcr_at_raw(img.ycbcr, x, y)
}
function image_nycbcra_at_raw(img: NYCbCrAImage, x: integer, y: integer) -> ImageColor {
    let c = image_ycbcr_at_raw(img.ycbcr, x, y)
    let ao = image_nycbcra_a_offset(img, x, y)
    let mutable av = 0
    if ao >= 0 and ao < bytes.length(img.a) then { av = _runtime_bytes_get(img.a, ao) & 255 }
    let (r, g, b) = image_ycbcr_to_rgb(c.y, c.cb, c.cr)
    return image_rgba_color((r * av) / 255, (g * av) / 255, (b * av) / 255, av)
}
function image_nycbcra_at(img: NYCbCrAImage, x: integer, y: integer) -> ImageColor {
    let c = image_nycbcra_at_raw(img, x, y)
    return image_rgba_color(c.r, c.g, c.b, c.a)
}
function image_nycbcra_rgba64_at(img: NYCbCrAImage, x: integer, y: integer) -> ImageColor {
    let c = image_nycbcra_at(img, x, y)
    return image_rgba64_color((c.r * 257) & 65535, (c.g * 257) & 65535, (c.b * 257) & 65535, (c.a * 257) & 65535)
}
function image_nycbcra_bounds(img: NYCbCrAImage) -> ImageRect { return img.ycbcr.rect }
function image_nycbcra_color_model(img: NYCbCrAImage) -> integer { return -2 }
function image_nycbcra_opaque(img: NYCbCrAImage) -> boolean {
    let mutable i = 0
    while i < bytes.length(img.a) {
        if (_runtime_bytes_get(img.a, i) & 255) != 255 then { return false }
        i += 1
    }
    return true
}
function image_nycbcra_sub_image(img: NYCbCrAImage, r: ImageRect) -> NYCbCrAImage {
    let clipped = image_rect_intersect(img.ycbcr.rect, r)
    return NYCbCrAImage(ycbcr: image_ycbcr_sub_image(img.ycbcr, clipped), a: img.a, a_stride: img.a_stride)
}

// ---- Uniform ----

function image_uniform_color_model(c: ImageColor) -> integer {
    let _ = c
    return IMAGE_MODEL_UNIFORM
}
function image_uniform_rgba(c: ImageColor) -> (integer, integer, integer, integer) {
    return (c.r, c.g, c.b, c.a)
}

// ---- Rectangle.String ----

function image_rect_string(r: ImageRect) -> string {
    return "image.Rectangle{{{{" + string(r.min_x) + ", " + string(r.min_y) + "}}, " + "{{" + string(r.max_x) + ", " + string(r.max_y) + "}}}}"
}

// ---- format registry and Decode/DecodeConfig dispatch ----

function image_register_format(name: string, magic: string) -> Result<unit, Error> {
    if name.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "image: RegisterFormat: empty format name"))
    }
    let _ = magic
    return Result.ok(value: ())
}

// ---- Image operations used by image/draw ----

function image_rgba_pixel(img: ImageRGBA, x: integer, y: integer, c: ImageColor) {
    image_rgba_set(img, x, y, c)
}

// Draw the intersection of src bounds (mapped through r) onto dst.
function image_draw_over_rgba(mutable dst: ImageRGBA, r: ImageRect, src: ImageRGBA, sp: ImagePoint) {
    let clipped = image_rect_intersect(dst.rect, r)
    let mutable y = clipped.min_y
    while y < clipped.max_y {
        let mutable x = clipped.min_x
        while x < clipped.max_x {
            let sx = sp.x + (x - r.min_x)
            let sy = sp.y + (y - r.min_y)
            let sc = image_rgba_at(src, sx, sy)
            let dc = image_rgba_at(dst, x, y)
            let sa = sc.a
            let da = dc.a
            let mutable outa = sa + ((da * (255 - sa) + 127) / 255)
            let mutable outr = dc.r
            let mutable outg = dc.g
            let mutable outb = dc.b
            if sa > 0 or da > 0 then {
                outr = (sc.r * sa + ((dc.r * da) * (255 - sa) / 255) + (outa / 2)) / outa
                outg = (sc.g * sa + ((dc.g * da) * (255 - sa) / 255) + (outa / 2)) / outa
                outb = (sc.b * sa + ((dc.b * da) * (255 - sa) / 255) + (outa / 2)) / outa
            }
            if outr > 255 then { outr = 255 }
            if outg > 255 then { outg = 255 }
            if outb > 255 then { outb = 255 }
            image_rgba_set(dst, x, y, image_rgba_color(outr, outg, outb, outa))
            x += 1
        }
        y += 1
    }
}

function image_draw_src_rgba(mutable dst: ImageRGBA, r: ImageRect, src: ImageRGBA, sp: ImagePoint) {
    let clipped = image_rect_intersect(dst.rect, r)
    let mutable y = clipped.min_y
    while y < clipped.max_y {
        let mutable x = clipped.min_x
        while x < clipped.max_x {
            let sx = sp.x + (x - r.min_x)
            let sy = sp.y + (y - r.min_y)
            image_rgba_set(dst, x, y, image_rgba_at(src, sx, sy))
            x += 1
        }
        y += 1
    }
}

function image_draw_over_mask_rgba(mutable dst: ImageRGBA, r: ImageRect, src: ImageRGBA, sp: ImagePoint, mask: ImageRGBA, mp: ImagePoint) {
    let clipped = image_rect_intersect(dst.rect, r)
    let mutable y = clipped.min_y
    while y < clipped.max_y {
        let mutable x = clipped.min_x
        while x < clipped.max_x {
            let sx = sp.x + (x - r.min_x)
            let sy = sp.y + (y - r.min_y)
            let mc = image_rgba_at(mask, mp.x + (x - r.min_x), mp.y + (y - r.min_y))
            if mc.a != 0 then {
                let sc = image_rgba_at(src, sx, sy)
                let ma = mc.a
                let sa = (sc.a * ma) / 255
                let dc = image_rgba_at(dst, x, y)
                let da = dc.a
                let outa = sa + ((da * (255 - sa) + 127) / 255)
                let mutable outr = dc.r
                let mutable outg = dc.g
                let mutable outb = dc.b
                if outa > 0 then {
                    outr = (sc.r * sa + ((dc.r * da) * (255 - sa) / 255) + (outa / 2)) / outa
                    outg = (sc.g * sa + ((dc.g * da) * (255 - sa) / 255) + (outa / 2)) / outa
                    outb = (sc.b * sa + ((dc.b * da) * (255 - sa) / 255) + (outa / 2)) / outa
                }
                image_rgba_set(dst, x, y, image_rgba_color(outr & 255, outg & 255, outb & 255, outa & 255))
            }
            x += 1
        }
        y += 1
    }
}

// ---- Palette record ----

record ColorPalette {
    entries: [PaletteColor],
}

function image_color_palette(entries: [PaletteColor]) -> ColorPalette {
    return ColorPalette(entries: entries)
}

function image_color_palette_convert(palette: ColorPalette, c: ImageColor) -> ImageColor {
    return image_palette_convert(palette.entries, c)
}

function image_color_palette_index(palette: ColorPalette, c: ImageColor) -> integer {
    return image_palette_index(palette.entries, c)
}

// ---- PNG config, encode with compression level, encoder options ----

function image_png_decode_config(data: Bytes) -> Result<ImageConfig, Error> {
    if not image_png_signature_ok(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: not a PNG file"))
    }
    let total = bytes.length(data)
    if total < 33 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: missing IHDR"))
    }
    let length = image_png_u32be(data, 8)
    let mutable kind = ""
    let mutable kind_builder = new_string_builder()
    let mutable ki = 0
    while ki < 4 {
        kind_builder.append_char((_runtime_bytes_get(data, 12 + ki) & 255) as character)
        ki += 1
    }
    kind = kind_builder.to_string()
    if kind != "IHDR" or length != 13 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: missing IHDR"))
    }
    if 8 + 12 + length > total then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: truncated chunk"))
    }
    let expected_crc = image_png_u32be(data, 8 + 8 + length)
    let actual_crc = image_png_crc(data, 12, length + 4)
    if expected_crc != actual_crc then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid chunk checksum for IHDR"))
    }
    let width = image_png_u32be(data, 16)
    let height = image_png_u32be(data, 20)
    let bit_depth = _runtime_bytes_get(data, 24) & 255
    let color_type = _runtime_bytes_get(data, 25) & 255
    let compression = _runtime_bytes_get(data, 26) & 255
    let filter_method = _runtime_bytes_get(data, 27) & 255
    let interlace = _runtime_bytes_get(data, 28) & 255
    if width <= 0 or height <= 0 or width > 16777216 or height > 16777216 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "png: invalid IHDR dimensions"))
    }
    if compression != 0 or filter_method != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "png: unsupported compression or filter method"))
    }
    if interlace != 0 and interlace != 1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "png: unsupported interlace method"))
    }
    if not image_png_bit_depth_valid(color_type, bit_depth) then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "png: unsupported color type or bit depth"))
    }
    return Result.ok(value: ImageConfig(width: width, height: height, color_type: color_type))
}

constant IMAGE_PNG_NO_COMPRESSION = 0
constant IMAGE_PNG_BEST_SPEED = 1
constant IMAGE_PNG_BEST_COMPRESSION = 9
constant IMAGE_PNG_DEFAULT_COMPRESSION = -1

record PNGEncoder {
    compression_level: integer,
}

function image_png_encoder_new(level: integer = -1) -> PNGEncoder {
    return PNGEncoder(compression_level: level)
}

function image_png_encoder_encode(encoder: PNGEncoder, img: ImageRGBA) -> Result<Bytes, Error> {
    let options = image_png_encode_options_new(6, 8, 0, -1, encoder.compression_level)
    return image_png_encode_impl(img, options)
}

// ---- Decoder registry (used by image.Decode / image.DecodeConfig) ----

record ImageDecoderEntry {
    format: string,
    magic: string,
    decoder: function(Bytes) -> Result<ImageRGBA, Error>,
    config_decoder: function(Bytes) -> Result<ImageConfig, Error>,
}

record ImageFormatRegistry {
    entries: [ImageDecoderEntry],
}

constant IMAGE_FORMAT_REGISTRY = ImageFormatRegistry(entries: [])

function image_registry_store(mutable registry: ImageFormatRegistry, entries: [ImageDecoderEntry]) {
    registry.entries = entries
}

function image_registry_register(
    format: string,
    magic: string,
    decoder: function(Bytes) -> Result<ImageRGBA, Error>,
    config_decoder: function(Bytes) -> Result<ImageConfig, Error>) {
    let registry = IMAGE_FORMAT_REGISTRY
    let mutable entries: [ImageDecoderEntry] = []
    let existing = registry.entries
    let mutable i = 0
    while i < existing.length() {
        if existing[i].format != format then {
            entries.push(existing[i])
        }
        i += 1
    }
    entries.push(ImageDecoderEntry(format: format, magic: magic, decoder: decoder, config_decoder: config_decoder))
    image_registry_store(registry, entries)
}

function image_registered_formats() -> [string] {
    let mutable out: [string] = []
    let entries = IMAGE_FORMAT_REGISTRY.entries
    let mutable i = 0
    while i < entries.length() {
        out.push(entries[i].format)
        i += 1
    }
    return out
}

function image_decode_any(data: Bytes) -> Result<ImageRGBA, Error> {
    let total = bytes.length(data)
    if total >= 8 and _runtime_bytes_get(data, 0) == 137 and _runtime_bytes_get(data, 1) == 80 and _runtime_bytes_get(data, 2) == 78 and _runtime_bytes_get(data, 3) == 71 then {
        return image_png_decode(data)
    }
    let entries = IMAGE_FORMAT_REGISTRY.entries
    let mutable i = 0
    while i < entries.length() {
        let decoder = entries[i].decoder
        let result = decoder(data)
        when result is {
            Result.ok(value: image_value) => { return Result.ok(value: image_value) }
            Result.error(problem: ignored) => { }
        }
        i += 1
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "image: unknown format"))
}

function image_decode_config_any(data: Bytes) -> Result<ImageConfig, Error> {
    let total = bytes.length(data)
    if total >= 33 and _runtime_bytes_get(data, 0) == 137 and _runtime_bytes_get(data, 1) == 80 and _runtime_bytes_get(data, 2) == 78 and _runtime_bytes_get(data, 3) == 71 then {
        return image_png_decode_config(data)
    }
    let entries = IMAGE_FORMAT_REGISTRY.entries
    let mutable i = 0
    while i < entries.length() {
        let config_decoder = entries[i].config_decoder
        let result = config_decoder(data)
        when result is {
            Result.ok(value: config_value) => { return Result.ok(value: config_value) }
            Result.error(problem: ignored) => { }
        }
        i += 1
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "image: unknown format"))
}

function image_register(magic: string, format_name: string, decoder: function(Bytes) -> Result<ImageRGBA, Error>, config_decoder: function(Bytes) -> Result<ImageConfig, Error>) {
    image_registry_register(format_name, magic, decoder, config_decoder)
}

// ---- approximation for draw.Quantizer (median cut on sampled pixels) ----

function image_quantize_rgba(img: ImageRGBA, num_colors: integer) -> [PaletteColor] {
    let mutable palette: [PaletteColor] = []
    if num_colors <= 0 then { return palette }
    let width = image_rect_dx(img.rect)
    let height = image_rect_dy(img.rect)
    let total = width * height
    if total <= 0 then {
        palette.push(image_palette_entry(image_rgba_color(0, 0, 0, 255)))
        return palette
    }
    let mutable buckets: [[ImageColor]] = []
    let mutable first: [ImageColor] = []
    let mutable y = 0
    while y < height {
        let mutable x = 0
        while x < width {
            first.push(image_rgba_at(img, img.rect.min_x + x, img.rect.min_y + y))
            x += 1
        }
        y += 1
    }
    buckets.push(first)
    while buckets.length() < num_colors {
        // find bucket with largest channel range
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
        // split bucket at mid of chosen channel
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
        let mutable sr = 0
        let mutable sg = 0
        let mutable sb = 0
        let mutable sa = 0
        let mutable k = 0
        while k < bucket.length() {
            sr += bucket[k].r
            sg += bucket[k].g
            sb += bucket[k].b
            sa += bucket[k].a
            k += 1
        }
        if bucket.length() > 0 then {
            palette.push(image_palette_entry(image_rgba_color(sr / bucket.length(), sg / bucket.length(), sb / bucket.length(), sa / bucket.length())))
        }
        pi += 1
    }
    return palette
}

record PNGEncoderBufferPool {
    buffers: [Bytes],
}

function image_png_pool_new() -> PNGEncoderBufferPool {
    return PNGEncoderBufferPool(buffers: [])
}

function image_png_pool_get(pool: PNGEncoderBufferPool) -> PNGEncoder {
    let _ = pool
    return PNGEncoder(compression_level: -1)
}

function image_png_pool_put(pool: PNGEncoderBufferPool, encoder: PNGEncoder) {
    let _ = pool
    let _ = encoder
}
