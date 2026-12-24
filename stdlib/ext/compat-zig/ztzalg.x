// X standard library: TZif (v1/v2/v3) timezone file parser (module ztzalg)
// Implements the RFC 8536 header and transition/type/abbreviation records.

module ztzalg

import bytes
import errors

record ZigTzType {
    utoff: integer,
    isdst: boolean,
    abbr_index: integer,
    isstd: boolean,
    isut: boolean,
}

record ZigTz {
    version: string,
    transition_times: [integer],
    transition_types: [integer],
    types: [ZigTzType],
    abbrev: string,
    leap_count: integer,
}

record ZigTzHeader {
    version: string,
    isutcnt: integer,
    isstdcnt: integer,
    leapcnt: integer,
    timecnt: integer,
    typecnt: integer,
    charcnt: integer,
}

function ztzalg_u8(data: Bytes, offset: integer) -> integer {
    when bytes.get(data, offset) is {
        Option.some(value: b) => { return b }
        Option.none => { return 0 }
    }
    return 0
}
function ztzalg_u32_be(data: Bytes, offset: integer) -> integer {
    return (ztzalg_u8(data, offset) << 24) | (ztzalg_u8(data, offset + 1) << 16) | (ztzalg_u8(data, offset + 2) << 8) | ztzalg_u8(data, offset + 3)
}
function ztzalg_i32_be(data: Bytes, offset: integer) -> integer {
    let v = ztzalg_u32_be(data, offset)
    if (v & 2147483648) != 0 then { return v - 4294967296 }
    return v
}
function ztzalg_i64_be(data: Bytes, offset: integer) -> integer {
    let hi = ztzalg_i32_be(data, offset)
    let lo = ztzalg_u32_be(data, offset + 4)
    return hi * 4294967296 + lo
}

function ztzalg_read_header(data: Bytes, offset: integer) -> Result<ZigTzHeader, Error> {
    if offset + 44 > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "TZif header truncated"))
    }
    let magic = bytes.slice(data, offset, offset + 4)
    let magic_str = bytes.to_string(magic)
    let mutable mut_magic = ""
    when magic_str is {
        Result.ok(value: s) => { mut_magic = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if mut_magic != "TZif" then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid TZif magic"))
    }
    let version_code = ztzalg_u8(data, offset + 4)
    let mutable mut_version = "0"
    if version_code == 50 then { mut_version = "2" }
    else if version_code == 51 then { mut_version = "3" }
    else if version_code == 52 then { mut_version = "4" }
    let h = ZigTzHeader(version: mut_version, isutcnt: ztzalg_u32_be(data, offset + 20), isstdcnt: ztzalg_u32_be(data, offset + 24), leapcnt: ztzalg_u32_be(data, offset + 28), timecnt: ztzalg_u32_be(data, offset + 32), typecnt: ztzalg_u32_be(data, offset + 36), charcnt: ztzalg_u32_be(data, offset + 40))
    return Result.ok(value: h)
}

function ztzalg_block_size(header: ZigTzHeader, time_size: integer) -> integer {
    return header.timecnt * time_size + header.timecnt + header.typecnt * 6 + header.charcnt + header.leapcnt * (time_size + 4) + header.isstdcnt + header.isutcnt
}

function ztzalg_parse_block(data: Bytes, offset: integer, header: ZigTzHeader, time_size: integer) -> Result<ZigTz, Error> {
    let total = ztzalg_block_size(header, time_size)
    if offset + total > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "TZif data block truncated"))
    }
    let mutable mut_pos = offset
    let mutable mut_times: [integer] = []
    let mutable i = 0
    while i < header.timecnt {
        if time_size == 8 then { mut_times.push(ztzalg_i64_be(data, mut_pos)) }
        else { mut_times.push(ztzalg_i32_be(data, mut_pos)) }
        mut_pos = mut_pos + time_size
        i = i + 1
    }
    let mutable mut_types_idx: [integer] = []
    i = 0
    while i < header.timecnt {
        mut_types_idx.push(ztzalg_u8(data, mut_pos))
        mut_pos = mut_pos + 1
        i = i + 1
    }
    let mutable mut_type_rows: [ZigTzType] = []
    i = 0
    while i < header.typecnt {
        let utoff = ztzalg_i32_be(data, mut_pos)
        let isdst = ztzalg_u8(data, mut_pos + 4) != 0
        let abbr_index = ztzalg_u8(data, mut_pos + 5)
        mut_type_rows.push(ZigTzType(utoff: utoff, isdst: isdst, abbr_index: abbr_index, isstd: false, isut: false))
        mut_pos = mut_pos + 6
        i = i + 1
    }
    let abbrev_bytes = bytes.slice(data, mut_pos, mut_pos + header.charcnt)
    let mutable mut_pos_abbr = mut_pos + header.charcnt
    let abbrev_text_res = bytes.to_string(abbrev_bytes)
    let mutable mut_abbrev = ""
    when abbrev_text_res is {
        Result.ok(value: s) => { mut_abbrev = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    // Leap records are validated for bounds and skipped here.
    let mutable mut_after_leaps = mut_pos_abbr + header.leapcnt * (time_size + 4)
    let mutable mut_after_std = mut_after_leaps + header.isstdcnt
    i = 0
    while i < header.isstdcnt and i < mut_type_rows.length() {
        if ztzalg_u8(data, mut_after_leaps + i) != 0 then { let row = mut_type_rows[i]; mut_type_rows[i] = ZigTzType(utoff: row.utoff, isdst: row.isdst, abbr_index: row.abbr_index, isstd: true, isut: row.isut) }
        i = i + 1
    }
    i = 0
    while i < header.isutcnt and i < mut_type_rows.length() {
        if ztzalg_u8(data, mut_after_std + i) != 0 then { let row2 = mut_type_rows[i]; mut_type_rows[i] = ZigTzType(utoff: row2.utoff, isdst: row2.isdst, abbr_index: row2.abbr_index, isstd: row2.isstd, isut: true) }
        i = i + 1
    }
    return Result.ok(value: ZigTz(version: header.version, transition_times: mut_times, transition_types: mut_types_idx, types: mut_type_rows, abbrev: mut_abbrev, leap_count: header.leapcnt))
}

function ztzalg_tz_parse(data: Bytes) -> Result<ZigTz, Error> {
    let h1_res = ztzalg_read_header(data, 0)
    let mutable mut_h1 = ZigTzHeader(version: "0", isutcnt: 0, isstdcnt: 0, leapcnt: 0, timecnt: 0, typecnt: 0, charcnt: 0)
    when h1_res is {
        Result.ok(value: h) => { mut_h1 = h }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if mut_h1.version == "0" then {
        return ztzalg_parse_block(data, 44, mut_h1, 4)
    }
    let v1_end = 44 + ztzalg_block_size(mut_h1, 4)
    let h2_res = ztzalg_read_header(data, v1_end)
    let mutable mut_h2 = mut_h1
    when h2_res is {
        Result.ok(value: h2) => { mut_h2 = h2 }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return ztzalg_parse_block(data, v1_end + 44, mut_h2, 8)
}
