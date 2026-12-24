module tar

constant TAR_FORMAT_UNKNOWN = 0
constant TAR_FORMAT_USTAR = 4
constant TAR_FORMAT_PAX = 2
constant TAR_FORMAT_GNU = 3
constant TAR_TYPE_REG = 48
constant TAR_TYPE_REGA = 0
constant TAR_TYPE_LINK = 49
constant TAR_TYPE_SYMLINK = 50
constant TAR_TYPE_CHAR = 51
constant TAR_TYPE_BLOCK = 52
constant TAR_TYPE_DIR = 53
constant TAR_TYPE_FIFO = 54
constant TAR_TYPE_CONT = 55
constant TAR_TYPE_XHEADER = 120
constant TAR_TYPE_XGLOBALHEADER = 103
constant TAR_TYPE_GNUSPARSE = 83
constant TAR_TYPE_GNULONGNAME = 76
constant TAR_TYPE_GNULONGLINK = 75

import bytes
import errors
import filesystem
import parse
import path
import strings

// TAR archive reader and writer: USTAR headers, number parsing, checksum
// validation, long names/links (GNU 'L'/'K' and PAX 'x' records) and writer.

record TarHeader {
    typeflag: character,
    name: string,
    linkname: string,
    size: integer,
    mode: integer,
    uid: integer,
    gid: integer,
    uname: string,
    gname: string,
    mod_time: string,
    access_time: string,
    change_time: string,
    devmajor: integer,
    devminor: integer,
    pax_records: [TarPaxRecord],
    format: integer,
    xattrs: [TarPaxRecord],
}

record TarPaxRecord {
    key: string,
    value: string,
}

record TarReadEntry {
    header: TarHeader,
    data: Bytes,
    next_offset: integer,
}

record TarReader {
    archive: Bytes,
    position: integer,
    pending_long_name: string,
    pending_long_link: string,
    current_entry: Option<TarReadEntry>,
    files: [TarReadEntry],
    index: integer,
    pending_pax_records: [TarPaxRecord],
    global_pax_records: [TarPaxRecord],
}

record TarWriteEntry {
    header: TarHeader,
    data: Bytes,
}

record TarWriter {
    entries: [TarWriteEntry],
    closed: boolean,
}

function tar_format_unknown() -> integer { return 0 }
function tar_format_ustar() -> integer { return 4 }
function tar_format_pax() -> integer { return 2 }
function tar_format_gnu() -> integer { return 3 }

function tar_format_string(format: integer) -> string {
    if format == 0 then { return "FormatUnknown" }
    if format == 3 then { return "FormatGNU" }
    if format == 2 then { return "FormatPAX" }
    if format == 4 then { return "FormatUSTAR" }
    if format == 1 then { return "FormatUSTAR" }
    return "FormatUnknown"
}

function tar_data_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function tar_header_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function tar_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return _runtime_bytes_get(data, offset) & 255
}

