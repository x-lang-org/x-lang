module zip

import bytes
import compression
import errors
import filesystem
import hash
import path
import strings

// ZIP archive reader and writer (archive/zip): end-of-central-directory parsing,
// central/local file headers, store and DEFLATE methods, CRC-32 verification,
// and archive construction with standard headers.

record ZipFileHeader {
    creator_version: integer,
    reader_version: integer,
    flags: integer,
    method: integer,
    modified_time: integer,
    modified_date: integer,
    crc32: integer,
    compressed_size: integer,
    compressed_size64: integer,
    uncompressed_size: integer,
    uncompressed_size64: integer,
    name: string,
    extra: Bytes,
    comment: string,
    non_utf8: boolean,
    external_attrs: integer,
    modified_text: string,
}

record ZipFile {
    file_header: ZipFileHeader,
    archive: Bytes,
    data_offset: integer,
    modified: string,
}

record ZipReader {
    files: [ZipFile],
    comment: string,
    archive: Bytes,
}

record ZipWriteEntry {
    name: string,
    data: Bytes,
    method: integer,
    comment: string,
    modified_time: integer,
    modified_date: integer,
}

record ZipWriter {
    entries: [ZipWriteEntry],
    comment: string,
    level: integer,
    offset: integer,
    closed: boolean,
}

record ZipFileInfo {
    name: string,
    size: integer,
    mode: integer,
    is_dir: boolean,
}

function zip_format_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function zip_algorithm_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.unsupported, message: message)
}

function zip_checksum_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function zip_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return bytes.at(data, offset) & 255
}

function zip_u16(data: Bytes, offset: integer) -> integer {
    return zip_u8(data, offset) | (zip_u8(data, offset + 1) << 8)
}

function zip_u32(data: Bytes, offset: integer) -> integer {
    return zip_u8(data, offset) | (zip_u8(data, offset + 1) << 8) | (zip_u8(data, offset + 2) << 16) | (zip_u8(data, offset + 3) << 24)
}

function zip_append_u16(out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
}

function zip_append_u32(out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
}

