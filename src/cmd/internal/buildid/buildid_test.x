// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/buildid/buildid_test.go
module buildid

import bytes
import crypto.sha256
import debug.elf
import encoding.binary
import internal.obscuretestdata
import os
import reflect
import strings
import testing

const EXPECTED_ID = "abcdefghijklmnopqrstuvwxyz.1234567890123456789012345678901234567890123456789012345678901234"

const NEW_ID = "bcdefghijklmnopqrstuvwxyza.2345678901234567890123456789012345678901234567890123456789012341"

export function test_read_file(mutable t: &testing::T) {
    let (mutable f, err) = os::create_temp("", "buildid-test-")
    if err != nil {
        t.common.fatal(err)
    }
    let tmp = f.name()
    defer os::remove(tmp)
    f.close()
    let files = ["p.a.base64", "a.elf.base64", "a.macho.base64", "a.pe.base64"]
    for name in files {
        let (f, mutable err) = obscuretestdata::decode_to_temp_file("testdata/" + name)
        if err != nil {
            t.common.errorf("obscuretestdata.DecodeToTempFile(testdata/%s): %v", name, err)
            continue
        }
        defer os::remove(f)
        let mutable id: string = ""
        (id, err) = read_file(f)
        if id != EXPECTED_ID or err != nil {
            t.common.errorf("ReadFile(testdata/%s) = %q, %v, want %q, nil", f, id, err, EXPECTED_ID)
        }
        let old = read_size
        read_size = 2048
        (id, err) = read_file(f)
        read_size = old
        if id != EXPECTED_ID or err != nil {
            t.common.errorf("ReadFile(%s) [readSize=2k] = %q, %v, want %q, nil", f, id, err, EXPECTED_ID)
        }
        let mutable data: [byte] = nil
        (data, err) = os::read_file(f)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable m: [int64] = nil
        (m, _, err) = find_and_hash(bytes::new_reader(data), EXPECTED_ID, 1024)
        if err != nil {
            t.common.errorf("FindAndHash(%s): %v", f, err)
            continue
        }
        {
            let err = os::write_file(tmp, data, 0o666)
            if err != nil {
                t.common.error(err)
                continue
            }
        }
        let mutable tf: &os::File = nil
        (tf, err) = os::open_file(tmp, os::O_WRONLY, 0)
        if err != nil {
            t.common.error(err)
            continue
        }
        err = rewrite(tf, m, NEW_ID)
        let err2 = tf.close()
        if err != nil {
            t.common.errorf("Rewrite(%s): %v", f, err)
            continue
        }
        if err2 != nil {
            t.common.fatal(err2)
        }
        (id, err) = read_file(tmp)
        if id != NEW_ID or err != nil {
            t.common.errorf("ReadFile(%s after Rewrite) = %q, %v, want %q, nil", f, id, err, NEW_ID)
        }
        if strings::contains(name, "elf") {
            if data[elf::EI_CLASS] as elf::Class != elf::ELFCLASS64 {
                continue
            }
            if data[elf::EI_DATA] as elf::Data != elf::ELFDATA2_LSB {
                continue
            }
            let order = binary::little_endian
            let mutable hdr = elf::Header64 {}
            {
                let err = binary::read(bytes::new_reader(data), order, &hdr)
                if err != nil {
                    t.common.error(err)
                    continue
                }
            }
            let mutable phoff = hdr.phoff
            let phnum = hdr.phnum as integer
            let phsize = hdr.phentsize as uint64
            {
                let mutable i = 0
                while i < phnum {
                    let mutable phdr = elf::Prog64 {}
                    {
                        let err = binary::read(bytes::new_reader(data[phoff..]), order, &phdr)
                        if err != nil {
                            t.common.error(err)
                            i += 1
                            continue
                        }
                    }
                    if phdr.type as elf::ProgType == elf::PT_NOTE {
                        order.put_uint64(data[phoff + 4 * 8..], phdr.filesz + 1)
                        order.put_uint64(data[phoff + 6 * 8..], 0)
                        order.put_uint32(data[phdr.off + 12..], 0)
                    }
                    phoff += phsize
                    i += 1
                }
            }
            {
                let err = os::write_file(tmp, data, 0o666)
                if err != nil {
                    t.common.error(err)
                    continue
                }
            }
            let (id, err) = read_file(tmp)
            if id != "" or err != nil {
                t.common.errorf("ReadFile with zero ELF Align = %q, %v, want %q, nil", id, err, "")
                continue
            }
        }
    }
}

