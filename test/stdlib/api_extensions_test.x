import bits
import bytes
import complex
import errors
import fenv
import filesystem
import iterators
import limits
import math
import sync
import testing

function bytes_text(data: Bytes) -> string {
    when bytes.to_string(data) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => {
            testing.fail("bytes.to_string failed: " + e.message)
            return ""
        }
    }
}

function ext_double(value: integer) -> integer {
    return value * 2
}

function ext_is_even(value: integer) -> boolean {
    return value % 2 == 0
}

function ext_add(accumulator: integer, value: integer) -> integer {
    return accumulator + value
}

function main() {
    // bits: integer bit queries, byte rotation/swapping and 32-bit helpers.
    testing.equal(bits.leading_zeros(0), 64)
    testing.equal(bits.leading_zeros(1), 63)
    testing.equal(bits.leading_zeros(255), 56)
    testing.equal(bits.leading_zeros(-1), 0)
    testing.equal(bits.trailing_zeros(0), 64)
    testing.equal(bits.trailing_zeros(1), 0)
    testing.equal(bits.trailing_zeros(8), 3)
    testing.equal(bits.count_ones(0), 0)
    testing.equal(bits.count_ones(7), 3)
    testing.equal(bits.count_ones(-1), 64)
    testing.equal(bits.bit_width(0), 0)
    testing.equal(bits.bit_width(255), 8)
    testing.equal(bits.bit_width(256), 9)
    testing.equal(bits.rotate_left_u8(129, 1), 3)
    testing.equal(bits.rotate_left_u8(129, 0), 129)
    testing.equal(bits.rotate_left_u8(129, 9), 3)
    testing.equal(bits.rotate_left_u8(1, 7), 128)
    testing.equal(bits.reverse_bytes_u16(4660), 13330)
    testing.equal(bits.reverse_bytes_u16(255), 65280)
    testing.equal(bits.reverse_bytes_u16(0), 0)
    let (sum32, carry32) = bits.add32(10, 20)
    testing.equal(sum32, 30)
    testing.equal(carry32, 0)
    let (wrapped32, overflow32) = bits.add32(4294967295, 1)
    testing.equal(wrapped32, 0)
    testing.equal(overflow32, 1)
    let (quotient, remainder) = bits.div(100, 7)
    testing.equal(quotient, 14)
    testing.equal(remainder, 2)

    // math: extended libm wrappers, integer helpers and floating-point ordering.
    testing.close_enough(math.acosh(2.0), 1.3169578969248166, 1.0e-12)
    testing.close_enough(math.cbrt(27.0), 3.0, 1.0e-12)
    testing.close_enough(math.cbrt(-8.0), -2.0, 1.0e-12)
    testing.close_enough(math.erf(1.0), 0.8427007929497149, 1.0e-12)
    testing.close_enough(math.erf(0.0), 0.0, 1.0e-12)
    testing.close_enough(math.erf(math.erfinv(0.9)), 0.9, 1.0e-12)
    testing.close_enough(math.erfinv(0.0), 0.0, 1.0e-12)
    testing.is_true(math.is_infinite(math.erfinv(1.0)))
    testing.is_true(math.is_infinite(math.erfinv(-1.0)))
    // gamma is exposed as math.tgamma/math.lgamma.
    testing.close_enough(math.tgamma(5.0), 24.0, 1.0e-9)
    testing.close_enough(math.tgamma(0.5), 1.7724538509055159, 1.0e-12)
    testing.close_enough(math.fma(2.0, 3.0, 4.0), 10.0, 1.0e-12)
    testing.close_enough(math.fma(1.5, 2.0, 3.25), 6.25, 1.0e-12)
    testing.close_enough(math.sinpi(0.0), 0.0, 1.0e-12)
    testing.close_enough(math.sinpi(0.5), 1.0, 1.0e-12)
    testing.close_enough(math.sinpi(-0.5), -1.0, 1.0e-12)
    testing.close_enough(math.sinpi(1.5), -1.0, 1.0e-12)
    testing.is_true(math.next_up(1.0) > 1.0)
    testing.is_true(math.next_up(-1.0) > -1.0)
    testing.is_true(math.next_up(0.0) > 0.0)
    testing.is_true(math.next_up(math.next_up(1.0)) > math.next_up(1.0))
    testing.equal(math.total_order(1.0, 2.0), -1)
    testing.equal(math.total_order(2.0, 1.0), 1)
    testing.equal(math.total_order(1.5, 1.5), 0)
    testing.equal(math.total_order(-0.0, 0.0), -1)
    testing.equal(math.total_order(0.0, -0.0), 1)
    testing.equal(math.total_order(math.nan(), 1.0), 1)
    testing.equal(math.total_order(1.0, math.nan()), -1)
    testing.equal(math.isqrt(0), 0)
    testing.equal(math.isqrt(1), 1)
    testing.equal(math.isqrt(2), 1)
    testing.equal(math.isqrt(15), 3)
    testing.equal(math.isqrt(16), 4)
    testing.equal(math.isqrt(81), 9)
    testing.equal(math.isqrt(9223372036854775807), 3037000499)
    testing.equal(math.ilog2(1), 0)
    testing.equal(math.ilog2(2), 1)
    testing.equal(math.ilog2(3), 1)
    testing.equal(math.ilog2(15), 3)
    testing.equal(math.ilog2(16), 4)
    testing.equal(math.ilog2(1024), 10)
    when math.checked_div(10, 2) is {
        Option.some(value: divided) => { testing.equal(divided, 5) }
        Option.none => { testing.fail("math.checked_div(10, 2) should succeed") }
    }
    when math.checked_div(-7, 2) is {
        Option.some(value: negative_divided) => { testing.equal(negative_divided, -3) }
        Option.none => { testing.fail("math.checked_div(-7, 2) should succeed") }
    }
    testing.is_none(math.checked_div(1, 0))
    testing.is_none(math.checked_div(limits.INTEGER_MIN, -1))
    testing.equal(math.pow_integer(2, 10), 1024)
    testing.equal(math.pow_integer(3, 0), 1)
    testing.equal(math.pow_integer(5, 3), 125)
    testing.equal(math.pow_integer(-2, 3), -8)
    testing.is_true(math.is_finite(math.bessel_j0(0.0)))
    testing.is_true(math.is_finite(math.bessel_j0(1.0)))
    testing.is_true(math.is_finite(math.bessel_j0(12.5)))
    testing.close_enough(math.bessel_j0(-2.5), math.bessel_j0(2.5), 1.0e-12)

    // complex: construction, polar data, arithmetic, square root and conjugate.
    let z = complex.new(3.0, 4.0)
    testing.close_enough(z.real, 3.0, 1.0e-12)
    testing.close_enough(z.imaginary, 4.0, 1.0e-12)
    testing.close_enough(complex.abs(z), 5.0, 1.0e-12)
    testing.close_enough(complex.arg(z), 0.9272952180016122, 1.0e-12)
    testing.close_enough(complex.arg(complex.new(1.0, 0.0)), 0.0, 1.0e-12)
    testing.close_enough(complex.arg(complex.new(0.0, 1.0)), 1.5707963267948966, 1.0e-12)
    let sum = complex.add(complex.new(1.0, 2.0), complex.new(3.0, -1.0))
    testing.close_enough(sum.real, 4.0, 1.0e-12)
    testing.close_enough(sum.imaginary, 1.0, 1.0e-12)
    let product = complex.mul(complex.new(1.0, 2.0), complex.new(3.0, -1.0))
    testing.close_enough(product.real, 5.0, 1.0e-12)
    testing.close_enough(product.imaginary, 5.0, 1.0e-12)
    let root = complex.sqrt(complex.new(3.0, 4.0))
    testing.close_enough(root.real, 2.0, 1.0e-12)
    testing.close_enough(root.imaginary, 1.0, 1.0e-12)
    let negative_root = complex.sqrt(complex.new(-1.0, 0.0))
    testing.close_enough(negative_root.real, 0.0, 1.0e-12)
    testing.close_enough(negative_root.imaginary, 1.0, 1.0e-12)
    let zero_root = complex.sqrt(complex.new(0.0, 0.0))
    testing.close_enough(zero_root.real, 0.0, 1.0e-12)
    testing.close_enough(zero_root.imaginary, 0.0, 1.0e-12)
    let conjugated = complex.conjugate(z)
    testing.close_enough(conjugated.real, 3.0, 1.0e-12)
    testing.close_enough(conjugated.imaginary, -4.0, 1.0e-12)

    // fenv: assert calls succeed and return plausible values without assuming
    // exact platform fegetround values.
    let initial_round = fenv.get_round()
    testing.is_true(initial_round >= 0)
    testing.is_true(errors.is_ok(fenv.set_round(fenv.TONEAREST)))
    let restored_round = fenv.get_round()
    testing.is_true(restored_round >= 0)
    testing.is_true(errors.is_ok(fenv.clear_except(fenv.ALL_EXCEPT)))
    testing.is_true(fenv.test_except(fenv.ALL_EXCEPT) >= 0)
    testing.is_true(errors.is_ok(fenv.clear_except()))
    testing.is_true(fenv.test_except() >= 0)
    testing.is_true(errors.is_ok(fenv.set_round(fenv.TONEAREST)))

    // iterators: callback-based adapters and reducers.
    let mapped = iterators.map(iterators.from_list([1, 2, 3, 4, 5]), ext_double)
    let mapped_items = iterators.collect_list(mapped)
    testing.equal(mapped_items.length(), 5)
    testing.equal(mapped_items[0], 2)
    testing.equal(mapped_items[2], 6)
    testing.equal(mapped_items[4], 10)
    let filtered = iterators.filter(iterators.from_list([1, 2, 3, 4, 5]), ext_is_even)
    let filtered_items = iterators.collect_list(filtered)
    testing.equal(filtered_items.length(), 2)
    testing.equal(filtered_items[0], 2)
    testing.equal(filtered_items[1], 4)
    let folded = iterators.fold(iterators.from_list([1, 2, 3, 4, 5]), 0, ext_add)
    testing.equal(folded, 15)
    testing.is_true(iterators.any(iterators.from_list([1, 3, 4]), ext_is_even))
    testing.is_false(iterators.any(iterators.from_list([1, 3, 5]), ext_is_even))
    testing.is_true(iterators.all(iterators.from_list([2, 4, 6]), ext_is_even))
    testing.is_false(iterators.all(iterators.from_list([2, 4, 5]), ext_is_even))
    when iterators.find(iterators.from_list([1, 2, 3, 4]), ext_is_even) is {
        Option.some(value: found_value) => { testing.equal(found_value, 2) }
        Option.none => { testing.fail("iterators.find should locate an even value") }
    }
    testing.is_none(iterators.find(iterators.from_list([1, 3, 5]), ext_is_even))

    // sync: bitwise atomic helpers and weak compare-exchange.
    let atom = sync.atomic_integer(12)
    when sync.atomic_integer_or(atom, 3) is {
        Result.ok(value: previous) => { testing.equal(previous, 12) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_load(atom) is {
        Result.ok(value: current) => { testing.equal(current, 15) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_and(atom, 14) is {
        Result.ok(value: previous) => { testing.equal(previous, 15) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_load(atom) is {
        Result.ok(value: current) => { testing.equal(current, 14) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_xor(atom, 3) is {
        Result.ok(value: previous) => { testing.equal(previous, 14) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_load(atom) is {
        Result.ok(value: current) => { testing.equal(current, 13) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_compare_exchange_weak(atom, 13, 99) is {
        Result.ok(value: exchange) => {
            testing.is_true(exchange.swapped)
            testing.equal(exchange.actual, 99)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_compare_exchange_weak(atom, 13, 42) is {
        Result.ok(value: exchange) => {
            testing.is_false(exchange.swapped)
            testing.equal(exchange.actual, 99)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_ok(sync.atomic_integer_destroy(atom)))

    // bytes: filling, bulk appends, prefix/suffix/contains checks and truncation.
    let filled = bytes.from_string("abcdef")
    bytes.fill(filled, 65)
    testing.equal(bytes.length(filled), 6)
    testing.equal(bytes_text(filled), "AAAAAA")
    let appended = bytes.new()
    bytes.append_ints(appended, [72, 105, 33])
    testing.equal(bytes.length(appended), 3)
    testing.equal(bytes_text(appended), "Hi!")
    let sample = bytes.from_string("hello world")
    testing.is_true(bytes.starts_with(sample, bytes.from_string("hello")))
    testing.is_false(bytes.starts_with(sample, bytes.from_string("world")))
    testing.is_true(bytes.starts_with(sample, bytes.new()))
    testing.is_false(bytes.starts_with(bytes.from_string("he"), sample))
    testing.is_true(bytes.ends_with(sample, bytes.from_string("world")))
    testing.is_false(bytes.ends_with(sample, bytes.from_string("hello")))
    testing.is_true(bytes.ends_with(sample, bytes.new()))
    testing.is_false(bytes.ends_with(bytes.from_string("world"), sample))
    testing.is_true(bytes.contains(sample, bytes.from_string("lo wo")))
    testing.is_false(bytes.contains(sample, bytes.from_string("xyz")))
    testing.is_true(bytes.contains(sample, bytes.new()))
    let shortened = bytes.from_string("abcdef")
    bytes.truncate(shortened, 3)
    testing.equal(bytes.length(shortened), 3)
    testing.equal(bytes_text(shortened), "abc")
    bytes.truncate(shortened, 10)
    testing.equal(bytes.length(shortened), 3)
    testing.equal(bytes_text(shortened), "abc")
    let emptied = bytes.from_string("abc")
    bytes.truncate(emptied, 0)
    testing.is_true(bytes.is_empty(emptied))

    // filesystem: temporary file handle operations, leaving no file behind.
    when filesystem.temporary_file() is {
        Result.ok(value: temp_path) => {
            testing.is_true(filesystem.exists(temp_path))
            when filesystem.open(temp_path, read: true, write: true) is {
                Result.ok(value: file) => {
                    when filesystem.file_write(file, bytes.from_string("abcdef")) is {
                        Result.ok(value: written) => { testing.equal(written, 6) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when filesystem.file_seek(file, 2, 0) is {
                        Result.ok(value: position) => { testing.equal(position, 2) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when filesystem.file_tell(file) is {
                        Result.ok(value: position) => { testing.equal(position, 2) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    testing.is_false(filesystem.file_eof(file))
                    when filesystem.file_read(file, 2) is {
                        Result.ok(value: chunk) => { testing.equal(bytes_text(chunk), "cd") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when filesystem.file_tell(file) is {
                        Result.ok(value: position) => { testing.equal(position, 4) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    testing.is_false(filesystem.file_eof(file))
                    when filesystem.file_ungetc(file, 88) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when filesystem.file_read(file, 1) is {
                        Result.ok(value: chunk) => { testing.equal(bytes_text(chunk), "X") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when filesystem.file_read(file, 10) is {
                        Result.ok(value: chunk) => { testing.equal(bytes_text(chunk), "ef") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    testing.is_true(filesystem.file_eof(file))
                    when filesystem.file_clear_error(file) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    testing.is_false(filesystem.file_eof(file))
                    when filesystem.file_close(file) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    testing.is_true(filesystem.file_is_closed(file))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when filesystem.remove_file(temp_path) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.is_false(filesystem.exists(temp_path))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    print("api extensions ok")
}
