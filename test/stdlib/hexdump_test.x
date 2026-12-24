import bytes
import errors
import hexdump
import testing

function main() {
    let mutable state = hexdump.new_decoder("48656c6c6f")
    let chunk = hexdump.decoder_read(state, 100)
    when chunk is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "Hello") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable encoder = hexdump.new_encoder()
    hexdump.encoder_write(encoder, bytes.from_string("Hi"))
    when bytes.to_string(hexdump.encoder_bytes(encoder)) is {
        Result.ok(value: text) => { testing.equal(text, "4869") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let dump = hexdump.dump(bytes.from_string("ABC"))
    testing.is_true(dump.length() > 0)
    let mutable bad = hexdump.new_decoder("zz")
    let bad_chunk = hexdump.decoder_read(bad, 100)
    testing.is_true(errors.is_error(bad_chunk))
    print("hexdump ok")
}
