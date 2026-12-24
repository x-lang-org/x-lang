import bytes
import errors
import guuid
import html
import multipart
import qprint
import strings
import testing

function buf(s: string) -> Bytes {
    return bytes.from_string(s)
}

function main() {
    test_html()
    test_guuid()
    test_multipart()
    test_qprint()
    print("net2 hardening ok")
}

function test_html() {
    testing.equal(html.unescape_string("&amp;"), "&", "html amp semi")
    testing.equal(html.unescape_string("&amp"), "&", "html amp legacy")
    testing.equal(html.unescape_string("&ampx"), "&x", "html amp prefix")
    testing.equal(html.unescape_string("&lt"), "<", "html lt legacy")
    testing.equal(html.unescape_string("&quot"), "\"", "html quot legacy")
    testing.equal(html.unescape_string("&apos"), "&apos", "html apos requires semi")
    testing.equal(html.unescape_string("&apos;"), "'", "html apos semi")
    testing.equal(html.unescape_string("&aacute"), "\u00E1", "html aacute legacy")
    testing.equal(html.unescape_string("&aacute;"), "\u00E1", "html aacute semi")
    testing.equal(html.unescape_string("&Aacute"), "\u00C1", "html Aacute legacy")
    testing.equal(html.unescape_string("&notit;"), "\u00ACit;", "html longest prefix")
    testing.equal(html.unescape_string("&notin;"), "\u2209", "html notin")
    testing.equal(html.unescape_string("&unknown;"), "&unknown;", "html unknown")
    testing.equal(html.unescape_string("&&amp;"), "&&", "html double amp")
    testing.equal(html.unescape_string("&#65"), "A", "html numeric no semi")
    testing.equal(html.unescape_string("&#00065;"), "A", "html numeric zeros")
    testing.equal(html.unescape_string("&#6"), "&#6", "html numeric short literal")
    testing.equal(html.unescape_string("&#x;"), "\uFFFD", "html hex empty replacement")
    testing.equal(html.unescape_string("&#;"), "&#;", "html empty numeric literal")
    testing.equal(html.unescape_string("&#x110000;"), "\uFFFD", "html out of range")
    testing.equal(html.unescape_string("&#xD800;"), "\uFFFD", "html surrogate")
    testing.equal(html.unescape_string("&#128;"), "\u20AC", "html cp1252 euro")
    testing.equal(html.unescape_string("&#x9F;"), "\u0178", "html cp1252 yuml")
    testing.equal(html.unescape_string("&#13;"), "\r", "html cr numeric")
    testing.equal(html.unescape_string("&#65x"), "Ax", "html numeric trailing char")
    testing.equal(html.unescape_string("&#x"), "&#x", "html hex short literal")
    testing.equal(html.unescape_string("&euro"), "&euro", "html euro needs semi")
    testing.equal(html.unescape_string("&euro;"), "\u20AC", "html euro semi")
    testing.equal(html.escape_string("a<b>&'\"\u0000"), "a&lt;b&gt;&amp;&#39;&#34;\uFFFD", "html escape")
    testing.equal(html.unescape_string("&#x1F600;"), html.code_to_string(128512), "html astral scalar")
}

