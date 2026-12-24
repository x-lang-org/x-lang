import bytes
import http
import testing
import textproto

function main() {
    testing.equal(textproto.trim_string("  hello \t\r\n"), "hello", "trim string")
    let trimmed = textproto.trim_bytes(bytes.from_string("\t abc \n"))
    let trimmed_text = bytes.to_string(trimmed)
    when trimmed_text is {
        Result.ok(value: s) => { testing.equal(s, "abc", "trim bytes") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_reader = textproto.new_reader_bytes(bytes.from_string("hello\r\nworld \r\n continued\r\n\r\n"))
    let mutable reader = mut_reader
    when textproto.read_line(reader) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.equal(s, "hello", "read line") }
                Option.none => { testing.fail("unexpected EOF") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.read_continued_line(reader) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.equal(s, "world continued", "read continued line") }
                Option.none => { testing.fail("unexpected EOF") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.read_line(reader) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.equal(s, "", "trailing empty line") }
                Option.none => { testing.fail("trailing empty line treated as EOF") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.read_line(reader) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.fail("expected EOF got " + s) }
                Option.none => { }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable dot_reader = textproto.new_reader_bytes(bytes.from_string("line1\r\n..dot\r\nlast\r\n.\r\n"))
    when textproto.read_dot_bytes(dot_reader) is {
        Result.ok(value: data) => {
            let text = bytes.to_string(data)
            when text is {
                Result.ok(value: s) => { testing.equal(s, "line1\n.dot\nlast\n", "read dot bytes") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable header_reader = textproto.new_reader_bytes(bytes.from_string("My-Key: Value 1\r\nLong-Key: Even\r\n \tLonger Value\r\nMy-Key: Value 2\r\n\r\nbody"))
    when textproto.read_mime_header(header_reader) is {
        Result.ok(value: headers) => {
            testing.equal(http.headers_get_all(headers, "My-Key").length(), 2, "mime my-key count")
            testing.equal(http.headers_get_all(headers, "My-Key")[0], "Value 1", "mime value 1")
            testing.equal(http.headers_get_all(headers, "My-Key")[1], "Value 2", "mime value 2")
            when http.headers_get(headers, "Long-Key") is {
                Option.some(value: v) => { testing.equal(v, "Even Longer Value", "mime continued value") }
                Option.none => { testing.fail("long key missing") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable code_reader = textproto.new_reader_bytes(bytes.from_string("220 host ready\r\n"))
    when textproto.read_code_line(code_reader, 220) is {
        Result.ok(value: r) => {
            testing.equal(r.code, 220, "code line code")
            testing.equal(r.message, "host ready", "code line message")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable bad_code_reader = textproto.new_reader_bytes(bytes.from_string("220 host ready\r\n"))
    when textproto.read_code_line(bad_code_reader, 250) is {
        Result.ok(value: r) => { testing.fail("wrong code accepted") }
        Result.error(problem: e) => { testing.equal(e.message, "220 \"host ready\"", "code mismatch error") }
    }
    let mutable resp_reader = textproto.new_reader_bytes(bytes.from_string("250-first\r\nsecond\r\n250 last\r\n"))
    when textproto.read_response(resp_reader, 250) is {
        Result.ok(value: r) => {
            testing.equal(r.code, 250, "response code")
            testing.equal(r.message, "first\nsecond\nlast", "response message")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let err = TextprotoError(code: 42, msg: "hi")
    testing.equal(textproto.error_error(err), "042 \"hi\"", "error formatting")
    let perr = TextprotoProtocolError(message: "bad protocol")
    testing.equal(textproto.protocol_error_error(perr), "bad protocol", "protocol error")
    let mut_writer = textproto.new_writer_bytes()
    let mutable writer = mut_writer
    when textproto.writer_printf_line(writer, "HELO example") is {
        Result.ok(value: u) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.writer_dot_writer(writer, bytes.from_string("a\n.b\n")) is {
        Result.ok(value: u) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let written_text = bytes.to_string(writer.buffer)
    when written_text is {
        Result.ok(value: s) => { testing.equal(s, "HELO example\r\na\r\n..b\r\n.\r\n", "writer output") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_conn = textproto.new_conn_bytes(bytes.from_string("220 welcome\r\n"))
    let mutable conn = mut_conn
    let id = textproto.conn_next(conn)
    testing.equal(id, 0, "first pipeline id")
    when textproto.conn_start_request(conn, id) is {
        Result.ok(value: u) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.conn_printf_line(conn, "EHLO x") is {
        Result.ok(value: u) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.conn_end_request(conn, id) is {
        Result.ok(value: u) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.conn_end_request(conn, 5) is {
        Result.ok(value: u) => { testing.fail("out of sync pipeline accepted") }
        Result.error(problem: e) => { }
    }
    when textproto.conn_read_response(conn, 220) is {
        Result.ok(value: r) => { testing.equal(r.message, "welcome", "conn response") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let out_text = bytes.to_string(conn.writer.buffer)
    when out_text is {
        Result.ok(value: s) => { testing.equal(s, "EHLO x\r\n", "conn writer output") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.conn_dot_writer(conn, bytes.from_string("x\n.y\n")) is {
        Result.ok(value: u) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable conn2 = textproto.new_conn_bytes(conn.writer.buffer)
    when textproto.conn_read_dot_bytes(conn2) is {
        Result.ok(value: data) => {
            let text = bytes.to_string(data)
            when text is {
                Result.ok(value: s) => { testing.equal(s, "EHLO x\nx\n.y\n", "conn dot roundtrip") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_empty_writer = textproto.new_writer_bytes()
    let mutable empty_writer = mut_empty_writer
    when textproto.writer_dot_writer(empty_writer, bytes.from_string("")) is {
        Result.ok(value: u) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when bytes.to_string(empty_writer.buffer) is {
        Result.ok(value: s) => { testing.equal(s, ".\r\n", "empty dot writer output") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_no_nl_writer = textproto.new_writer_bytes()
    let mutable no_nl_writer = mut_no_nl_writer
    when textproto.writer_dot_writer(no_nl_writer, bytes.from_string("a\n.b")) is {
        Result.ok(value: u) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when bytes.to_string(no_nl_writer.buffer) is {
        Result.ok(value: s) => { testing.equal(s, "a\r\n..b\r\n.\r\n", "dot writer without trailing newline") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_trailing_writer = textproto.new_writer_bytes()
    let mutable trailing_writer = mut_trailing_writer
    when textproto.writer_dot_writer(trailing_writer, bytes.from_string("a\n.b\n")) is {
        Result.ok(value: u) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when bytes.to_string(trailing_writer.buffer) is {
        Result.ok(value: s) => { testing.equal(s, "a\r\n..b\r\n.\r\n", "dot writer with trailing newline") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_empty_lines = textproto.new_reader_bytes(bytes.from_string("\r\n\nx\n"))
    let mutable empty_lines = mut_empty_lines
    when textproto.read_line_bytes(empty_lines) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: raw) => { testing.equal(bytes.length(raw), 0, "empty CRLF line is some empty") }
                Option.none => { testing.fail("empty CRLF line treated as EOF") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.read_line(empty_lines) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.equal(s, "", "empty LF line") }
                Option.none => { testing.fail("empty LF line treated as EOF") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.read_line(empty_lines) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.equal(s, "x", "line after empty lines") }
                Option.none => { testing.fail("unexpected EOF after empty lines") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.read_line(empty_lines) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.fail("expected clean EOF got " + s) }
                Option.none => { }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_clean_eof = textproto.new_reader_bytes(bytes.from_string(""))
    let mutable clean_eof = mut_clean_eof
    when textproto.read_line(clean_eof) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.fail("clean EOF returned line") }
                Option.none => { }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_tail_reader = textproto.new_reader_bytes(bytes.from_string("tail"))
    let mutable tail_reader = mut_tail_reader
    when textproto.read_line(tail_reader) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.equal(s, "tail", "data at EOF") }
                Option.none => { testing.fail("data at EOF treated as clean EOF") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when textproto.read_line(tail_reader) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.fail("expected EOF got " + s) }
                Option.none => { }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_empty_dot = textproto.new_reader_bytes(bytes.from_string("\r\n.\r\n"))
    let mutable empty_dot = mut_empty_dot
    when textproto.read_dot_bytes(empty_dot) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: s) => { testing.equal(s, "\n", "empty line in dot block") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_eof_dot = textproto.new_reader_bytes(bytes.from_string("a\r\n"))
    let mutable eof_dot = mut_eof_dot
    when textproto.read_dot_bytes(eof_dot) is {
        Result.ok(value: data) => { testing.fail("unterminated dot block accepted") }
        Result.error(problem: e) => { testing.equal(e.message, "unexpected EOF in dot block", "dot block true EOF error") }
    }
    print("textproto ok")
}
