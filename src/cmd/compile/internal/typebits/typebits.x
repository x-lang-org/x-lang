// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typebits/typebits.go
module typebits

import cmd.compile.internal.base
import cmd.compile.internal.bitvec
import cmd.compile.internal.types

// NOTE: The bitmap for a specific type t could be cached in t after
// the first run and then simply copied into bv at the correct offset
// on future calls with the same type t.
export function set(t: &types::Type, off: int64, bv: bitvec::BitVec) {
    set_inner(t, off, bv, false)
}

// set_no_check is like Set, but do not check for alignment.
export function set_no_check(t: &types::Type, off: int64, bv: bitvec::BitVec) {
    set_inner(t, off, bv, true)
}

function set_inner(mutable t: &types::Type, mutable off: int64, bv: bitvec::BitVec, skip: boolean) {
    if not skip and t.alignment() as uint8 > 0 and off & (((t.alignment() as uint8) - 1) as int64) != 0 {
        base::fatalf("typebits.Set: invalid initial alignment: type %v has alignment %d, but offset is %v", t, t.alignment() as uint8, off)
    }
    if not t.has_pointers() {
        return
    }
    when t.kind() is {
        types::TPTR | types::TUNSAFEPTR | types::TFUNC | types::TCHAN | types::TMAP => {
            if off & ((types::ptr_size - 1) as int64) != 0 {
                base::fatalf("typebits.Set: invalid alignment, %v", t)
            }
            bv.set((off / (types::ptr_size as int64)) as int32)
        }
        types::TSTRING => {
            if off & ((types::ptr_size - 1) as int64) != 0 {
                base::fatalf("typebits.Set: invalid alignment, %v", t)
            }
            bv.set((off / (types::ptr_size as int64)) as int32)
        }
        types::TINTER => {
            if off & ((types::ptr_size - 1) as int64) != 0 {
                base::fatalf("typebits.Set: invalid alignment, %v", t)
            }
            bv.set((off / (types::ptr_size as int64) + 1) as int32)
        }
        types::TSLICE => {
            if off & ((types::ptr_size - 1) as int64) != 0 {
                base::fatalf("typebits.Set: invalid TARRAY alignment, %v", t)
            }
            bv.set((off / (types::ptr_size as int64)) as int32)
        }
        types::TARRAY => {
            let mutable elt = t.elem()
            if elt.size() == 0 {
                break
            }
            {
                let mutable i = 0 as int64
                while i < t.num_elem() {
                    set_inner(elt, off, bv, skip)
                    off += elt.size()
                    i += 1
                }
            }
        }
        types::TSTRUCT => {
            for f in t.fields() {
                set_inner(f.type, off + f.offset, bv, skip)
            }
        }
        _ => {
            base::fatalf("typebits.Set: unexpected type, %v", t)
        }
    }
}
