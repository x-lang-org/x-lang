import bytes
import compression
import errors
import filesystem
import flate
import gzip
import hash
import lzw
import path
import strings
import tar
import testing
import zip
import zlib

function zero_bytes(size: integer) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < size {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function expect_ok_bytes(result: Result<Bytes, Error>, label: string) -> Bytes {
    let mutable out = bytes.new()
    when result is {
        Result.ok(value: data) => { out = data }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return out
}

function expect_ok_integer(result: Result<integer, Error>, label: string) -> integer {
    let mutable out = 0
    when result is {
        Result.ok(value: n) => { out = n }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return out
}

function expect_ok_lzw_reader(result: Result<LzwReader, Error>, label: string) -> LzwReader {
    when result is {
        Result.ok(value: reader) => { return reader }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return LzwReader(data: bytes.new(), order: 0, lit_width: 8, position: 0, bit_buffer: 0, bit_count: 0, clear_code: 256, eoi_code: 257, next_code: 258, width: 9, dictionary: [], output: bytes.new(), done: false, closed: false)
}

function expect_ok_zip_reader(result: Result<ZipReader, Error>, label: string) -> ZipReader {
    when result is {
        Result.ok(value: reader) => { return reader }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return ZipReader(files: [], comment: "", archive: bytes.new())
}

function expect_bytes_eq(actual: Bytes, expected: Bytes, label: string) {
    if bytes.length(actual) != bytes.length(expected) then {
        testing.fail(label + ": length " + string(bytes.length(actual)) + " != " + string(bytes.length(expected)))
    }
    let mutable i = 0
    while i < bytes.length(expected) {
        let a = _runtime_bytes_get(actual, i) & 255
        let e = _runtime_bytes_get(expected, i) & 255
        if a != e then {
            testing.fail(label + ": byte " + string(i) + " differs")
        }
        i += 1
    }
}

function expect_bytes_text(actual: Bytes, expected: string, label: string) {
    let converted = bytes.to_string(actual)
    when converted is {
        Result.ok(value: text) => { testing.equal(text, expected) }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function lzw_pack_codes(codes: [integer], width: integer, order: integer) -> Bytes {
    let out = bytes.new()
    let mutable bit_buffer = 0
    let mutable bit_count = 0
    let mask = (1 << width) - 1
    let mutable i = 0
    while i < codes.length() {
        let code = codes[i] & mask
        if order == 0 then {
            bit_buffer = bit_buffer | (code << bit_count)
            bit_count += width
            while bit_count >= 8 {
                bytes.append(out, bit_buffer & 255)
                bit_buffer = bit_buffer >> 8
                bit_count -= 8
            }
        } else {
            bit_buffer = (bit_buffer << width) | code
            bit_count += width
            while bit_count >= 8 {
                let shift = bit_count - 8
                bytes.append(out, (bit_buffer >> shift) & 255)
                if shift == 0 then { bit_buffer = 0 } else { bit_buffer = bit_buffer & ((1 << shift) - 1) }
                bit_count -= 8
            }
        }
        i += 1
    }
    if bit_count > 0 then {
        if order == 1 then {
            bytes.append(out, (bit_buffer << (8 - bit_count)) & 255)
        } else {
            bytes.append(out, bit_buffer & 255)
        }
    }
    return out
}

function lzw_roundtrip_data(width: integer, order: integer, size: integer) -> Bytes {
    let limit = (1 << width) - 1
    let data = bytes.new()
    let mutable i = 0
    let mutable state = 1
    while i < size {
        state = (state * 17 + 5) & 255
        bytes.append(data, state & limit)
        i += 1
    }
    let mutable writer = lzw.new_writer(order, width)
    let first = expect_ok_bytes(lzw.writer_write(writer, data), "lzw write")
    let second = expect_ok_bytes(lzw.writer_close(writer), "lzw close")
    let stream = bytes.new()
    bytes.append_bytes(stream, first)
    bytes.append_bytes(stream, second)
    let decoded = expect_ok_bytes(lzw.decode_all(stream, order, width), "lzw decode")
    expect_bytes_eq(decoded, data, "lzw roundtrip " + string(width) + "/" + string(order))
    if bytes.length(data) > 0 then {
        let too_small = lzw.decode_all(stream, order, width, bytes.length(data) - 1)
        testing.is_true(errors.is_kind(too_small, ErrorKind.out_of_range))
    }
    return stream
}

function tar_test_header(typeflag: character, name: string, size: integer, format: integer) -> TarHeader {
    return TarHeader(typeflag: typeflag, name: name, linkname: "", size: size, mode: 420, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: format, xattrs: [])
}

function tar_archive_one(header: TarHeader, data: Bytes, label: string) -> [TarReadEntry] {
    let mutable writer = tar.new_writer()
    let wh = tar.writer_write_header(writer, header)
    when wh is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(label + " header: " + e.message) }
    }
    if bytes.length(data) > 0 then {
        let ww = tar.writer_write(writer, data)
        when ww is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { testing.fail(label + " write: " + e.message) }
        }
    }
    let archive = expect_ok_bytes(tar.writer_close(writer), label + " close")
    let mutable entries: [TarReadEntry] = []
    when tar.reader_read_all(archive) is {
        Result.ok(value: list) => { entries = list }
        Result.error(problem: e) => { testing.fail(label + " read: " + e.message) }
    }
    return entries
}

function test_zip_core() {
    let payload = bytes.from_string("zip offset payload zip offset payload")
    let mutable writer = zip.new_writer()
    zip.writer_set_offset(writer, 100)
    zip.writer_create(writer, "stored.txt", payload, 0)
    let archive = expect_ok_bytes(zip.writer_close(writer), "zip offset close")
    let prefix = zero_bytes(100)
    bytes.set(prefix, 0, 65)
    let combined = bytes.new()
    bytes.append_bytes(combined, prefix)
    bytes.append_bytes(combined, archive)
    let parsed = expect_ok_zip_reader(zip.new_reader(combined), "zip offset parse")
    let mutable reader = parsed
    testing.equal(reader.files.length(), 1)
    testing.equal(reader.files[0].file_header.name, "stored.txt")
    testing.is_true(zip.file_data_offset(reader.files[0]) >= 100)
    expect_bytes_eq(expect_ok_bytes(zip.file_open(reader.files[0]), "zip offset open"), payload, "zip offset payload")

    let mutable neg = zip.new_writer()
    zip.writer_set_offset(neg, -4)
    zip.writer_create(neg, "a.txt", bytes.from_string("a"), 0)
    let neg_archive = expect_ok_bytes(zip.writer_close(neg), "zip negative offset close")
    let neg_parsed = expect_ok_zip_reader(zip.new_reader(neg_archive), "zip negative offset parse")
    testing.equal(neg_parsed.files.length(), 1)

    let mutable late = zip.new_writer()
    zip.writer_create(late, "a.txt", bytes.from_string("a"), 0)
    zip.writer_set_offset(late, 64)
    let late_archive = expect_ok_bytes(zip.writer_close(late), "zip late offset close")
    let late_parsed = expect_ok_zip_reader(zip.new_reader(late_archive), "zip late offset parse")
    testing.equal(late_parsed.files.length(), 1)
    testing.equal(zip.file_data_offset(late_parsed.files[0]), 30 + 5)

    let mutable state_writer = zip.new_writer()
    testing.equal(expect_ok_integer(zip.writer_flush(state_writer), "zip flush"), 0)
    zip.writer_create(state_writer, "one.txt", payload)
    let written = expect_ok_bytes(zip.writer_write(state_writer, bytes.from_string(" tail")), "zip writer write")
    testing.equal(bytes.length(written), 5)
    let built = expect_ok_bytes(zip.writer_close(state_writer), "zip state close")
    testing.is_true(errors.is_kind(zip.writer_close(state_writer), ErrorKind.invalid_state))
    testing.is_true(errors.is_kind(zip.writer_flush(state_writer), ErrorKind.invalid_state))
    testing.is_true(errors.is_kind(zip.writer_write(state_writer, bytes.from_string("x")), ErrorKind.invalid_state))
    testing.is_true(errors.is_kind(zip.writer_create_header(state_writer, reader.files[0].file_header, bytes.new()), ErrorKind.invalid_state))
    testing.is_true(errors.is_kind(zip.writer_add_fs(state_writer, ["missing-path"]), ErrorKind.invalid_state))
    let built_parsed = expect_ok_zip_reader(zip.new_reader(built), "zip built parse")
    testing.equal(built_parsed.files.length(), 1)
    let built_open = expect_ok_bytes(zip.file_open(built_parsed.files[0]), "zip built open")
    expect_bytes_text(built_open, "zip offset payload zip offset payload tail", "zip writer append")

    let corrupted = bytes.copy(built)
    let data_offset = zip.file_data_offset(built_parsed.files[0])
    let old_byte = _runtime_bytes_get(corrupted, data_offset) & 255
    bytes.set(corrupted, data_offset, (old_byte ^ 1) & 255)
    let corrupted_parsed = expect_ok_zip_reader(zip.new_reader(corrupted), "zip corrupted parse")
    let bad_open = zip.file_open(corrupted_parsed.files[0])
    testing.is_true(errors.is_kind(bad_open, ErrorKind.invalid_data))

    let mutable bad_writer = zip.new_writer()
    zip.writer_create(bad_writer, "bad.bin", payload, 99)
    testing.is_true(errors.is_kind(zip.writer_close(bad_writer), ErrorKind.unsupported))

    zip.reader_close(reader)
    expect_bytes_eq(expect_ok_bytes(zip.file_open(reader.files[0]), "zip close open"), payload, "zip memory close")
}

function test_flate_zlib() {
    let sample = bytes.from_string("flate zlib streaming sample flate zlib streaming sample flate zlib streaming sample")
    let deflated = expect_ok_bytes(flate.compress(sample, 6), "flate compress")
    expect_bytes_eq(expect_ok_bytes(flate.decompress(deflated), "flate decompress"), sample, "flate roundtrip")
    expect_bytes_eq(expect_ok_bytes(flate.decompress(deflated, bytes.length(sample)), "flate exact limit"), sample, "flate exact limit")
    testing.is_true(errors.is_kind(flate.decompress(deflated, bytes.length(sample) - 1), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(flate.decompress(deflated, -1), ErrorKind.invalid_input))

    let reader = flate.new_reader(deflated)
    let first = expect_ok_bytes(flate.reader_read(reader), "flate reader read")
    expect_bytes_eq(first, sample, "flate reader data")
    testing.equal(bytes.length(expect_ok_bytes(flate.reader_read(reader), "flate reader eof")), 0)

    let byte_reader = flate.new_reader(deflated)
    let mutable i = 0
    while i < bytes.length(sample) {
        let value = expect_ok_integer(flate.reader_read_byte(byte_reader), "flate read_byte")
        testing.equal(value, _runtime_bytes_get(sample, i) & 255)
        i += 1
    }
    testing.is_true(errors.is_kind(flate.reader_read_byte(byte_reader), ErrorKind.not_found))
    let bad_reader = flate.new_reader(bytes.from_string("not deflate"))
    testing.is_true(errors.is_error(flate.reader_read(bad_reader)))
    let reset_reader = flate.reset_reader(deflated)
    expect_bytes_eq(expect_ok_bytes(flate.reader_read(reset_reader), "flate reset reader"), sample, "flate reset reader data")

    let mutable writer = flate.new_writer(5)
    expect_ok_integer(flate.writer_write(writer, sample), "flate writer write")
    testing.equal(expect_ok_integer(flate.writer_flush(writer), "flate writer flush"), 0)
    let raw = expect_ok_bytes(flate.writer_close(writer), "flate writer close")
    expect_bytes_eq(expect_ok_bytes(flate.decompress(raw), "flate writer decompress"), sample, "flate writer data")
    testing.equal(bytes.length(expect_ok_bytes(flate.writer_close(writer), "flate second close")), 0)
    testing.is_true(errors.is_kind(flate.writer_write(writer, sample), ErrorKind.invalid_state))
    testing.is_true(errors.is_kind(flate.writer_flush(writer), ErrorKind.invalid_state))
    let replacement = bytes.from_string("replacement data")
    let _reset_writer = flate.writer_reset(writer, replacement)
    testing.equal(writer.level, 5)
    expect_ok_integer(flate.writer_write(writer, bytes.from_string(" plus")), "flate reset write")
    let reset_raw = expect_ok_bytes(flate.writer_close(writer), "flate reset close")
    expect_bytes_eq(expect_ok_bytes(flate.decompress(reset_raw), "flate reset decompress"), bytes.from_string("replacement data plus"), "flate reset data")
    let _level_writer = flate.writer_reset(writer, bytes.new(), 2)
    testing.equal(writer.level, 2)

    let zipped = expect_ok_bytes(zlib.compress(sample, 6), "zlib compress")
    expect_bytes_eq(expect_ok_bytes(zlib.decompress(zipped), "zlib decompress"), sample, "zlib roundtrip")
    testing.is_true(errors.is_kind(zlib.decompress(zipped, bytes.length(sample) - 1), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(zlib.decompress(zipped, -1), ErrorKind.invalid_input))
    let zreader = zlib.new_reader(zipped)
    expect_bytes_eq(expect_ok_bytes(zlib.reader_read(zreader), "zlib reader"), sample, "zlib reader data")
    testing.equal(bytes.length(expect_ok_bytes(zlib.reader_read(zreader), "zlib reader eof")), 0)
    let zbad = bytes.copy(zipped)
    bytes.set(zbad, bytes.length(zbad) - 1, (_runtime_bytes_get(zbad, bytes.length(zbad) - 1) ^ 1) & 255)
    testing.is_true(errors.is_kind(zlib.decompress(zbad), ErrorKind.invalid_data))
    let zreset = zlib.reset_reader(zipped)
    expect_bytes_eq(expect_ok_bytes(zlib.reader_read(zreset), "zlib reset reader"), sample, "zlib reset reader data")

    let mutable zwriter = zlib.new_writer(4)
    expect_ok_integer(zlib.writer_write(zwriter, sample), "zlib writer write")
    testing.equal(expect_ok_integer(zlib.writer_flush(zwriter), "zlib writer flush"), 0)
    let zraw = expect_ok_bytes(zlib.writer_close(zwriter), "zlib writer close")
    expect_bytes_eq(expect_ok_bytes(zlib.decompress(zraw), "zlib writer decompress"), sample, "zlib writer data")
    testing.equal(bytes.length(expect_ok_bytes(zlib.writer_close(zwriter), "zlib second close")), 0)
    testing.is_true(errors.is_kind(zlib.writer_write(zwriter, sample), ErrorKind.invalid_state))
    testing.is_true(errors.is_kind(zlib.writer_flush(zwriter), ErrorKind.invalid_state))
    let _zreset_writer = zlib.writer_reset(zwriter, bytes.from_string("zlib reset"))
    testing.equal(zwriter.level, 4)
    let zreset_raw = expect_ok_bytes(zlib.writer_close(zwriter), "zlib reset close")
    expect_bytes_text(expect_ok_bytes(zlib.decompress(zreset_raw), "zlib reset decompress"), "zlib reset", "zlib reset data")
}

function test_gzip_core() {
    let first = bytes.from_string("gzip member one ")
    let second = bytes.from_string("gzip member two")
    let part1 = expect_ok_bytes(gzip.compress(first, 6), "gzip compress one")
    let part2 = expect_ok_bytes(gzip.compress(second, 6), "gzip compress two")
    let combined = bytes.new()
    bytes.append_bytes(combined, part1)
    bytes.append_bytes(combined, part2)
    expect_bytes_eq(expect_ok_bytes(gzip.decompress(combined), "gzip multistream"), bytes.from_string("gzip member one gzip member two"), "gzip multistream data")
    testing.is_true(errors.is_kind(gzip.decompress(combined, 17), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(gzip.decompress(combined, -1), ErrorKind.invalid_input))

    let mreader = gzip.new_reader(combined)
    expect_bytes_eq(expect_ok_bytes(gzip.reader_read(mreader), "gzip reader multistream"), bytes.from_string("gzip member one gzip member two"), "gzip reader multistream data")
    testing.equal(bytes.length(expect_ok_bytes(gzip.reader_read(mreader), "gzip reader eof")), 0)
    gzip.reader_close(mreader)
    testing.is_true(errors.is_kind(gzip.reader_read(mreader), ErrorKind.invalid_state))
    let mutistate = gzip.new_reader(combined)
    gzip.reader_set_multistream(mutistate, false)
    expect_bytes_eq(expect_ok_bytes(gzip.reader_read(mutistate), "gzip single member"), first, "gzip single member data")
    let reopened = gzip.reader_reset(mutistate, part2)
    testing.equal(gzip.reader_multistream(reopened), true)
    expect_bytes_eq(expect_ok_bytes(gzip.reader_read(reopened), "gzip reset read"), second, "gzip reset data")
    gzip.reader_close(reopened)
    testing.is_true(errors.is_kind(gzip.reader_read(reopened), ErrorKind.invalid_state))

    let corrupt_trailer = bytes.copy(part1)
    bytes.set(corrupt_trailer, bytes.length(corrupt_trailer) - 1, (_runtime_bytes_get(corrupt_trailer, bytes.length(corrupt_trailer) - 1) ^ 1) & 255)
    testing.is_true(errors.is_kind(gzip.decompress(corrupt_trailer), ErrorKind.invalid_data))
    let corrupt_crc = bytes.copy(part1)
    bytes.set(corrupt_crc, bytes.length(corrupt_crc) - 8, (_runtime_bytes_get(corrupt_crc, bytes.length(corrupt_crc) - 8) ^ 1) & 255)
    testing.is_true(errors.is_kind(gzip.decompress(corrupt_crc), ErrorKind.invalid_data))
    let reserved = bytes.copy(part1)
    bytes.set(reserved, 3, 32)
    testing.is_true(errors.is_kind(gzip.parse_header(reserved), ErrorKind.invalid_data))
    let bad_magic = bytes.copy(part1)
    bytes.set(bad_magic, 0, 0)
    testing.is_true(errors.is_kind(gzip.parse_header(bad_magic), ErrorKind.invalid_data))

    let extra = bytes.new()
    bytes.append(extra, 1)
    bytes.append(extra, 2)
    bytes.append(extra, 3)
    let mutable writer = gzip.new_writer(6)
    writer.header = GzipHeader(comment: "writer note", extra: extra, mod_time: "123456789", name: "gzip-name.txt", os: 3)
    expect_ok_integer(gzip.writer_write(writer, first), "gzip writer write")
    testing.equal(expect_ok_integer(gzip.writer_flush(writer), "gzip writer flush"), 0)
    let raw = expect_ok_bytes(gzip.writer_close(writer), "gzip writer close")
    expect_bytes_eq(expect_ok_bytes(gzip.decompress(raw), "gzip writer decompress"), first, "gzip writer data")
    let parsed = gzip.parse_header(raw)
    when parsed is {
        Result.ok(value: pair) => {
            let (header, offset) = pair
            testing.equal(header.comment, "writer note")
            testing.equal(header.name, "gzip-name.txt")
            testing.equal(header.mod_time, "123456789")
            testing.equal(header.os, 3)
            testing.equal(bytes.length(header.extra), 3)
            testing.is_true(offset > 10)
        }
        Result.error(problem: e) => { testing.fail("gzip parse header: " + e.message) }
    }
    testing.equal(bytes.length(expect_ok_bytes(gzip.writer_close(writer), "gzip second close")), 0)
    testing.is_true(errors.is_kind(gzip.writer_write(writer, first), ErrorKind.invalid_state))
    testing.is_true(errors.is_kind(gzip.writer_flush(writer), ErrorKind.invalid_state))
    let _reset_writer = gzip.writer_reset(writer, second)
    testing.equal(writer.header.name, "gzip-name.txt")
    expect_ok_integer(gzip.writer_write(writer, bytes.from_string(" plus")), "gzip reset write")
    let reset_raw = expect_ok_bytes(gzip.writer_close(writer), "gzip reset close")
    expect_bytes_text(expect_ok_bytes(gzip.decompress(reset_raw), "gzip reset decompress"), "gzip member two plus", "gzip reset data")

    let huge_extra = zero_bytes(70000)
    let mutable huge_writer = gzip.new_writer()
    huge_writer.header = GzipHeader(comment: "", extra: huge_extra, mod_time: "", name: "", os: 255)
    testing.is_true(errors.is_kind(gzip.writer_close(huge_writer), ErrorKind.invalid_input))

    let empty_deflate = expect_ok_bytes(compression.deflate(bytes.new(), 6), "gzip empty deflate")
    let header = bytes.new()
    bytes.append(header, 31)
    bytes.append(header, 139)
    bytes.append(header, 8)
    bytes.append(header, 2)
    bytes.append(header, 0)
    bytes.append(header, 0)
    bytes.append(header, 0)
    bytes.append(header, 0)
    bytes.append(header, 0)
    bytes.append(header, 255)
    let crc16 = hash.crc32(header) & 65535
    bytes.append(header, crc16 & 255)
    bytes.append(header, (crc16 >> 8) & 255)
    bytes.append_bytes(header, empty_deflate)
    compression.append_u32_le(header, 0)
    compression.append_u32_le(header, 0)
    testing.is_true(errors.is_ok(gzip.parse_header(header)))
    expect_bytes_text(expect_ok_bytes(gzip.decompress(header), "gzip header crc decompress"), "", "gzip header crc data")
    let bad_header_crc = bytes.copy(header)
    bytes.set(bad_header_crc, 10, (_runtime_bytes_get(bad_header_crc, 10) ^ 1) & 255)
    testing.is_true(errors.is_kind(gzip.parse_header(bad_header_crc), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(gzip.decompress(bad_header_crc), ErrorKind.invalid_data))
}

function test_lzw_core() {
    let mutable width = 2
    while width <= 8 {
        let lsb = lzw_roundtrip_data(width, 0, 600)
        if bytes.length(lsb) > 0 then {
            testing.is_true(errors.is_kind(lzw.decode_all(lsb, 0, width, -1), ErrorKind.invalid_input))
        }
        let msb = lzw_roundtrip_data(width, 1, 600)
        testing.is_true(bytes.length(msb) > 0)
        width += 1
    }
    let _large = lzw_roundtrip_data(8, 0, 20000)

    let chunk1 = bytes.new()
    let chunk2 = bytes.new()
    let mutable x = 0
    while x < 200 {
        bytes.append(chunk1, (x * 7 + 3) & 15)
        bytes.append(chunk2, (x * 5 + 1) & 15)
        x += 1
    }
    let expected = bytes.new()
    bytes.append_bytes(expected, chunk1)
    bytes.append_bytes(expected, chunk2)
    let mutable order = 0
    while order <= 1 {
        let mutable sw = lzw.new_writer(order, 4)
        let out1 = expect_ok_bytes(lzw.writer_write(sw, chunk1), "lzw split first")
        let out2 = expect_ok_bytes(lzw.writer_write(sw, chunk2), "lzw split second")
        let out3 = expect_ok_bytes(lzw.writer_close(sw), "lzw split close")
        let stream = bytes.new()
        bytes.append_bytes(stream, out1)
        bytes.append_bytes(stream, out2)
        bytes.append_bytes(stream, out3)
        expect_bytes_eq(expect_ok_bytes(lzw.decode_all(stream, order, 4), "lzw split decode"), expected, "lzw split roundtrip")
        order += 1
    }

    let malformed = lzw_pack_codes([256, 300], 9, 0)
    testing.is_true(errors.is_kind(lzw.decode_all(malformed, 0, 8), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(lzw.decode_all(bytes.new(), 0, 8), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(lzw.decode_all(bytes.new(), 9, 8), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(lzw.decode_all(bytes.new(), 0, 1), ErrorKind.invalid_input))

    let data = bytes.from_string("reader reset data reader reset data")
    let mutable rw = lzw.new_writer(0, 8)
    let stream = bytes.new()
    bytes.append_bytes(stream, expect_ok_bytes(lzw.writer_write(rw, data), "lzw reader stream write"))
    bytes.append_bytes(stream, expect_ok_bytes(lzw.writer_close(rw), "lzw reader stream close"))
    let mutable reader = expect_ok_lzw_reader(lzw.new_reader(stream, 0, 8), "lzw new reader")
    expect_bytes_eq(expect_ok_bytes(lzw.reader_read(reader), "lzw reader read"), data, "lzw reader data")
    expect_bytes_eq(expect_ok_bytes(lzw.reader_read(reader), "lzw reader eof"), bytes.new(), "lzw reader eof")
    lzw.reader_close(reader)
    testing.is_true(errors.is_kind(lzw.reader_read(reader), ErrorKind.invalid_state))
    let reset_stream = lzw_pack_codes([256, 65, 257], 9, 0)
    let reset = lzw.reader_reset(reader, reset_stream)
    expect_bytes_text(expect_ok_bytes(lzw.reader_read(reset), "lzw reset reader"), "A", "lzw reset reader data")

    let mutable bad_width = lzw.new_writer(0, 4)
    let bad_input = bytes.new()
    bytes.append(bad_input, 16)
    testing.is_true(errors.is_kind(lzw.writer_write(bad_width, bad_input), ErrorKind.invalid_input))
    let mutable closed_writer = lzw.new_writer(0, 8)
    expect_ok_bytes(lzw.writer_write(closed_writer, data), "lzw writer write")
    expect_ok_bytes(lzw.writer_close(closed_writer), "lzw writer close")
    testing.is_true(errors.is_kind(lzw.writer_write(closed_writer, data), ErrorKind.invalid_state))
    testing.equal(bytes.length(expect_ok_bytes(lzw.writer_close(closed_writer), "lzw writer second close")), 0)
    let _lzw_reset = lzw.writer_reset(closed_writer, 1, 8)
    let reset_out = expect_ok_bytes(lzw.writer_write(closed_writer, bytes.from_string("ok")), "lzw writer reset write")
    let reset_close = expect_ok_bytes(lzw.writer_close(closed_writer), "lzw writer reset close")
    let reset_data = bytes.new()
    bytes.append_bytes(reset_data, reset_out)
    bytes.append_bytes(reset_data, reset_close)
    expect_bytes_text(expect_ok_bytes(lzw.decode_all(reset_data, 1, 8), "lzw writer reset decode"), "ok", "lzw writer reset data")
}

function test_tar_core() {
    let long_name = strings.repeat("segment/", 16) + "long-file.txt"
    let file_data = bytes.from_string("gnu long name payload")
    let gnu_header = tar_test_header('0', long_name, bytes.length(file_data), 3)
    let gnu_entries = tar_archive_one(gnu_header, file_data, "tar gnu long")
    testing.equal(gnu_entries.length(), 1)
    testing.equal(gnu_entries[0].header.name, long_name)
    testing.equal(gnu_entries[0].header.format, 3)
    expect_bytes_eq(gnu_entries[0].data, file_data, "tar gnu data")

    let long_link = strings.repeat("target/", 18) + "end"
    let link_header = TarHeader(typeflag: '2', name: "link", linkname: long_link, size: 0, mode: 511, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 3, xattrs: [])
    let link_entries = tar_archive_one(link_header, bytes.new(), "tar gnu link")
    testing.equal(link_entries.length(), 1)
    testing.equal(link_entries[0].header.linkname, long_link)
    testing.equal(link_entries[0].header.format, 3)

    let split_name = strings.repeat("p", 110) + "/" + strings.repeat("s", 80)
    testing.equal(tar.ustar_split_index(split_name), 110)
    let split_header = tar_test_header('0', split_name, 0, 4)
    let split_entries = tar_archive_one(split_header, bytes.new(), "tar ustar split")
    testing.equal(split_entries.length(), 1)
    testing.equal(split_entries[0].header.name, split_name)
    testing.equal(split_entries[0].header.format, 4)
    let edge_split = strings.repeat("e", 155) + "/" + strings.repeat("f", 100)
    testing.equal(edge_split.length(), 256)
    testing.equal(tar.ustar_split_index(edge_split), 155)
    let edge_header = tar_test_header('0', edge_split, 0, 4)
    let edge_entries = tar_archive_one(edge_header, bytes.new(), "tar ustar edge")
    testing.equal(edge_entries[0].header.name, edge_split)

    let auto_long = strings.repeat("z", 140)
    let auto_header = tar_test_header('0', auto_long, 0, 0)
    let auto_entries = tar_archive_one(auto_header, bytes.new(), "tar auto pax")
    testing.equal(auto_entries[0].header.name, auto_long)
    testing.equal(auto_entries[0].header.format, 2)
    testing.is_true(auto_entries[0].header.pax_records.length() > 0)

    let payload = bytes.from_string("pax payload")
    let pax_records: [TarPaxRecord] = [
        TarPaxRecord(key: "path", value: "pax/real.txt"),
        TarPaxRecord(key: "linkpath", value: "pax/link-target"),
        TarPaxRecord(key: "uname", value: "pax-user"),
        TarPaxRecord(key: "gname", value: "pax-group"),
        TarPaxRecord(key: "gid", value: "99"),
        TarPaxRecord(key: "mtime", value: "123456"),
    ]
    let xattrs: [TarPaxRecord] = [TarPaxRecord(key: "user.test", value: "attr-value")]
    let pax_header = TarHeader(typeflag: '0', name: "fallback.txt", linkname: "orig-link", size: bytes.length(payload), mode: 420, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "1700000001", change_time: "1700000002", devmajor: 0, devminor: 0, pax_records: pax_records, format: 2, xattrs: xattrs)
    let pax_entries = tar_archive_one(pax_header, payload, "tar pax records")
    testing.equal(pax_entries.length(), 1)
    testing.equal(pax_entries[0].header.name, "pax/real.txt")
    testing.equal(pax_entries[0].header.linkname, "pax/link-target")
    testing.equal(pax_entries[0].header.uname, "pax-user")
    testing.equal(pax_entries[0].header.gname, "pax-group")
    testing.equal(pax_entries[0].header.gid, 99)
    testing.equal(pax_entries[0].header.mod_time, "123456")
    testing.equal(pax_entries[0].header.access_time, "1700000001")
    testing.equal(pax_entries[0].header.change_time, "1700000002")
    testing.equal(pax_entries[0].header.format, 2)
    testing.equal(pax_entries[0].header.xattrs.length(), 1)
    testing.equal(pax_entries[0].header.xattrs[0].key, "user.test")
    testing.equal(pax_entries[0].header.xattrs[0].value, "attr-value")
    expect_bytes_eq(pax_entries[0].data, payload, "tar pax data")

    let global_payload = bytes.from_string(tar.pax_record("uname", "global-user"))
    let global_header = TarHeader(typeflag: 'g', name: "GlobalHead.0", linkname: "", size: bytes.length(global_payload), mode: 0, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 2, xattrs: [])
    let mutable gw = tar.new_writer()
    when tar.writer_write_header(gw, global_header) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("tar global header: " + e.message) }
    }
    when tar.writer_write(gw, global_payload) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("tar global write: " + e.message) }
    }
    let file_header = tar_test_header('0', "global-file.txt", 0, 4)
    when tar.writer_write_header(gw, file_header) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("tar global file header: " + e.message) }
    }
    let global_archive = expect_ok_bytes(tar.writer_close(gw), "tar global close")
    let mutable global_entries: [TarReadEntry] = []
    when tar.reader_read_all(global_archive) is {
        Result.ok(value: entries) => { global_entries = entries }
        Result.error(problem: e) => { testing.fail("tar global parse: " + e.message) }
    }
    testing.equal(global_entries.length(), 1)
    testing.equal(global_entries[0].header.uname, "global-user")

    testing.is_true(errors.is_kind(tar.parse_pax_records(bytes.from_string("15 path=foo.txt"), 0, 15), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(tar.parse_pax_records(bytes.from_string("9 =value\n"), 0, 9), ErrorKind.invalid_data))
    let bad_pax_data = bytes.from_string("15 path=foo.txt")
    let bad_pax_header = TarHeader(typeflag: 'x', name: "PaxHeaders", linkname: "", size: bytes.length(bad_pax_data), mode: 0, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 2, xattrs: [])
    let bad_pax_archive = bytes.new()
    let mutable bpw = tar.new_writer()
    when tar.writer_write_header(bpw, bad_pax_header) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when tar.writer_write(bpw, bad_pax_data) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let normal_header = tar_test_header('0', "after.txt", 0, 4)
    when tar.writer_write_header(bpw, normal_header) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    bytes.append_bytes(bad_pax_archive, expect_ok_bytes(tar.writer_close(bpw), "tar bad pax close"))
    testing.is_true(errors.is_kind(tar.reader_read_all(bad_pax_archive), ErrorKind.invalid_data))

    let block = zero_bytes(512)
    tar.put_string(block, 0, 100, "signed.txt")
    tar.put_string(block, 100, 8, "0000644\x00")
    tar.put_string(block, 108, 8, "0000000\x00")
    tar.put_string(block, 116, 8, "0000000\x00")
    tar.put_string(block, 124, 12, "00000000000\x00")
    tar.put_string(block, 136, 12, "00000000000\x00")
    bytes.set(block, 156, '0' as integer)
    tar.put_string(block, 257, 6, "ustar\x00")
    tar.put_string(block, 263, 2, "00")
    bytes.set(block, 500, 233)
    let mutable ci = 148
    while ci < 156 {
        bytes.set(block, ci, 32)
        ci += 1
    }
    let mutable unsigned_sum = 0
    let mutable signed_sum = 0
    let mutable bi = 0
    while bi < 512 {
        let value = _runtime_bytes_get(block, bi) & 255
        unsigned_sum += value
        if value >= 128 then { signed_sum += value - 256 } else { signed_sum += value }
        bi += 1
    }
    testing.is_true(unsigned_sum != signed_sum)
    tar.put_string(block, 148, 8, tar.octal_field(signed_sum, 8))
    let signed_archive = bytes.new()
    bytes.append_bytes(signed_archive, block)
    bytes.append_bytes(signed_archive, zero_bytes(1024))
    let mutable signed_entries: [TarReadEntry] = []
    when tar.reader_read_all(signed_archive) is {
        Result.ok(value: entries) => { signed_entries = entries }
        Result.error(problem: e) => { testing.fail("tar signed checksum: " + e.message) }
    }
    testing.equal(signed_entries.length(), 1)
    testing.equal(signed_entries[0].header.name, "signed.txt")
    let wrong_block = bytes.copy(block)
    tar.put_string(wrong_block, 148, 8, tar.octal_field(signed_sum + 1, 8))
    let wrong_archive = bytes.new()
    bytes.append_bytes(wrong_archive, wrong_block)
    bytes.append_bytes(wrong_archive, zero_bytes(1024))
    testing.is_true(errors.is_kind(tar.reader_read_all(wrong_archive), ErrorKind.invalid_data))

    let mutable fw = tar.new_writer()
    let partial_header = tar_test_header('0', "partial.txt", 5, 4)
    when tar.writer_write_header(fw, partial_header) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when tar.writer_write(fw, bytes.from_string("ab")) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(tar.writer_flush(fw), ErrorKind.invalid_data))
    when tar.writer_write(fw, bytes.from_string("cde")) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(expect_ok_integer(tar.writer_flush(fw), "tar flush complete"), 0)
    let partial_archive = expect_ok_bytes(tar.writer_close(fw), "tar partial close")
    testing.is_true(errors.is_kind(tar.writer_flush(fw), ErrorKind.invalid_state))
    testing.equal(bytes.length(expect_ok_bytes(tar.writer_close(fw), "tar second close")), 0)
    let too_long_write = tar.writer_write(fw, bytes.from_string("x"))
    testing.is_true(errors.is_kind(too_long_write, ErrorKind.invalid_state))
    let too_long_header = tar.writer_write_header(fw, tar_test_header('0', "x", 0, 4))
    testing.is_true(errors.is_kind(too_long_header, ErrorKind.invalid_state))
    when tar.reader_read_all(partial_archive) is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 1)
            expect_bytes_text(entries[0].data, "abcde", "tar partial data")
        }
        Result.error(problem: e) => { testing.fail("tar partial parse: " + e.message) }
    }
    let mutable val_writer = tar.new_writer()
    let negative = tar_test_header('0', "neg", -1, 4)
    testing.is_true(errors.is_error(tar.writer_write_header(val_writer, negative)))
    let too_long_ustar = tar_test_header('0', strings.repeat("x", 101), 0, 4)
    testing.is_true(errors.is_kind(tar.writer_write_header(val_writer, too_long_ustar), ErrorKind.invalid_input))
    let gnu_bad_user = TarHeader(typeflag: '0', name: "u", linkname: "", size: 0, mode: 420, uid: 0, gid: 0, uname: strings.repeat("u", 33), gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 3, xattrs: [])
    testing.is_true(errors.is_kind(tar.writer_write_header(val_writer, gnu_bad_user), ErrorKind.invalid_input))
}

function test_add_fs() {
    let mutable base = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: directory) => { base = directory }
        Result.error(problem: e) => { testing.fail("temp dir: " + e.message) }
    }
    let sub = path.join([base, "sub"])
    let deep = path.join([sub, "deep"])
    let empty = path.join([base, "empty"])
    when filesystem.create_directories(deep) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("mkdir: " + e.message) }
    }
    when filesystem.create_directory(empty) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("mkdir empty: " + e.message) }
    }
    when filesystem.write_text(path.join([base, "a.txt"]), "alpha") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("write a: " + e.message) }
    }
    when filesystem.write_text(path.join([sub, "b.txt"]), "beta") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("write b: " + e.message) }
    }
    when filesystem.write_text(path.join([deep, "c.txt"]), "gamma") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("write c: " + e.message) }
    }

    let mutable zw = zip.new_writer()
    let added = expect_ok_integer(zip.writer_add_fs(zw, [base]), "zip add_fs")
    testing.equal(added, 7)
    let zarchive = expect_ok_bytes(zip.writer_close(zw), "zip add_fs close")
    let zparsed = expect_ok_zip_reader(zip.new_reader(zarchive), "zip add_fs parse")
    testing.equal(zparsed.files.length(), 7)
    let mutable found_a = false
    let mutable found_b = false
    let mutable found_c = false
    let mutable dir_entries = 0
    let mutable i = 0
    while i < zparsed.files.length() {
        let file = zparsed.files[i]
        let name = file.file_header.name
        if zip.file_is_dir(file) then {
            dir_entries += 1
            testing.is_true(name.length() > 0 and name[name.length() - 1] == '/')
        } else if strings.ends_with(name, "/a.txt") then {
            found_a = true
            expect_bytes_text(expect_ok_bytes(zip.file_open(file), "zip add_fs a"), "alpha", "zip add_fs a data")
        } else if strings.ends_with(name, "/sub/b.txt") then {
            found_b = true
            expect_bytes_text(expect_ok_bytes(zip.file_open(file), "zip add_fs b"), "beta", "zip add_fs b data")
        } else if strings.ends_with(name, "/sub/deep/c.txt") then {
            found_c = true
            expect_bytes_text(expect_ok_bytes(zip.file_open(file), "zip add_fs c"), "gamma", "zip add_fs c data")
        }
        i += 1
    }
    testing.is_true(found_a)
    testing.is_true(found_b)
    testing.is_true(found_c)
    testing.equal(dir_entries, 4)

    let mutable direct_zip = zip.new_writer()
    let direct_path = path.join([base, "a.txt"])
    testing.equal(expect_ok_integer(zip.writer_add_fs(direct_zip, [direct_path]), "zip add_fs direct"), 1)
    let direct_archive = expect_ok_bytes(zip.writer_close(direct_zip), "zip add_fs direct close")
    let direct_parsed = expect_ok_zip_reader(zip.new_reader(direct_archive), "zip add_fs direct parse")
    testing.equal(direct_parsed.files.length(), 1)
    testing.is_true(strings.ends_with(direct_parsed.files[0].file_header.name, "/a.txt"))
    expect_bytes_text(expect_ok_bytes(zip.file_open(direct_parsed.files[0]), "zip add_fs direct open"), "alpha", "zip add_fs direct data")
    let mutable zip_missing = zip.new_writer()
    testing.is_true(errors.is_error(zip.writer_add_fs(zip_missing, [path.join([base, "missing.txt"])])))
    testing.is_true(errors.is_kind(zip.writer_add_fs(zip_missing, ["."]), ErrorKind.invalid_input))

    let mutable tw = tar.new_writer()
    let tar_added = expect_ok_integer(tar.writer_add_fs(tw, [base]), "tar add_fs")
    testing.equal(tar_added, 7)
    let tarchive = expect_ok_bytes(tar.writer_close(tw), "tar add_fs close")
    let mutable tentries: [TarReadEntry] = []
    when tar.reader_read_all(tarchive) is {
        Result.ok(value: entries) => { tentries = entries }
        Result.error(problem: e) => { testing.fail("tar add_fs parse: " + e.message) }
    }
    testing.equal(tentries.length(), 7)
    let mutable tfound_a = false
    let mutable tfound_b = false
    let mutable tfound_c = false
    let mutable tdirs = 0
    let mutable ti = 0
    while ti < tentries.length() {
        let entry = tentries[ti]
        let name = entry.header.name
        if entry.header.typeflag == '5' then {
            tdirs += 1
            testing.is_true(name.length() > 0 and name[name.length() - 1] == '/')
        } else if strings.ends_with(name, "/a.txt") then {
            tfound_a = true
            expect_bytes_text(entry.data, "alpha", "tar add_fs a data")
        } else if strings.ends_with(name, "/sub/b.txt") then {
            tfound_b = true
            expect_bytes_text(entry.data, "beta", "tar add_fs b data")
        } else if strings.ends_with(name, "/sub/deep/c.txt") then {
            tfound_c = true
            expect_bytes_text(entry.data, "gamma", "tar add_fs c data")
        }
        ti += 1
    }
    testing.is_true(tfound_a)
    testing.is_true(tfound_b)
    testing.is_true(tfound_c)
    testing.equal(tdirs, 4)
    let mutable tar_missing = tar.new_writer()
    testing.is_true(errors.is_error(tar.writer_add_fs(tar_missing, [path.join([base, "missing.txt"])])))
    testing.is_true(errors.is_kind(tar.writer_add_fs(tar_missing, ["."]), ErrorKind.invalid_input))

    when filesystem.remove_all(base) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("cleanup: " + e.message) }
    }
}

function main() {
    test_zip_core()
    test_flate_zlib()
    test_gzip_core()
    test_lzw_core()
    test_tar_core()
    test_add_fs()
    write_string("compression_hardening_test ok\n")
}
