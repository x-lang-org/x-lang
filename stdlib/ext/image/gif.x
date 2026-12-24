// X standard library: GIF89a encoder/decoder (module gif)
//
// Decodes and encodes real GIF89a byte streams: header, logical screen
// descriptor, global/local color tables, graphic control extensions (delay,
// disposal, transparency), image descriptors (with interlacing support),
// LZW image data through module lzw, and NETSCAPE2.0 loop extensions.
// GIF images decode to image.ImageRGBA (Paletted images are converted via
// their palette; transparency maps to alpha 0).

module gif

import bytes
import errors
import image
import lzw
import gifcodec
import lists

constant GIF_DISPOSAL_NONE = 0
constant GIF_DISPOSAL_BACKGROUND = 1
constant GIF_DISPOSAL_PREVIOUS = 2

record GIFOptions {
    num_colors: integer,
    quantizer: integer,
}

function gif_options_default() -> GIFOptions {
    return GIFOptions(num_colors: 256, quantizer: 0)
}

function gif_u16_le(data: Bytes, offset: integer) -> integer {
    return (_runtime_bytes_get(data, offset) & 255) | ((_runtime_bytes_get(data, offset + 1) & 255) << 8)
}

function gif_append_u16_le(out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
}

function gif_read_subblocks(data: Bytes, mutable offset: integer) -> (Bytes, integer) {
    let out = bytes.new()
    let total = bytes.length(data)
    let mutable running = true
    while running and offset < total {
        let size = _runtime_bytes_get(data, offset) & 255
        offset += 1
        if size == 0 then {
            running = false
        } else {
            let mutable j = 0
            while j < size and offset + j < total {
                bytes.append(out, _runtime_bytes_get(data, offset + j))
                j += 1
            }
            offset += size
            if offset > total then { offset = total }
        }
    }
    return (out, offset)
}

function gif_write_subblocks(out: Bytes, data: Bytes) {
    let total = bytes.length(data)
    let mutable pos = 0
    while pos < total {
        let mutable chunk = total - pos
        if chunk > 255 then { chunk = 255 }
        bytes.append(out, chunk)
        let mutable j = 0
        while j < chunk {
            bytes.append(out, _runtime_bytes_get(data, pos + j))
            j += 1
        }
        pos += chunk
    }
    bytes.append(out, 0)
}

record GIFDecoded {
    frames: [GIFImage],
    canvas: ImageRGBA,
    width: integer,
    height: integer,
    loop_count: integer,
    background_index: integer,
}

function gif_copy_canvas(img: ImageRGBA) -> ImageRGBA {
    return ImageRGBA(pix: bytes.copy(img.pix), stride: img.stride, rect: img.rect)
}

function gif_restore_canvas(canvas: ImageRGBA, saved: Bytes) {
    bytes.clear(canvas.pix)
    bytes.append_bytes(canvas.pix, saved)
}

function gif_clear_rect(canvas: ImageRGBA, left: integer, top: integer, width: integer, height: integer, r: integer, g: integer, b: integer, a: integer) {
    let c = image_rgba_color(r, g, b, a)
    let mutable y = 0
    while y < height {
        let mutable x = 0
        while x < width {
            image_rgba_set(canvas, left + x, top + y, c)
            x += 1
        }
        y += 1
    }
}

