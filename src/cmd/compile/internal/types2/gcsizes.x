// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/gcsizes.go
module types2

struct GcSizes {
    export word_size: int64,
    export max_align: int64,
}

export function (mutable s: &GcSizes).alignof(t: Type) -> int64 {
    let result: int64 = 0
    defer function() {
        assert(result >= 1)
    }()
    when t.underlying() is {
        &Array as t => {
            return s.alignof(t.elem_field)
        }
        &Struct as t => {
            if t.fields.length() == 0 and is_sync_atomic_align64(t) {
                return 8
            }
            let mutable max = 1 as int64
            for f in t.fields {
                {
                    let a = s.alignof(f.object.typ)
                    if a > max {
                        max = a
                    }
                }
            }
            return max
        }
        &Slice | &Interface => {
            assert(not is_type_param(t))
            return s.word_size
        }
        &Basic as t => {
            if t.info() & IS_STRING != 0 {
                return s.word_size
            }
        }
        &TypeParam | &Union => {
            panic("unreachable")
        }
    }
    let mutable a = s.sizeof(t)
    if a < 1 {
        return 1
    }
    if is_complex(t) {
        a /= 2
    }
    if a > s.max_align {
        return s.max_align
    }
    return a
}

export function (mutable s: &GcSizes).offsetsof(fields: [&Var]) -> [int64] {
    let mutable offsets = ([int64])::with_length(fields.length())
    let mutable offs: int64 = 0
    for (i, f) in fields {
        if offs < 0 {
            offsets[i] = -1
            continue
        }
        let a = s.alignof(f.object.typ)
        offs = align(offs, a)
        offsets[i] = offs
        {
            let d = s.sizeof(f.object.typ)
            if d >= 0 and offs >= 0 {
                offs += d
            } else {
                offs = -1
            }
        }
    }
    return offsets
}

export function (mutable s: &GcSizes).sizeof(t: Type) -> int64 {
    when t.underlying() is {
        &Basic as t => {
            assert(is_typed(t))
            let k = t.kind_field
            if k as integer < basic_sizes.length() {
                {
                    let s = basic_sizes[k]
                    if s > 0 {
                        return s as int64
                    }
                }
            }
            if k == STRING {
                return s.word_size * 2
            }
        }
        &Array as t => {
            let n = t.len_field
            if n <= 0 {
                return 0
            }
            let esize = s.sizeof(t.elem_field)
            if esize < 0 {
                return -1
            }
            if esize == 0 {
                return 0
            }
            // esize > 0
            // Final size is esize * n; and size must be <= maxInt64.
            const MAX_INT64 = (1 << 63) - 1
            if esize > MAX_INT64 / n {
                return -1
            }
            return esize * n
        }
        &Slice => {
            return s.word_size * 3
        }
        &Struct as t => {
            let n = t.num_fields()
            if n == 0 {
                return 0
            }
            let offsets = s.offsetsof(t.fields)
            let offs = offsets[n - 1]
            let mutable size = s.sizeof(t.fields[n - 1].object.typ)
            if offs < 0 or size < 0 {
                return -1
            }
            if offs > 0 and size == 0 {
                size = 1
            }
            return align(offs + size, s.alignof(t))
        }
        &Interface => {
            assert(not is_type_param(t))
            return s.word_size * 2
        }
        &TypeParam | &Union => {
            panic("unreachable")
        }
    }
    return s.word_size
}

// gc_sizes_for returns the Sizes used by gc for an architecture.
// The result is a nil *gcSizes pointer (which is not a valid types.Sizes)
// if a compiler/architecture pair is not known.
function gc_sizes_for(compiler: string, arch: string) -> &GcSizes {
    if compiler != "gc" {
        return nil
    }
    return gc_arch_sizes[arch]
}
