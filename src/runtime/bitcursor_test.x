// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/bitcursor_test.go
module runtime_test

import runtime as .
import testing
import unsafe as _

//go:linkname test_bit_cursor runtime.TestBitCursor
export function test_bit_cursor(mutable t: &testing::T) {
    let mutable ones = ([byte; 5]) { 0xff, 0xff, 0xff, 0xff, 0xff }
    let mutable zeros = ([byte; 5]) { 0, 0, 0, 0, 0 }
    {
        let mutable start = 0 as uintptr
        while start < 16 {
            {
                let mutable end = start + 1
                while end < 32 {
                    let mutable buf = zeros
                    new_bit_cursor(&buf[0]).offset(start).write(&ones[0], end - start)
                    {
                        let mutable i = 0 as uintptr
                        while i < (buf.length() * 8) as uintptr {
                            let bit = (buf[i / 8] >> (i % 8)) & 1
                            if bit == 0 and i >= start and i < end {
                                t.errorf("bit %d not set in [%d:%d]", i, start, end)
                            }
                            if bit == 1 and (i < start or i >= end) {
                                t.errorf("bit %d is set outside [%d:%d]", i, start, end)
                            }
                            i += 1
                        }
                    }
                    end += 1
                }
            }
            start += 1
        }
    }
    {
        let mutable start = 0 as uintptr
        while start < 16 {
            {
                let mutable end = start + 1
                while end < 32 {
                    let mutable buf = ones
                    new_bit_cursor(&buf[0]).offset(start).write(&zeros[0], end - start)
                    {
                        let mutable i = 0 as uintptr
                        while i < (buf.length() * 8) as uintptr {
                            let bit = (buf[i / 8] >> (i % 8)) & 1
                            if bit == 1 and i >= start and i < end {
                                t.errorf("bit %d not cleared in [%d:%d]", i, start, end)
                            }
                            if bit == 0 and (i < start or i >= end) {
                                t.errorf("bit %d cleared outside [%d:%d]", i, start, end)
                            }
                            i += 1
                        }
                    }
                    end += 1
                }
            }
            start += 1
        }
    }
}
