import bytes
import errors
import gobx
import testing

function main() {
    let mutable encoder = gobx.new_encoder()
    let fields: [GobValue] = [GobValue.gob_string(value: "hi"), GobValue.gob_int(value: 42)]
    let item = GobValue.gob_fields(value: [("a", fields[0]), ("b", fields[1])])
    testing.is_true(errors.is_ok(gobx.encoder_encode(encoder, item)))
    let encoded = gobx.encoder_bytes(encoder)
    testing.is_true(bytes.length(encoded) > 0)
    let mutable decoder = gobx.new_decoder(encoded)
    let decoded = gobx.decoder_decode(decoder)
    when decoded is {
        Result.ok(value: value) => {
            when value is {
                GobValue.gob_fields(fs) => {
                    testing.equal(fs.length(), 2)
                    let (k0, v0) = fs[0]
                    let (k1, v1) = fs[1]
                    testing.equal(k0, "a")
                    testing.equal(k1, "b")
                    when v0 is {
                        GobValue.gob_string(text) => { testing.equal(text, "hi") }
                        other => { testing.fail("expected string field") }
                    }
                    when v1 is {
                        GobValue.gob_int(number) => { testing.equal(number, 42) }
                        other => { testing.fail("expected int field") }
                    }
                }
                other => { testing.fail("unexpected gob value") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let id = gobx.register_name("example.Type")
    testing.is_true(id >= 65)
    let common = gobx.common_type(id)
    when common is {
        Option.some(value: ct) => { testing.equal(ct.name, "example.Type") }
        Option.none => { testing.fail("missing common type") }
    }
    let found = gobx.common_type_for("example.Type")
    testing.is_true(found != Option.none)
    print("gobx ok")
}
