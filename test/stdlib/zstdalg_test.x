import testing
import bytes
import zstdalg

function main() {
    testing.is_true(zstdalg.magic_is_skippable(407710288))
    when zstdalg.magic_kind(4247762216) is {
        Option.some(value: k) => { testing.equal(k, "zstandard") }
        Option.none => { testing.fail("missing zstandard magic kind") }
    }
    let hbytes = bytes.new()
    bytes.append(hbytes, 96)
    bytes.append(hbytes, 5)
    bytes.append(hbytes, 0)
    let hr = zstdalg.header_decode(hbytes, 0)
    when hr is {
        Result.ok(value: h) => {
            testing.equal(h.consumed, 3)
            when zstdalg.header_window_size(h) is {
                Option.some(value: w) => { testing.equal(w, 261) }
                Option.none => { testing.fail("missing window size") }
            }
            let fr = zstdalg.frame_init(h, 10000, false)
            when fr is {
                Result.ok(value: f) => {
                    testing.equal(f.window_size, 261)
                    testing.equal(f.block_size_max, 261)
                    testing.is_false(f.verify_checksum)
                    testing.is_false(f.has_checksum)
                }
                Result.error(problem: e) => { testing.fail("frame init failed") }
            }
            let fr_true = zstdalg.frame_init(h, 10000, true)
            when fr_true is {
                Result.ok(value: f) => {
                    testing.equal(f.window_size, 261)
                    testing.is_true(f.verify_checksum)
                    testing.is_false(f.has_checksum)
                }
                Result.error(problem: e) => { testing.fail("frame init true failed") }
            }
        }
        Result.error(problem: e) => { testing.fail("header decode failed") }
    }
    let ldata = bytes.new()
    bytes.append(ldata, 40)
    bytes.append_string(ldata, "hello")
    let lr = zstdalg.literals_decode(ldata, 0)
    when lr is {
        Result.ok(value: triple) => {
            let (lh, decoded, consumed) = triple
            testing.equal(lh.regenerated_size, 5)
            testing.equal(consumed, 6)
            testing.equal(bytes.length(decoded), 5)
        }
        Result.error(problem: e) => { testing.fail("literals decode failed") }
    }
    testing.equal(zstdalg.literals_stream_count(1, 2), "four")
    testing.equal(zstdalg.literals_stream_count(0, 2), "one")
    let sdata = bytes.new()
    bytes.append(sdata, 128)
    bytes.append(sdata, 1)
    bytes.append(sdata, 0)
    let sr = zstdalg.sequences_header_decode(sdata, 0)
    when sr is {
        Result.ok(value: sh) => {
            testing.equal(sh.sequence_count, 1)
            testing.equal(sh.consumed, 3)
            testing.equal(sh.offsets, 0)
        }
        Result.error(problem: e) => { testing.fail("sequences header failed") }
    }
    testing.equal(zstdalg.weight_to_bit_count(3, 5), 3)
    testing.equal(zstdalg.weight_to_bit_count(0, 5), 0)
    let tr = zstdalg.table_build([3, 3], 4)
    when tr is {
        Result.ok(value: entries) => { testing.equal(entries.length(), 4) }
        Result.error(problem: e) => { testing.fail("table build failed") }
    }
    let huff = bytes.new()
    bytes.append(huff, 128)
    bytes.append(huff, 0)
    let hfr = zstdalg.huffman_decode(huff, 0)
    when hfr is {
        Result.ok(value: pair) => {
            let (tree, used) = pair
            testing.equal(used, 2)
        }
        Result.error(problem: e) => { testing.fail("huffman decode failed: " + e.message) }
    }
    let rbytes = bytes.new()
    bytes.append(rbytes, 255)
    bytes.append(rbytes, 255)
    bytes.append(rbytes, 255)
    bytes.append(rbytes, 255)
    let fsr = zstdalg.decode_read_initial_fse_state(rbytes, 0)
    when fsr is {
        Result.ok(value: st) => {
            testing.equal(st.literal_state, 511)
            testing.equal(st.offset_state, 255)
            testing.equal(st.match_state, 511)
        }
        Result.error(problem: e) => { testing.fail("initial fse state failed") }
    }
    let dr = zstdalg.decompress_init(10, 65536, false)
    when dr is {
        Result.ok(value: ds) => { testing.fail("expected undersize error") }
        Result.error(problem: e) => {
            when e.kind is {
                ErrorKind.invalid_input => { let ok_err = true }
                ErrorKind.not_found => { testing.fail("wrong kind") }
                ErrorKind.permission_denied => { testing.fail("wrong kind") }
                ErrorKind.already_exists => { testing.fail("wrong kind") }
                ErrorKind.invalid_data => { testing.fail("wrong kind") }
                ErrorKind.out_of_range => { testing.fail("wrong kind") }
                ErrorKind.unsupported => { testing.fail("wrong kind") }
                ErrorKind.interrupted => { testing.fail("wrong kind") }
                ErrorKind.would_block => { testing.fail("wrong kind") }
                ErrorKind.io_failure => { testing.fail("wrong kind") }
                ErrorKind.invalid_state => { testing.fail("wrong kind") }
                ErrorKind.other => { testing.fail("wrong kind") }
            }
        }
    }
    let zframe = bytes.new()
    bytes.append(zframe, 40)
    bytes.append(zframe, 181)
    bytes.append(zframe, 47)
    bytes.append(zframe, 253)
    bytes.append(zframe, 36)
    bytes.append(zframe, 0)
    bytes.append(zframe, 1)
    bytes.append(zframe, 0)
    bytes.append(zframe, 0)
    bytes.append(zframe, 0)
    bytes.append(zframe, 0)
    bytes.append(zframe, 0)
    bytes.append(zframe, 0)
    let zd_bad = zstdalg.decompress(zframe, true, 10000)
    when zd_bad is {
        Result.ok(value: out) => { let ignored = out; testing.fail("expected checksum failure") }
        Result.error(problem: e) => { testing.equal(e.message, "ChecksumFailure") }
    }
    let zd_skip = zstdalg.decompress(zframe, false, 10000)
    when zd_skip is {
        Result.ok(value: out) => { testing.equal(bytes.length(out), 0) }
        Result.error(problem: e) => { testing.fail("checksum skip failed: " + e.message) }
    }
    print("zstdalg ok")
}