export function test_find_and_hash(mutable t: &testing::T) {
    let mutable buf = ([byte])::with_length(64)
    let buf2 = ([byte])::with_length(64)
    let mutable id = ([byte])::with_length(8)
    let zero = ([byte])::with_length(8)
    for i in 0..<id.length() {
        id[i] = i as byte
    }
    let mutable num_error = 0
    let errorf = function(msg: string, args: [any]...) {
        t.common.errorf(msg, args...)
        {
            num_error += 1
            if num_error > 20 {
                t.common.logf("stopping after too many errors")
                t.common.fail_now()
            }
        }
    }
    {
        let mutable buf_size = id.length()
        while buf_size <= buf.length() {
            for j in 0..<buf.length() {
                {
                    let mutable k = 0
                    while k < 2 * id.length() and j + k < buf.length() {
                        for i in 0..<buf.length() {
                            buf[i] = 1
                        }
                        buf[j..].copy_from(id)
                        buf[j + k..].copy_from(id)
                        let mutable m: [int64] = nil
                        if j + id.length() <= j + k {
                            m = m.appending(j as int64)
                        }
                        if j + k + id.length() <= buf.length() {
                            m = m.appending((j + k) as int64)
                        }
                        buf2.copy_from(buf)
                        for p in m {
                            buf2[p..].copy_from(zero)
                        }
                        let h = sha256::sum256(buf2)
                        let (matches, hash, err) = find_and_hash(bytes::new_reader(buf), id as string, buf_size)
                        if err != nil {
                            errorf("bufSize=%d j=%d k=%d: findAndHash: %v", buf_size, j, k, err)
                            k += 1
                            continue
                        }
                        if not reflect::deep_equal(matches, m) {
                            errorf("bufSize=%d j=%d k=%d: findAndHash: matches=%v, want %v", buf_size, j, k, matches, m)
                            k += 1
                            continue
                        }
                        if hash != h {
                            errorf("bufSize=%d j=%d k=%d: findAndHash: matches correct, but hash=%x, want %x", buf_size, j, k, hash, h)
                        }
                        k += 1
                    }
                }
            }
            buf_size += 1
        }
    }
}

export function test_excluded_reader(mutable t: &testing::T) {
    const S = "0123456789abcdefghijklmn"
    let tests: [struct { start: int64, end: int64, results: [string] }] = [
        struct { start: int64, end: int64, results: [string] } { start: 12, end: 15, results: ["0123456789", "ab\x00\x00\x00fghij", "klmn"] },
        struct { start: int64, end: int64, results: [string] } { start: 8, end: 21, results: ["01234567\x00\x00", "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00", "\x00lmn"] },
        struct { start: int64, end: int64, results: [string] } { start: 10, end: 20, results: ["0123456789", "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00", "klmn"] },
        struct { start: int64, end: int64, results: [string] } { start: 0, end: 5, results: ["\x00\x00\x00\x00\x0056789", "abcdefghij", "klmn"] },
        struct { start: int64, end: int64, results: [string] } { start: 12, end: 24, results: ["0123456789", "ab\x00\x00\x00\x00\x00\x00\x00\x00", "\x00\x00\x00\x00"] }
    ]
    let p = ([byte])::with_length(10)
    for test in tests {
        let mutable r = &ExcludedReader { r: strings::new_reader(S), off: 0, start: test.start, end: test.end }
        for res in test.results {
            let (n, err) = r.read(p)
            if err != nil {
                t.common.errorf("read failed: %v", err)
            }
            if n != res.length() {
                t.common.errorf("unexpected number of bytes read: want %d, got %d", res.length(), n)
            }
            if p[..<n] as string != res {
                t.common.errorf("unexpected bytes: want %q, got %q", res, p[..<n])
            }
        }
    }
}

export function test_empty_id(mutable t: &testing::T) {
    let r = strings::new_reader("aha!")
    let (matches, hash, err) = find_and_hash(r, "", 1000)
    if matches != nil or hash != ([byte; 32])::zero() or err == nil or not strings::contains(err.error(), "no id") {
        t.common.errorf("FindAndHash: want nil, [32]byte{}, no id specified, got %v, %v, %v", matches, hash, err)
    }
}
