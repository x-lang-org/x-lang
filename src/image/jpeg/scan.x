// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/jpeg/scan.go
module jpeg

import image

// Decoder.make_img allocates and initializes the destination image.
function (mutable d: &Decoder).make_img(mxx: integer, myy: integer) {
    if d.n_comp == 1 {
        let mutable m = image::new_gray(image::rect(0, 0, 8 * mxx, 8 * myy))
        d.img1 = assert_as<&image::Gray>(m.sub_image(image::rect(0, 0, d.width, d.height)))
        return
    }
    let mutable subsample_ratio = image::Y_CB_CR_SUBSAMPLE_RATIO444
    if d.comp[1].h != d.comp[2].h or d.comp[1].v != d.comp[2].v or d.max_h != d.comp[0].h or d.max_v != d.comp[0].v {
        d.flex = true
    } else {
        let h_ratio = d.max_h / d.comp[1].h
        let v_ratio = d.max_v / d.comp[1].v
        when (h_ratio << 4) | v_ratio is {
            0x11 => {
                subsample_ratio = image::Y_CB_CR_SUBSAMPLE_RATIO444
            }
            0x12 => {
                subsample_ratio = image::Y_CB_CR_SUBSAMPLE_RATIO440
            }
            0x21 => {
                subsample_ratio = image::Y_CB_CR_SUBSAMPLE_RATIO422
            }
            0x22 => {
                subsample_ratio = image::Y_CB_CR_SUBSAMPLE_RATIO420
            }
            0x41 => {
                subsample_ratio = image::Y_CB_CR_SUBSAMPLE_RATIO411
            }
            0x42 => {
                subsample_ratio = image::Y_CB_CR_SUBSAMPLE_RATIO410
            }
            _ => {
                d.flex = true
            }
        }
    }
    let mutable m = image::new_y_cb_cr(image::rect(0, 0, 8 * d.max_h * mxx, 8 * d.max_v * myy), subsample_ratio)
    d.img3 = assert_as<&image::YCbCr>(m.sub_image(image::rect(0, 0, d.width, d.height)))
    if d.n_comp == 4 {
        let h3 = d.comp[3].h
        let v3 = d.comp[3].v
        d.black_pix = ([byte])::with_length(8 * h3 * mxx * 8 * v3 * myy)
        d.black_stride = 8 * h3 * mxx
    }
}