function tar_field_string(data: Bytes, offset: integer, width: integer) -> string {
    let total = bytes.length(data)
    let mutable end = offset
    let finish = offset + width
    let mutable start = offset
    while start < finish and start < total and tar_u8(data, start) == 0 {
        start += 1
    }
    end = start
    while end < finish and end < total and tar_u8(data, end) != 0 {
        end += 1
    }
    let converted = bytes.to_string(bytes.slice(data, start, end))
    when converted is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function tar_is_octal_digits(text: string) -> boolean {
    if text.length() == 0 then { return false }
    let mutable i = 0
    while i < text.length() {
        let c = text[i] as integer
        if c < 48 or c > 55 then { return false }
        i += 1
    }
    return true
}

function tar_parse_number(data: Bytes, offset: integer, width: integer) -> Result<integer, Error> {
    let first = tar_u8(data, offset)
    if (first & 128) != 0 then {
        // base-256 big-endian binary encoding
        let mutable value = first & 127
        let mutable i = 1
        while i < width {
            value = (value << 8) | tar_u8(data, offset + i)
            i += 1
        }
        return Result.ok(value: value)
    }
    let text = tar_field_string(data, offset, width)
    let trimmed = strings_trim(text)
    if trimmed.length() == 0 then { return Result.ok(value: 0) }
    let parsed = parse.integer(trimmed, 8)
    when parsed is {
        Result.ok(value: value) => { return Result.ok(value: value) }
        Result.error(problem: e) => { return Result.error(problem: tar_header_error("tar: invalid octal number")) }
    }
    return Result.error(problem: tar_header_error("tar: invalid octal number"))
}

function tar_parse_pax_records(data: Bytes, offset: integer, length: integer) -> Result<[TarPaxRecord], Error> {
    let mutable records: [TarPaxRecord] = []
    let mutable pos = offset
    let finish = offset + length
    let total = bytes.length(data)
    if offset < 0 or length < 0 or finish > total then {
        return Result.error(problem: tar_header_error("tar: PAX data out of range"))
    }
    while pos < finish {
        let mutable space = pos
        while space < finish and tar_u8(data, space) != 32 {
            space += 1
        }
        if space >= finish then {
            return Result.error(problem: tar_header_error("tar: malformed PAX record length"))
        }
        let len_text_result = bytes.to_string(bytes.slice(data, pos, space))
        let mutable rec_len = 0
        when len_text_result is {
            Result.ok(value: text) => {
                let parsed = parse.integer(strings_trim(text), 10)
                when parsed is {
                    Result.ok(value: n) => { rec_len = n }
                    Result.error(problem: e) => { return Result.error(problem: tar_header_error("tar: malformed PAX record length")) }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: tar_header_error("tar: malformed PAX record length")) }
        }
        if rec_len < 5 then {
            return Result.error(problem: tar_header_error("tar: malformed PAX record length"))
        }
        let rec_end = pos + rec_len
        if rec_end > finish then {
            return Result.error(problem: tar_header_error("tar: PAX record extends past PAX data"))
        }
        if tar_u8(data, rec_end - 1) != 10 then {
            return Result.error(problem: tar_header_error("tar: PAX record missing trailing newline"))
        }
        // skip "len " and the trailing newline
        let body_start = space + 1
        let mutable eq = body_start
        while eq < rec_end - 1 and tar_u8(data, eq) != 61 {
            eq += 1
        }
        let body_end = rec_end - 1
        if eq >= body_end or eq == body_start then {
            return Result.error(problem: tar_header_error("tar: malformed PAX key=value record"))
        }
        let key_result = bytes.to_string(bytes.slice(data, body_start, eq))
        let val_result = bytes.to_string(bytes.slice(data, eq + 1, body_end))
        let mutable key = ""
        let mutable val = ""
        when key_result is {
            Result.ok(value: text) => { key = text }
            Result.error(problem: e) => { return Result.error(problem: tar_header_error("tar: PAX key is not text")) }
        }
        when val_result is {
            Result.ok(value: text) => { val = text }
            Result.error(problem: e) => { return Result.error(problem: tar_header_error("tar: PAX value is not text")) }
        }
        records.push(TarPaxRecord(key: key, value: val))
        pos = rec_end
    }
    return Result.ok(value: records)
}

function tar_pax_get(records: [TarPaxRecord], key: string) -> Option<string> {
    let mutable i = 0
    while i < records.length() {
        if records[i].key == key then {
            return Option.some(value: records[i].value)
        }
        i += 1
    }
    return Option.none
}

function tar_header_from_block(data: Bytes, offset: integer) -> Result<TarHeader, Error> {
    if offset < 0 or offset + 512 > bytes.length(data) then {
        return Result.error(problem: tar_header_error("tar: header out of range"))
    }
    let mutable expected = tar_parse_number(data, offset + 148, 8)
    let mutable stored = 0
    when expected is {
        Result.ok(value: n) => { stored = n }
        Result.error(problem: e) => {
            // checksum field can have legacy variants; parse permissively
            let text = strings_trim(tar_field_string(data, offset + 148, 8))
            if tar_is_octal_digits(text) then {
                when parse.integer(text, 8) is {
                    Result.ok(value: v) => { stored = v }
                    Result.error(problem: pe) => { return Result.error(problem: tar_header_error("tar: invalid checksum field")) }
                }
            } else {
                return Result.error(problem: tar_header_error("tar: invalid checksum field"))
            }
        }
    }
    let mutable sum = 0
    let mutable signed_sum = 0
    let mutable i = 0
    while i < 512 {
        let mutable byte_value = tar_u8(data, offset + i)
        if i >= 148 and i < 156 then { byte_value = 32 }
        sum += byte_value
        if byte_value >= 128 then { signed_sum += byte_value - 256 } else { signed_sum += byte_value }
        i += 1
    }
    if sum != stored and signed_sum != stored then {
        return Result.error(problem: tar_header_error("tar: invalid header checksum"))
    }
    let mutable name = tar_field_string(data, offset, 100)
    let mutable linkname = tar_field_string(data, offset + 157, 100)
    let size_result = tar_parse_number(data, offset + 124, 12)
    let mutable size = 0
    when size_result is {
        Result.ok(value: n) => { size = n }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mode_result = tar_parse_number(data, offset + 100, 8)
    let mutable mode = 0
    when mode_result is {
        Result.ok(value: n) => { mode = n }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let uid_result = tar_parse_number(data, offset + 108, 8)
    let mutable uid = 0
    when uid_result is {
        Result.ok(value: n) => { uid = n }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let gid_result = tar_parse_number(data, offset + 116, 8)
    let mutable gid = 0
    when gid_result is {
        Result.ok(value: n) => { gid = n }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mtime_result = tar_parse_number(data, offset + 136, 12)
    let mutable mtime = 0
    when mtime_result is {
        Result.ok(value: n) => { mtime = n }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable devmajor = 0
    let mutable devminor = 0
    let mutable uname = tar_field_string(data, offset + 265, 32)
    let mutable gname = tar_field_string(data, offset + 297, 32)
    let mutable access_time = ""
    let mutable change_time = ""
    let prefix = tar_field_string(data, offset + 345, 155)
    let magic = tar_field_string(data, offset + 257, 6)
    let mutable format = 0
    if magic == "ustar" then {
        format = 4
        let mutable dm = 0
        let d1 = tar_parse_number(data, offset + 329, 8)
        when d1 is {
            Result.ok(value: n) => { dm = n }
            Result.error(problem: e) => { }
        }
        devmajor = dm
        let mutable dn = 0
        let d2 = tar_parse_number(data, offset + 337, 8)
        when d2 is {
            Result.ok(value: n) => { dn = n }
            Result.error(problem: e) => { }
        }
        devminor = dn
        if prefix.length() > 0 then { name = prefix + "/" + name }
    } else if magic == "ustar " then {
        format = 3
        let mutable dm = 0
        let d1 = tar_parse_number(data, offset + 329, 8)
        when d1 is {
            Result.ok(value: n) => { dm = n }
            Result.error(problem: e) => { }
        }
        devmajor = dm
        let mutable dn = 0
        let d2 = tar_parse_number(data, offset + 337, 8)
        when d2 is {
            Result.ok(value: n) => { dn = n }
            Result.error(problem: e) => { }
        }
        devminor = dn
        let at = tar_parse_number(data, offset + 345, 12)
        when at is {
            Result.ok(value: n) => { if n != 0 then { access_time = string(n) } }
            Result.error(problem: e) => { }
        }
        let ct = tar_parse_number(data, offset + 357, 12)
        when ct is {
            Result.ok(value: n) => { if n != 0 then { change_time = string(n) } }
            Result.error(problem: e) => { }
        }
    }
    let type_code = tar_u8(data, offset + 156)
    let mutable typeflag = type_code as character
    if typeflag == '\x00' then {
        // TypeRegA is promoted to TypeReg or TypeDir
        let n = name.length()
        if n > 0 and name[n - 1] == '/' then { typeflag = '5' } else { typeflag = '0' }
    }
    let header = TarHeader(
        typeflag: typeflag, name: name, linkname: linkname, size: size, mode: mode,
        uid: uid, gid: gid, uname: uname, gname: gname,
        mod_time: string(mtime), access_time: access_time, change_time: change_time,
        devmajor: devmajor, devminor: devminor, pax_records: [], format: format, xattrs: [])
    return Result.ok(value: header)
}

function tar_round_block(length: integer) -> integer {
    let rem = length % 512
    if rem == 0 then { return length }
    return length + (512 - rem)
}

function tar_new_reader(data: Bytes) -> TarReader {
    return TarReader(archive: data, position: 0, pending_long_name: "", pending_long_link: "", current_entry: Option.none, files: [], index: 0, pending_pax_records: [], global_pax_records: [])
}

function tar_long_name_from_payload(payload: Bytes) -> string {
    let converted = bytes.to_string(bytes.slice(payload, 0, bytes.length(payload)))
    let mutable text = ""
    when converted is {
        Result.ok(value: s) => { text = s }
        Result.error(problem: e) => { return "" }
    }
    let mutable end = text.length()
    while end > 0 and (text[end - 1] == '\x00' or text[end - 1] == '\n') {
        end -= 1
    }
    let mutable out_text = new_string_builder()
    let mutable k = 0
    while k < end {
        out_text.append_char(text[k])
        k += 1
    }
    return out_text.to_string()
}

function tar_merge_pax_header(header: TarHeader, records: [TarPaxRecord], format_value: integer) -> Result<TarHeader, Error> {
    if records.length() == 0 then {
        return Result.ok(value: header)
    }
    let mutable name = header.name
    let mutable linkname = header.linkname
    let mutable uname = header.uname
    let mutable gname = header.gname
    let mutable size = header.size
    let mutable uid = header.uid
    let mutable gid = header.gid
    let mutable mod_time = header.mod_time
    let mutable access_time = header.access_time
    let mutable change_time = header.change_time
    let mutable xattrs: [TarPaxRecord] = []
    let mutable index = 0
    while index < records.length() {
        let item = records[index]
        let key = item.key
        let value = item.value
        if value.length() > 0 then {
            if key == "path" then {
                name = value
            } else if key == "linkpath" then {
                linkname = value
            } else if key == "uname" then {
                uname = value
            } else if key == "gname" then {
                gname = value
            } else if key == "size" then {
                when parse.integer(value, 10) is {
                    Result.ok(value: n) => {
                        if n < 0 then { return Result.error(problem: tar_header_error("tar: negative PAX size")) }
                        size = n
                    }
                    Result.error(problem: e) => { return Result.error(problem: tar_header_error("tar: invalid PAX size")) }
                }
            } else if key == "uid" then {
                when parse.integer(value, 10) is {
                    Result.ok(value: n) => { uid = n }
                    Result.error(problem: e) => { return Result.error(problem: tar_header_error("tar: invalid PAX uid")) }
                }
            } else if key == "gid" then {
                when parse.integer(value, 10) is {
                    Result.ok(value: n) => { gid = n }
                    Result.error(problem: e) => { return Result.error(problem: tar_header_error("tar: invalid PAX gid")) }
                }
            } else if key == "mtime" then {
                mod_time = value
            } else if key == "atime" then {
                access_time = value
            } else if key == "ctime" then {
                change_time = value
            } else if strings_starts_with(key, "SCHILY.xattr.") then {
                let attr_key = key[from 13 until key.length()]
                xattrs.push(TarPaxRecord(key: attr_key, value: value))
            }
        }
        index += 1
    }
    let merged = TarHeader(typeflag: header.typeflag, name: name, linkname: linkname, size: size, mode: header.mode, uid: uid, gid: gid, uname: uname, gname: gname, mod_time: mod_time, access_time: access_time, change_time: change_time, devmajor: header.devmajor, devminor: header.devminor, pax_records: records, format: format_value, xattrs: xattrs)
    return Result.ok(value: merged)
}

function tar_apply_long_name(header: TarHeader, name: string) -> TarHeader {
    return TarHeader(typeflag: header.typeflag, name: name, linkname: header.linkname, size: header.size, mode: header.mode, uid: header.uid, gid: header.gid, uname: header.uname, gname: header.gname, mod_time: header.mod_time, access_time: header.access_time, change_time: header.change_time, devmajor: header.devmajor, devminor: header.devminor, pax_records: header.pax_records, format: header.format, xattrs: header.xattrs)
}

function tar_apply_long_link(header: TarHeader, linkname: string) -> TarHeader {
    return TarHeader(typeflag: header.typeflag, name: header.name, linkname: linkname, size: header.size, mode: header.mode, uid: header.uid, gid: header.gid, uname: header.uname, gname: header.gname, mod_time: header.mod_time, access_time: header.access_time, change_time: header.change_time, devmajor: header.devmajor, devminor: header.devminor, pax_records: header.pax_records, format: header.format, xattrs: header.xattrs)
}

function tar_set_header_format(header: TarHeader, format_value: integer) -> TarHeader {
    return TarHeader(typeflag: header.typeflag, name: header.name, linkname: header.linkname, size: header.size, mode: header.mode, uid: header.uid, gid: header.gid, uname: header.uname, gname: header.gname, mod_time: header.mod_time, access_time: header.access_time, change_time: header.change_time, devmajor: header.devmajor, devminor: header.devminor, pax_records: header.pax_records, format: format_value, xattrs: header.xattrs)
}

function tar_reader_next(mutable reader: TarReader) -> Result<Option<TarReadEntry>, Error> {
    let total = bytes.length(reader.archive)
    while reader.position + 512 <= total {
        let mutable all_zero = true
        let mutable zindex = 0
        while zindex < 512 and all_zero {
            if tar_u8(reader.archive, reader.position + zindex) != 0 then { all_zero = false }
            zindex += 1
        }
        if all_zero then {
            reader.position = total
            return Result.ok(value: Option.none)
        }
        let header_result = tar_header_from_block(reader.archive, reader.position)
        let mutable header = TarHeader(typeflag: '0', name: "", linkname: "", size: 0, mode: 0, uid: 0, gid: 0, uname: "", gname: "", mod_time: "", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 0, xattrs: [])
        when header_result is {
            Result.ok(value: h) => { header = h }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let data_start = reader.position + 512
        if header.typeflag == 'L' or header.typeflag == 'K' or header.typeflag == 'x' or header.typeflag == 'g' then {
            let mutable meta_end = data_start + header.size
            if header.size < 0 or meta_end > total then {
                return Result.error(problem: tar_header_error("tar: unexpected EOF in file data"))
            }
            let meta_payload = bytes.slice(reader.archive, data_start, meta_end)
            reader.position = data_start + tar_round_block(header.size)
            if header.typeflag == 'L' then {
                reader.pending_long_name = tar_long_name_from_payload(meta_payload)
            } else if header.typeflag == 'K' then {
                reader.pending_long_link = tar_long_name_from_payload(meta_payload)
            } else if header.typeflag == 'x' then {
                let recs = tar_parse_pax_records(reader.archive, data_start, header.size)
                when recs is {
                    Result.ok(value: r) => { reader.pending_pax_records = r }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            } else {
                let recs = tar_parse_pax_records(reader.archive, data_start, header.size)
                when recs is {
                    Result.ok(value: r) => { reader.global_pax_records = r }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            continue
        }
        let mutable merged = header
        if reader.global_pax_records.length() > 0 or reader.pending_pax_records.length() > 0 then {
            let mutable combined: [TarPaxRecord] = []
            let mutable gi = 0
            while gi < reader.global_pax_records.length() {
                combined.push(reader.global_pax_records[gi])
                gi += 1
            }
            let mutable pi = 0
            while pi < reader.pending_pax_records.length() {
                combined.push(reader.pending_pax_records[pi])
                pi += 1
            }
            let merged_result = tar_merge_pax_header(header, combined, 2)
            when merged_result is {
                Result.ok(value: h) => { merged = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            reader.pending_pax_records = []
        }
        if reader.pending_long_name.length() > 0 then {
            merged = tar_apply_long_name(merged, reader.pending_long_name)
            if merged.format != 2 then { merged = tar_set_header_format(merged, 3) }
            reader.pending_long_name = ""
        }
        if reader.pending_long_link.length() > 0 then {
            merged = tar_apply_long_link(merged, reader.pending_long_link)
            if merged.format != 2 then { merged = tar_set_header_format(merged, 3) }
            reader.pending_long_link = ""
        }
        let mutable data_end = data_start + merged.size
        if merged.size < 0 or data_end > total then {
            return Result.error(problem: tar_header_error("tar: unexpected EOF in file data"))
        }
        let payload = bytes.slice(reader.archive, data_start, data_end)
        reader.position = data_start + tar_round_block(merged.size)
        let entry = TarReadEntry(header: merged, data: payload, next_offset: reader.position)
        reader.files.push(entry)
        reader.current_entry = Option.some(value: entry)
        return Result.ok(value: Option.some(value: entry))
    }
    return Result.ok(value: Option.none)
}

function tar_reader_read_all(data: Bytes) -> Result<[TarReadEntry], Error> {
    let mutable reader = tar_new_reader(data)
    let mutable entries: [TarReadEntry] = []
    let mutable state = 1
    while state == 1 {
        let next = tar_reader_next(reader)
        when next is {
            Result.ok(value: option) => {
                when option is {
                    Option.some(value: entry) => { entries.push(entry) }
                    Option.none => { state = 0 }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: entries)
}

function tar_octal_field(value: integer, width: integer) -> string {
    let mutable text = ""
    let mutable n = value
    if n < 0 then { n = 0 }
    let mutable max_value = 0
    let mutable max_i = 0
    while max_i < width - 1 {
        max_value = (max_value << 3) | 7
        max_i += 1
    }
    if n > max_value then { n = max_value }
    if n == 0 then {
        text = "0"
    } else {
        while n > 0 {
            let digit = n % 8
            let mutable digit_builder = new_string_builder()
            digit_builder.append_char((48 + digit) as character)
            text = digit_builder.to_string() + text
            n = n / 8
        }
    }
    let padded = strings_pad_left(text, width - 1, "0")
    return padded + "\x00"
}

function tar_put_string(data: Bytes, offset: integer, width: integer, text: string) {
    let mutable i = 0
    while i < width {
        if i < text.length() then {
            bytes.set(data, offset + i, text[i] as integer)
        } else {
            bytes.set(data, offset + i, 0)
        }
        i += 1
    }
}

function tar_put_octal(data: Bytes, offset: integer, width: integer, value: integer) {
    if width <= 0 then { return }
    let mutable max_value = 0
    let mutable max_i = 0
    while max_i < width - 1 {
        max_value = (max_value << 3) | 7
        max_i += 1
    }
    if value >= 0 and value > max_value then {
        // GNU base-256 encoding for values that do not fit the octal field.
        let mutable n = value
        let mutable i = width - 1
        while i >= 1 {
            bytes.set(data, offset + i, n & 255)
            n = n >> 8
            i -= 1
        }
        bytes.set(data, offset, 128 | (n & 127))
        return
    }
    let text = tar_octal_field(value, width)
    let mutable i = 0
    while i < width {
        if i < text.length() then {
            bytes.set(data, offset + i, text[i] as integer)
        } else {
            bytes.set(data, offset + i, 0)
        }
        i += 1
    }
}

function tar_ustar_split_index(name: string) -> integer {
    let size = name.length()
    if size <= 100 then { return -2 }
    if size > 256 then { return -1 }
    let mutable limit = size - 1
    if limit > 155 then { limit = 155 }
    let mutable i = limit
    while i >= 1 {
        if name[i] == '/' then {
            let suffix_len = size - i - 1
            if suffix_len > 0 and suffix_len <= 100 and i <= 155 then {
                return i
            }
        }
        i -= 1
    }
    return -1
}

function tar_pax_record(key: string, value: string) -> string {
    let key_len = bytes.from_string(key).length()
    let value_len = bytes.from_string(value).length()
    let base = key_len + value_len + 3
    let mutable size = base + string(base).length()
    let mutable record_text = string(size) + " " + key + "=" + value + "\n"
    if bytes.from_string(record_text).length() != size then {
        size = bytes.from_string(record_text).length()
        record_text = string(size) + " " + key + "=" + value + "\n"
    }
    return record_text
}

function tar_build_pax_payload(header: TarHeader, force_all: boolean) -> string {
    let mutable text = ""
    let mutable i = 0
    while i < header.pax_records.length() {
        let item = header.pax_records[i]
        text = text + tar_pax_record(item.key, item.value)
        i += 1
    }
    i = 0
    while i < header.xattrs.length() {
        let item = header.xattrs[i]
        text = text + tar_pax_record("SCHILY.xattr." + item.key, item.value)
        i += 1
    }
    if header.name.length() > 0 and (force_all or header.name.length() > 100) then {
        text = text + tar_pax_record("path", header.name)
    }
    if header.linkname.length() > 0 and (force_all or header.linkname.length() > 100) then {
        text = text + tar_pax_record("linkpath", header.linkname)
    }
    if header.uname.length() > 0 and (force_all or header.uname.length() > 32) then {
        text = text + tar_pax_record("uname", header.uname)
    }
    if header.gname.length() > 0 and (force_all or header.gname.length() > 32) then {
        text = text + tar_pax_record("gname", header.gname)
    }
    if header.mod_time.length() > 0 and header.mod_time != "0" then {
        when tar_pax_get(header.pax_records, "mtime") is {
            Option.some(value: _) => { }
            Option.none => { text = text + tar_pax_record("mtime", header.mod_time) }
        }
    }
    if header.access_time.length() > 0 then {
        when tar_pax_get(header.pax_records, "atime") is {
            Option.some(value: _) => { }
            Option.none => { text = text + tar_pax_record("atime", header.access_time) }
        }
    }
    if header.change_time.length() > 0 then {
        when tar_pax_get(header.pax_records, "ctime") is {
            Option.some(value: _) => { }
            Option.none => { text = text + tar_pax_record("ctime", header.change_time) }
        }
    }
    return text
}

function tar_pax_header_name(name: string) -> string {
    let base = path.base_name(name)
    let mutable piece = base
    if piece.length() > 80 then {
        piece = piece[from 0 until 80]
    }
    if piece.length() == 0 then { piece = "entry" }
    return "PaxHeaders.0/" + piece
}

function tar_build_header_block(header: TarHeader) -> Bytes {
    let block = bytes.new(512)
    let mutable filled = 0
    while filled < 512 {
        bytes.append(block, 0)
        filled += 1
    }
    let mutable typeflag = header.typeflag
    if typeflag == '\x00' then {
        let n = header.name.length()
        if n > 0 and header.name[n - 1] == '/' then { typeflag = '5' } else { typeflag = '0' }
    }
    let is_gnu = header.format == 3
    let split = tar_ustar_split_index(header.name)
    if is_gnu then {
        tar_put_string(block, 0, 100, header.name)
    } else if split >= 0 then {
        let name_size = header.name.length()
        tar_put_string(block, 0, 100, header.name[from split + 1 until name_size])
        tar_put_string(block, 345, 155, header.name[from 0 until split])
    } else {
        tar_put_string(block, 0, 100, header.name)
    }
    tar_put_octal(block, 100, 8, header.mode)
    tar_put_octal(block, 108, 8, header.uid)
    tar_put_octal(block, 116, 8, header.gid)
    tar_put_octal(block, 124, 12, header.size)
    let mutable mtime = 0
    let parsed_mtime = parse.integer(header.mod_time, 10)
    when parsed_mtime is {
        Result.ok(value: n) => { mtime = n }
        Result.error(problem: e) => { }
    }
    tar_put_octal(block, 136, 12, mtime)
    bytes.set(block, 148, 32)
    bytes.set(block, 149, 32)
    bytes.set(block, 150, 32)
    bytes.set(block, 151, 32)
    bytes.set(block, 152, 32)
    bytes.set(block, 153, 32)
    bytes.set(block, 154, 32)
    bytes.set(block, 155, 32)
    bytes.set(block, 156, typeflag as integer)
    tar_put_string(block, 157, 100, header.linkname)
    if is_gnu then {
        tar_put_string(block, 257, 6, "ustar ")
        tar_put_string(block, 263, 2, " \x00")
        let mutable atime = 0
        when parse.integer(header.access_time, 10) is {
            Result.ok(value: n) => { atime = n }
            Result.error(problem: e) => { }
        }
        tar_put_octal(block, 345, 12, atime)
        let mutable ctime = 0
        when parse.integer(header.change_time, 10) is {
            Result.ok(value: n) => { ctime = n }
            Result.error(problem: e) => { }
        }
        tar_put_octal(block, 357, 12, ctime)
    } else {
        tar_put_string(block, 257, 6, "ustar\x00")
        tar_put_string(block, 263, 2, "00")
    }
    tar_put_string(block, 265, 32, header.uname)
    tar_put_string(block, 297, 32, header.gname)
    tar_put_octal(block, 329, 8, header.devmajor)
    tar_put_octal(block, 337, 8, header.devminor)
    let mutable sum = 0
    let mutable i = 0
    while i < 512 {
        sum += tar_u8(block, i)
        i += 1
    }
    let mutable checksum_text = ""
    let mutable n = sum
    if n == 0 then { checksum_text = "0" } else {
        while n > 0 {
            let mutable c_builder = new_string_builder()
            c_builder.append_char((48 + (n % 8)) as character)
            checksum_text = c_builder.to_string() + checksum_text
            n = n / 8
        }
    }
    let padded = strings_pad_left(checksum_text, 6, "0")
    tar_put_string(block, 148, 8, padded + "\x00 ")
    return block
}

function tar_new_writer() -> TarWriter {
    return TarWriter(entries: [], closed: false)
}

function tar_make_raw_header(typeflag: character, name: string, linkname: string, size: integer, format_value: integer) -> TarHeader {
    return TarHeader(typeflag: typeflag, name: name, linkname: linkname, size: size, mode: 0, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: format_value, xattrs: [])
}

function tar_writer_emit_pax(mutable writer: TarWriter, header: TarHeader, force_all: boolean) {
    let pax_text = tar_build_pax_payload(header, force_all)
    let pax_bytes = bytes.from_string(pax_text)
    if bytes.length(pax_bytes) > 0 then {
        let pax_header = tar_make_raw_header('x', tar_pax_header_name(header.name), "", bytes.length(pax_bytes), 2)
        writer.entries.push(TarWriteEntry(header: pax_header, data: pax_bytes))
    }
    writer.entries.push(TarWriteEntry(header: header, data: bytes.new()))
}

function tar_writer_emit_gnu(mutable writer: TarWriter, header: TarHeader) {
    if header.name.length() > 100 then {
        let name_text = bytes.from_string(header.name)
        bytes.append(name_text, 0)
        let long_name_header = tar_make_raw_header('L', "././@LongLink", "", bytes.length(name_text), 3)
        writer.entries.push(TarWriteEntry(header: long_name_header, data: name_text))
    }
    if header.linkname.length() > 100 then {
        let link_text = bytes.from_string(header.linkname)
        bytes.append(link_text, 0)
        let long_link_header = tar_make_raw_header('K', "././@LongLink", "", bytes.length(link_text), 3)
        writer.entries.push(TarWriteEntry(header: long_link_header, data: link_text))
    }
    writer.entries.push(TarWriteEntry(header: header, data: bytes.new()))
}

function tar_writer_write_header(mutable writer: TarWriter, header: TarHeader) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "tar: write after close"))
    }
    if header.size < 0 then {
        return Result.error(problem: tar_header_error("tar: negative size"))
    }
    let mutable format_value = header.format
    if format_value == 1 then { format_value = 4 }
    if header.typeflag == 'x' or header.typeflag == 'L' or header.typeflag == 'K' or header.typeflag == 'g' then {
        writer.entries.push(TarWriteEntry(header: header, data: bytes.new()))
        return Result.ok(value: 0)
    }
    let fits_ustar = tar_ustar_split_index(header.name) != -1 and header.linkname.length() <= 100 and header.uname.length() <= 32 and header.gname.length() <= 32
    if format_value == 3 then {
        if header.uname.length() > 32 or header.gname.length() > 32 then {
            return Result.error(problem: tar_err_field_too_long())
        }
        let gnu_header = tar_set_header_format(header, 3)
        tar_writer_emit_gnu(writer, gnu_header)
        return Result.ok(value: 0)
    }
    if format_value == 2 then {
        let needs_pax = not fits_ustar or header.name.length() > 100 or header.linkname.length() > 100 or header.uname.length() > 32 or header.gname.length() > 32 or header.pax_records.length() > 0 or header.xattrs.length() > 0
        if needs_pax then {
            tar_writer_emit_pax(writer, header, false)
        } else {
            writer.entries.push(TarWriteEntry(header: header, data: bytes.new()))
        }
        return Result.ok(value: 0)
    }
    if format_value == 4 then {
        if not fits_ustar then {
            return Result.error(problem: tar_err_field_too_long())
        }
        writer.entries.push(TarWriteEntry(header: header, data: bytes.new()))
        return Result.ok(value: 0)
    }
    if fits_ustar then {
        writer.entries.push(TarWriteEntry(header: header, data: bytes.new()))
    } else {
        tar_writer_emit_pax(writer, header, false)
    }
    return Result.ok(value: 0)
}

function tar_writer_write(mutable writer: TarWriter, data: Bytes) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "tar: write after close"))
    }
    if writer.entries.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "tar: no open header"))
    }
    let index = writer.entries.length() - 1
    let entry = writer.entries[index]
    if bytes.length(entry.data) + bytes.length(data) > entry.header.size then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "tar: write too long"))
    }
    bytes.append_bytes(entry.data, data)
    return Result.ok(value: 0)
}

function tar_writer_flush(mutable writer: TarWriter) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "tar: write after close"))
    }
    if writer.entries.length() > 0 then {
        let last = writer.entries[writer.entries.length() - 1]
        let remaining = last.header.size - bytes.length(last.data)
        if remaining > 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "tar: missed writing " + string(remaining) + " bytes"))
        }
    }
    return Result.ok(value: 0)
}

