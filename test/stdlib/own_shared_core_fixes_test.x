// Regression tests for shared-core fixes: math Bessel/inverse-erf/Euclidean
// helpers, bits overflow-safe helpers, complex division/atan/projection,
// Unicode print/graphic classification, ASN.1 two's-complement integers,
// fmtx debug escaping and sign-aware zero padding, gzip header parsing,
// zip modification-time setters, ptrx standalone import, panicx hook
// semantics and tar reader current-entry tracking.

import asn1
import bits
import bytes
import complex
import errors
import fmtx
import gzip
import hex
import math
import panicx
import ptrx
import strings
import tar
import testing
import unicode
import zip

function expect_ok_text(decoded: Result<Bytes, Error>) -> string {
    when decoded is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { return text }
                Result.error(problem: e) => { return "<bad utf8>" }
            }
        }
        Result.error(problem: e) => { return "<error>" }
    }
    return "<error>"
}

function test_math_bessel() {
    // Reference values from Go math.J0/Y0/Y1/J1/Jn/Yn.
    testing.close_enough(math.bessel_j0(1.0), 0.7651976865579666, 1.0e-6)
    testing.close_enough(math.bessel_j0(0.0), 1.0, 1.0e-12)
    testing.close_enough(math.bessel_j0(8.5), 0.041939251842934504, 1.0e-6)
    testing.close_enough(math.bessel_j0(-2.5), -0.048383776468198025, 1.0e-6)
    testing.close_enough(math.bessel_y0(1.0), 0.08825696421567697, 1.0e-6)
    testing.close_enough(math.bessel_y1(1.0), -0.7812128213002887, 1.0e-6)
    testing.close_enough(math.bessel_y0(8.5), 0.27020510536578746, 1.0e-6)
    testing.close_enough(math.bessel_y1(8.5), -0.026168679398537474, 1.0e-6)
    testing.close_enough(math.bessel_j1(1.0), 0.4400505857449335, 1.0e-9)
    testing.is_true(math.is_nan(math.bessel_y0(0.0)))
    testing.is_true(math.is_nan(math.bessel_y1(-1.0)))
    // Negative integer order: J_{-n}(x) = (-1)^n J_n(x).
    testing.close_enough(math.bessel_jn(-1, 1.0), -0.4400505857449335, 1.0e-9)
    testing.close_enough(math.bessel_yn(-1, 1.0), 0.7812128213002887, 1.0e-6)
    testing.close_enough(math.bessel_jn(2, 1.0), 0.11490348493190049, 1.0e-6)
    testing.close_enough(math.bessel_yn(2, 1.0), -1.6506826068162543, 1.0e-6)
}

function test_math_erfinv() {
    testing.close_enough(math.erf(math.erfinv(0.5)), 0.5, 1.0e-12)
    testing.close_enough(math.erf(math.erfinv(0.3)), 0.3, 1.0e-12)
    testing.close_enough(math.erf(math.erfinv(0.95)), 0.95, 1.0e-12)
    testing.close_enough(math.erf(math.erfinv(-0.75)), -0.75, 1.0e-12)
    testing.is_true(math.is_infinite(math.erfinv(1.0)))
    testing.is_true(math.is_infinite(math.erfinv(-1.0)))
    testing.equal(math.erfinv(0.0), 0.0)
}

function test_math_euclid_midpoint() {
    testing.equal(math.div_euclid(-1.0, 3.0), -1.0)
    testing.equal(math.rem_euclid(-1.0, 3.0), 2.0)
    testing.equal(math.div_euclid(1.0, -3.0), 0.0)
    testing.equal(math.rem_euclid(1.0, -3.0), 1.0)
    testing.equal(math.div_euclid(-1.0, -3.0), 1.0)
    testing.equal(math.rem_euclid(-1.0, -3.0), 2.0)
    testing.equal(math.div_euclid(7.0, 3.0), 2.0)
    // Extreme midpoint does not overflow to infinity.
    testing.equal(math.midpoint(1.5e308, 1.5e308), 1.5e308)
    let big = limits_max_float()
    testing.close_enough(math.midpoint(big, big), big, 0.0)
    testing.is_true(math.is_infinite(math.midpoint(math.inf(1), math.inf(1))))
    // Unsigned bit-pattern difference at the integer boundaries.
    testing.equal(math.abs_diff(-9223372036854775807 - 1, 9223372036854775807), -1)
    testing.equal(math.abs_diff(5, 2), 3)
    testing.equal(math.abs_diff(2, 5), 3)
    testing.equal(math.abs_diff(-3, 2), 5)
}