// Specified in section B.2.3.
function (mutable d: &Decoder).process_sos(n: integer) -> Error {
    if d.n_comp == 0 {
        return "missing SOF marker" as FormatError
    }
    if n < 6 or 4 + 2 * d.n_comp < n or n % 2 != 0 {
        return "SOS has wrong length" as FormatError
    }
    {
        let err = d.read_full(d.tmp[..<n])
        if err != nil {
            return err
        }
    }
    let n_comp = d.tmp[0] as integer
    if n != 4 + 2 * n_comp {
        return "SOS length inconsistent with number of components" as FormatError
    }
    let mutable scan: [struct { comp_index: uint8, td: uint8, ta: uint8 }; MAX_COMPONENTS] = ([struct { comp_index: byte, td: byte, ta: byte }; 4])::zero()
    let mutable total_hv = 0
    {
        let mutable i = 0
        while i < n_comp {
            let cs = d.tmp[1 + 2 * i]
            let mutable comp_index = -1
            for (j, comp) in d.comp[..<d.n_comp] {
                if cs == comp.c {
                    comp_index = j
                }
            }
            if comp_index < 0 {
                return "unknown component selector" as FormatError
            }
            scan[i].comp_index = comp_index as uint8
            {
                let mutable j = 0
                while j < i {
                    if scan[i].comp_index == scan[j].comp_index {
                        return "repeated component selector" as FormatError
                    }
                    j += 1
                }
            }
            total_hv += d.comp[comp_index].h * d.comp[comp_index].v
            scan[i].td = d.tmp[2 + 2 * i] >> 4
            {
                let t = scan[i].td
                if t > MAX_TH or (d.baseline and t > 1) {
                    return "bad Td value" as FormatError
                }
            }
            scan[i].ta = d.tmp[2 + 2 * i] & 0x0f
            {
                let t = scan[i].ta
                if t > MAX_TH or (d.baseline and t > 1) {
                    return "bad Ta value" as FormatError
                }
            }
            i += 1
        }
    }
    if d.n_comp > 1 and total_hv > 10 {
        return "total sampling factors too large" as FormatError
    }
    let mutable zig_start = 0 as int32
    let mutable zig_end = (BLOCK_SIZE - 1) as int32
    let mutable ah = 0 as uint32
    let mutable al = 0 as uint32
    if d.progressive {
        zig_start = d.tmp[1 + 2 * n_comp] as int32
        zig_end = d.tmp[2 + 2 * n_comp] as int32
        ah = (d.tmp[3 + 2 * n_comp] >> 4) as uint32
        al = (d.tmp[3 + 2 * n_comp] & 0x0f) as uint32
        if (zig_start == 0 and zig_end != 0) or zig_start > zig_end or BLOCK_SIZE <= zig_end {
            return "bad spectral selection bounds" as FormatError
        }
        if zig_start != 0 and n_comp != 1 {
            return "progressive AC coefficients for more than one component" as FormatError
        }
        if ah != 0 and ah != al + 1 {
            return "bad successive approximation values" as FormatError
        }
    }
    let mxx = (d.width + 8 * d.max_h - 1) / (8 * d.max_h)
    let myy = (d.height + 8 * d.max_v - 1) / (8 * d.max_v)
    if d.img1 == nil and d.img3 == nil {
        d.make_img(mxx, myy)
    }
    if d.progressive {
        {
            let mutable i = 0
            while i < n_comp {
                let comp_index = scan[i].comp_index
                if d.prog_coeffs[comp_index] == nil {
                    d.prog_coeffs[comp_index] = ([Block])::with_length(mxx * myy * d.comp[comp_index].h * d.comp[comp_index].v)
                }
                i += 1
            }
        }
    }
    d.bits = Bits {}
    let mutable mcu = 0
    let mutable expected_rst = RST0_MARKER as uint8
    let mutable b: Block = Block::zero()
    let mutable dc: [int32; MAX_COMPONENTS] = ([int32; 4])::zero()
    let mutable bx: integer = 0
    let mutable by: integer = 0
    let mutable block_count: integer = 0
    {
        let mutable my = 0
        while my < myy {
            {
                let mutable mx = 0
                while mx < mxx {
                    {
                        let mutable i = 0
                        while i < n_comp {
                            let comp_index = scan[i].comp_index
                            let hi = d.comp[comp_index].h
                            let vi = d.comp[comp_index].v
                            {
                                let mutable j = 0
                                while j < hi * vi {
                                    if n_comp != 1 {
                                        bx = hi * mx + j % hi
                                        by = vi * my + j / hi
                                    } else {
                                        let q = mxx * hi
                                        bx = block_count % q
                                        by = block_count / q
                                        block_count += 1
                                        if bx * 8 >= d.width or by * 8 >= d.height {
                                            j += 1
                                            continue
                                        }
                                    }
                                    if d.progressive {
                                        b = d.prog_coeffs[comp_index][by * mxx * hi + bx]
                                    } else {
                                        b = Block::zero()
                                    }
                                    if ah != 0 {
                                        {
                                            let err = d.refine(&b, &d.huff[AC_TABLE][scan[i].ta], zig_start, zig_end, 1 << al)
                                            if err != nil {
                                                return err
                                            }
                                        }
                                    } else {
                                        let mutable zig = zig_start
                                        if zig == 0 {
                                            zig += 1
                                            let (value, mutable err) = d.decode_huffman(&d.huff[DC_TABLE][scan[i].td])
                                            if err != nil {
                                                return err
                                            }
                                            if value > 16 {
                                                return "excessive DC component" as UnsupportedError
                                            }
                                            let mutable dc_delta: int32 = 0
                                            (dc_delta, err) = d.receive_extend(value)
                                            if err != nil {
                                                return err
                                            }
                                            dc[comp_index] += dc_delta
                                            b[0] = dc[comp_index] << al
                                        }
                                        if zig <= zig_end and d.eob_run > 0 {
                                            d.eob_run -= 1
                                        } else {
                                            let huff = &d.huff[AC_TABLE][scan[i].ta]
                                            while zig <= zig_end {
                                                let (value, err) = d.decode_huffman(huff)
                                                if err != nil {
                                                    return err
                                                }
                                                let val0 = value >> 4
                                                let val1 = value & 0x0f
                                                if val1 != 0 {
                                                    zig += val0 as int32
                                                    if zig > zig_end {
                                                        break
                                                    }
                                                    let (ac, err) = d.receive_extend(val1)
                                                    if err != nil {
                                                        return err
                                                    }
                                                    b[unzig[zig]] = ac << al
                                                } else {
                                                    if val0 != 0x0f {
                                                        d.eob_run = (1 << val0) as uint16
                                                        if val0 != 0 {
                                                            let (bits, err) = d.decode_bits(val0 as int32)
                                                            if err != nil {
                                                                return err
                                                            }
                                                            d.eob_run |= bits as uint16
                                                        }
                                                        d.eob_run -= 1
                                                        break
                                                    }
                                                    zig += 0x0f
                                                }
                                                zig += 1
                                            }
                                        }
                                    }
                                    if d.progressive {
                                        d.prog_coeffs[comp_index][by * mxx * hi + bx] = b
                                        j += 1
                                        continue
                                    }
                                    {
                                        let err = d.reconstruct_block(&b, bx, by, comp_index as integer)
                                        if err != nil {
                                            return err
                                        }
                                    }
                                    j += 1
                                }
                            }
                            i += 1
                        }
                    }
                    mcu += 1
                    if d.ri > 0 and mcu % d.ri == 0 and mcu < mxx * myy {
                        {
                            let err = d.read_full(d.tmp[..<2])
                            if err != nil {
                                return err
                            } else if d.tmp[0] != 0xff or d.tmp[1] != expected_rst {
                                {
                                    let err = d.find_rst(expected_rst)
                                    if err != nil {
                                        return err
                                    }
                                }
                            }
                        }
                        expected_rst += 1
                        if expected_rst == RST7_MARKER + 1 {
                            expected_rst = RST0_MARKER
                        }
                        d.bits = Bits {}
                        dc = ([int32; MAX_COMPONENTS])::zero()
                        d.eob_run = 0
                    }
                    mx += 1
                }
            }
            my += 1
        }
    }
    return nil
}