function zip_text(data: Bytes, offset: integer, length: integer) -> string {
    if offset < 0 or length < 0 or offset + length > bytes.length(data) then { return "" }
    let converted = bytes.to_string(bytes.slice(data, offset, offset + length))
    when converted is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function zip_find_eocd(data: Bytes) -> integer {
    let total = bytes.length(data)
    if total < 22 then { return -1 }
    let start = total - 22
    let min_start = start - 65535
    let mutable lowest = min_start
    if lowest < 0 then { lowest = 0 }
    let mutable i = start
    while i >= lowest {
        if zip_u32(data, i) == 0x06054b50 then {
            let comment_len = zip_u16(data, i + 20)
            if i + 22 + comment_len <= total then { return i }
        }
        i -= 1
    }
    return -1
}

function zip_parse_file(data: Bytes, entry_offset: integer) -> Result<ZipFile, Error> {
    let total = bytes.length(data)
    if entry_offset < 0 or entry_offset + 46 > total then {
        return Result.error(problem: zip_format_error("zip: central directory entry out of range"))
    }
    if zip_u32(data, entry_offset) != 0x02014b50 then {
        return Result.error(problem: zip_format_error("zip: bad central directory signature"))
    }
    let creator_version = zip_u16(data, entry_offset + 4)
    let reader_version = zip_u16(data, entry_offset + 6)
    let flags = zip_u16(data, entry_offset + 8)
    let method = zip_u16(data, entry_offset + 10)
    let mod_time = zip_u16(data, entry_offset + 12)
    let mod_date = zip_u16(data, entry_offset + 14)
    let crc = zip_u32(data, entry_offset + 16)
    let comp_size = zip_u32(data, entry_offset + 20)
    let uncomp_size = zip_u32(data, entry_offset + 24)
    let name_len = zip_u16(data, entry_offset + 28)
    let extra_len = zip_u16(data, entry_offset + 30)
    let comment_len = zip_u16(data, entry_offset + 32)
    let disk_start = zip_u16(data, entry_offset + 34)
    let external_attrs = zip_u32(data, entry_offset + 38)
    let local_offset = zip_u32(data, entry_offset + 42)
    let name_offset = entry_offset + 46
    let extra_offset = name_offset + name_len
    let comment_offset = extra_offset + extra_len
    if comment_offset + comment_len > total then {
        return Result.error(problem: zip_format_error("zip: truncated central directory entry"))
    }
    let name = zip_text(data, name_offset, name_len)
    let mutable extra = bytes.new()
    if extra_len > 0 then { extra = bytes.slice(data, extra_offset, extra_offset + extra_len) }
    let comment = zip_text(data, comment_offset, comment_len)
    let non_utf8 = (flags & 2048) == 0
    if local_offset + 30 > total or zip_u32(data, local_offset) != 0x04034b50 then {
        return Result.error(problem: zip_format_error("zip: bad local file header"))
    }
    let local_name_len = zip_u16(data, local_offset + 26)
    let local_extra_len = zip_u16(data, local_offset + 28)
    let data_offset = local_offset + 30 + local_name_len + local_extra_len
    if data_offset + comp_size > total then {
        return Result.error(problem: zip_format_error("zip: file data out of range"))
    }
    let block = bytes.slice(data, data_offset, data_offset + comp_size)
    let header = ZipFileHeader(
        creator_version: creator_version, reader_version: reader_version,
        flags: flags, method: method, modified_time: mod_time, modified_date: mod_date,
        crc32: crc, compressed_size: comp_size, compressed_size64: comp_size,
        uncompressed_size: uncomp_size, uncompressed_size64: uncomp_size,
        name: name, extra: extra, comment: comment, non_utf8: non_utf8,
        external_attrs: external_attrs, modified_text: zip_dos_time_string(mod_date, mod_time))
    return Result.ok(value: ZipFile(file_header: header, archive: block, data_offset: data_offset, modified: zip_dos_time_string(mod_date, mod_time)))
}

function zip_dos_time_string(date: integer, time: integer) -> string {
    let year = 1980 + ((date >> 9) & 127)
    let month = (date >> 5) & 15
    let day = date & 31
    let hour = (time >> 11) & 31
    let minute = (time >> 5) & 63
    let second = (time & 31) * 2
    return string(year) + "-" + strings_pad_left(string(month), 2, "0") + "-" + strings_pad_left(string(day), 2, "0") + " " + strings_pad_left(string(hour), 2, "0") + ":" + strings_pad_left(string(minute), 2, "0") + ":" + strings_pad_left(string(second), 2, "0")
}

function zip_new_reader(data: Bytes) -> Result<ZipReader, Error> {
    let eocd = zip_find_eocd(data)
    if eocd < 0 then {
        return Result.error(problem: zip_format_error("zip: not a valid zip archive"))
    }
    let entries_disk = zip_u16(data, eocd + 8)
    let entries_total = zip_u16(data, eocd + 10)
    let cd_size = zip_u32(data, eocd + 12)
    let cd_offset = zip_u32(data, eocd + 16)
    let comment_len = zip_u16(data, eocd + 20)
    if entries_disk != entries_total then {
        return Result.error(problem: zip_format_error("zip: multi-disk archives are not supported"))
    }
    if cd_offset + cd_size > eocd or cd_offset + cd_size > bytes.length(data) then {
        return Result.error(problem: zip_format_error("zip: central directory out of range"))
    }
    let mutable files: [ZipFile] = []
    let mutable pos = cd_offset
    let mutable i = 0
    while i < entries_total {
        let parsed = zip_parse_file(data, pos)
        when parsed is {
            Result.ok(value: file) => {
                files.push(file)
                let name_len = zip_u16(data, pos + 28)
                let extra_len = zip_u16(data, pos + 30)
                let comment_length = zip_u16(data, pos + 32)
                pos += 46 + name_len + extra_len + comment_length
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    let comment = zip_text(data, eocd + 22, comment_len)
    return Result.ok(value: ZipReader(files: files, comment: comment, archive: data))
}

function zip_file_open(file: ZipFile) -> Result<Bytes, Error> {
    return zip_decode_entry(file.archive, file.file_header)
}

function zip_file_open_raw(file: ZipFile) -> Result<Bytes, Error> {
    return Result.ok(value: bytes.copy(file.archive))
}

function zip_decode_entry(compressed: Bytes, header: ZipFileHeader) -> Result<Bytes, Error> {
    if (header.flags & 33) != 0 then {
        return Result.error(problem: zip_algorithm_error("zip: encrypted or patched entries are not supported"))
    }
    let mutable raw = bytes.new()
    if header.method == 0 then {
        raw = bytes.copy(compressed)
    } else if header.method == 8 then {
        let inflated = compression_inflate(compressed, 67108864)
        when inflated is {
            Result.ok(value: out) => { raw = out }
            Result.error(problem: e) => { return Result.error(problem: zip_format_error("zip: deflate failed: " + e.message)) }
        }
    } else {
        return Result.error(problem: zip_algorithm_error("zip: unsupported compression method " + string(header.method)))
    }
    if bytes.length(raw) != header.uncompressed_size then {
        return Result.error(problem: zip_format_error("zip: uncompressed size mismatch"))
    }
    if hash.crc32(raw) != header.crc32 then {
        return Result.error(problem: zip_checksum_error("zip: checksum mismatch"))
    }
    return Result.ok(value: raw)
}

function zip_reader_file(reader: ZipReader, index: integer) -> Option<ZipFile> {
    if index < 0 or index >= reader.files.length() then { return Option.none }
    return Option.some(value: reader.files[index])
}

function zip_reader_open(reader: ZipReader, name: string) -> Option<ZipFile> {
    let mutable i = 0
    while i < reader.files.length() {
        if reader.files[i].file_header.name == name then {
            return Option.some(value: reader.files[i])
        }
        i += 1
    }
    return Option.none
}

function zip_open_reader(path: string) -> Result<ZipReader, Error> {
    let loaded = filesystem.read_bytes(path)
    when loaded is {
        Result.ok(value: data) => { return zip_new_reader(data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zip_format_error("zip: failed to read file"))
}

function zip_file_info_header(file: ZipFile) -> ZipFileInfo {
    let name = file.file_header.name
    let length = name.length()
    let mutable is_dir = false
    if length > 0 and name[length - 1] == '/' then { is_dir = true }
    return ZipFileInfo(name: name, size: file.file_header.uncompressed_size, mode: 0, is_dir: is_dir)
}


function zip_new_writer() -> ZipWriter {
    return ZipWriter(entries: [], comment: "", level: 6, offset: 0, closed: false)
}

function zip_writer_set_comment(mutable writer: ZipWriter, comment: string) -> unit {
    writer.comment = comment
}

function zip_writer_create(mutable writer: ZipWriter, name: string, data: Bytes, method: integer = -1) {
    let mutable entry_method = method
    if entry_method < 0 then { entry_method = 8 }
    writer.entries.push(ZipWriteEntry(name: name, data: bytes.copy(data), method: entry_method, comment: "", modified_time: 0, modified_date: 0))
}

function zip_writer_write(mutable writer: ZipWriter, data: Bytes) -> Result<Bytes, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "zip: writer is closed"))
    }
    if writer.entries.length() == 0 then {
        return Result.error(problem: zip_format_error("zip: writer has no open entry"))
    }
    let index = writer.entries.length() - 1
    let entry = writer.entries[index]
    bytes.append_bytes(entry.data, data)
    return Result.ok(value: data)
}

function zip_writer_close(writer: ZipWriter) -> Result<Bytes, Error> {
    let mutable w = writer
    if w.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "zip: writer closed twice"))
    }
    let base_offset = w.offset
    if base_offset < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zip: writer offset must not be negative"))
    }
    let out = bytes.new()
    let mutable central: [ZipLocalRecord] = []
    let mutable i = 0
    while i < w.entries.length() {
        let entry = w.entries[i]
        let offset = base_offset + bytes.length(out)
        let name_bytes = bytes.from_string(entry.name)
        let mutable method = entry.method
        let mutable payload = bytes.new()
        if method == 0 then {
            payload = entry.data
        } else if method == 8 then {
            let deflated = compression_deflate(entry.data, w.level)
            when deflated is {
                Result.ok(value: raw) => { payload = raw }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            return Result.error(problem: zip_algorithm_error("zip: unsupported compression method"))
        }
        let crc = hash.crc32(entry.data)
        zip_append_u32(out, 0x04034b50)
        zip_append_u16(out, 20)
        zip_append_u16(out, 2048)
        zip_append_u16(out, method)
        zip_append_u16(out, entry.modified_time)
        zip_append_u16(out, entry.modified_date)
        zip_append_u32(out, crc)
        zip_append_u32(out, bytes.length(payload))
        zip_append_u32(out, bytes.length(entry.data))
        zip_append_u16(out, name_bytes.length())
        zip_append_u16(out, 0)
        bytes.append_bytes(out, name_bytes)
        bytes.append_bytes(out, payload)
        central.push(ZipLocalRecord(name_bytes: name_bytes, name: entry.name, method: method, crc: crc, comp_size: bytes.length(payload), uncomp_size: bytes.length(entry.data), offset: offset, mod_time: entry.modified_time, mod_date: entry.modified_date, comment: entry.comment))
        i += 1
    }
    let cd_offset = bytes.length(out)
    let mutable c = 0
    while c < central.length() {
        let rec = central[c]
        let comment_bytes = bytes.from_string(rec.comment)
        zip_append_u32(out, 0x02014b50)
        zip_append_u16(out, 20)
        zip_append_u16(out, 20)
        zip_append_u16(out, 2048)
        zip_append_u16(out, rec.method)
        zip_append_u16(out, rec.mod_time)
        zip_append_u16(out, rec.mod_date)
        zip_append_u32(out, rec.crc)
        zip_append_u32(out, rec.comp_size)
        zip_append_u32(out, rec.uncomp_size)
        zip_append_u16(out, rec.name_bytes.length())
        zip_append_u16(out, 0)
        zip_append_u16(out, comment_bytes.length())
        zip_append_u16(out, 0)
        zip_append_u16(out, 0)
        zip_append_u32(out, 0)
        zip_append_u32(out, rec.offset)
        bytes.append_bytes(out, rec.name_bytes)
        bytes.append_bytes(out, comment_bytes)
        c += 1
    }
    let cd_size = bytes.length(out) - cd_offset
    let comment_bytes = bytes.from_string(w.comment)
    zip_append_u32(out, 0x06054b50)
    zip_append_u16(out, 0)
    zip_append_u16(out, 0)
    zip_append_u16(out, central.length())
    zip_append_u16(out, central.length())
    zip_append_u32(out, cd_size)
    zip_append_u32(out, base_offset + cd_offset)
    zip_append_u16(out, comment_bytes.length())
    bytes.append_bytes(out, comment_bytes)
    w.closed = true
    return Result.ok(value: out)
}