function gif_decode_full(data: Bytes) -> Result<GIFDecoded, Error> {
    let total = bytes.length(data)
    if total < 13 or _runtime_bytes_get(data, 0) != 71 or _runtime_bytes_get(data, 1) != 73 or _runtime_bytes_get(data, 2) != 70 or _runtime_bytes_get(data, 3) != 56 or (_runtime_bytes_get(data, 4) != 55 and _runtime_bytes_get(data, 4) != 57) or _runtime_bytes_get(data, 5) != 97 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: not a GIF file"))
    }
    let screen_w = gif_u16_le(data, 6)
    let screen_h = gif_u16_le(data, 8)
    if screen_w <= 0 or screen_h <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: invalid logical screen dimensions"))
    }
    let packed = _runtime_bytes_get(data, 10) & 255
    let background_index = _runtime_bytes_get(data, 11) & 255
    let mutable pos = 13
    let mutable global_table: [integer] = []
    if (packed & 128) != 0 then {
        let entries = 1 << ((packed & 7) + 1)
        if pos + entries * 3 > total then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: truncated global color table"))
        }
        let mutable i = 0
        while i < entries {
            global_table.push((_runtime_bytes_get(data, pos) & 255) << 16 | (_runtime_bytes_get(data, pos + 1) & 255) << 8 | (_runtime_bytes_get(data, pos + 2) & 255))
            pos += 3
            i += 1
        }
    }
    let mutable bg_r = 0
    let mutable bg_g = 0
    let mutable bg_b = 0
    let mutable bg_a = 0
    if global_table.length() > 0 and background_index < global_table.length() then {
        let rgb = global_table[background_index]
        bg_r = (rgb >> 16) & 255
        bg_g = (rgb >> 8) & 255
        bg_b = rgb & 255
        bg_a = 255
    }
    let canvas = image.new_rgba(image.rect(0, 0, screen_w, screen_h))
    let mutable frames: [GIFImage] = []
    let mutable transparent = -1
    let mutable disposal = 0
    let mutable delay = 0
    let mutable loop_count = 0
    let mutable prev_disposal = 0
    let mutable prev_left = 0
    let mutable prev_top = 0
    let mutable prev_width = 0
    let mutable prev_height = 0
    let mutable prev_snapshot = bytes.new()
    let mutable have_prev = false
    let mutable running = true
    while running and pos < total {
        let block = _runtime_bytes_get(data, pos) & 255
        pos += 1
        if block == 0x3B then {
            running = false
        } else if block == 0x21 then {
            if pos >= total then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: truncated extension"))
            }
            let label = _runtime_bytes_get(data, pos) & 255
            pos += 1
            if label == 0xF9 then {
                if pos >= total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: truncated graphic control extension"))
                }
                let size = _runtime_bytes_get(data, pos) & 255
                if size == 4 and pos + 6 <= total then {
                    let gce_packed = _runtime_bytes_get(data, pos + 1) & 255
                    disposal = (gce_packed >> 2) & 7
                    delay = gif_u16_le(data, pos + 2)
                    if (gce_packed & 1) != 0 then {
                        transparent = _runtime_bytes_get(data, pos + 4) & 255
                    } else {
                        transparent = -1
                    }
                    pos += 6
                } else {
                    let (ignored, next) = gif_read_subblocks(data, pos)
                    pos = next
                    let _ = ignored
                }
            } else if label == 0xFF then {
                let (app_data, next) = gif_read_subblocks(data, pos)
                pos = next
                if bytes.length(app_data) >= 14 and (_runtime_bytes_get(app_data, 11) & 255) == 1 then {
                    let mut_id = bytes.slice(app_data, 0, 11)
                    let netscape = bytes.from_string("NETSCAPE2.0")
                    let animexts = bytes.from_string("ANIMEXTS1.0")
                    if bytes.equal(mut_id, netscape) or bytes.equal(mut_id, animexts) then {
                        loop_count = (_runtime_bytes_get(app_data, 12) & 255) | ((_runtime_bytes_get(app_data, 13) & 255) << 8)
                    }
                }
            } else {
                let (ignored, next) = gif_read_subblocks(data, pos)
                pos = next
                let _ = ignored
            }
        } else if block == 0x2C then {
            if pos + 9 > total then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: truncated image descriptor"))
            }
            let left = gif_u16_le(data, pos)
            let top = gif_u16_le(data, pos + 2)
            let width = gif_u16_le(data, pos + 4)
            let height = gif_u16_le(data, pos + 6)
            let img_packed = _runtime_bytes_get(data, pos + 8) & 255
            pos += 9
            let mutable table: [integer] = []
            if (img_packed & 128) != 0 then {
                let entries = 1 << ((img_packed & 7) + 1)
                if pos + entries * 3 > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: truncated local color table"))
                }
                let mutable i = 0
                while i < entries {
                    table.push(((_runtime_bytes_get(data, pos) & 255) << 16) | ((_runtime_bytes_get(data, pos + 1) & 255) << 8) | (_runtime_bytes_get(data, pos + 2) & 255))
                    pos += 3
                    i += 1
                }
            } else {
                table = global_table
            }
            let interlaced = (img_packed & 64) != 0
            if pos >= total then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: missing LZW minimum code size"))
            }
            let min_code = _runtime_bytes_get(data, pos) & 255
            pos += 1
            let (compressed, next) = gif_read_subblocks(data, pos)
            pos = next
            let decoded = lzw.decode_all(compressed, lzw.LSB, min_code)
            let mutable pixels = bytes.new()
            when decoded is {
                Result.ok(value: raw) => { pixels = raw }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            // Apply the previous frame's disposal before drawing this frame.
            if have_prev then {
                if prev_disposal == 3 then {
                    gif_clear_rect(canvas, prev_left, prev_top, prev_width, prev_height, bg_r, bg_g, bg_b, bg_a)
                } else if prev_disposal == 2 then {
                    gif_restore_canvas(canvas, prev_snapshot)
                }
            }
            let mutable current_snapshot = bytes.new()
            if disposal == 2 then {
                current_snapshot = bytes.copy(canvas.pix)
            }
            let mutable order: [integer] = []
            if interlaced then {
                let starts = [0, 4, 2, 1]
                let steps = [8, 8, 4, 2]
                let mutable s = 0
                while s < 4 {
                    let mutable ry = starts[s]
                    while ry < height {
                        order.push(ry)
                        ry += steps[s]
                    }
                    s += 1
                }
            } else {
                let mutable yy = 0
                while yy < height {
                    order.push(yy)
                    yy += 1
                }
            }
            let mutable row_index = 0
            while row_index < height and row_index < order.length() {
                let target_y = top + order[row_index]
                let mutable x = 0
                while x < width {
                    let pindex = row_index * width + x
                    if pindex < bytes.length(pixels) and left + x < screen_w and target_y < screen_h then {
                        let index = _runtime_bytes_get(pixels, pindex) & 255
                        if index != transparent and index < table.length() then {
                            let rgb = table[index]
                            image_rgba_set(canvas, left + x, target_y, image_rgba_color((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, 255))
                        }
                    }
                    x += 1
                }
                row_index += 1
            }
            let frame_image = gif_copy_canvas(canvas)
            frames.push(GIFImage(
                background_index: background_index,
                config: ImageConfig(width: screen_w, height: screen_h, color_type: 2),
                delay: delay,
                disposal: disposal,
                image: frame_image,
                loop_count: loop_count))
            prev_disposal = disposal
            prev_left = left
            prev_top = top
            prev_width = width
            prev_height = height
            prev_snapshot = current_snapshot
            have_prev = true
            disposal = 0
            transparent = -1
            delay = 0
        } else {
            running = false
        }
    }
    if frames.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: no image found"))
    }
    let mutable final_frames: [GIFImage] = []
    let mutable fi = 0
    while fi < frames.length() {
        let f = frames[fi]
        final_frames.push(GIFImage(
            background_index: background_index,
            config: ImageConfig(width: screen_w, height: screen_h, color_type: 2),
            delay: f.delay,
            disposal: f.disposal,
            image: f.image,
            loop_count: loop_count))
        fi += 1
    }
    return Result.ok(value: GIFDecoded(
        frames: final_frames, canvas: canvas, width: screen_w,
        height: screen_h, loop_count: loop_count, background_index: background_index))
}

