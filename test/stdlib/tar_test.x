import bytes
import errors
import tar
import testing

function main() {
    let payload = bytes.from_string("hello tar world")
    let header = TarHeader(typeflag: '0', name: "dir/hello.txt", linkname: "", size: bytes.length(payload), mode: 420, uid: 1000, gid: 100, uname: "user", gname: "group", mod_time: "1700000000", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 4, xattrs: [])
    let mutable writer = tar.new_writer()
    let wh = tar.writer_write_header(writer, header)
    when wh is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { testing.fail("write header failed: " + e.message) }
    }
    let ww = tar.writer_write(writer, payload)
    when ww is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { testing.fail("write failed: " + e.message) }
    }
    let dir_header = tar.file_info_header("empty/", 0)
    testing.equal(dir_header.typeflag, '5')
    let wh2 = tar.writer_write_header(writer, dir_header)
    let closed = tar.writer_close(writer)
    let mutable archive = bytes.new()
    when closed is {
        Result.ok(value: raw) => { archive = raw }
        Result.error(problem: e) => { testing.fail("close failed: " + e.message) }
    }
    testing.is_true(bytes.length(archive) >= 512 * 2 + 1024)
    let parsed = tar.reader_read_all(archive)
    when parsed is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 2)
            testing.equal(entries[0].header.name, "dir/hello.txt")
            testing.equal(entries[0].header.mode, 420)
            testing.equal(entries[0].header.uid, 1000)
            testing.equal(entries[0].header.gid, 100)
            testing.equal(entries[0].header.uname, "user")
            testing.equal(entries[0].header.gname, "group")
            testing.equal(entries[0].header.mod_time, "1700000000")
            testing.equal(entries[0].header.format, 4)
            testing.equal(bytes.length(entries[0].data), bytes.length(payload))
            let text = bytes.to_string(entries[0].data)
            when text is {
                Result.ok(value: s) => { testing.equal(s, "hello tar world") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.equal(entries[1].header.name, "empty/")
            testing.equal(entries[1].header.typeflag, '5')
        }
        Result.error(problem: e) => { testing.fail("tar parse failed: " + e.message) }
    }
    testing.equal(tar.format_string(4), "FormatUSTAR")
    testing.equal(tar.format_string(3), "FormatGNU")
    let bad = bytes.new()
    let mutable i = 0
    while i < 600 { bytes.append(bad, 65); i += 1 }
    let bad_parsed = tar.reader_read_all(bad)
    when bad_parsed is {
        Result.ok(value: entries) => { testing.fail("expected checksum failure") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_data)) }
    }
    let empty = bytes.new()
    let empty_parsed = tar.reader_read_all(empty)
    when empty_parsed is {
        Result.ok(value: entries) => { testing.equal(entries.length(), 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // regression: USTAR format constant/function agreement
    testing.equal(tar.FORMAT_USTAR, 4)
    testing.equal(tar.format_ustar(), 4)
    testing.equal(tar.format_ustar(), tar.FORMAT_USTAR)
    testing.equal(tar.format_string(tar.format_ustar()), "FormatUSTAR")
    // regression: oversized octal fields use base-256 and round-trip
    let octal_buf = bytes.new()
    let mutable octal_i = 0
    while octal_i < 8 { bytes.append(octal_buf, 0); octal_i += 1 }
    tar.put_octal(octal_buf, 0, 8, 16777216)
    when tar.parse_number(octal_buf, 0, 8) is {
        Result.ok(value: v) => { testing.equal(v, 16777216) }
        Result.error(problem: e) => { testing.fail("large octal field parse failed: " + e.message) }
    }
    testing.equal(tar.octal_field(16777216, 8).length(), 8)
    let octal_buf12 = bytes.new()
    let mutable octal_i12 = 0
    while octal_i12 < 12 { bytes.append(octal_buf12, 0); octal_i12 += 1 }
    tar.put_octal(octal_buf12, 0, 12, 8589934592)
    when tar.parse_number(octal_buf12, 0, 12) is {
        Result.ok(value: v) => { testing.equal(v, 8589934592) }
        Result.error(problem: e) => { testing.fail("large width-12 field parse failed: " + e.message) }
    }
    // regression: close pads partial entry data to the actual written data block
    let partial_header = TarHeader(typeflag: '0', name: "partial.txt", linkname: "", size: 5, mode: 420, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 4, xattrs: [])
    let mutable partial_writer = tar.new_writer()
    let ph = tar.writer_write_header(partial_writer, partial_header)
    when ph is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { testing.fail("partial header failed: " + e.message) }
    }
    let pw_res = tar.writer_write(partial_writer, bytes.from_string("ab"))
    when pw_res is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { testing.fail("partial write failed: " + e.message) }
    }
    let pclosed = tar.writer_close(partial_writer)
    when pclosed is {
        Result.ok(value: partial_raw) => {
            testing.equal(bytes.length(partial_raw), 512 + 512 + 1024)
            when tar.reader_read_all(partial_raw) is {
                Result.ok(value: partial_entries) => { testing.equal(partial_entries.length(), 1) }
                Result.error(problem: e) => { testing.fail("partial archive parse failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("partial close failed: " + e.message) }
    }
    write_string("tar_test ok\n")
}