record ZipLocalRecord {
    name_bytes: Bytes,
    name: string,
    method: integer,
    crc: integer,
    comp_size: integer,
    uncomp_size: integer,
    offset: integer,
    mod_time: integer,
    mod_date: integer,
    comment: string,
}


function zip_file_is_dir(file: ZipFile) -> boolean {
    let name = file.file_header.name
    let length = name.length()
    if length > 0 and name[length - 1] == '/' then { return true }
    return false
}

function zip_err_algorithm() -> Error { return zip_algorithm_error("zip: unsupported compression method") }
function zip_err_checksum() -> Error { return zip_checksum_error("zip: checksum mismatch") }
function zip_err_format() -> Error { return zip_format_error("zip: not a valid zip file") }
function zip_err_insecure_path() -> Error { return errors.new(kind: ErrorKind.invalid_input, message: "zip: insecure path") }

function zip_file_header_file_info(header: ZipFileHeader) -> ZipFileInfo {
    let name = header.name
    let length = name.length()
    let mutable is_dir = false
    if length > 0 and name[length - 1] == '/' then { is_dir = true }
    return ZipFileInfo(name: name, size: header.uncompressed_size, mode: 0, is_dir: is_dir)
}



function zip_reader_register_decompressor(mutable reader: ZipReader, method: integer) -> boolean {
    return zip_register_decompressor(method)
}

