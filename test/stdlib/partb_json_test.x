import bytes
import errors
import json
import jsoncompat
import jsoncore
import jsontext
import jsonv2
import testing

function main() {
    // jsontext encoder
    let mutable encoder = jsontext.new_encoder()
    let t1 = JsonTextToken(kind: 6, text: "{{")
    let t2 = JsonTextToken(kind: 5, text: "\"a\"")
    let t3 = JsonTextToken(kind: 4, text: "1")
    let t4 = JsonTextToken(kind: 7, text: "}}")
    testing.is_true(errors.is_ok(jsontext.encoder_write_token(encoder, t1)))
    testing.is_true(errors.is_ok(jsontext.encoder_write_token(encoder, t2)))
    testing.is_true(errors.is_ok(jsontext.encoder_write_token(encoder, t3)))
    testing.equal(jsontext.encoder_stack_depth(encoder), 1)
    testing.equal(jsontext.encoder_stack_index(encoder), 2)
    testing.is_true(errors.is_ok(jsontext.encoder_write_token(encoder, t4)))
    testing.equal(jsontext.encoder_stack_depth(encoder), 0)
    testing.equal(jsontext.encoder_string(encoder), "{{\"a\"1}}")
    let value = jsontext.value("{{\"x\": [1, 2]}}")
    testing.is_true(errors.is_ok(value))
    when value is {
        Result.ok(value: v) => {
            testing.is_true(jsontext.value_canonicalize(v) != Result.ok(value: v))
            testing.is_true(jsontext.value_marshal_json(v).length() > 0)
        }
    }
    let mutable dec = jsontext.new_token_decoder("{{\"a\": 1}}")
    let skip = jsontext.decoder_skip_value(dec)
    testing.is_true(errors.is_ok(skip))
    testing.is_true(jsontext.decoder_stack_depth(dec) >= 0)
    testing.is_true(jsontext.true(3))
    testing.is_true(jsontext.false(2))
    testing.is_true(jsontext.null(1))
    testing.is_true(jsontext.begin_object(6))
    testing.is_true(jsontext.end_object(7))
    testing.is_true(jsontext.begin_array(8))
    testing.is_true(jsontext.end_array(9))
    // jsoncompat
    let mutable options = jsoncompat.default_options()
    options = jsoncompat.format_byte_array_as_array(options)
    options = jsoncompat.format_duration_as_nano(options)
    testing.is_true(jsoncompat.has_option(options, "FormatByteArrayAsArray"))
    print("partb_json ok")
}
