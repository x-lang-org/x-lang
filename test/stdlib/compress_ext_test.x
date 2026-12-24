import bytes
import compression
import flate
import gzip
import lzw
import zlib
import errors
import testing

function main() {
    let sample = bytes.from_string("hello hello hello compress hello hello")
    let deflated = flate.compress(sample, 6)
    when deflated is {
        Result.ok(value: raw) => {
            let inflated = flate.decompress(raw)
            when inflated is {
                Result.ok(value: out) => {
                    let text = bytes.to_string(out)
                    when text is {
                        Result.ok(value: s) => { testing.equal(s, "hello hello hello compress hello hello") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let zipped = zlib.compress(sample)
    when zipped is {
        Result.ok(value: raw) => {
            let unzipped = zlib.decompress(raw)
            when unzipped is {
                Result.ok(value: out) => { testing.equal(bytes.length(out), bytes.length(sample)) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let gz = gzip.compress(sample)
    when gz is {
        Result.ok(value: raw) => {
            let ungz = gzip.decompress(raw)
            when ungz is {
                Result.ok(value: out) => { testing.equal(bytes.length(out), bytes.length(sample)) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable fw = flate.new_writer(6)
    let _w1 = flate.writer_write(fw, sample)
    let closed = flate.writer_close(fw)
    when closed is {
        Result.ok(value: raw) => { testing.is_true(bytes.length(raw) > 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    write_string("compress_ext_test ok\n")
}
