// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/qpack.go
module http3

import errors
import io
import "golang.org/x/net/http/httpguts"
import "golang.org/x/net/http2/hpack"

// TableType is the static or dynamic table.
// The T bit in QPACK instructions indicates whether a table index refers to
// the dynamic (T=0) or static (T=1) table. tableTypeForTBit and tableType.tbit
// convert a T bit from the wire encoding to/from a tableType.
type TableType = byte

const DYNAMIC_TABLE = 0x00

const STATIC_TABLE = 0xff

// table_type_for_tbit returns the table type corresponding to a T bit value.
// The input parameter contains a byte masked to contain only the T bit.
function table_type_for_tbit(bit: byte) -> TableType {
    if bit == 0 {
        return DYNAMIC_TABLE
    }
    return STATIC_TABLE
}

// TableType.tbit produces the T bit corresponding to the table type.
// The input parameter contains a byte with the T bit set to 1,
// and the return is either the input or 0 depending on the table type.
function (t: TableType).tbit(bit: byte) -> byte {
    return bit & (t as byte)
}

// IndexType indicates a literal's indexing status.
// The N bit in QPACK instructions indicates whether a literal is "never-indexed".
// A never-indexed literal (N=1) must not be encoded as an indexed literal if it
// forwarded on another connection.
// (See https://www.rfc-editor.org/rfc/rfc9204.html#section-7.1 for details on the
// security reasons for never-indexed literals.)
type IndexType = byte

const MAY_INDEX = 0x00

const NEVER_INDEX = 0xff

// index_type_for_n_bit returns the index type corresponding to a N bit value.
// The input parameter contains a byte masked to contain only the N bit.
function index_type_for_n_bit(bit: byte) -> IndexType {
    if bit == 0 {
        return MAY_INDEX
    }
    return NEVER_INDEX
}

// IndexType.nbit produces the N bit corresponding to the table type.
// The input parameter contains a byte with the N bit set to 1,
// and the return is either the input or 0 depending on the table type.
function (t: IndexType).nbit(bit: byte) -> byte {
    return bit & (t as byte)
}

function append_indexed_field_line(b: [byte], ttype: TableType, index: integer) -> [byte] {
    const TBIT = 0b_01000000
    return append_prefixed_int(b, 0b_1000_0000 | ttype.tbit(TBIT), 6, index as int64)
}

function (mutable st: &Stream).decode_indexed_field_line(b: byte) -> (IndexType, string, string, Error) {
    let mutable err: Error = nil
    let mutable index: int64 = 0
    (index, err) = st.read_prefixed_int_with_byte(b, 6)
    if err != nil {
        return (0, "", "", err)
    }
    const TBIT = 0b_0100_0000
    if table_type_for_tbit(b & TBIT) == STATIC_TABLE {
        let (ent, err) = static_table_entry(index)
        if err != nil {
            return (0, "", "", err)
        }
        return (MAY_INDEX, ent.name, ent.value, nil)
    } else {
        return (0, "", "", errors::new("dynamic table is not supported yet"))
    }
}

function append_literal_field_line_with_name_reference(mutable b: [byte], ttype: TableType, itype: IndexType, name_index: integer, value: string) -> [byte] {
    const TBIT = 0b_0001_0000
    const NBIT = 0b_0010_0000
    b = append_prefixed_int(b, 0b_0100_0000 | itype.nbit(NBIT) | ttype.tbit(TBIT), 4, name_index as int64)
    b = append_prefixed_string(b, 0, 7, value)
    return b
}

function (mutable st: &Stream).decode_literal_field_line_with_name_reference(b: byte) -> (IndexType, string, string, Error) {
    let mutable itype: IndexType = 0
    let mutable name: string = ""
    let mutable value: string = ""
    let mutable err: Error = nil
    let mutable name_index: int64 = 0
    (name_index, err) = st.read_prefixed_int_with_byte(b, 4)
    if err != nil {
        return (0, "", "", err)
    }
    const TBIT = 0b_0001_0000
    if table_type_for_tbit(b & TBIT) == STATIC_TABLE {
        let (ent, err) = static_table_entry(name_index)
        if err != nil {
            return (0, "", "", err)
        }
        name = ent.name
    } else {
        return (0, "", "", errors::new("dynamic table is not supported yet"))
    }
    (_, value, err) = st.read_prefixed_string(7)
    if err != nil {
        return (0, "", "", err)
    }
    const NBIT = 0b_0010_0000
    itype = index_type_for_n_bit(b & NBIT)
    return (itype, name, value, nil)
}

function append_literal_field_line_with_literal_name(mutable b: [byte], itype: IndexType, name: string, value: string) -> [byte] {
    const NBIT = 0b_0001_0000
    b = append_prefixed_string(b, 0b_0010_0000 | itype.nbit(NBIT), 3, name)
    b = append_prefixed_string(b, 0, 7, value)
    return b
}

function (mutable st: &Stream).decode_literal_field_line_with_literal_name(b: byte) -> (IndexType, string, string, Error) {
    let mutable itype: IndexType = 0
    let mutable name: string = ""
    let mutable value: string = ""
    let mutable err: Error = nil
    (name, err) = st.read_prefixed_string_with_byte(b, 3)
    if err != nil {
        return (0, "", "", err)
    }
    (_, value, err) = st.read_prefixed_string(7)
    if err != nil {
        return (0, "", "", err)
    }
    const NBIT = 0b_0001_0000
    itype = index_type_for_n_bit(b & NBIT)
    return (itype, name, value, nil)
}