function zip_writer_register_compressor(mutable writer: ZipWriter, method: integer) -> boolean {
    return zip_register_compressor(method, writer.level)
}

function zip_writer_create_header(mutable writer: ZipWriter, header: ZipFileHeader, data: Bytes) -> Result<Bytes, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "zip: writer is closed"))
    }
    let method = header.method
    if method != 0 and method != 8 then {
        return Result.error(problem: zip_algorithm_error("zip: unsupported compression method"))
    }
    writer.entries.push(ZipWriteEntry(name: header.name, data: bytes.copy(data), method: method, comment: header.comment, modified_time: header.modified_time, modified_date: header.modified_date))
    return Result.ok(value: bytes.new())
}

function zip_writer_create_raw(mutable writer: ZipWriter, header: ZipFileHeader, compressed: Bytes) -> Result<Bytes, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "zip: writer is closed"))
    }
    if header.method != 0 then {
        return Result.error(problem: zip_algorithm_error("zip: CreateRaw requires Store method"))
    }
    return zip_writer_create_header(writer, header, compressed)
}

// Copies an existing archive entry into the writer, preserving its header
// fields, comments and modification time while re-encoding the payload with
// the entry's compression method.
function zip_writer_copy(mutable writer: ZipWriter, file: ZipFile) -> Result<Bytes, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "zip: writer is closed"))
    }
    let opened = zip_file_open(file)
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            let mutable method = file.file_header.method
            if method != 0 and method != 8 then { method = 8 }
            writer.entries.push(ZipWriteEntry(name: file.file_header.name, data: bytes.copy(data), method: method, comment: file.file_header.comment, modified_time: file.file_header.modified_time, modified_date: file.file_header.modified_date))
            return Result.ok(value: bytes.new())
        }
    }
    return Result.error(problem: zip_format_error("zip: copy failed"))
}