// Decoder.refine decodes a successive approximation refinement block, as specified in
// section G.1.2.
function (mutable d: &Decoder).refine(mutable b: &Block, h: &Huffman, zig_start: int32, zig_end: int32, delta: int32) -> Error {
    if zig_start == 0 {
        if zig_end != 0 {
            panic("unreachable")
        }
        let (bit, err) = d.decode_bit()
        if err != nil {
            return err
        }
        if bit {
            b[0] |= delta
        }
        return nil
    }
    let mutable zig = zig_start
    if d.eob_run == 0 {
        label 'loop:
        while zig <= zig_end {
            let mutable z = 0 as int32
            let (value, mutable err) = d.decode_huffman(h)
            if err != nil {
                return err
            }
            let val0 = value >> 4
            let val1 = value & 0x0f
            when val1 is {
                0 => {
                    if val0 != 0x0f {
                        d.eob_run = (1 << val0) as uint16
                        if val0 != 0 {
                            let (bits, err) = d.decode_bits(val0 as int32)
                            if err != nil {
                                return err
                            }
                            d.eob_run |= bits as uint16
                        }
                        break 'loop
                    }
                }
                1 => {
                    z = delta
                    let (bit, err) = d.decode_bit()
                    if err != nil {
                        return err
                    }
                    if not bit {
                        z = -z
                    }
                }
                _ => {
                    return "unexpected Huffman code" as FormatError
                }
            }
            (zig, err) = d.refine_non_zeroes(b, zig, zig_end, val0 as int32, delta)
            if err != nil {
                return err
            }
            if zig > zig_end {
                return "too many coefficients" as FormatError
            }
            if z != 0 {
                b[unzig[zig]] = z
            }
            zig += 1
        }
    }
    if d.eob_run > 0 {
        d.eob_run -= 1
        {
            let (_, err) = d.refine_non_zeroes(b, zig, zig_end, -1, delta)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// Decoder.refine_non_zeroes refines non-zero entries of b in zig-zag order. If nz >= 0,
// the first nz zero entries are skipped over.
function (mutable d: &Decoder).refine_non_zeroes(mutable b: &Block, mutable zig: int32, zig_end: int32, mutable nz: int32, delta: int32) -> (int32, Error) {
    while zig <= zig_end {
        let u = unzig[zig]
        if b[u] == 0 {
            if nz == 0 {
                break
            }
            nz -= 1
            zig += 1
            continue
        }
        let (bit, err) = d.decode_bit()
        if err != nil {
            return (0, err)
        }
        if not bit {
            zig += 1
            continue
        }
        if b[u] >= 0 {
            b[u] += delta
        } else {
            b[u] -= delta
        }
        zig += 1
    }
    return (zig, nil)
}

function (mutable d: &Decoder).reconstruct_progressive_image() -> Error {
    let mxx = (d.width + 8 * d.max_h - 1) / (8 * d.max_h)
    {
        let mutable i = 0
        while i < d.n_comp {
            if d.prog_coeffs[i] == nil {
                i += 1
                continue
            }
            let v = 8 * d.max_v / d.comp[i].v
            let h = 8 * d.max_h / d.comp[i].h
            let stride = mxx * d.comp[i].h
            {
                let mutable by = 0
                while by * v < d.height {
                    {
                        let mutable bx = 0
                        while bx * h < d.width {
                            {
                                let err = d.reconstruct_block(&d.prog_coeffs[i][by * stride + bx], bx, by, i)
                                if err != nil {
                                    return err
                                }
                            }
                            bx += 1
                        }
                    }
                    by += 1
                }
            }
            i += 1
        }
    }
    return nil
}

// Decoder.reconstruct_block dequantizes, performs the inverse DCT and stores the block
// to the image.
function (mutable d: &Decoder).reconstruct_block(mutable b: &Block, mutable bx: integer, mutable by: integer, comp_index: integer) -> Error {
    let qt = &d.quant[d.comp[comp_index].tq]
    {
        let mutable zig = 0
        while zig < BLOCK_SIZE {
            b[unzig[zig]] *= qt[zig]
            zig += 1
        }
    }
    idct(b)
    let mutable h: integer = 0
    let mutable v: integer = 0
    if d.flex {
        h = d.comp[comp_index].expand_h
        v = d.comp[comp_index].expand_v
        (bx, by) = (bx * h, by * v)
    }
    let mutable dst = nil as [byte]
    let mutable stride = 0
    if d.n_comp == 1 {
        (dst, stride) = (d.img1.pix[8 * (by * d.img1.stride + bx)..], d.img1.stride)
    } else {
        when comp_index is {
            0 => {
                (dst, stride) = (d.img3.y[8 * (by * d.img3.y_stride + bx)..], d.img3.y_stride)
            }
            1 => {
                (dst, stride) = (d.img3.cb[8 * (by * d.img3.c_stride + bx)..], d.img3.c_stride)
            }
            2 => {
                (dst, stride) = (d.img3.cr[8 * (by * d.img3.c_stride + bx)..], d.img3.c_stride)
            }
            3 => {
                (dst, stride) = (d.black_pix[8 * (by * d.black_stride + bx)..], d.black_stride)
            }
            _ => {
                return "too many components" as UnsupportedError
            }
        }
    }
    if d.flex {
        {
            let mutable y = 0
            while y < 8 {
                let y8 = y * 8
                let yv = y * v
                {
                    let mutable x = 0
                    while x < 8 {
                        let val = max(0, min(255, b[y8 + x] + 128)) as uint8
                        let xh = x * h
                        {
                            let mutable yy = 0
                            while yy < v {
                                {
                                    let mutable xx = 0
                                    while xx < h {
                                        dst[(yv + yy) * stride + xh + xx] = val
                                        xx += 1
                                    }
                                }
                                yy += 1
                            }
                        }
                        x += 1
                    }
                }
                y += 1
            }
        }
        return nil
    }
    {
        let mutable y = 0
        while y < 8 {
            let y8 = y * 8
            let y_stride = y * stride
            {
                let mutable x = 0
                while x < 8 {
                    dst[y_stride + x] = max(0, min(255, b[y8 + x] + 128)) as uint8
                    x += 1
                }
            }
            y += 1
        }
    }
    return nil
}

// Decoder.find_rst advances past the next RST restart marker that matches expectedRST.
// Other than I/O errors, it is also an error if we encounter an {0xFF, M}
// two-byte marker sequence where M is not 0x00, 0xFF or the expectedRST.
// This is similar to libjpeg's jdmarker.c's next_marker function.
// https://github.com/libjpeg-turbo/libjpeg-turbo/blob/2dfe6c0fe9e18671105e94f7cbf044d4a1d157e6/jdmarker.c#L892-L935
// Precondition: d.tmp[:2] holds the next two bytes of JPEG-encoded input
// (input in the d.readFull sense).
function (mutable d: &Decoder).find_rst(expected_rst: uint8) -> Error {
    loop {
        let mutable i = 0
        if d.tmp[0] == 0xff {
            if d.tmp[1] == expected_rst {
                return nil
            } else if d.tmp[1] == 0xff {
                i = 1
            } else if d.tmp[1] != 0x00 {
                return "bad RST marker" as FormatError
            }
        } else if d.tmp[1] == 0xff {
            d.tmp[0] = 0xff
            i = 1
        }
        {
            let err = d.read_full(d.tmp[i..<2])
            if err != nil {
                return err
            }
        }
    }
}