function test_guuid() {
    let sample = "6ba7b810-9dad-11d1-80b4-00c04fd430c8"
    when guuid.parse("URN:UUID:6BA7B810-9DAD-11D1-80B4-00C04FD430C8") is {
        Result.ok(value: u) => { testing.equal(guuid.string(u), sample, "guuid upper urn") }
        Result.error(problem: e) => { testing.fail("guuid upper urn: " + e.message) }
    }
    when guuid.parse("{{6BA7B810-9DAD-11D1-80B4-00C04FD430C8}}") is {
        Result.ok(value: u) => { testing.equal(guuid.string(u), sample, "guuid braces") }
        Result.error(problem: e) => { testing.fail("guuid braces: " + e.message) }
    }
    testing.is_true(errors.is_kind(guuid.parse("6ba7b8109dad11d180b400c04fd430c8x"), ErrorKind.invalid_input), "guuid bad len kind")
    testing.is_true(errors.is_kind(guuid.parse("6ba7b810-9dad-11d1-80b4-00c04fd430cg"), ErrorKind.invalid_input), "guuid bad hex kind")
    testing.is_true(errors.is_kind(guuid.parse("6ba7b810-9dad-11d1-80b4-00c04fd430c"), ErrorKind.invalid_input), "guuid short kind")
    testing.is_true(errors.is_kind(guuid.parse("6ba7b810-9dad11d1-80b4-00c04fd430c8"), ErrorKind.invalid_input), "guuid misplaced dash")
    let mutable short_raw = bytes.new()
    bytes.append(short_raw, 1)
    bytes.append(short_raw, 2)
    guuid.set_version_variant(short_raw, 4)
    testing.equal(bytes.length(short_raw), 2, "guuid short unchanged len")
    let mutable raw7 = bytes.new()
    let mutable i = 0
    while i < 16 {
        bytes.append(raw7, i)
        i += 1
    }
    guuid.set_version_variant(raw7, 4)
    testing.equal(guuid.byte(raw7, 6), 70, "guuid version set")
    testing.equal(guuid.byte(raw7, 8), 136, "guuid variant set")
}

