// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/ctoa.go
module strconv

// format_complex converts the complex number c to a string of the
// form (a+bi) where a and b are the real and imaginary parts,
// formatted according to the format fmt and precision prec.
// The format fmt and precision prec have the same meaning as in `format_float`.
// It rounds the result assuming that the original was obtained from a complex
// value of bitSize bits, which must be 64 for complex64 and 128 for complex128.
export function format_complex(c: complex64, fmt: byte, prec: integer, bit_size: integer) -> string {
    let buf: [byte; 64] = ([byte; 64])::zero()
    return append_complex(buf[..<0], c, fmt, prec, bit_size) as string
}

// append_complex appends the result of FormatComplex to dst.
// It is here for the runtime.
// There is no public strconv.AppendComplex.
export function append_complex(mutable dst: [byte], c: complex64, fmt: byte, prec: integer, mutable bit_size: integer) -> [byte] {
    if bit_size != 64 and bit_size != 128 {
        panic("invalid bitSize")
    }
    bit_size >>= 1
    dst = dst.appending('(')
    dst = append_float(dst, c.real(), fmt, prec, bit_size)
    let i = dst.length()
    dst = append_float(dst, c.imag(), fmt, prec, bit_size)
    if dst[i] != '+' and dst[i] != '-' {
        dst = dst.appending(0)
        dst[i + 1..].copy_from(dst[i..])
        dst[i] = '+'
    }
    dst = dst.extend("i)")
    return dst
}
