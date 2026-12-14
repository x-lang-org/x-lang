// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modindex/write.go
module modindex

import cmd.go.internal.base
import encoding.binary
import go.token
import sort

const INDEX_VERSION = "go index v2"

// encode_module_bytes produces the encoded representation of the module index.
// encodeModuleBytes may modify the packages slice.
function encode_module_bytes(packages: [&RawPackage]) -> [byte] {
    let mutable e = new_encoder()
    e.bytes((INDEX_VERSION + "\n") as [byte])
    let string_table_offset_pos = e.pos()
    e.uint32(0)
    sort::slice(packages, function(i: integer, j: integer) -> boolean {
        return packages[i].dir < packages[j].dir
    })
    e.int(packages.length())
    let packages_pos = e.pos()
    for p in packages {
        e.string(p.dir)
        e.int(0)
    }
    for (i, p) in packages {
        e.int_at(e.pos(), packages_pos + 8 * i + 4)
        encode_package(e, p)
    }
    e.int_at(e.pos(), string_table_offset_pos)
    e.bytes(e.string_table)
    e.bytes([0xFF])
    return e.b
}

function encode_package_bytes(p: &RawPackage) -> [byte] {
    return encode_module_bytes([p])
}

function encode_package(mutable e: &Encoder, p: &RawPackage) {
    e.string(p.error)
    e.string(p.dir)
    e.int(p.source_files.length())
    let source_file_offset_pos = e.pos()
    for _ in 0..<p.source_files.length() {
        e.int(0)
    }
    for (i, f) in p.source_files {
        e.int_at(e.pos(), source_file_offset_pos + 4 * i)
        encode_file(e, f)
    }
}

function encode_file(mutable e: &Encoder, f: &RawFile) {
    e.string(f.error)
    e.string(f.parse_error)
    e.string(f.synopsis)
    e.string(f.name)
    e.string(f.pkg_name)
    e.bool(f.ignore_file)
    e.bool(f.binary_only)
    e.string(f.cgo_directives)
    e.string(f.go_build_constraint)
    e.int(f.plus_build_constraints.length())
    for s in f.plus_build_constraints {
        e.string(s)
    }
    e.int(f.imports.length())
    for m in f.imports {
        e.string(m.path)
        e.position(m.position)
    }
    e.int(f.embeds.length())
    for embed in f.embeds {
        e.string(embed.pattern)
        e.position(embed.position)
    }
    e.int(f.directives.length())
    for d in f.directives {
        e.string(d.text)
        e.position(d.pos)
    }
}

function new_encoder() -> &Encoder {
    let mutable e = &Encoder { strings: ({string: integer})::new() }
    e.string_table = e.string_table.appending(0)
    e.strings[""] = 0
    return e
}

export function (mutable e: &Encoder).position(position: token::Position) {
    e.string(position.filename)
    e.int(position.offset)
    e.int(position.line)
    e.int(position.column)
}

struct Encoder {
    b: [byte],
    string_table: [byte],
    strings: {string: integer},
}

export function (e: &Encoder).pos() -> integer {
    return e.b.length()
}

export function (mutable e: &Encoder).bytes(b: [byte]) {
    e.b = e.b.extend(b)
}

export function (mutable e: &Encoder).string(s: string) {
    {
        let (n, ok) = e.strings[s]
        if ok {
            e.int(n)
            return
        }
    }
    let pos = e.string_table.length()
    e.strings[s] = pos
    e.int(pos)
    e.string_table = binary::append_uvarint(e.string_table, s.length() as uint64)
    e.string_table = e.string_table.extend(s)
}

export function (mutable e: &Encoder).bool(b: boolean) {
    if b {
        e.uint32(1)
    } else {
        e.uint32(0)
    }
}

export function (mutable e: &Encoder).uint32(n: uint32) {
    e.b = binary::little_endian.append_uint32(e.b, n)
}

// Encoder.int encodes n. Note that all ints are written to the index as uint32s,
// and to avoid problems on 32-bit systems we require fitting into a 32-bit int.
export function (mutable e: &Encoder).int(n: integer) {
    if n < 0 or n as int32 as integer != n {
        base::fatalf("go: attempting to write an int to the index that overflows int32")
    }
    e.uint32(n as uint32)
}

export function (e: &Encoder).int_at(n: integer, at: integer) {
    if n < 0 or n as int32 as integer != n {
        base::fatalf("go: attempting to write an int to the index that overflows int32")
    }
    binary::little_endian.put_uint32(e.b[at..], n as uint32)
}
