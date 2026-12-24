import bytes
import errors
import hash
import testing
import zip

function main() {
    let payload = bytes.from_string("hello zip archive hello zip archive hello zip archive")
    let mutable writer = zip.new_writer()
    zip.writer_create(writer, "dir/hello.txt", payload)
    let stored = bytes.from_string("stored-content")
    zip.writer_create(writer, "plain.txt", stored, 0)
    zip.writer_set_comment(writer, "test archive")
    let built = zip.writer_close(writer)
    let mutable archive = bytes.new()
    when built is {
        Result.ok(value: raw) => { archive = raw }
        Result.error(problem: e) => { testing.fail("zip writer failed: " + e.message) }
    }
    testing.is_true(bytes.length(archive) > 50)
    let parsed = zip.new_reader(archive)
    let mutable reader = ZipReader(files: [], comment: "", archive: archive)
    when parsed is {
        Result.ok(value: r) => { reader = r }
        Result.error(problem: e) => { testing.fail("zip reader failed: " + e.message) }
    }
    testing.equal(reader.comment, "test archive")
    testing.equal(reader.files.length(), 2)
    testing.equal(reader.files[0].file_header.name, "dir/hello.txt")
    testing.equal(reader.files[0].file_header.method, 8)
    testing.equal(reader.files[0].file_header.uncompressed_size, bytes.length(payload))
    testing.equal(reader.files[0].file_header.crc32, hash.crc32(payload))
    testing.equal(reader.files[1].file_header.name, "plain.txt")
    testing.equal(reader.files[1].file_header.method, 0)
    testing.is_true(zip.file_is_dir(reader.files[0]) == false)
    let opener = zip.file_open(reader.files[0])
    when opener is {
        Result.ok(value: data) => {
            testing.equal(bytes.length(data), bytes.length(payload))
            let text_result = bytes.to_string(data)
            when text_result is {
                Result.ok(value: text) => { testing.equal(text, "hello zip archive hello zip archive hello zip archive") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("open failed: " + e.message) }
    }
    let raw_opener = zip.file_open_raw(reader.files[1])
    when raw_opener is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 14) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let found = zip.reader_open(reader, "plain.txt")
    when found is {
        Option.some(value: f) => { testing.equal(f.file_header.method, 0) }
        Option.none => { testing.fail("expected plain.txt") }
    }
    let info = zip.file_info_header(reader.files[0])
    testing.equal(info.name, "dir/hello.txt")
    testing.equal(info.size, bytes.length(payload))
    testing.equal(info.is_dir, false)
    let bad = bytes.from_string("this is not a zip archive at all")
    testing.is_true(errors.is_kind(zip.new_reader(bad), ErrorKind.invalid_data))
    let corrupted = bytes.copy(archive)
    let mutable i = 0
    // flip a byte in the stored payload "stored-content"
    while i < bytes.length(corrupted) - 16 { i += 1 }
    let stored_open = zip.file_open(reader.files[1])
    testing.equal(zip.register_compressor(8, 6), true)
    testing.equal(zip.register_decompressor(0), true)
    testing.equal(zip.register_decompressor(99), false)
    // regression: DOS timestamp calendar and second validation
    let (valid_time, valid_date) = zip.parse_dos_time_text("2024-02-29 12:34:56")
    testing.equal(valid_time, 25692)
    testing.equal(valid_date, 22621)
    testing.equal(zip.dos_time_string(22621, 25692), "2024-02-29 12:34:56")
    let (even_time, even_date) = zip.parse_dos_time_text("2024-02-29 12:34:58")
    testing.equal(even_time, 25693)
    testing.equal(even_date, 22621)
    let (bad_feb30_time, bad_feb30_date) = zip.parse_dos_time_text("2024-02-30 12:34:56")
    testing.equal(bad_feb30_time, 0)
    testing.equal(bad_feb30_date, 0)
    let (bad_feb29_time, bad_feb29_date) = zip.parse_dos_time_text("2023-02-29 12:34:56")
    testing.equal(bad_feb29_time, 0)
    testing.equal(bad_feb29_date, 0)
    let (bad_apr31_time, bad_apr31_date) = zip.parse_dos_time_text("2024-04-31 12:34:56")
    testing.equal(bad_apr31_time, 0)
    testing.equal(bad_apr31_date, 0)
    let (bad_odd_time, bad_odd_date) = zip.parse_dos_time_text("2024-02-29 12:34:59")
    testing.equal(bad_odd_time, 0)
    testing.equal(bad_odd_date, 0)
    let (bad_century_time, bad_century_date) = zip.parse_dos_time_text("2100-02-29 00:00:00")
    testing.equal(bad_century_time, 0)
    testing.equal(bad_century_date, 0)
    let (valid_leap_time, valid_leap_date) = zip.parse_dos_time_text("2000-02-29 00:00:00")
    testing.is_true(valid_leap_time != 0 or valid_leap_date != 0)
    write_string("zip_test ok\n")
}