function tar_writer_close(mutable writer: TarWriter) -> Result<Bytes, Error> {
    if writer.closed then {
        return Result.ok(value: bytes.new())
    }
    let out = bytes.new()
    let mutable i = 0
    while i < writer.entries.length() {
        let entry = writer.entries[i]
        let block = tar_build_header_block(entry.header)
        bytes.append_bytes(out, block)
        bytes.append_bytes(out, entry.data)
        let actual_size = bytes.length(entry.data)
        let padded = tar_round_block(actual_size)
        let mutable z = 0
        while z < padded - actual_size {
            bytes.append(out, 0)
            z += 1
        }
        i += 1
    }
    let mutable end = 0
    while end < 1024 {
        bytes.append(out, 0)
        end += 1
    }
    writer.closed = true
    return Result.ok(value: out)
}

function tar_header_file_info(header: TarHeader) -> string {
    return header.name
}

function tar_file_info_header(name: string, size: integer) -> TarHeader {
    let mutable typeflag = '0'
    let n = name.length()
    if n > 0 and name[n - 1] == '/' then { typeflag = '5' }
    return TarHeader(typeflag: typeflag, name: name, linkname: "", size: size, mode: 420, uid: 0, gid: 0, uname: "", gname: "", mod_time: "0", access_time: "", change_time: "", devmajor: 0, devminor: 0, pax_records: [], format: 4, xattrs: [])
}

