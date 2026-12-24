import testing
import bytes
import hash
import zlzma2alg

function main() {
    let cb0 = zlzma2alg.accum_init(100)
    let cb1 = zlzma2alg.accum_append_byte(cb0, 1)
    let mutable mut_cb = zlzma2alg.accum_init(100)
    when cb1 is {
        Result.ok(value: c) => { mut_cb = c }
        Result.error(problem: e) => { testing.fail("append byte failed") }
    }
    when zlzma2alg.accum_append_literal(mut_cb, 2) is {
        Result.ok(value: c) => { mut_cb = c }
        Result.error(problem: e) => { testing.fail("append literal failed") }
    }
    when zlzma2alg.accum_append_lz(mut_cb, 3, 2) is {
        Result.ok(value: c) => { mut_cb = c }
        Result.error(problem: e) => { testing.fail("append lz failed") }
    }
    let (cb2, out) = zlzma2alg.accum_finish(mut_cb)
    testing.equal(bytes.length(out), 5)
    when bytes.get(out, 4) is {
        Option.some(value: b) => { testing.equal(b, 1) }
        Option.none => { testing.fail("missing last byte") }
    }
    let d = bytes.new()
    bytes.append(d, 1)
    bytes.append(d, 0)
    bytes.append(d, 2)
    bytes.append(d, 97)
    bytes.append(d, 98)
    bytes.append(d, 99)
    bytes.append(d, 0)
    let dec = zlzma2alg.decode_init()
    let res = zlzma2alg.decode_decompress(dec, d, 0)
    when res is {
        Result.ok(value: triple) => {
            let (nd, decoded, consumed) = triple
            testing.equal(consumed, 7)
            testing.equal(bytes.length(decoded), 3)
            when bytes.get(decoded, 1) is {
                Option.some(value: b) => { testing.equal(b, 98) }
                Option.none => { testing.fail("missing decoded byte") }
            }
        }
        Result.error(problem: e) => { testing.fail("lzma2 decompress failed") }
    }
    let res_limit = zlzma2alg.decode_decompress(dec, d, 0, 2)
    when res_limit is {
        Result.ok(value: triple) => { let ignored = triple; testing.fail("expected max_output failure") }
        Result.error(problem: e) => { testing.equal(e.message, "LZMA2 accumulation memory limit exceeded") }
    }
    let d2 = bytes.new()
    bytes.append(d2, 1)
    bytes.append(d2, 0)
    bytes.append(d2, 1)
    bytes.append(d2, 97)
    bytes.append(d2, 98)
    bytes.append(d2, 1)
    bytes.append(d2, 0)
    bytes.append(d2, 1)
    bytes.append(d2, 99)
    bytes.append(d2, 100)
    bytes.append(d2, 0)
    let res_limit2 = zlzma2alg.decode_decompress(dec, d2, 0, 3)
    when res_limit2 is {
        Result.ok(value: triple) => { let ignored = triple; testing.fail("expected cross-chunk max_output failure") }
        Result.error(problem: e) => { testing.equal(e.message, "LZMA2 accumulation memory limit exceeded") }
    }
    let res_limit_ok = zlzma2alg.decode_decompress(dec, d2, 0, 4)
    when res_limit_ok is {
        Result.ok(value: triple) => {
            let (nd, decoded, consumed) = triple
            testing.equal(bytes.length(decoded), 4)
            testing.equal(consumed, 11)
        }
        Result.error(problem: e) => { testing.fail("max_output boundary failed: " + e.message) }
    }
    let ac_empty = zlzma2alg.accum_init(10)
    when zlzma2alg.accum_last_n(ac_empty, 0) is {
        Result.ok(value: v) => { let ignored = v; testing.fail("expected zero last_n error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzma2alg.accum_last_n(ac_empty, -1) is {
        Result.ok(value: v) => { let ignored = v; testing.fail("expected negative last_n error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzma2alg.accum_append_lz(ac_empty, -1, 1) is {
        Result.ok(value: c) => { let ignored = c; testing.fail("expected negative accum len error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzma2alg.accum_append_lz(ac_empty, 1, 0) is {
        Result.ok(value: c) => { let ignored = c; testing.fail("expected zero accum dist error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzma2alg.accum_append_lz(ac_empty, 1, 1) is {
        Result.ok(value: c) => { let ignored = c; testing.fail("expected empty accum dist error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    let mutable ac1 = zlzma2alg.accum_init(1)
    when zlzma2alg.accum_append_byte(ac1, 7) is {
        Result.ok(value: c) => { ac1 = c }
        Result.error(problem: e) => { testing.fail("accum byte failed: " + e.message) }
    }
    when zlzma2alg.accum_append_lz(ac1, 1, 1) is {
        Result.ok(value: c) => { let ignored = c; testing.fail("expected memlimit reached error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    let mutable ac2 = zlzma2alg.accum_init(2)
    when zlzma2alg.accum_append_byte(ac2, 7) is {
        Result.ok(value: c) => { ac2 = c }
        Result.error(problem: e) => { testing.fail("accum byte 2 failed: " + e.message) }
    }
    when zlzma2alg.accum_append_lz(ac2, 2, 1) is {
        Result.ok(value: c) => { let ignored = c; testing.fail("expected memlimit overflow error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    let badd = bytes.new()
    bytes.append(badd, 128)
    bytes.append(badd, 0)
    bytes.append(badd, 0)
    bytes.append(badd, 0)
    bytes.append(badd, 0)
    when zlzma2alg.decode_decompress(dec, badd, 0) is {
        Result.ok(value: triple) => { let ignored = triple; testing.fail("expected truncated chunk error") }
        Result.error(problem: e) => { testing.equal(e.message, "LZMA2 compressed chunk data truncated") }
    }
    let hdr = bytes.new()
    bytes.append(hdr, 253)
    bytes.append(hdr, 55)
    bytes.append(hdr, 122)
    bytes.append(hdr, 88)
    bytes.append(hdr, 90)
    bytes.append(hdr, 0)
    bytes.append(hdr, 0)
    bytes.append(hdr, 1)
    let flags = bytes.slice(hdr, 6, 8)
    let crc = hash.crc32(flags)
    bytes.append(hdr, crc & 255)
    bytes.append(hdr, (crc >> 8) & 255)
    bytes.append(hdr, (crc >> 16) & 255)
    bytes.append(hdr, (crc >> 24) & 255)
    let buf = bytes.new()
    let xr = zlzma2alg.xz_init(hdr, buf)
    when xr is {
        Result.ok(value: xz) => {
            testing.equal(xz.check_type, 1)
            let (tb, xz2) = zlzma2alg.xz_take_buffer(xz)
            testing.equal(bytes.length(xz2.buffer), 0)
        }
        Result.error(problem: e) => { testing.fail("xz init failed: " + e.message) }
    }
    let bad_hdr = bytes.new()
    bytes.append(bad_hdr, 253)
    bytes.append(bad_hdr, 55)
    bytes.append(bad_hdr, 122)
    bytes.append(bad_hdr, 88)
    bytes.append(bad_hdr, 90)
    bytes.append(bad_hdr, 0)
    bytes.append(bad_hdr, 0)
    bytes.append(bad_hdr, 2)
    let bad_flags = bytes.slice(bad_hdr, 6, 8)
    let bad_crc = hash.crc32(bad_flags)
    bytes.append(bad_hdr, bad_crc & 255)
    bytes.append(bad_hdr, (bad_crc >> 8) & 255)
    bytes.append(bad_hdr, (bad_crc >> 16) & 255)
    bytes.append(bad_hdr, (bad_crc >> 24) & 255)
    let bad_buf = bytes.new()
    let bxr = zlzma2alg.xz_init(bad_hdr, bad_buf)
    when bxr is {
        Result.ok(value: xz) => { let ignored = xz; testing.fail("expected unsupported check error") }
        Result.error(problem: e) => { testing.equal(e.message, "UnsupportedCheck") }
    }
    let bxdata = bytes.new()
    bytes.append(bxdata, 253)
    bytes.append(bxdata, 55)
    bytes.append(bxdata, 122)
    bytes.append(bxdata, 88)
    bytes.append(bxdata, 90)
    bytes.append(bxdata, 0)
    bytes.append(bxdata, 0)
    bytes.append(bxdata, 1)
    let bx_flags = bytes.slice(bxdata, 6, 8)
    let bx_crc = hash.crc32(bx_flags)
    bytes.append(bxdata, bx_crc & 255)
    bytes.append(bxdata, (bx_crc >> 8) & 255)
    bytes.append(bxdata, (bx_crc >> 16) & 255)
    bytes.append(bxdata, (bx_crc >> 24) & 255)
    bytes.append(bxdata, 3)
    bytes.append(bxdata, 0)
    bytes.append(bxdata, 33)
    bytes.append(bxdata, 1)
    bytes.append(bxdata, 41)
    let mutable bpad = 0
    while bpad < 7 { bytes.append(bxdata, 0); bpad = bpad + 1 }
    let bh_crc = hash.crc32(bytes.slice(bxdata, 12, 24))
    bytes.append(bxdata, bh_crc & 255)
    bytes.append(bxdata, (bh_crc >> 8) & 255)
    bytes.append(bxdata, (bh_crc >> 16) & 255)
    bytes.append(bxdata, (bh_crc >> 24) & 255)
    let bxd = zlzma2alg.xz_decompress(bxdata, 0)
    when bxd is {
        Result.ok(value: out) => { let ignored = out; testing.fail("expected corrupt block props error") }
        Result.error(problem: e) => { testing.equal(e.message, "CorruptInput") }
    }
    print("zlzma2alg ok")
}
