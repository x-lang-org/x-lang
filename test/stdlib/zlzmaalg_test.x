import testing
import bytes
import zlzmaalg

function main() {
    let rdata = bytes.new()
    let mutable i = 0
    while i < 5 { bytes.append(rdata, 0); i = i + 1 }
    let r1 = zlzmaalg.range_init(rdata)
    let mutable mut_rd = ZigLzmaRangeDecoder(data: rdata, pos: 0, range: 0, code: 1, n_read: 0)
    when r1 is {
        Result.ok(value: rd) => {
            mut_rd = rd
            testing.is_true(zlzmaalg.range_is_finished(rd))
            testing.equal(rd.range, 4294967295)
        }
        Result.error(problem: e) => { testing.fail("range init failed") }
    }
    let rb = zlzmaalg.range_decode_bit(mut_rd, 1024)
    when rb is {
        Result.ok(value: triple) => {
            let (bit, new_prob, nd) = triple
            testing.is_false(bit)
            testing.equal(new_prob, 1056)
        }
        Result.error(problem: e) => { testing.fail("decode bit failed") }
    }
    let cb0 = zlzmaalg.circular_init(8, 100)
    let mutable mut_cb = cb0
    let a1 = zlzmaalg.circular_append_literal(mut_cb, 65)
    when a1 is {
        Result.ok(value: c) => { mut_cb = c }
        Result.error(problem: e) => { testing.fail("lit1 failed") }
    }
    let a2 = zlzmaalg.circular_append_literal(mut_cb, 66)
    when a2 is {
        Result.ok(value: c) => { mut_cb = c }
        Result.error(problem: e) => { testing.fail("lit2 failed") }
    }
    let a3 = zlzmaalg.circular_append_literal(mut_cb, 67)
    when a3 is {
        Result.ok(value: c) => { mut_cb = c }
        Result.error(problem: e) => { testing.fail("lit3 failed") }
    }
    let a4 = zlzmaalg.circular_append_lz(mut_cb, 2, 2)
    when a4 is {
        Result.ok(value: c) => { mut_cb = c }
        Result.error(problem: e) => { testing.fail("lz failed") }
    }
    let out = zlzmaalg.circular_finish(mut_cb)
    testing.equal(bytes.length(out), 5)
    when bytes.get(out, 3) is {
        Option.some(value: b) => { testing.equal(b, 66) }
        Option.none => { testing.fail("missing output byte") }
    }
    let hdr = bytes.new()
    bytes.append(hdr, 93)
    bytes.append(hdr, 0)
    bytes.append(hdr, 16)
    bytes.append(hdr, 0)
    bytes.append(hdr, 0)
    bytes.append(hdr, 100)
    let mutable z = 0
    while z < 7 { bytes.append(hdr, 0); z = z + 1 }
    let hr = zlzmaalg.params_read_header(hdr, 0)
    when hr is {
        Result.ok(value: pair) => {
            let (p, off) = pair
            testing.equal(off, 13)
            testing.equal(p.properties.lc, 3)
            testing.equal(p.properties.pb, 2)
            testing.equal(p.dict_size, 4096)
        }
        Result.error(problem: e) => { testing.fail("header parse failed") }
    }
    let v0 = zlzmaalg.vec2d_init(7, 2, 2)
    when v0 is {
        Result.ok(value: v) => {
            let v2 = zlzmaalg.vec2d_fill(v, 9)
            testing.equal(v2.data[3], 9)
        }
        Result.error(problem: e) => { testing.fail("vec2d failed") }
    }
    let ld = zlzmaalg.len_decoder_init()
    testing.equal(ld.choice, 1024)
    let defcb = ZigLzmaCircularBuffer(buf: [65], dict_size: 0, mem_limit: 10, cursor: 1, len: 1, output: bytes.new())
    testing.equal(zlzmaalg.circular_last_or(defcb, 77), 77)
    let empty_cb = zlzmaalg.circular_init(8, 100)
    when zlzmaalg.circular_last_n(empty_cb, 1) is {
        Result.ok(value: v) => { let ignored = v; testing.fail("expected empty last_n error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzmaalg.circular_last_n(mut_cb, 0) is {
        Result.ok(value: v) => { let ignored = v; testing.fail("expected zero dist error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzmaalg.circular_last_n(mut_cb, -1) is {
        Result.ok(value: v) => { let ignored = v; testing.fail("expected negative dist error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzmaalg.circular_append_lz(empty_cb, 1, 1) is {
        Result.ok(value: c) => { let ignored = c; testing.fail("expected empty lz error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzmaalg.circular_append_lz(mut_cb, -1, 2) is {
        Result.ok(value: c) => { let ignored = c; testing.fail("expected negative len error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzmaalg.circular_append_lz(mut_cb, 1, 0) is {
        Result.ok(value: c) => { let ignored = c; testing.fail("expected zero lz dist error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzmaalg.circular_append_lz(mut_cb, 1, 9) is {
        Result.ok(value: c) => { let ignored = c; testing.fail("expected large lz dist error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    let mutable lb = zlzmaalg.linear_init(8, 100)
    when zlzmaalg.linear_append_literal(lb, 65) is {
        Result.ok(value: nb) => { lb = nb }
        Result.error(problem: e) => { testing.fail("linear literal failed: " + e.message) }
    }
    when zlzmaalg.linear_append_lz(lb, -1, 1) is {
        Result.ok(value: nb) => { let ignored = nb; testing.fail("expected negative linear len error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    when zlzmaalg.linear_append_lz(lb, 1, 0) is {
        Result.ok(value: nb) => { let ignored = nb; testing.fail("expected zero linear dist error") }
        Result.error(problem: e) => { let ignored = e.message }
    }
    print("zlzmaalg ok")
}