function tar_err_header() -> Error {
    return tar_header_error("tar: invalid header")
}

function tar_err_field_too_long() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "tar: field too long")
}

function tar_err_write_after_close() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "tar: write after close")
}


function tar_new_reader_of(data: Bytes) -> TarReader {
    return tar_new_reader(data)
}

function tar_reader_next_entry(mutable reader: TarReader) -> Result<Option<TarReadEntry>, Error> {
    return tar_reader_next(reader)
}

function tar_reader_read(mutable reader: TarReader) -> Result<Bytes, Error> {
    when reader.current_entry is {
        Option.some(value: entry) => { return Result.ok(value: entry.data) }
        Option.none => { }
    }
    return Result.ok(value: bytes.new())
}

function tar_archive_path(source: string) -> string {
    let cleaned = path.to_slash(path.clean(source))
    let mutable text = cleaned
    while text.length() > 1 and text[text.length() - 1] == '/' {
        text = text[from 0 until text.length() - 1]
    }
    return text
}

function tar_add_fs_header(name: string, size: integer) -> TarHeader {
    let mutable header = tar_file_info_header(name, size)
    if header.name.length() > 100 and tar_ustar_split_index(header.name) == -1 then {
        header = tar_set_header_format(header, 0)
    } else if header.uname.length() > 32 or header.gname.length() > 32 then {
        header = tar_set_header_format(header, 0)
    }
    return header
}