function test_multipart() {
    let data = buf("--b\r\nContent-Disposition: form-data; filename=\"file.txt\"\r\n\r\npayload\r\n--b--\r\n")
    let mutable r = multipart.new_reader("b", data)
    when multipart.reader_next_part(r) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: p) => {
                    testing.equal(multipart.part_form_name(p), "", "mp name not inside filename")
                    testing.equal(multipart.part_file_name(p), "file.txt", "mp filename")
                }
                Option.none => { testing.fail("mp missing part") }
            }
        }
        Result.error(problem: e) => { testing.fail("mp part: " + e.message) }
    }
    let data2 = buf("--b\r\nContent-Disposition: form-data;\r\n name=\"a\\\"b\"\r\nX-Fold: one\r\n two\r\n\r\nhello\r\n--b--")
    let mutable r2 = multipart.new_reader("b", data2)
    when multipart.reader_next_part(r2) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: p) => {
                    testing.equal(multipart.part_form_name(p), "a\"b", "mp escaped param")
                    when multipart.header_get(p.header, "X-Fold") is {
                        Option.some(value: v) => { testing.equal(v, "one two", "mp folded header") }
                        Option.none => { testing.fail("mp folded header missing") }
                    }
                    let closed_part = p
                    // Part close is mutating; create through reader then close using mutable copy.
                    let mutable mp = p
                    multipart.part_close(mp)
                    testing.is_true(errors.is_kind(multipart.part_read(mp), ErrorKind.invalid_state), "mp closed part read")
                }
                Option.none => { testing.fail("mp missing part2") }
            }
        }
        Result.error(problem: e) => { testing.fail("mp part2: " + e.message) }
    }
    let data3 = buf("--bx\r\nHeader: no\r\n\r\nnotpart\r\n--b \r\nHeader: yes\r\n\r\nok\r\n--b--\r\n")
    let mutable r3 = multipart.new_reader("b", data3)
    let mutable count = 0
    let mutable running = true
    while running {
        when multipart.reader_next_part(r3) is {
            Result.ok(value: opt) => {
                when opt is {
                    Option.some(value: p) => {
                        count += 1
                        when bytes.to_string(p.body) is {
                            Result.ok(value: t) => { testing.equal(strings.trim(t), "ok", "mp anchored body") }
                            Result.error(problem: e) => { testing.fail("mp body utf8") }
                        }
                    }
                    Option.none => { running = false }
                }
            }
            Result.error(problem: e) => { testing.fail("mp boundary: " + e.message) }
        }
    }
    testing.equal(count, 1, "mp anchored count")
    // LF-only boundary and headers.
    let lf_data = buf("--LF\nContent-Disposition: form-data; name=\"x\"\n\ny\n--LF--\n")
    let mutable rlf = multipart.new_reader("LF", lf_data)
    when multipart.reader_next_part(rlf) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: p) => {
                    testing.equal(multipart.part_form_name(p), "x", "mp lf name")
                    when bytes.to_string(p.body) is {
                        Result.ok(value: t) => { testing.equal(t, "y", "mp lf body") }
                        Result.error(problem: e) => { testing.fail("mp lf body utf8") }
                    }
                }
                Option.none => { testing.fail("mp lf no part") }
            }
        }
        Result.error(problem: e) => { testing.fail("mp lf parse: " + e.message) }
    }
    // Form limits, unnamed parts, file/value split.
    let mutable w = multipart.new_writer()
    let _ = multipart.writer_set_boundary(w, "LIMIT")
    let _ = multipart.writer_write_part(w, [("Content-Disposition", "form-data; name=\"x\"")], buf("123456"))
    let _ = multipart.writer_close(w)
    let mutable r4 = multipart.new_reader("LIMIT", multipart.writer_bytes(w))
    when multipart.reader_read_form(r4, 5) is {
        Result.ok(value: f) => { testing.fail("mp limit accepted") }
        Result.error(problem: e) => {
            testing.equal(e.message, "multipart: message too large", "mp limit message")
            testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_data), "mp limit kind")
        }
    }
    let form_data = buf("--F\r\nContent-Disposition: form-data\r\n\r\nignored\r\n--F\r\nContent-Disposition: form-data; name=\"v\"; filename=\"\"\r\n\r\nvalue\r\n--F\r\nContent-Disposition: form-data; name=\"f\"; filename=\"a.bin\"\r\n\r\nDATA\r\n--F--\r\n")
    let mutable rf = multipart.new_reader("F", form_data)
    when multipart.reader_read_form(rf) is {
        Result.ok(value: form) => {
            testing.equal(multipart.form_value(form, "").length(), 0, "mp unnamed ignored")
            testing.equal(multipart.form_value(form, "v").length(), 1, "mp empty filename value")
            testing.equal(multipart.form_file(form, "f").length(), 1, "mp file stored")
        }
        Result.error(problem: e) => { testing.fail("mp form: " + e.message) }
    }
    // Writer validation.
    let mutable wb = multipart.new_writer()
    testing.is_true(errors.is_ok(multipart.writer_set_boundary(wb, "a b")), "mp boundary space")
    testing.equal(multipart.writer_form_data_content_type(wb), "multipart/form-data; boundary=\"a b\"", "mp quoted content type")
    let mutable wbad = multipart.new_writer()
    testing.is_true(errors.is_kind(multipart.writer_set_boundary(wbad, ""), ErrorKind.invalid_input), "mp empty boundary")
    let long_boundary = strings.repeat("a", 71)
    testing.is_true(errors.is_kind(multipart.writer_set_boundary(wbad, long_boundary), ErrorKind.invalid_input), "mp long boundary")
    testing.is_true(errors.is_kind(multipart.writer_set_boundary(wbad, "a@b"), ErrorKind.invalid_input), "mp bad boundary char")
    let mutable wtrail = multipart.new_writer()
    testing.is_true(errors.is_kind(multipart.writer_set_boundary(wtrail, "a "), ErrorKind.invalid_input), "mp trailing space boundary")
    // File seek/closed behavior.
    let fh = MultipartFileHeader(filename: "x", header: [], size: 3, content: buf("abc"))
    let mutable mf = MultipartFile(content: fh.content, pos: 0, closed: false)
    when multipart.file_seek(mf, 0, 9) is {
        Result.ok(value: _) => { testing.fail("mp seek bad whence accepted") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input), "mp seek bad whence kind") }
    }
    multipart.file_close(mf)
    testing.is_true(errors.is_kind(multipart.file_seek(mf, 0, 0), ErrorKind.invalid_state), "mp seek closed")
}