function zip_writer_flush(mutable writer: ZipWriter) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "zip: writer is closed"))
    }
    return Result.ok(value: 0)
}

// SetOffset records the absolute byte offset at which this zip section will
// be embedded.  Local header offsets and the central-directory offset written
// by writer_close are then relative to that base.  As in Go archive/zip, it
// must be called before any entries are created; negative offsets are rejected
// (the call is a no-op for invalid state or offsets).
function zip_writer_set_offset(mutable writer: ZipWriter, offset: integer) -> unit {
    if writer.closed or offset < 0 or writer.entries.length() > 0 then {
        return
    }
    writer.offset = offset
}

function zip_archive_path(source: string) -> string {
    let cleaned = path.to_slash(path.clean(source))
    let mutable text = cleaned
    while text.length() > 1 and text[text.length() - 1] == '/' {
        text = text[from 0 until text.length() - 1]
    }
    return text
}

function zip_add_fs_entry(mutable writer: ZipWriter, name: string, source: string, is_directory: boolean) -> Result<unit, Error> {
    if is_directory then {
        let mutable dir_name = name
        if dir_name.length() == 0 or dir_name[dir_name.length() - 1] != '/' then {
            dir_name = dir_name + "/"
        }
        zip_writer_create(writer, dir_name, bytes.new(), 0)
        return Result.ok(value: ())
    }
    let loaded = filesystem.read_bytes(source)
    when loaded is {
        Result.ok(value: content) => {
            zip_writer_create(writer, name, content)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zip_format_error("zip: failed to read file"))
}

function zip_writer_add_fs(mutable writer: ZipWriter, names: [string]) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "zip: writer is closed"))
    }
    let mutable count = 0
    let mutable index = 0
    while index < names.length() {
        let source = names[index]
        let archive_name = zip_archive_path(source)
        if archive_name.length() == 0 or archive_name == "." then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zip: invalid filesystem path"))
        }
        let metadata = filesystem.metadata(source)
        when metadata is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: info) => {
                if info.is_directory then {
                    zip_writer_create(writer, archive_name + "/", bytes.new(), 0)
                    count += 1
                    let walked = filesystem.walk(source)
                    when walked is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: paths) => {
                            let mutable path_index = 0
                            while path_index < paths.length() {
                                let child = paths[path_index]
                                let child_name = zip_archive_path(child)
                                let child_meta = filesystem.metadata(child)
                                when child_meta is {
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                    Result.ok(value: child_info) => {
                                        let added = zip_add_fs_entry(writer, child_name, child, child_info.is_directory)
                                        when added is {
                                            Result.ok(value: ignored) => { count += 1 }
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                        }
                                    }
                                }
                                path_index += 1
                            }
                        }
                    }
                } else {
                    let added = zip_add_fs_entry(writer, archive_name, source, false)
                    when added is {
                        Result.ok(value: ignored) => { count += 1 }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
            }
        }
        index += 1
    }
    return Result.ok(value: count)
}

function zip_parse_dos_time_text(time: string) -> (integer, integer) {
    // Parses "YYYY-MM-DD HH:MM:SS" (the format produced by zip_dos_time_string)
    // into DOS time/date words.  Returns (0, 0) when the text is malformed.
    if time.length() != 19 then { return (0, 0) }
    if time[4] != '-' or time[7] != '-' or time[10] != ' ' or time[13] != ':' or time[16] != ':' then {
        return (0, 0)
    }
    let mutable parts: [integer] = []
    let mutable i = 0
    let mutable current = 0
    while i < time.length() {
        let code = time[i] as integer
        if code >= 48 and code <= 57 then {
            current = current * 10 + (code - 48)
        } else {
            parts.push(current)
            current = 0
        }
        i += 1
    }
    parts.push(current)
    if parts.length() != 6 then { return (0, 0) }
    let year = parts[0]
    let month = parts[1]
    let day = parts[2]
    let hour = parts[3]
    let minute = parts[4]
    let second = parts[5]
    if year < 1980 or year > 2107 or month < 1 or month > 12 or day < 1 or day > 31 then { return (0, 0) }
    let is_leap = (year % 4 == 0 and year % 100 != 0) or year % 400 == 0
    let mutable max_day = 31
    if month == 4 or month == 6 or month == 9 or month == 11 then { max_day = 30 }
    if month == 2 then {
        if is_leap then { max_day = 29 } else { max_day = 28 }
    }
    if day > max_day then { return (0, 0) }
    if hour > 23 or minute > 59 or second > 59 or second % 2 != 0 then { return (0, 0) }
    let dos_time = (hour << 11) | (minute << 5) | (second / 2)
    let dos_date = ((year - 1980) << 9) | (month << 5) | day
    return (dos_time, dos_date)
}