function limits_max_float() -> float {
    return 1.7976931348623157e308
}

function test_bits_helpers() {
    testing.equal(bits.div_ceil(7, 3), 3)
    testing.equal(bits.div_ceil(-7, 3), -2)
    testing.equal(bits.div_ceil(7, -3), -2)
    testing.equal(bits.div_ceil(-7, -3), 3)
    testing.equal(bits.div_ceil(-6, 3), -2)
    testing.equal(bits.next_multiple_of(7, 3), 9)
    testing.equal(bits.next_multiple_of(-7, 3), -6)
    testing.equal(bits.next_multiple_of(6, 3), 6)
    testing.equal(bits.next_multiple_of(-6, 3), -6)
    testing.equal(bits.midpoint(-9223372036854775807 - 1, 9223372036854775807), -1)
    testing.equal(bits.midpoint(-7, 3), -2)
    testing.equal(bits.midpoint(3, 7), 5)
    testing.equal(bits.abs_diff(-9223372036854775807 - 1, 9223372036854775807), -1)
    testing.equal(bits.abs_diff(1, 4), 3)
}

function test_complex_fixes() {
    let quotient = complex.div(complex.new(1.0, 2.0), complex.new(3.0, -4.0))
    testing.close_enough(quotient.real, -0.2, 1.0e-12)
    testing.close_enough(quotient.imaginary, 0.4, 1.0e-12)
    let scaled = complex.div(complex.new(1.0e300, 1.0e300), complex.new(1.0e300, 1.0e300))
    testing.close_enough(scaled.real, 1.0, 1.0e-12)
    testing.close_enough(scaled.imaginary, 0.0, 1.0e-12)
    let atan_one = complex.atan(complex.new(1.0, 0.0))
    testing.close_enough(atan_one.real, 0.7853981633974483, 1.0e-12)
    testing.close_enough(atan_one.imaginary, 0.0, 1.0e-12)
    let atan_pair = complex.atan(complex.new(1.0, 1.0))
    testing.close_enough(atan_pair.real, 1.0172219678978514, 1.0e-12)
    testing.close_enough(atan_pair.imaginary, 0.40235947810852507, 1.0e-12)
    let projected = complex.proj(complex.new(math.inf(1), 2.0))
    testing.is_true(math.is_infinite(projected.real))
    testing.equal(projected.imaginary, 0.0)
}

function test_unicode_print_graphic() {
    testing.is_true(unicode.is_printable(' '))
    testing.is_true(unicode.is_printable('A'))
    testing.is_false(unicode.is_printable(0 as character))
    testing.is_false(unicode.is_printable(127 as character))
    testing.is_true(unicode.is_graphic('A'))
    testing.is_false(unicode.is_graphic(' '))
    testing.is_false(unicode.is_graphic(9 as character))
    testing.is_true(unicode.is_ascii_graphic('!'))
}

