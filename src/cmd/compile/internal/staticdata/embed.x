// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/staticdata/embed.go
module staticdata

import path
import sort
import strings
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.objw
import cmd.compile.internal.types
import cmd.internal.obj

const EMBED_UNKNOWN = 0

const EMBED_BYTES = 1

const EMBED_STRING = 2

const EMBED_FILES = 3

function embed_file_list(mutable v: &ir::Name, kind: integer) -> [string] {
    let mutable have = ({string: boolean})::new()
    let mutable list: [string] = nil
    for e in *v.embed {
        for pattern in e.patterns {
            let (files, ok) = base::flag.cfg.embed.patterns[pattern]
            if not ok {
                base::errorf_at(e.pos, 0, "invalid go:embed: build system did not map pattern: %s", pattern)
            }
            for file in files {
                if base::flag.cfg.embed.files[file] == "" {
                    base::errorf_at(e.pos, 0, "invalid go:embed: build system did not map file: %s", file)
                    continue
                }
                if not have[file] {
                    have[file] = true
                    list = list.appending(file)
                }
                if kind == EMBED_FILES {
                    {
                        let mutable dir = path::dir(file)
                        while dir != "." and not have[dir] {
                            have[dir] = true
                            list = list.appending(dir + "/")
                            dir = path::dir(dir)
                        }
                    }
                }
            }
        }
    }
    sort::slice(list, function(i: integer, j: integer) -> boolean {
        return embed_file_less(list[i], list[j])
    })
    if kind == EMBED_STRING or kind == EMBED_BYTES {
        if list.length() > 1 {
            base::errorf_at(v.mini_expr.mini_node.pos(), 0, "invalid go:embed: multiple files for type %v", v.mini_expr.type())
            return nil
        }
    }
    return list
}

// embed_kind determines the kind of embedding variable.
function embed_kind(mutable typ: &types::Type) -> integer {
    if typ.sym() != nil and typ.sym().name == "FS" and typ.sym().pkg.path == "embed" {
        return EMBED_FILES
    }
    if typ.kind() == types::TSTRING {
        return EMBED_STRING
    }
    if typ.is_slice() and typ.elem().kind() == types::TUINT8 {
        return EMBED_BYTES
    }
    return EMBED_UNKNOWN
}

function embed_file_name_split(mutable name: string) -> (string, string, boolean) {
    let mutable is_dir: boolean = false
    (name, is_dir) = strings::cut_suffix(name, "/")
    let i = strings::last_index_byte(name, '/')
    if i < 0 {
        return (".", name, is_dir)
    }
    return (name[..<i], name[i + 1..], is_dir)
}

// embed_file_less implements the sort order for a list of embedded files.
// See the comment inside ../../../../embed/embed.go's Files struct for rationale.
function embed_file_less(x: string, y: string) -> boolean {
    let (xdir, xelem, _) = embed_file_name_split(x)
    let (ydir, yelem, _) = embed_file_name_split(y)
    return xdir < ydir or (xdir == ydir and xelem < yelem)
}

// write_embed emits the init data for a //go:embed variable,
// which is either a string, a [byte], or an embed.FS.
export function write_embed(mutable v: &ir::Name) {
    let comment_pos = (*v.embed)[0].pos
    if base::flag.cfg.embed.patterns == nil {
        base::errorf_at(comment_pos, 0, "invalid go:embed: build system did not supply embed configuration")
        return
    }
    let kind = embed_kind(v.mini_expr.type())
    if kind == EMBED_UNKNOWN {
        base::errorf_at(v.mini_expr.mini_node.pos(), 0, "go:embed cannot apply to var of type %v", v.mini_expr.type())
        return
    }
    let files = embed_file_list(v, kind)
    if base::errors() > 0 {
        return
    }
    when kind is {
        EMBED_STRING | EMBED_BYTES => {
            let file = files[0]
            let (fsym, size, err) = file_string_sym(v.mini_expr.mini_node.pos(), base::flag.cfg.embed.files[file], kind == EMBED_STRING, nil)
            if err != nil {
                base::errorf_at(v.mini_expr.mini_node.pos(), 0, "embed %s: %v", file, err)
            }
            let sym = v.linksym()
            let mutable off = 0
            off = objw::sym_ptr(sym, off, fsym, 0)
            off = objw::uintptr(sym, off, size as uint64)
            if kind == EMBED_BYTES {
                objw::uintptr(sym, off, size as uint64)
            }
        }
        EMBED_FILES => {
            let mutable slicedata = v.sym().pkg.lookup(v.sym().name + ".files").linksym()
            let mutable off = 0
            off = objw::sym_ptr(slicedata, off, slicedata, 3 * types::ptr_size)
            off = objw::uintptr(slicedata, off, files.length() as uint64)
            off = objw::uintptr(slicedata, off, files.length() as uint64)
            // embed/embed.go type file is:
            // name string
            // data string
            // hash [16]byte
            // Emit one of these per file in the set.
            const HASH_SIZE = 16
            let hash = ([byte])::with_length(HASH_SIZE)
            for file in files {
                off = objw::sym_ptr(slicedata, off, string_sym(v.mini_expr.mini_node.pos(), file), 0)
                off = objw::uintptr(slicedata, off, file.length() as uint64)
                if strings::has_suffix(file, "/") {
                    off = objw::uintptr(slicedata, off, 0)
                    off = objw::uintptr(slicedata, off, 0)
                    off += HASH_SIZE
                } else {
                    let (fsym, size, err) = file_string_sym(v.mini_expr.mini_node.pos(), base::flag.cfg.embed.files[file], true, hash)
                    if err != nil {
                        base::errorf_at(v.mini_expr.mini_node.pos(), 0, "embed %s: %v", file, err)
                    }
                    off = objw::sym_ptr(slicedata, off, fsym, 0)
                    off = objw::uintptr(slicedata, off, size as uint64)
                    off = slicedata.write_bytes(base::ctxt, off as int64, hash) as integer
                }
            }
            objw::global(slicedata, off as int32, obj::RODATA | obj::LOCAL)
            let sym = v.linksym()
            objw::sym_ptr(sym, 0, slicedata, 0)
        }
    }
}