function test_qprint() {
    let long_text = strings.repeat("a", 100)
    let enc_long = qprint.encode(buf(long_text), false)
    when bytes.to_string(enc_long) is {
        Result.ok(value: s) => {
            let lines = strings.split(s, "\n")
            let mutable i = 0
            while i < lines.length() {
                testing.is_true(lines[i].length() <= 76, "qp long line <= 76")
                i += 1
            }
        }
        Result.error(problem: e) => { testing.fail("qp long utf8") }
    }
    when qprint.decode(enc_long) is {
        Result.ok(value: raw) => {
            when bytes.to_string(raw) is {
                Result.ok(value: s) => { testing.equal(s, long_text, "qp long roundtrip") }
                Result.error(problem: e) => { testing.fail("qp long back utf8") }
            }
        }
        Result.error(problem: e) => { testing.fail("qp long decode: " + e.message) }
    }
    when bytes.to_string(qprint.encode(buf("a "), false)) is {
        Result.ok(value: s) => { testing.equal(s, "a=20", "qp encode trailing space") }
        Result.error(problem: e) => { testing.fail("qp trailing space utf8") }
    }
    when bytes.to_string(qprint.encode(buf("a\tb\t"), false)) is {
        Result.ok(value: s) => { testing.equal(s, "a=09b=09", "qp encode text tab") }
        Result.error(problem: e) => { testing.fail("qp trailing tab utf8") }
    }
    when bytes.to_string(qprint.encode(buf("a\t"), true)) is {
        Result.ok(value: s) => { testing.equal(s, "a=09", "qp binary trailing tab encoded") }
        Result.error(problem: e) => { testing.fail("qp binary tab utf8") }
    }
    when qprint.decode(buf("abc   \r\n")) is {
        Result.ok(value: raw) => {
            when bytes.to_string(raw) is {
                Result.ok(value: s) => { testing.equal(s, "abc\r\n", "qp decode strips raw trailing ws preserves crlf") }
                Result.error(problem: e) => { testing.fail("qp crypto?") }
            }
        }
        Result.error(problem: e) => { testing.fail("qp decode crlf: " + e.message) }
    }
    when qprint.decode(buf("=zz")) is {
        Result.ok(value: raw) => {
            when bytes.to_string(raw) is {
                Result.ok(value: s) => { testing.equal(s, "=zz", "qp literal equals on invalid hex") }
                Result.error(problem: e) => { testing.fail("qp literal utf8") }
            }
        }
        Result.error(problem: e) => { testing.fail("qp literal equals rejected: " + e.message) }
    }
    when qprint.decode(buf("abc=")) is {
        Result.ok(value: raw) => {
            when bytes.to_string(raw) is {
                Result.ok(value: s) => { testing.equal(s, "abc", "qp trailing soft equals eof") }
                Result.error(problem: e) => { testing.fail("qp soft eof utf8") }
            }
        }
        Result.error(problem: e) => { testing.fail("qp soft eof: " + e.message) }
    }
    testing.is_true(errors.is_kind(qprint.decode(buf("= ")), ErrorKind.invalid_data), "qp invalid soft ws eof")
    testing.is_true(errors.is_kind(qprint.decode(buf("=")), ErrorKind.invalid_data), "qp lone equals error")
    testing.is_true(errors.is_kind(qprint.decode(buf("a\u0001b")), ErrorKind.invalid_data), "qp raw control reject")
    testing.is_true(errors.is_kind(qprint.decode(buf("a\u007Fb")), ErrorKind.invalid_data), "qp raw del reject")
    let mutable reader = qprint.new_reader(buf("a=20\r\nb"))
    when qprint.reader_read(reader) is {
        Result.ok(value: first) => {
            when bytes.to_string(first) is {
                Result.ok(value: s) => { testing.equal(s, "a \r\nb", "qp reader read advances") }
                Result.error(problem: e) => { testing.fail("qp reader utf8") }
            }
            testing.equal(reader.position, bytes.length(reader.data), "qp reader position end")
        }
        Result.error(problem: e) => { testing.fail("qp reader: " + e.message) }
    }
    when qprint.reader_read(reader) is {
        Result.ok(value: second) => { testing.equal(bytes.length(second), 0, "qp reader eof empty") }
        Result.error(problem: e) => { testing.fail("qp reader eof: " + e.message) }
    }
    let mutable writer = qprint.new_writer(false)
    let _ = qprint.writer_write(writer, buf("hi "))
    let _ = qprint.writer_close(writer)
    testing.is_true(errors.is_kind(qprint.writer_write(writer, buf("x")), ErrorKind.invalid_state), "qp write after close")
}

