// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements Sizes.

// X 0.0.3 — src/cmd/compile/internal/types2/sizes.x
module types2

// Sizes defines the sizing functions for package unsafe.
export interface Sizes {
    function alignof(t: Type) -> int64
    function offsetsof(fields: [&Var]) -> [int64]
    function sizeof(t: Type) -> int64
}

// StdSizes is a convenience type for creating commonly used Sizes.
// It makes the following simplifying assumptions:
// - The size of explicitly sized basic types (int16, etc.) is the
// specified size.
// - The size of strings and interfaces is 2*WordSize.
// - The size of slices is 3*WordSize.
// - The size of an array of n elements corresponds to the size of
// a struct of n consecutive fields of the array's element type.
// - The size of a struct is the offset of the last field plus that
// field's size. As with all element types, if the struct is used
// in an array its size must first be aligned to a multiple of the
// struct's alignment.
// - All other types have size WordSize.
// - Arrays and structs are aligned per spec definition; all other
// types are naturally aligned with a maximum alignment MaxAlign.
// *StdSizes implements Sizes.
export struct StdSizes {
    export word_size: int64,
    export max_align: int64,
}

export function (mutable s: &StdSizes).alignof(t_1: Type) -> (mutable result: int64) {
    defer function() {
        assert(result >= 1)
    }()
    when t_1.underlying() is {
        &Array as t => {
            return s.alignof(t.elem_field)
        }
        &Struct as t => {
            if t.fields.length() == 0 and is_sync_atomic_align64(t_1) {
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
            assert(not is_type_param(t_1))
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
    let mutable a = s.sizeof(t_1)
    if a < 1 {
        return 1
    }
    if is_complex(t_1) {
        a /= 2
    }
    if a > s.max_align {
        return s.max_align
    }
    return a
}

export function is_sync_atomic_align64(t: Type) -> boolean {
    let mutable named = as_named(t)
    if named == nil {
        return false
    }
    let mutable obj = named.obj()
    return obj.object.name() == "align64" and obj.object.pkg() != nil and (obj.object.pkg().path() == "sync/atomic" or obj.object.pkg().path() == "internal/runtime/atomic")
}

export function (mutable s: &StdSizes).offsetsof(fields: [&Var]) -> [int64] {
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

let basic_sizes = ([byte; 17]) { 0, 1, 0, 1, 2, 4, 8, 0, 1, 2, 4, 8, 0, 4, 8, 8, 16 }

export function (mutable s: &StdSizes).sizeof(t_1: Type) -> int64 {
    when t_1.underlying() is {
        &Basic as t => {
            assert(is_typed(t_1))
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
            let a = s.alignof(t.elem_field)
            let ea = align(esize, a)
            if ea < 0 {
                return -1
            }
            let n1 = n - 1
            // Final size is ea*n1 + esize; and size must be <= maxInt64.
            const MAX_INT64 = (1 << 63) - 1
            if n1 > 0 and ea > MAX_INT64 / n1 {
                return -1
            }
            return ea * n1 + esize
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
            let size = s.sizeof(t.fields[n - 1].object.typ)
            if offs < 0 or size < 0 {
                return -1
            }
            return offs + size
        }
        &Interface => {
            assert(not is_type_param(t_1))
            return s.word_size * 2
        }
        &TypeParam | &Union => {
            panic("unreachable")
        }
    }
    return s.word_size
}

// common architecture word sizes and alignments
let gc_arch_sizes: {string: &GcSizes} = {
    "386": &GcSizes { word_size: 4, max_align: 4 },
    "amd64": &GcSizes { word_size: 8, max_align: 8 },
    "amd64p32": &GcSizes { word_size: 4, max_align: 8 },
    "arm": &GcSizes { word_size: 4, max_align: 4 },
    "arm64": &GcSizes { word_size: 8, max_align: 8 },
    "loong64": &GcSizes { word_size: 8, max_align: 8 },
    "mips": &GcSizes { word_size: 4, max_align: 4 },
    "mipsle": &GcSizes { word_size: 4, max_align: 4 },
    "mips64": &GcSizes { word_size: 8, max_align: 8 },
    "mips64le": &GcSizes { word_size: 8, max_align: 8 },
    "ppc64": &GcSizes { word_size: 8, max_align: 8 },
    "ppc64le": &GcSizes { word_size: 8, max_align: 8 },
    "riscv64": &GcSizes { word_size: 8, max_align: 8 },
    "s390x": &GcSizes { word_size: 8, max_align: 8 },
    "sparc64": &GcSizes { word_size: 8, max_align: 8 },
    "wasm": &GcSizes { word_size: 8, max_align: 8 },
}

// sizes_for returns the Sizes used by a compiler for an architecture.
// The result is nil if a compiler/architecture pair is not known.
// Supported architectures for compiler "gc":
// "386", "amd64", "amd64p32", "arm", "arm64", "loong64", "mips", "mipsle",
// "mips64", "mips64le", "ppc64", "ppc64le", "riscv64", "s390x", "sparc64", "wasm".
export function sizes_for(compiler: string, arch: string) -> Sizes {
    when compiler is {
        "gc" => {
            {
                let s = gc_sizes_for(compiler, arch)
                if s != nil {
                    return s as Sizes
                }
            }
        }
        "gccgo" => {
            {
                let (s, ok) = gccgo_arch_sizes[arch]
                if ok {
                    return s as Sizes
                }
            }
        }
    }
    return nil
}

// std_sizes is used if Config.Sizes == nil.
let std_sizes = sizes_for("gc", "amd64")

function (conf: &Config).alignof(t: Type) -> int64 {
    let mutable f = std_sizes.alignof
    if conf.sizes != nil {
        f = conf.sizes.alignof
    }
    {
        let a = f(t)
        if a >= 1 {
            return a
        }
    }
    panic("implementation of alignof returned an alignment < 1")
}

function (conf: &Config).offsetsof(mutable t: &Struct) -> [int64] {
    let mutable offsets: [int64] = nil
    if t.num_fields() > 0 {
        let mutable f = std_sizes.offsetsof
        if conf.sizes != nil {
            f = conf.sizes.offsetsof
        }
        offsets = f(t.fields)
        if offsets.length() != t.num_fields() {
            panic("implementation of offsetsof returned the wrong number of offsets")
        }
    }
    return offsets
}

// Config.offsetof returns the offset of the field specified via
// the index sequence relative to T. All embedded fields
// must be structs (rather than pointers to structs).
// If the offset is too large (because T is too large),
// the result is negative.
function (mutable conf: &Config).offsetof(mutable t: Type, index: [integer]) -> int64 {
    let mutable offs: int64 = 0
    for i in index {
        let s = assert_as<&Struct>(t.underlying())
        let d = conf.offsetsof(s)[i]
        if d < 0 {
            return -1
        }
        offs += d
        if offs < 0 {
            return -1
        }
        t = s.fields[i].object.typ
    }
    return offs
}

// Config.sizeof returns the size of T.
// If T is too large, the result is negative.
function (conf: &Config).sizeof(t: Type) -> int64 {
    let mutable f = std_sizes.sizeof
    if conf.sizes != nil {
        f = conf.sizes.sizeof
    }
    return f(t)
}

// align returns the smallest y >= x such that y % a == 0.
// a must be within 1 and 8 and it must be a power of 2.
// The result may be negative due to overflow.
function align(x: int64, a: int64) -> int64 {
    assert(x >= 0 and 1 <= a and a <= 8 and a & (a - 1) == 0)
    return (x + a - 1) & ~(a - 1)
}
