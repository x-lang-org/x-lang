import bytes
import network
import strings
import testing
import websocket

function main() {
    // RFC 6455 accept key vector from section 1.3 of the RFC.
    testing.equal(websocket.accept_key("dGhlIHNhbXBsZSBub25jZQ=="), "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=", "rfc6455 accept key")
    let response = websocket.build_handshake_response("dGhlIHNhbXBsZSBub25jZQ==")
    testing.is_true(strings.starts_with(response, "HTTP/1.1 101"), "response starts with 101")
    testing.is_true(strings.contains(response, "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="), "response contains accept")
    let parsed = websocket.parse_accept_header("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nSec-WebSocket-Accept: abc=\r\n\r\n")
    when parsed is {
        Option.some(value: got) => { testing.equal(got, "abc=", "parse accept header") }
        Option.none => { testing.fail("missing accept header") }
    }
    // Frame encoding: client text frame is masked, length encodings 7/16/64-bit.
    let mask = bytes.from_string("abcd")
    let short_frame = websocket.encode_text_frame("hello", mask)
    when short_frame is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: frame_bytes) => {
            testing.equal(_runtime_bytes_get(frame_bytes, 0) & 255, 129, "fin+text opcode")
            testing.equal(_runtime_bytes_get(frame_bytes, 1) & 255, 128 | 5, "masked length 5")
            testing.equal(bytes.length(frame_bytes), 6 + 5, "short frame size")
            when websocket.parse_frame(frame_bytes, true) is {
                Result.ok(value: parsed_frame) => {
                    let (frame, consumed) = parsed_frame
                    testing.equal(consumed, 11, "short frame consumed")
                    testing.is_true(frame.fin, "fin set")
                    testing.equal(frame.opcode, 1, "text opcode")
                    testing.is_true(frame.masked, "masked flag")
                    when bytes.to_string(frame.payload) is {
                        Result.ok(value: text) => { testing.equal(text, "hello", "unmasked payload") }
                        Result.error(problem: _) => { testing.fail("payload decode") }
                    }
                }
                Result.error(problem: e) => { testing.fail("parse short: " + e.message) }
            }
        }
    }
    let mutable medium = bytes.new()
    let mutable mi = 0
    while mi < 200 { bytes.append(medium, mi & 255); mi += 1 }
    let medium_result = websocket.encode_binary_frame(medium, mask)
    when medium_result is {
        Result.ok(value: mb) => {
            testing.equal(_runtime_bytes_get(mb, 1) & 255, 128 | 126, "16-bit length marker")
            testing.equal(bytes.length(mb), 4 + 4 + 200, "medium frame size")
            when websocket.parse_frame(mb, true) is {
                Result.ok(value: st) => {
                    let (fr, consumed) = st
                    testing.equal(consumed, bytes.length(mb), "medium consumed")
                    testing.equal(fr.opcode, 2, "binary opcode")
                    testing.equal(bytes.length(fr.payload), 200, "medium payload length")
                }
                Result.error(problem: e) => { testing.fail("parse medium: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("encode medium: " + e.message) }
    }
    let mutable big = bytes.new()
    let mutable bi = 0
    while bi < 70000 { bytes.append(big, bi & 127); bi += 1 }
    when websocket.encode_binary_frame(big, mask) is {
        Result.ok(value: bb) => {
            testing.equal(_runtime_bytes_get(bb, 1) & 255, 128 | 127, "64-bit length marker")
            testing.equal(bytes.length(bb), 2 + 8 + 4 + 70000, "big frame size")
            when websocket.parse_frame(bb, true) is {
                Result.ok(value: st) => {
                    let (fr, consumed) = st
                    testing.equal(consumed, bytes.length(bb), "big consumed")
                    testing.equal(bytes.length(fr.payload), 70000, "big payload length")
                }
                Result.error(problem: e) => { testing.fail("parse big: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("encode big: " + e.message) }
    }
    // Unmasked server frame is rejected when a masked client frame is expected.
    let server_text = websocket.encode_text_frame("srv", bytes.new())
    when server_text is {
        Result.ok(value: sb) => {
            let wrong = websocket.parse_frame(sb, true)
            let mutable rejected = false
            when wrong is {
                Result.error(problem: _) => { rejected = true }
                Result.ok(value: _) => { }
            }
            testing.is_true(rejected, "unmasked frame rejected when client mask expected")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Partial frame returns consumed == 0.
    when websocket.encode_text_frame("partial", mask) is {
        Result.ok(value: pb) => {
            let slice = bytes.slice(pb, 0, 3)
            when websocket.parse_frame(slice, true) is {
                Result.ok(value: st) => {
                    let (frame, consumed) = st
                    testing.equal(consumed, 0, "truncated frame needs more data")
                }
                Result.error(problem: e) => { testing.fail("partial: " + e.message) }
            }
        }
        Result.error(problem: _) => { }
    }
    print("websocket ok")
}
