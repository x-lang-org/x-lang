// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/allocators.go
module main

import bytes
import fmt
import go.format
import io
import log
import os

struct Allocator {
    name: string,
    typ: string,
    mak: string,
    capacity: string,
    resize: string,
    clear: string,
    min_log: integer,
    max_log: integer,
}

struct Derived {
    name: string,
    typ: string,
    base: string,
}

function gen_allocators() {
    let allocators: [Allocator] = [Allocator {
        name: "ValueSlice",
        typ: "[]*Value",
        capacity: "cap(%s)",
        mak: "make([]*Value, %s)",
        resize: "%s[:%s]",
        clear: "clear(%s)",
        min_log: 5,
        max_log: 32,
    }, Allocator {
        name: "LimitSlice",
        typ: "[]limit",
        capacity: "cap(%s)",
        mak: "make([]limit, %s)",
        resize: "%s[:%s]",
        clear: "clear(%s)",
        min_log: 3,
        max_log: 30,
    }, Allocator {
        name: "SparseSet",
        typ: "*sparseSet",
        capacity: "%s.cap()",
        mak: "newSparseSet(%s)",
        resize: "",
        clear: "%s.clear()",
        min_log: 5,
        max_log: 32,
    }, Allocator {
        name: "SparseMap",
        typ: "*sparseMap",
        capacity: "%s.cap()",
        mak: "newSparseMap(%s)",
        resize: "",
        clear: "%s.clear()",
        min_log: 5,
        max_log: 32,
    }, Allocator {
        name: "SparseMapPos",
        typ: "*sparseMapPos",
        capacity: "%s.cap()",
        mak: "newSparseMapPos(%s)",
        resize: "",
        clear: "%s.clear()",
        min_log: 5,
        max_log: 32,
    }]
    let deriveds: [Derived] = [
        Derived { name: "BlockSlice", typ: "[]*Block", base: "ValueSlice" },
        Derived { name: "Int64", typ: "[]int64", base: "LimitSlice" },
        Derived { name: "IntSlice", typ: "[]int", base: "LimitSlice" },
        Derived { name: "Int32Slice", typ: "[]int32", base: "LimitSlice" },
        Derived { name: "Int8Slice", typ: "[]int8", base: "LimitSlice" },
        Derived { name: "BoolSlice", typ: "[]bool", base: "LimitSlice" },
        Derived { name: "IDSlice", typ: "[]ID", base: "LimitSlice" },
        Derived { name: "UintSlice", typ: "[]uint", base: "LimitSlice" },
        Derived { name: "KnownBitsEntriesSlice", typ: "[]knownBitsEntry", base: "LimitSlice" }
    ]
    let mutable w = &bytes::Buffer {}
    fmt::fprintf(w, "// Code generated from _gen/allocators.go using 'go generate'; DO NOT EDIT.\n")
    fmt::fprintln(w)
    fmt::fprintln(w, "package ssa")
    fmt::fprintln(w, "import (")
    fmt::fprintln(w, "\"internal/unsafeheader\"")
    fmt::fprintln(w, "\"math/bits\"")
    fmt::fprintln(w, "\"sync\"")
    fmt::fprintln(w, "\"unsafe\"")
    fmt::fprintln(w, ")")
    for a in allocators {
        gen_allocator(w, a)
    }
    for d in deriveds {
        for base in allocators {
            if base.name == d.base {
                gen_derived(w, d, base)
                break
            }
        }
    }
    let mutable b = w.bytes()
    let mutable err: Error = nil
    (b, err) = format::source(b)
    if err != nil {
        fmt::printf("%s\n", w.bytes())
        panic(err)
    }
    {
        let err = os::write_file(out_file("allocators.go"), b, 0o666)
        if err != nil {
            log::fatalf("can't write output: %v\n", err)
        }
    }
}

