// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/settings.go
module http3

// https://www.rfc-editor.org/rfc/rfc9114.html#section-7.2.4.1
const SETTINGS_MAX_FIELD_SECTION_SIZE = 0x06

// https://www.rfc-editor.org/rfc/rfc9204.html#section-5
const SETTINGS_QPACK_MAX_TABLE_CAPACITY = 0x01

const SETTINGS_QPACK_BLOCKED_STREAMS = 0x07

// Stream.write_settings writes a complete SETTINGS frame.
// Its parameter is a list of alternating setting types and values.
function (mutable st: &Stream).write_settings(settings: [int64]...) {
    let mutable size: int64 = 0
    for s in settings {
        size += size_varint(s as uint64) as int64
    }
    st.write_varint(FRAME_TYPE_SETTINGS as int64)
    st.write_varint(size)
    for s in settings {
        st.write_varint(s)
    }
}

// Stream.read_settings reads a complete SETTINGS frame, including the frame header.
function (mutable st: &Stream).read_settings(f: (int64, int64) -> Error) -> Error {
    let (frame_type, err) = st.read_frame_header()
    if err != nil or frame_type != FRAME_TYPE_SETTINGS {
        return &ConnectionError { code: ERR_H3_MISSING_SETTINGS, message: "settings not sent on control stream" }
    }
    while st.lim > 0 {
        let (settings_type, mutable err) = st.read_varint()
        if err != nil {
            return err
        }
        let mutable settings_value: int64 = 0
        (settings_value, err) = st.read_varint()
        if err != nil {
            return err
        }
        when settings_type is {
            0x02 | 0x03 | 0x04 | 0x05 => {
                return &ConnectionError { code: ERR_H3_SETTINGS_ERROR, message: "use of reserved setting" }
            }
        }
        {
            let err = f(settings_type, settings_value)
            if err != nil {
                return err
            }
        }
    }
    return st.end_frame()
}