function gif_decode(data: Bytes) -> Result<ImageRGBA, Error> {
    let full = gif_decode_full(data)
    when full is {
        Result.ok(value: d) => { return Result.ok(value: d.canvas) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: decode failed"))
}

function gif_decode_config(data: Bytes) -> Result<ImageConfig, Error> {
    let total = bytes.length(data)
    if total < 13 or _runtime_bytes_get(data, 0) != 71 or _runtime_bytes_get(data, 1) != 73 or _runtime_bytes_get(data, 2) != 70 or _runtime_bytes_get(data, 3) != 56 or (_runtime_bytes_get(data, 4) != 55 and _runtime_bytes_get(data, 4) != 57) or _runtime_bytes_get(data, 5) != 97 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: not a GIF file"))
    }
    return Result.ok(value: ImageConfig(width: gif_u16_le(data, 6), height: gif_u16_le(data, 8), color_type: 2))
}

function gif_encode_rgba(img: ImageRGBA, num_colors: integer = 256) -> Result<Bytes, Error> {
    let width = image.rect_dx(img.rect)
    let height = image.rect_dy(img.rect)
    if width <= 0 or height <= 0 or width > 65535 or height > 65535 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "gif: invalid image dimensions"))
    }
    let palette = image.quantize_rgba(img, num_colors)
    let mutable entries = palette.length()
    if entries == 0 then { entries = 1 }
    let mutable size_bits = 2
    while (1 << size_bits) < entries and size_bits < 8 { size_bits += 1 }
    let table_entries = 1 << size_bits
    let out = bytes.new()
    bytes.append_string(out, "GIF89a")
    gif_append_u16_le(out, width)
    gif_append_u16_le(out, height)
    bytes.append(out, 128 | ((size_bits - 1) << 4) | (size_bits - 1))
    bytes.append(out, 0)
    bytes.append(out, 0)
    let mutable i = 0
    while i < table_entries {
        if i < palette.length() then {
            let c = palette[i]
            bytes.append(out, c.r & 255)
            bytes.append(out, c.g & 255)
            bytes.append(out, c.b & 255)
        } else {
            bytes.append(out, 0); bytes.append(out, 0); bytes.append(out, 0)
        }
        i += 1
    }
    // image descriptor: full screen
    bytes.append(out, 0x2C)
    gif_append_u16_le(out, 0)
    gif_append_u16_le(out, 0)
    gif_append_u16_le(out, width)
    gif_append_u16_le(out, height)
    bytes.append(out, 0)
    let min_code = size_bits
    let raw = bytes.new()
    let mutable y = 0
    while y < height {
        let mutable x = 0
        while x < width {
            let c = image.rgba_at(img, img.rect.min_x + x, img.rect.min_y + y)
            let mutable idx = image.palette_index(palette, c)
            if idx < 0 then { idx = 0 }
            bytes.append(raw, idx & 255)
            x += 1
        }
        y += 1
    }
    // encode using GIF LZW with clear codes; may be requested at any code size.
    let compressed = gif_lzw_encode(raw, min_code)
    bytes.append(out, min_code)
    gif_write_subblocks(out, compressed)
    bytes.append(out, 0x3B)
    return Result.ok(value: out)
}