function gen_allocator(w: io::Writer, a: Allocator) {
    fmt::fprintf(w, "var poolFree%s [%d]sync.Pool\n", a.name, a.max_log - a.min_log)
    fmt::fprintf(w, "func (c *Cache) alloc%s(n int) %s {\n", a.name, a.typ)
    fmt::fprintf(w, "var s %s\n", a.typ)
    fmt::fprintf(w, "n2 := n\n")
    fmt::fprintf(w, "if n2 < %d { n2 = %d }\n", 1 << a.min_log, 1 << a.min_log)
    fmt::fprintf(w, "b := bits.Len(uint(n2-1))\n")
    fmt::fprintf(w, "v := poolFree%s[b-%d].Get()\n", a.name, a.min_log)
    fmt::fprintf(w, "if v == nil {\n")
    fmt::fprintf(w, "  s = %s\n", fmt::sprintf(a.mak, "1<<b"))
    fmt::fprintf(w, "} else {\n")
    if a.typ[0] == '*' {
        fmt::fprintf(w, "s = v.(%s)\n", a.typ)
    } else {
        fmt::fprintf(w, "sp := v.(*%s)\n", a.typ)
        fmt::fprintf(w, "s = *sp\n")
        fmt::fprintf(w, "*sp = nil\n")
        fmt::fprintf(w, "c.hdr%s = append(c.hdr%s, sp)\n", a.name, a.name)
    }
    fmt::fprintf(w, "}\n")
    if a.resize != "" {
        fmt::fprintf(w, "s = %s\n", fmt::sprintf(a.resize, "s", "n"))
    }
    fmt::fprintf(w, "return s\n")
    fmt::fprintf(w, "}\n")
    fmt::fprintf(w, "func (c *Cache) free%s(s %s) {\n", a.name, a.typ)
    fmt::fprintf(w, "%s\n", fmt::sprintf(a.clear, "s"))
    fmt::fprintf(w, "b := bits.Len(uint(%s) - 1)\n", fmt::sprintf(a.capacity, "s"))
    if a.typ[0] == '*' {
        fmt::fprintf(w, "poolFree%s[b-%d].Put(s)\n", a.name, a.min_log)
    } else {
        fmt::fprintf(w, "var sp *%s\n", a.typ)
        fmt::fprintf(w, "if len(c.hdr%s) == 0 {\n", a.name)
        fmt::fprintf(w, "  sp = new(%s)\n", a.typ)
        fmt::fprintf(w, "} else {\n")
        fmt::fprintf(w, "  sp = c.hdr%s[len(c.hdr%s)-1]\n", a.name, a.name)
        fmt::fprintf(w, "  c.hdr%s[len(c.hdr%s)-1] = nil\n", a.name, a.name)
        fmt::fprintf(w, "  c.hdr%s = c.hdr%s[:len(c.hdr%s)-1]\n", a.name, a.name, a.name)
        fmt::fprintf(w, "}\n")
        fmt::fprintf(w, "*sp = s\n")
        fmt::fprintf(w, "poolFree%s[b-%d].Put(sp)\n", a.name, a.min_log)
    }
    fmt::fprintf(w, "}\n")
}

function gen_derived(w: io::Writer, d: Derived, base: Allocator) {
    fmt::fprintf(w, "func (c *Cache) alloc%s(n int) %s {\n", d.name, d.typ)
    if d.typ[..<2] != "[]" or base.typ[..<2] != "[]" {
        panic(fmt::sprintf("bad derived types: %s %s", d.typ, base.typ))
    }
    fmt::fprintf(w, "var base %s\n", base.typ[2..])
    fmt::fprintf(w, "var derived %s\n", d.typ[2..])
    fmt::fprintf(w, "if unsafe.Sizeof(base)%%unsafe.Sizeof(derived) != 0 { panic(\"bad\") }\n")
    fmt::fprintf(w, "scale := unsafe.Sizeof(base)/unsafe.Sizeof(derived)\n")
    fmt::fprintf(w, "b := c.alloc%s(int((uintptr(n)+scale-1)/scale))\n", base.name)
    fmt::fprintf(w, "s := unsafeheader.Slice {\n")
    fmt::fprintf(w, "  Data: unsafe.Pointer(&b[0]),\n")
    fmt::fprintf(w, "  Len: n,\n")
    fmt::fprintf(w, "  Cap: cap(b)*int(scale),\n")
    fmt::fprintf(w, "  }\n")
    fmt::fprintf(w, "return *(*%s)(unsafe.Pointer(&s))\n", d.typ)
    fmt::fprintf(w, "}\n")
    fmt::fprintf(w, "func (c *Cache) free%s(s %s) {\n", d.name, d.typ)
    fmt::fprintf(w, "var base %s\n", base.typ[2..])
    fmt::fprintf(w, "var derived %s\n", d.typ[2..])
    fmt::fprintf(w, "scale := unsafe.Sizeof(base)/unsafe.Sizeof(derived)\n")
    fmt::fprintf(w, "b := unsafeheader.Slice {\n")
    fmt::fprintf(w, "  Data: unsafe.Pointer(&s[0]),\n")
    fmt::fprintf(w, "  Len: int((uintptr(len(s))+scale-1)/scale),\n")
    fmt::fprintf(w, "  Cap: int((uintptr(cap(s))+scale-1)/scale),\n")
    fmt::fprintf(w, "  }\n")
    fmt::fprintf(w, "c.free%s(*(*%s)(unsafe.Pointer(&b)))\n", base.name, base.typ)
    fmt::fprintf(w, "}\n")
}
