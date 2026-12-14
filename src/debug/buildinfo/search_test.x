// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/buildinfo/search_test.go
module buildinfo

import bytes
import fmt
import io
import testing

struct ByteExe {
    b: [byte],
}

export function (x: &ByteExe).data_reader(addr: uint64) -> (io::ReaderAt, Error) {
    if addr >= x.b.length() as uint64 {
        return (nil, fmt::errorf("ReadData(%d) out of bounds of %d-byte slice", addr, x.b.length()))
    }
    return (bytes::new_reader(x.b[addr..]), nil)
}

export function (x: &ByteExe).data_start() -> (uint64, uint64) {
    return (0, x.b.length() as uint64)
}

export function test_search_magic(mutable t: &testing::T) {
    let tests: [struct { name: string, data: [byte], want: uint64, want_err: Error }] = [struct { name: string, data: [byte], want: uint64, want_err: Error } { name: "beginning", data: function() -> [byte] {
        let b = ([byte])::with_length(BUILD_INFO_HEADER_SIZE)
        b.copy_from(build_info_magic)
        return b
    }(), want: 0 }, struct { name: string, data: [byte], want: uint64, want_err: Error } { name: "offset", data: function() -> [byte] {
        let b = ([byte])::with_length(512)
        b[4 * BUILD_INFO_ALIGN..].copy_from(build_info_magic)
        return b
    }(), want: 4 * BUILD_INFO_ALIGN }, struct { name: string, data: [byte], want: uint64, want_err: Error } { name: "second_chunk", data: function() -> [byte] {
        let b = ([byte])::with_length(4 * SEARCH_CHUNK_SIZE)
        b[SEARCH_CHUNK_SIZE + 4 * BUILD_INFO_ALIGN..].copy_from(build_info_magic)
        return b
    }(), want: SEARCH_CHUNK_SIZE + 4 * BUILD_INFO_ALIGN }, struct { name: string, data: [byte], want: uint64, want_err: Error } { name: "second_chunk_short", data: function() -> [byte] {
        let b = ([byte])::with_length(SEARCH_CHUNK_SIZE + 4 * BUILD_INFO_ALIGN + BUILD_INFO_HEADER_SIZE)
        b[SEARCH_CHUNK_SIZE + 4 * BUILD_INFO_ALIGN..].copy_from(build_info_magic)
        return b
    }(), want: SEARCH_CHUNK_SIZE + 4 * BUILD_INFO_ALIGN }, struct { name: string, data: [byte], want: uint64, want_err: Error } { name: "missing", data: function() -> [byte] {
        let b = ([byte])::with_length(BUILD_INFO_HEADER_SIZE)
        return b
    }(), want_err: err_not_go_exe }, struct { name: string, data: [byte], want: uint64, want_err: Error } { name: "too_short", data: function() -> [byte] {
        let b = ([byte])::with_length(build_info_magic.length())
        b.copy_from(build_info_magic)
        return b
    }(), want_err: err_not_go_exe }, struct { name: string, data: [byte], want: uint64, want_err: Error } { name: "misaligned", data: function() -> [byte] {
        let b = ([byte])::with_length(512)
        b[7..].copy_from(build_info_magic)
        return b
    }(), want_err: err_not_go_exe }, struct { name: string, data: [byte], want: uint64, want_err: Error } { name: "misaligned_across_chunk", data: function() -> [byte] {
        let b = ([byte])::with_length(2 * SEARCH_CHUNK_SIZE)
        b[SEARCH_CHUNK_SIZE - 8..].copy_from(build_info_magic)
        return b
    }(), want_err: err_not_go_exe }, struct { name: string, data: [byte], want: uint64, want_err: Error } { name: "header_across_chunk", data: function() -> [byte] {
        let b = ([byte])::with_length(2 * SEARCH_CHUNK_SIZE)
        b[SEARCH_CHUNK_SIZE - BUILD_INFO_ALIGN..].copy_from(build_info_magic)
        return b
    }(), want: SEARCH_CHUNK_SIZE - BUILD_INFO_ALIGN }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable x = &ByteExe { b: tc.data }
            let (data_addr, data_size) = x.data_start()
            let (addr, err) = search_magic(x, data_addr, data_size)
            if tc.want_err == nil {
                if err != nil {
                    t.common.errorf("searchMagic got err %v want nil", err)
                }
                if addr != tc.want {
                    t.common.errorf("searchMagic got addr %d want %d", addr, tc.want)
                }
            } else {
                if err != tc.want_err {
                    t.common.errorf("searchMagic got err %v want %v", err, tc.want_err)
                }
            }
        })
    }
}