function test_asn1_integers() {
    let values = [0, 1, -1, 127, 128, -128, -129, 200, 255, 256, -300, 9223372036854775807, -9223372036854775807 - 1]
    let expected_lengths = [1, 1, 1, 1, 2, 1, 2, 2, 2, 2, 2, 8, 8]
    let mutable i = 0
    while i < values.length() {
        let value = values[i]
        let encoded = asn1.marshal_integer(value)
        let decoded = asn1.parse_tlv(encoded, 0)
        when decoded is {
            Result.ok(value: d) => {
                testing.equal(bytes.length(d.value.bytes), expected_lengths[i])
                when asn1.parse_integer(d.value) is {
                    Result.ok(value: back) => { testing.equal(back, value) }
                    Result.error(problem: e) => { testing.fail("parse_integer failed: " + e.message) }
                }
            }
            Result.error(problem: e) => { testing.fail("parse_tlv failed: " + e.message) }
        }
        i += 1
    }
    // Redundant leading sign bytes and too-large values.
    let padded = Asn1RawValue(class_value: 0, tag: 2, is_compound: false, bytes: bytes.from_string("\x00\x00\x01"), full_bytes: bytes.new())
    when asn1.parse_integer(padded) is {
        Result.ok(value: n) => { testing.equal(n, 1) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let too_big = Asn1RawValue(class_value: 0, tag: 2, is_compound: false, bytes: bytes.from_string("\x01\x00\x00\x00\x00\x00\x00\x00\x00"), full_bytes: bytes.new())
    testing.is_true(errors.is_kind(asn1.parse_integer(too_big), ErrorKind.invalid_data))
}

function test_fmtx_fixes() {
    testing.equal(fmtx.debug_text("a\"b"), "\"a\\\"b\"")
    testing.equal(fmtx.debug_text("line\nbreak"), "\"line\\nbreak\"")
    let options = fmtx.options_align(
        fmtx.options_fill(
            fmtx.options_sign_aware_zero_pad(
                fmtx.options_sign(fmtx.options_width(fmtx.options_new(), 8), true, false),
                true),
            '0'),
        Alignment.right)
    let formatter = fmtx.formatter_with_options(options)
    fmtx.pad_integral(formatter, false, "", "42")
    testing.equal(fmtx.formatter_contents(formatter), "+0000042")
}

function test_gzip_header() {
    let decoded = hex.decode("1f8b08180000000000ff68656c6c6f2e747874006772656574696e6700000700f8ff7061796c6f61640300156a2c4207000000")
    when decoded is {
        Result.ok(value: raw) => {
            let reader = gzip.new_reader(raw)
            testing.equal(reader.header.name, "hello.txt")
            testing.equal(reader.header.comment, "greeting")
            testing.equal(reader.header.os, 255)
            testing.is_true(gzip.reader_multistream(reader))
            when gzip.reader_read(reader) is {
                Result.ok(value: data) => { testing.equal(expect_ok_text(Result.ok(value: data)), "payload") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let bad = gzip.new_reader(bytes.from_string("not gzip data"))
            testing.is_true(errors.is_error(gzip.reader_read(bad)))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function test_zip_mod_time() {
    let mutable header = ZipFileHeader(
        creator_version: 20, reader_version: 20, flags: 0, method: 0,
        modified_time: 0, modified_date: 0, crc32: 0,
        compressed_size: 0, compressed_size64: 0,
        uncompressed_size: 0, uncompressed_size64: 0,
        name: "a.txt", extra: bytes.new(), comment: "",
        non_utf8: false, external_attrs: 0, modified_text: "")
    zip.file_header_set_mod_time(header, "2024-05-06 07:08:10")
    testing.equal(zip.file_header_mod_time(header), "2024-05-06 07:08:10")
    testing.is_true(header.modified_time != 0 or header.modified_date != 0)
}

function test_ptrx_panicx_tar() {
    let null_pointer = ptrx.null()
    testing.is_true(ptrx.is_null(null_pointer))
    let registry = panicx.registry_new()
    panicx.set_hook(registry, function(message: string) { })
    testing.equal(registry.hooks.length(), 1)
    panicx.set_hook(registry, function(message: string) { })
    testing.equal(registry.hooks.length(), 1)
    testing.equal(panicx.take_hook(registry), 1)
    testing.equal(registry.hooks.length(), 0)
    // tar reader tracks the current entry for subsequent tar_reader_read.
    let payload = bytes.from_string("current entry data")
    let header = tar.file_info_header("cur.txt", bytes.length(payload))
    let mutable writer = tar.new_writer()
    let _wh = tar.writer_write_header(writer, header)
    let _ww = tar.writer_write(writer, payload)
    when tar.writer_close(writer) is {
        Result.ok(value: archive) => {
            let mutable reader = tar.new_reader(archive)
            let first = tar.reader_next(reader)
            when first is {
                Result.ok(value: entry) => {
                    when tar.reader_read(reader) is {
                        Result.ok(value: data) => { testing.equal(bytes.length(data), bytes.length(payload)) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function main() {
    test_math_bessel()
    test_math_erfinv()
    test_math_euclid_midpoint()
    test_bits_helpers()
    test_complex_fixes()
    test_unicode_print_graphic()
    test_asn1_integers()
    test_fmtx_fixes()
    test_gzip_header()
    test_zip_mod_time()
    test_ptrx_panicx_tar()
    write_string("own_shared_core_fixes_test ok\n")
}
