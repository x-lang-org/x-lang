// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/qpack_decode.go
module http3

import errors
import math.bits

struct QpackDecoder {}

function (qd: &QpackDecoder).decode(mutable st: &Stream, f: (IndexType, string, string) -> Error) -> Error {
    let (_, required_insert_count, mutable err) = st.read_prefixed_int(8)
    if err != nil {
        return err
    }
    if required_insert_count != 0 {
        return ERR_QPACK_DECOMPRESSION_FAILED
    }
    (_, _, err) = st.read_prefixed_int(7)
    if err != nil {
        return err
    }
    let mutable saw_non_pseudo = false
    while st.lim > 0 {
        let (first_byte, mutable err) = st.read_byte()
        if err != nil {
            return err
        }
        let mutable name: string = ""
        let mutable value: string = ""
        let mutable itype: IndexType = 0
        when bits::leading_zeros8(first_byte) is {
            0 => {
                (itype, name, value, err) = st.decode_indexed_field_line(first_byte)
            }
            1 => {
                (itype, name, value, err) = st.decode_literal_field_line_with_name_reference(first_byte)
            }
            2 => {
                (itype, name, value, err) = st.decode_literal_field_line_with_literal_name(first_byte)
            }
            3 => {
                err = errors::new("dynamic table is not supported yet")
            }
            4 => {
                err = errors::new("dynamic table is not supported yet")
            }
        }
        if err != nil {
            return err
        }
        if name.length() == 0 {
            return ERR_H3_MESSAGE_ERROR
        }
        if name[0] == ':' {
            if saw_non_pseudo {
                return ERR_H3_MESSAGE_ERROR
            }
        } else {
            saw_non_pseudo = true
        }
        {
            let err = f(itype, name, value)
            if err != nil {
                return err
            }
        }
    }
    return nil
}