function zip_file_set_mod_time(mutable file: ZipFile, time: string) -> unit {
    file.modified = time
    let parsed = zip_parse_dos_time_text(time)
    let (dos_time, dos_date) = parsed
    if dos_time != 0 or dos_date != 0 then {
        file.file_header.modified_time = dos_time
        file.file_header.modified_date = dos_date
        file.file_header.modified_text = time
    }
}

function zip_file_set_mode(mutable file: ZipFile, mode: integer) -> unit {
    file.file_header.external_attrs = (mode & 65535) << 16
}

function zip_file_mod_time(file: ZipFile) -> string {
    return file.modified
}

function zip_file_mode(file: ZipFile) -> integer {
    return (file.file_header.external_attrs >> 16) & 65535
}

function zip_file_file_info(file: ZipFile) -> ZipFileInfo {
    return zip_file_info_header(file)
}

function zip_file_data_offset(file: ZipFile) -> integer {
    return file.data_offset
}

function zip_file_header_set_mod_time(mutable header: ZipFileHeader, time: string) -> unit {
    let parsed = zip_parse_dos_time_text(time)
    let (dos_time, dos_date) = parsed
    if dos_time != 0 or dos_date != 0 then {
        header.modified_time = dos_time
        header.modified_date = dos_date
        header.modified_text = time
    }
}

function zip_file_header_set_mode(mutable header: ZipFileHeader, mode: integer) {
    header.external_attrs = (mode & 65535) << 16
}

function zip_file_header_mod_time(header: ZipFileHeader) -> string {
    return zip_dos_time_string(header.modified_date, header.modified_time)
}

function zip_file_header_mode(header: ZipFileHeader) -> integer {
    return (header.external_attrs >> 16) & 65535
}

function zip_file_header_reader_file_info(header: ZipFileHeader) -> ZipFileInfo {
    let name = header.name
    let length = name.length()
    let mutable is_dir = false
    if length > 0 and name[length - 1] == '/' then { is_dir = true }
    return ZipFileInfo(name: name, size: header.uncompressed_size, mode: (header.external_attrs >> 16) & 65535, is_dir: is_dir)
}

// ZipReader holds a fully materialized in-memory archive (zip_open_reader reads
// the complete file into Bytes and closes the OS handle inside the runtime), so
// Close releases the materialized archive rather than an OS handle.  Records
// are reference values, so clearing archive marks this reader closed without
// adding a field that would break the public ZipReader literal constructor.
// The parsed ZipFile metadata remains readable (each entry owns its own block
// slice), matching Go's Reader.File after ReadCloser.Close; raw archive access
// via zip_reader_reader returns empty bytes for a closed reader.
constant ZIP_READER_CLOSED_MARKER = "zip:closed"

function zip_reader_close(reader: ZipReader) -> unit {
    let mutable r = reader
    r.archive = bytes.from_string(ZIP_READER_CLOSED_MARKER)
}

function zip_reader_is_closed(reader: ZipReader) -> boolean {
    return bytes.length(reader.archive) == ZIP_READER_CLOSED_MARKER.length() and bytes.equal(reader.archive, bytes.from_string(ZIP_READER_CLOSED_MARKER))
}

function zip_reader_reader(reader: ZipReader) -> Bytes {
    if zip_reader_is_closed(reader) then { return bytes.new() }
    return bytes.copy(reader.archive)
}

function zip_register_compressor(method: integer, level: integer) -> boolean {
    if method == 0 or method == 8 then { return true }
    return false
}

function zip_register_decompressor(method: integer) -> boolean {
    if method == 0 or method == 8 then { return true }
    return false
}
