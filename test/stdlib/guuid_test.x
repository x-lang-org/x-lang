import guuid
import bytes
import testing

function main() {
    let nil_u = guuid.nil()
    let nil_text = "00000000-0000-0000-0000-000000000000"
    testing.equal(guuid.string(nil_u), nil_text)
    let max_u = guuid.max()
    let max_text = "ffffffff-ffff-ffff-ffff-ffffffffffff"
    testing.equal(guuid.string(max_u), max_text)
    let sample = "6ba7b810-9dad-11d1-80b4-00c04fd430c8"
    when guuid.parse(sample) is {
        Result.ok(value: u) => {
            testing.equal(guuid.string(u), sample)
            testing.equal(guuid.compare(u, nil_u), 1)
            testing.equal(guuid.compare(u, u), 0)
            testing.equal(guuid.marshal_text(u), sample)
            let wrapped = guuid.append_text(u, "urn:uuid:")
            when guuid.unmarshal_text(wrapped) is {
                Result.ok(value: u2) => { testing.equal(guuid.compare(u, u2), 0) }
                Result.error(problem: e) => { testing.fail("unmarshal failed") }
            }
        }
        Result.error(problem: e) => { testing.fail("parse failed") }
    }
    when guuid.parse("not-a-uuid") is {
        Result.ok(value: u) => { testing.fail("bad parse accepted") }
        Result.error(problem: e) => { testing.is_true(true) }
    }
    let v4 = guuid.new_v4()
    let raw4 = v4.raw
    let ver = guuid.byte(raw4, 6) >> 4
    let variant = guuid.byte(raw4, 8) >> 6
    testing.equal(ver, 4)
    testing.equal(variant, 2)
    testing.equal(guuid.string(v4).length(), 36)
    let v7 = guuid.new_v7()
    testing.equal(guuid.byte(v7.raw, 6) >> 4, 7)
    testing.equal(guuid.byte(v7.raw, 8) >> 6, 2)
    let p = guuid.must_parse(guuid.string(v7))
    testing.equal(guuid.compare(v7, p), 0)
    let braced = "{{6BA7B810-9DAD-11D1-80B4-00C04FD430C8}}"
    when guuid.parse(braced) is {
        Result.ok(value: u) => { testing.equal(guuid.string(u), sample) }
        Result.error(problem: e) => { testing.fail("braced parse failed") }
    }
}
