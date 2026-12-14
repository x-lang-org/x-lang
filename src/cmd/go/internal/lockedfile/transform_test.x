// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// js and wasip1 do not support inter-process file locking.
//
//go:build !js && !wasip1

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/transform_test.go
module lockedfile_test

import bytes
import encoding.binary
import math.rand
import path.filepath
import testing
import time
import cmd.go.internal.lockedfile

function is_power_of2(x: integer) -> boolean {
    return x > 0 and x & (x - 1) == 0
}

function round_down_to_power_of2(mutable x: integer) -> integer {
    if x <= 0 {
        panic("nonpositive x")
    }
    let mutable bit = 1
    while x != bit {
        x = x & ~bit
        bit <<= 1
    }
    return x
}

export function test_transform(mutable t: &testing::T) {
    let path = filepath::join(t.common.temp_dir(), "blob.bin")
    const MAX_CHUNK_WORDS = 8 << 10
    let buf = ([byte])::with_length(2 * MAX_CHUNK_WORDS * 8)
    {
        let mutable i = 0 as uint64
        while i < 2 * MAX_CHUNK_WORDS {
            binary::little_endian.put_uint64(buf[i * 8..], i)
            i += 1
        }
    }
    {
        let err = lockedfile::write(path, bytes::new_reader(buf[..<8]), 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable attempts: int64 = 128
    if not testing::short() {
        attempts *= 16
    }
    const PARALLEL = 32
    let sem = Channel<boolean>::new(PARALLEL)
    {
        let mutable n = attempts
        while n > 0 {
            sem.send(true)
            concurrently { function() {
                defer function() {
                    sem.receive()
                }()
                time::sleep((rand::intn(100) as time::Duration) * time::MICROSECOND)
                let chunk_words = round_down_to_power_of2(rand::intn(MAX_CHUNK_WORDS) + 1)
                let offset = rand::intn(chunk_words)
                let err = lockedfile::transform(path, function(data: [byte]) -> ([byte], Error) {
                    let mutable chunk: [byte] = nil
                    chunk = buf[offset * 8..<(offset + chunk_words) * 8]
                    if data.length() & ~7 != data.length() {
                        t.common.errorf("read %d bytes, but each write is an integer multiple of 8 bytes", data.length())
                        return (chunk, nil)
                    }
                    let words = data.length() / 8
                    if not is_power_of2(words) {
                        t.common.errorf("read %d 8-byte words, but each write is a power-of-2 number of words", words)
                        return (chunk, nil)
                    }
                    let mutable u = binary::little_endian.uint64(data)
                    {
                        let mutable i = 1
                        while i < words {
                            let next = binary::little_endian.uint64(data[i * 8..])
                            if next != u + 1 {
                                t.common.errorf("wrote sequential integers, but read integer out of sequence at offset %d", i)
                                return (chunk, nil)
                            }
                            u = next
                            i += 1
                        }
                    }
                    return (chunk, nil)
                })
                if err != nil {
                    t.common.errorf("unexpected error from Transform: %v", err)
                }
            }() }
            n -= 1
        }
    }
    {
        let mutable n = PARALLEL
        while n > 0 {
            sem.send(true)
            n -= 1
        }
    }
}