// Stream.read_prefixed_int reads an RFC 7541 prefixed integer from st.
function (mutable st: &Stream).read_prefixed_int(prefix_len: uint8) -> (byte, int64, Error) {
    let mutable first_byte: byte = 0
    let mutable v: int64 = 0
    let mutable err: Error = nil
    (first_byte, err) = st.read_byte()
    if err != nil {
        return (0, 0, ERR_QPACK_DECOMPRESSION_FAILED)
    }
    (v, err) = st.read_prefixed_int_with_byte(first_byte, prefix_len)
    return (first_byte, v, err)
}

// Stream.read_prefixed_int_with_byte reads an RFC 7541 prefixed integer from st.
// The first byte has already been read from the stream.
function (mutable st: &Stream).read_prefixed_int_with_byte(first_byte: byte, prefix_len: uint8) -> (int64, Error) {
    let mutable v: int64 = 0
    let err: Error = nil
    let prefix_mask = ((1 as byte) << prefix_len) - 1
    v = (first_byte & prefix_mask) as int64
    if v != prefix_mask as int64 {
        return (v, nil)
    }
    let mutable m = 0
    loop {
        let (b, err) = st.read_byte()
        if err != nil {
            return (0, ERR_QPACK_DECOMPRESSION_FAILED)
        }
        v += ((b & 127) as int64) << m
        m += 7
        if b & 128 == 0 {
            break
        }
    }
    return (v, err)
}

// append_prefixed_int appends an RFC 7541 prefixed integer to b.
// The firstByte parameter includes the non-integer bits of the first byte.
// The other bits must be zero.
function append_prefixed_int(mutable b: [byte], first_byte: byte, prefix_len: uint8, i: int64) -> [byte] {
    let mutable u = i as uint64
    let prefix_mask = ((1 as uint64) << prefix_len) - 1
    if u < prefix_mask {
        return b.appending(first_byte | (u as byte))
    }
    b = b.appending(first_byte | (prefix_mask as byte))
    u -= prefix_mask
    while u >= 128 {
        b = b.appending(0x80 | ((u & 0x7f) as byte))
        u >>= 7
    }
    return b.appending(u as byte)
}

// Stream.read_prefixed_string reads an RFC 7541 string from st.
function (mutable st: &Stream).read_prefixed_string(prefix_len: uint8) -> (byte, string, Error) {
    let mutable first_byte: byte = 0
    let mutable s: string = ""
    let mutable err: Error = nil
    (first_byte, err) = st.read_byte()
    if err != nil {
        return (0, "", ERR_QPACK_DECOMPRESSION_FAILED)
    }
    (s, err) = st.read_prefixed_string_with_byte(first_byte, prefix_len)
    return (first_byte, s, err)
}

// Stream.read_prefixed_string_with_byte reads an RFC 7541 string from st.
// The first byte has already been read from the stream.
function (mutable st: &Stream).read_prefixed_string_with_byte(first_byte: byte, prefix_len: uint8) -> (string, Error) {
    let mutable err: Error = nil
    let mutable size: int64 = 0
    (size, err) = st.read_prefixed_int_with_byte(first_byte, prefix_len)
    if err != nil {
        return ("", ERR_QPACK_DECOMPRESSION_FAILED)
    }
    let hbit = (1 as byte) << prefix_len
    let is_huffman = first_byte & hbit != 0
    let data = ([byte])::with_length(size)
    {
        let (_, err) = io::read_full(st, data)
        if err != nil {
            return ("", ERR_QPACK_DECOMPRESSION_FAILED)
        }
    }
    if is_huffman {
        let (s, err) = hpack::huffman_decode_to_string(data)
        if err != nil {
            return ("", ERR_QPACK_DECOMPRESSION_FAILED)
        }
        return (s, nil)
    }
    return (data as string, nil)
}

// append_prefixed_string appends an RFC 7541 string to st,
// applying Huffman encoding and setting the H bit (indicating Huffman encoding)
// when appropriate.
// The firstByte parameter includes the non-integer bits of the first byte.
// The other bits must be zero.
function append_prefixed_string(mutable b: [byte], first_byte: byte, prefix_len: uint8, s: string) -> [byte] {
    let huffman_len = hpack::huffman_encode_length(s)
    if huffman_len < s.length() as uint64 {
        let hbit = (1 as byte) << prefix_len
        b = append_prefixed_int(b, first_byte | hbit, prefix_len, huffman_len as int64)
        b = hpack::append_huffman_string(b, s)
    } else {
        b = append_prefixed_int(b, first_byte, prefix_len, s.length() as int64)
        b = b.extend(s)
    }
    return b
}

// valid_wire_header_field_name reports whether v is a valid header field
// name (key). See httpguts.ValidHeaderFieldName for the base rules.
// Further, http3 says:
// "A request or response containing uppercase characters in field names MUST
// be treated as malformed."
// This function does not validate whether a pseudo-header field name is valid.
function valid_wire_header_field_name(v: string) -> boolean {
    if v.length() == 0 {
        return false
    }
    for r in v {
        if not httpguts::is_token_rune(r) {
            return false
        }
        if 'A' <= r and r <= 'Z' {
            return false
        }
    }
    return true
}