function tar_add_fs_write(mutable writer: TarWriter, name: string, data: Bytes) -> Result<unit, Error> {
    let header = tar_add_fs_header(name, bytes.length(data))
    let wh = tar_writer_write_header(writer, header)
    when wh is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ignored) => { }
    }
    if bytes.length(data) > 0 then {
        let ww = tar_writer_write(writer, data)
        when ww is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: ignored) => { }
        }
    }
    return Result.ok(value: ())
}

function tar_writer_add_fs(mutable writer: TarWriter, names: [string]) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "tar: write after close"))
    }
    let mutable count = 0
    let mutable index = 0
    while index < names.length() {
        let source = names[index]
        let archive_name = tar_archive_path(source)
        if archive_name.length() == 0 or archive_name == "." then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "tar: invalid filesystem path"))
        }
        let metadata = filesystem.metadata(source)
        when metadata is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: info) => {
                if info.is_directory then {
                    let added_dir = tar_add_fs_write(writer, archive_name + "/", bytes.new())
                    when added_dir is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: ignored) => { count += 1 }
                    }
                    let walked = filesystem.walk(source)
                    when walked is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: paths) => {
                            let mutable path_index = 0
                            while path_index < paths.length() {
                                let child = paths[path_index]
                                let child_name = tar_archive_path(child)
                                let child_meta = filesystem.metadata(child)
                                when child_meta is {
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                    Result.ok(value: child_info) => {
                                        if child_info.is_directory then {
                                            let added_child = tar_add_fs_write(writer, child_name + "/", bytes.new())
                                            when added_child is {
                                                Result.error(problem: e) => { return Result.error(problem: e) }
                                                Result.ok(value: ignored) => { count += 1 }
                                            }
                                        } else {
                                            let loaded = filesystem.read_bytes(child)
                                            when loaded is {
                                                Result.error(problem: e) => { return Result.error(problem: e) }
                                                Result.ok(value: content) => {
                                                    let added_file = tar_add_fs_write(writer, child_name, content)
                                                    when added_file is {
                                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                                        Result.ok(value: ignored) => { count += 1 }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                path_index += 1
                            }
                        }
                    }
                } else {
                    let loaded = filesystem.read_bytes(source)
                    when loaded is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: content) => {
                            let added_file = tar_add_fs_write(writer, archive_name, content)
                            when added_file is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: ignored) => { count += 1 }
                            }
                        }
                    }
                }
            }
        }
        index += 1
    }
    return Result.ok(value: count)
}

function tar_err_insecure_path() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "tar: insecure path")
}

function tar_err_write_too_long() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "tar: write too long")
}

function tar_format_string_checked(format: integer) -> string {
    return tar_format_string(format)
}