// GIF-compatible LZW encoder backed by the lzw module writer (dictionary
// compression with clear-code resets and GIF's LSB-first packing).
function gif_lzw_encode(data: Bytes, min_code: integer) -> Bytes {
    let out = bytes.new()
    if min_code < 2 or min_code > 8 then {
        return out
    }
    let writer = lzw.new_writer(lzw.LSB, min_code)
    let wrote = lzw.writer_write(writer, data)
    when wrote is {
        Result.ok(value: chunk) => { bytes.append_bytes(out, chunk) }
        Result.error(problem: ignored) => { let _ = ignored }
    }
    let closed = lzw.writer_close(writer)
    when closed is {
        Result.ok(value: chunk) => { bytes.append_bytes(out, chunk) }
        Result.error(problem: ignored) => { let _ = ignored }
    }
    return out
}

function gif_encode(img: ImageRGBA, options: GIFOptions) -> Result<Bytes, Error> {
    return gif_encode_rgba(img, options.num_colors)
}

function gif_collect_palette_frames(frames: [ImageRGBA], num_colors: integer) -> [PaletteColor] {
    let mutable palette: [PaletteColor] = []
    if num_colors <= 0 then {
        return palette
    }
    let mutable too_many = false
    let mutable f = 0
    while f < frames.length() and not too_many {
        let frame = frames[f]
        let width = image.rect_dx(frame.rect)
        let height = image.rect_dy(frame.rect)
        let mutable y = 0
        while y < height and not too_many {
            let mutable x = 0
            while x < width and not too_many {
                let c = image.rgba_at(frame, frame.rect.min_x + x, frame.rect.min_y + y)
                let idx = image.palette_index(palette, c)
                if idx < 0 then {
                    if palette.length() < num_colors then {
                        palette.push(image.palette_entry(c))
                    } else {
                        too_many = true
                    }
                }
                x += 1
            }
            y += 1
        }
        f += 1
    }
    if too_many then {
        return image.quantize_rgba(frames[0], num_colors)
    }
    if palette.length() == 0 then {
        palette.push(image.palette_entry(image.rgba_color(0, 0, 0, 255)))
    }
    return palette
}

