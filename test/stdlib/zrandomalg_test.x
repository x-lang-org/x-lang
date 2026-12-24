import testing
import random
import bytes
import zrandomalg

function main() {
    let src = zrandomalg.io_source_init(42)
    let iface = zrandomalg.io_source_interface(src)
    let buf = bytes.new(capacity: 4)
    bytes.append_byte_times(buf, 0, 4)
    let out = zrandomalg.io_source_fill(iface, buf)
    testing.equal(bytes.length(out), 4)
    let mutable mut_r = random.from_seed(0)
    let a = zrandomalg.exp_zero_case(mut_r, 0.5)
    testing.is_true(a > 0.0)
    let mutable mut_r2 = random.from_seed(1)
    let b = zrandomalg.norm_zero_case(mut_r2, 0.5)
    testing.is_true(b > 0.0)
    let mutable src2 = zrandomalg.io_source_init(42)
    let fill_buf1 = bytes.new(capacity: 4)
    bytes.append_byte_times(fill_buf1, 0, 4)
    let fill_out1 = zrandomalg.io_source_fill(src2, fill_buf1)
    testing.is_true(src2.seed != 42)
    let mid_seed = src2.seed
    let fill_buf2 = bytes.new(capacity: 4)
    bytes.append_byte_times(fill_buf2, 0, 4)
    let fill_out2 = zrandomalg.io_source_fill(src2, fill_buf2)
    testing.is_true(src2.seed != mid_seed)
    testing.is_false(bytes.equal(fill_out1, fill_out2))
    let mutable src3 = zrandomalg.io_source_init(42)
    let fill_buf3 = bytes.new(capacity: 4)
    bytes.append_byte_times(fill_buf3, 0, 4)
    let fill_out3 = zrandomalg.io_source_fill(src3, fill_buf3)
    testing.is_true(bytes.equal(fill_out1, fill_out3))
    let mutable src_empty = zrandomalg.io_source_init(7)
    let empty_buf = bytes.new()
    let empty_out = zrandomalg.io_source_fill(src_empty, empty_buf)
    testing.equal(bytes.length(empty_out), 0)
    testing.equal(src_empty.seed, 7)
    print("zrandomalg ok")
}
