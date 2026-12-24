import bytes
import errors
import strings
import tar
import testing

function build_gnu_long_name_archive() -> Bytes {
    let long_name = "deep/directory/" + strings.repeat("x", 120) + "/file.txt"
    let long_payload = bytes.from_string("long-name-content")
    let long_header = TarHeader(typeflag: 'L', name: "././@LongLink", linkname: "", size: long_name.length() + 1, mode: 0, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 3, xattrs: [])
    let data_header = TarHeader(typeflag: '0', name: "truncated", linkname: "", size: bytes.length(long_payload), mode: 420, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 3, xattrs: [])
    let mutable w = tar.new_writer()
    let w1 = tar.writer_write_header(w, long_header)
    let long_name_bytes = bytes.new()
    bytes.append_string(long_name_bytes, long_name)
    bytes.append(long_name_bytes, 0)
    let w2 = tar.writer_write(w, long_name_bytes)
    let w3 = tar.writer_write_header(w, data_header)
    let w4 = tar.writer_write(w, long_payload)
    let closed = tar.writer_close(w)
    let mutable archive = bytes.new()
    when closed is {
        Result.ok(value: raw) => { archive = raw }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return archive
}

function main() {
    let archive = build_gnu_long_name_archive()
    let parsed = tar.reader_read_all(archive)
    when parsed is {
        Result.ok(value: entries) => {
            let mutable found = false
            let mutable idx = 0
            while idx < entries.length() {
                if entries[idx].header.typeflag == '0' then {
                    found = true
                    testing.is_true(entries[idx].header.name.length() > 120)
                }
                idx += 1
            }
            testing.is_true(found)
        }
        Result.error(problem: e) => { testing.fail("gnu longname failed: " + e.message) }
    }
    let pax_data = bytes.from_string("20 path=foo/bar.txt\n10 size=5\n11 mtime=1\n")
    let pax_header = TarHeader(typeflag: 'x', name: "PaxHeaders", linkname: "", size: bytes.length(pax_data), mode: 0, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 2, xattrs: [])
    let file_header = TarHeader(typeflag: '0', name: "short", linkname: "", size: 5, mode: 420, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 2, xattrs: [])
    let mutable w = tar.new_writer()
    let w1 = tar.writer_write_header(w, pax_header)
    let w2 = tar.writer_write(w, pax_data)
    let w3 = tar.writer_write_header(w, file_header)
    let w4 = tar.writer_write(w, bytes.from_string("hello"))
    let closed = tar.writer_close(w)
    let mutable pax_archive = bytes.new()
    when closed is {
        Result.ok(value: raw) => { pax_archive = raw }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let pax_parsed = tar.reader_read_all(pax_archive)
    when pax_parsed is {
        Result.ok(value: entries) => {
            let mutable found = false
            let mutable idx = 0
            while idx < entries.length() {
                if entries[idx].header.typeflag == '0' then {
                    found = true
                    testing.equal(entries[idx].header.name, "foo/bar.txt")
                    testing.equal(entries[idx].header.format, 2)
                }
                idx += 1
            }
            testing.is_true(found)
        }
        Result.error(problem: e) => { testing.fail("pax failed: " + e.message) }
    }
    write_string("tar_pax_test ok\n")
}
