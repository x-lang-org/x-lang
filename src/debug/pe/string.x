// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/pe/string.go
module pe

import bytes
import encoding.binary
import fmt
import internal.saferio
import io

// cstring converts ASCII byte sequence b to string.
// It stops once it finds 0 or reaches end of b.
function cstring(b: [byte]) -> string {
    let mutable i = bytes::index_byte(b, 0)
    if i == -1 {
        i = b.length()
    }
    return b[..<i] as string
}

// StringTable is a COFF string table.
export type StringTable = [byte]

function read_string_table(fh: &FileHeader, r: io::ReadSeeker) -> (StringTable, Error) {
    if fh.pointer_to_symbol_table <= 0 {
        return (nil, nil)
    }
    let offset = fh.pointer_to_symbol_table + COFF_SYMBOL_SIZE * fh.number_of_symbols
    let (_, mutable err) = r.seek(offset as int64, io::SEEK_START)
    if err != nil {
        return (nil, fmt::errorf("fail to seek to string table: %v", err))
    }
    let mutable l: uint32 = 0
    err = binary::read(r, binary::little_endian, &l)
    if err != nil {
        return (nil, fmt::errorf("fail to read string table length: %v", err))
    }
    if l <= 4 {
        return (nil, nil)
    }
    l -= 4
    let mutable buf: [byte] = nil
    (buf, err) = saferio::read_data(r, l as uint64)
    if err != nil {
        return (nil, fmt::errorf("fail to read string table: %v", err))
    }
    return (buf as StringTable, nil)
}

// StringTable.string extracts string from COFF string table st at offset start.
export function (st: StringTable).string(mutable start: uint32) -> (string, Error) {
    if start < 4 {
        return ("", fmt::errorf("offset %d is before the start of string table", start))
    }
    start -= 4
    if start as integer > st.length() {
        return ("", fmt::errorf("offset %d is beyond the end of string table", start))
    }
    return (cstring(st[start..]), nil)
}