// EncodeAll: multi-frame GIF from per-frame RGBA images (no per-frame delay).
function gif_encode_all_rgba(frames: [ImageRGBA]) -> Result<Bytes, Error> {
    if frames.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "gif: no frames"))
    }
    let first = frames[0]
    let width = image.rect_dx(first.rect)
    let height = image.rect_dy(first.rect)
    let palette = gif_collect_palette_frames(frames, 256)
    let mutable entries = palette.length()
    if entries == 0 then { entries = 1 }
    let mutable size_bits = 2
    while (1 << size_bits) < entries and size_bits < 8 { size_bits += 1 }
    let table_entries = 1 << size_bits
    let out = bytes.new()
    bytes.append_string(out, "GIF89a")
    gif_append_u16_le(out, width)
    gif_append_u16_le(out, height)
    bytes.append(out, 128 | ((size_bits - 1) << 4) | (size_bits - 1))
    bytes.append(out, 0)
    bytes.append(out, 0)
    let mutable i = 0
    while i < table_entries {
        if i < palette.length() then {
            let c = palette[i]
            bytes.append(out, c.r & 255); bytes.append(out, c.g & 255); bytes.append(out, c.b & 255)
        } else { bytes.append(out, 0); bytes.append(out, 0); bytes.append(out, 0) }
        i += 1
    }
    let mutable f = 0
    while f < frames.length() {
        let frame = frames[f]
        bytes.append(out, 0x2C)
        gif_append_u16_le(out, 0); gif_append_u16_le(out, 0)
        gif_append_u16_le(out, width); gif_append_u16_le(out, height)
        bytes.append(out, 0)
        let raw = bytes.new()
        let mutable y = 0
        while y < height {
            let mutable x = 0
            while x < width {
                let c = image.rgba_at(frame, frame.rect.min_x + x, frame.rect.min_y + y)
                let mutable idx = image.palette_index(palette, c)
                if idx < 0 then { idx = 0 }
                bytes.append(raw, idx & 255)
                x += 1
            }
            y += 1
        }
        let compressed = gif_lzw_encode(raw, size_bits)
        bytes.append(out, size_bits)
        gif_write_subblocks(out, compressed)
        f += 1
    }
    bytes.append(out, 0x3B)
    return Result.ok(value: out)
}

