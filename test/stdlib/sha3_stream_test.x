import bytes
import hex
import sha3
import testing

function check_hex(data: Bytes, expected: string, label: string) {
    testing.equal(hex.encode(data), expected, label)
}

function main() {
    let abc = bytes.from_string("abc")
    let mutable h = sha3.new_hash_kind(256)
    testing.equal(sha3.hash_size(h), 32, "sha3 size")
    testing.equal(sha3.hash_block_size(h), 136, "sha3 blocksize")
    when sha3.hash_write(h, bytes.from_string("a")) is {
        Result.ok(value: n) => { testing.equal(n, 1, "write a") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sha3.hash_write(h, bytes.from_string("bc")) is {
        Result.ok(value: n) => { testing.equal(n, 2, "write bc") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    check_hex(sha3.hash_sum(h, bytes.new()), "3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532", "sha3-256 abc stream")
    let prefix = bytes.from_string("X")
    check_hex(sha3.hash_sum(h, prefix), "583a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532", "sha3 sum prefix")
    let clone = sha3.hash_clone(h)
    check_hex(sha3.hash_sum(clone, bytes.new()), "3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532", "clone sum")
    sha3.hash_reset(h)
    check_hex(sha3.hash_sum(h, bytes.new()), "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a", "sha3-256 empty after reset")
    let mutable h512 = sha3.new_hash_kind(512)
    when sha3.hash_write(h512, abc) is {
        Result.ok(value: n) => { }
        Result.error(problem: e) => { testing.fail(e.message)
    } }
    check_hex(sha3.hash_sum(h512, bytes.new()), "b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0", "sha3-512 abc")
    when sha3.hash_marshal_binary(h512) is {
        Result.ok(value: raw) => {
            let mutable restored = Sha3Hash(kind: 0, rate: 0, output_size: 0, data: bytes.new())
            when sha3.hash_unmarshal_binary(restored, raw) is {
                Result.ok(value: u) => { check_hex(sha3.hash_sum(restored, bytes.new()), "b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0", "sha3 marshal roundtrip") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sha3.hash_append_binary(h512, bytes.from_string("AB")) is {
        Result.ok(value: raw) => { testing.equal(bytes.length(raw) > 2, true, "append binary length") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable s = sha3.new_shake_kind(256)
    testing.equal(sha3.shake_block_size(s), 136, "shake blocksize")
    when sha3.shake_write(s, abc) is {
        Result.ok(value: n) => { testing.equal(n, 3, "shake write") }
        Result.error(problem: e) => { testing.fail(e.message)
    } }
    when sha3.shake_read(s, 4) is {
        Result.ok(value: part) => {
            check_hex(part, "48336660", "shake first read")
            when sha3.shake_read(s, 6) is {
                Result.ok(value: rest) => { check_hex(rest, "1360a8771c68", "shake second read") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sha3.shake_write(s, bytes.from_string("x")) is {
        Result.ok(value: n) => { testing.fail("write after read accepted") }
        Result.error(problem: e) => { }
    }
    when sha3.shake_marshal_binary(s) is {
        Result.ok(value: raw) => {
            let mutable s2 = ShakeHash(kind: 0, rate: 0, data: bytes.new(), read_offset: 0)
            when sha3.shake_unmarshal_binary(s2, raw) is {
                Result.ok(value: u) => {
                    when sha3.shake_read(s2, 4) is {
                        Result.ok(value: next) => { check_hex(next, "63080cc4", "shake resumed read") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    sha3.shake_reset(s)
    when sha3.shake_write(s, bytes.from_string("abc")) is {
        Result.ok(value: n) => { }
        Result.error(problem: e) => { testing.fail(e.message)
    } }
    when sha3.shake_read(s, 4) is {
        Result.ok(value: part) => { check_hex(part, "48336660", "shake reset read") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable s128 = sha3.new_shake_kind(128)
    when sha3.shake_write(s128, abc) is {
        Result.ok(value: n) => { }
        Result.error(problem: e) => { testing.fail(e.message)
    } }
    when sha3.shake_read(s128, 10) is {
        Result.ok(value: out) => { check_hex(out, "5881092dd818bf5cf8a3", "shake128 abc") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("sha3 stream ok")
}