// Multi-frame GIF animation encoder with per-frame delays (1/100 s) and
// disposals plus NETSCAPE2.0 loop extension (loop_count >= 0; 0 = forever).
function gif_encode_animation(frames: [ImageRGBA], delays: [integer], disposals: [integer], loop_count: integer = 0) -> Result<Bytes, Error> {
    if frames.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "gif: no frames"))
    }
    let first = frames[0]
    let width = image.rect_dx(first.rect)
    let height = image.rect_dy(first.rect)
    if width <= 0 or height <= 0 or width > 65535 or height > 65535 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "gif: invalid image dimensions"))
    }
    let mutable f = 1
    while f < frames.length() {
        if image.rect_dx(frames[f].rect) != width or image.rect_dy(frames[f].rect) != height then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "gif: frame dimensions differ"))
        }
        f += 1
    }
    let palette = gif_collect_palette_frames(frames, 256)
    let mutable entries = palette.length()
    if entries == 0 then { entries = 1 }
    let mutable size_bits = 2
    while (1 << size_bits) < entries and size_bits < 8 { size_bits += 1 }
    let table_entries = 1 << size_bits
    let out = bytes.new()
    bytes.append_string(out, "GIF89a")
    gif_append_u16_le(out, width)
    gif_append_u16_le(out, height)
    bytes.append(out, 128 | ((size_bits - 1) << 4) | (size_bits - 1))
    bytes.append(out, 0)
    bytes.append(out, 0)
    let mutable i = 0
    while i < table_entries {
        if i < palette.length() then {
            let c = palette[i]
            bytes.append(out, c.r & 255)
            bytes.append(out, c.g & 255)
            bytes.append(out, c.b & 255)
        } else {
            bytes.append(out, 0)
            bytes.append(out, 0)
            bytes.append(out, 0)
        }
        i += 1
    }
    if loop_count >= 0 then {
        bytes.append(out, 0x21)
        bytes.append(out, 0xFF)
        bytes.append(out, 0x0B)
        bytes.append_string(out, "NETSCAPE2.0")
        bytes.append(out, 0x03)
        bytes.append(out, 0x01)
        gif_append_u16_le(out, loop_count & 65535)
        bytes.append(out, 0)
    }
    f = 0
    while f < frames.length() {
        let frame = frames[f]
        let mutable delay = 0
        if f < delays.length() then { delay = delays[f] }
        let mutable disp = 0
        if f < disposals.length() then { disp = disposals[f] }
        if disp < 0 or disp > 7 then { disp = 0 }
        if delay < 0 then { delay = 0 }
        if delay > 65535 then { delay = 65535 }
        bytes.append(out, 0x21)
        bytes.append(out, 0xF9)
        bytes.append(out, 0x04)
        bytes.append(out, (disp << 2) & 255)
        gif_append_u16_le(out, delay)
        bytes.append(out, 0)
        bytes.append(out, 0)
        bytes.append(out, 0x2C)
        gif_append_u16_le(out, 0)
        gif_append_u16_le(out, 0)
        gif_append_u16_le(out, width)
        gif_append_u16_le(out, height)
        bytes.append(out, 0)
        let raw = bytes.new()
        let mutable y = 0
        while y < height {
            let mutable x = 0
            while x < width {
                let c = image.rgba_at(frame, frame.rect.min_x + x, frame.rect.min_y + y)
                let mutable idx = image.palette_index(palette, c)
                if idx < 0 then { idx = 0 }
                bytes.append(raw, idx & 255)
                x += 1
            }
            y += 1
        }
        let compressed = gif_lzw_encode(raw, size_bits)
        bytes.append(out, size_bits)
        gif_write_subblocks(out, compressed)
        f += 1
    }
    bytes.append(out, 0x3B)
    return Result.ok(value: out)
}

function gif_encode_img(img: ImageRGBA, options: GIFOptions) -> Result<Bytes, Error> {
    return gif_encode(img, options)
}

// decode_all decodes all frames as RGBA images (image.ImageRGBA); deltas are
// not composited across frames in this capability wrapper.
function gif_decode_all(data: Bytes) -> Result<[ImageRGBA], Error> {
    let full = gif_decode_full(data)
    when full is {
        Result.ok(value: d) => {
            let mutable images: [ImageRGBA] = []
            let mutable i = 0
            while i < d.frames.length() {
                images.push(d.frames[i].image)
                i += 1
            }
            return Result.ok(value: images)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: decode failed"))
}

function gif_decode_frames(data: Bytes) -> Result<[GIFImage], Error> {
    let full = gif_decode_full(data)
    when full is {
        Result.ok(value: d) => { return Result.ok(value: d.frames) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gif: decode failed"))
}

function gif_encode_all(frames: [ImageRGBA], options: GIFOptions) -> Result<Bytes, Error> {
    return gif_encode_all_rgba(frames)
}

record GIFImage {
    background_index: integer,
    config: ImageConfig,
    delay: integer,
    disposal: integer,
    image: ImageRGBA,
    loop_count: integer,
}
