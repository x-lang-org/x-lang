// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/stringtab/stringtab.go
module stringtab

import fmt
import internal.coverage.slicereader
import internal.coverage.uleb128
import io

// Writer implements a string table writing utility.
export struct Writer {
    stab: {string: uint32},
    strs: [string],
    tmp: [byte],
    frozen: boolean,
}

// Writer.init_writer initializes a stringtab.Writer.
export function (mutable stw: &Writer).init_writer() {
    stw.stab = ({string: uint32})::new()
    stw.tmp = ([byte])::with_length(64)
}

// Writer.nentries returns the number of strings interned so far.
export function (stw: &Writer).nentries() -> uint32 {
    return stw.strs.length() as uint32
}

// Writer.lookup looks up string 's' in the writer's table, adding
// a new entry if need be, and returning an index into the table.
export function (mutable stw: &Writer).lookup(s: string) -> uint32 {
    {
        let (idx, ok) = stw.stab[s]
        if ok {
            return idx
        }
    }
    if stw.frozen {
        panic("internal error: string table previously frozen")
    }
    let idx = stw.strs.length() as uint32
    stw.stab[s] = idx
    stw.strs = stw.strs.appending(s)
    return idx
}

// Writer.size computes the memory in bytes needed for the serialized
// version of a stringtab.Writer.
export function (mutable stw: &Writer).size() -> uint32 {
    let mutable rval = 0 as uint32
    stw.tmp = stw.tmp[..<0]
    stw.tmp = uleb128::append_uleb128(stw.tmp, stw.strs.length() as uint)
    rval += stw.tmp.length() as uint32
    for s in stw.strs {
        stw.tmp = stw.tmp[..<0]
        let slen = s.length() as uint
        stw.tmp = uleb128::append_uleb128(stw.tmp, slen)
        rval += (stw.tmp.length() as uint32) + (slen as uint32)
    }
    return rval
}

// Writer.write writes the string table in serialized form to the specified
// io.Writer.
export function (mutable stw: &Writer).write(w: io::Writer) -> Error {
    let wr128 = function(v: uint) -> Error {
        stw.tmp = stw.tmp[..<0]
        stw.tmp = uleb128::append_uleb128(stw.tmp, v)
        {
            let (nw, err) = w.write(stw.tmp)
            if err != nil {
                return fmt::errorf("writing string table: %v", err)
            } else if nw != stw.tmp.length() {
                return fmt::errorf("short write emitting stringtab uleb")
            }
        }
        return nil
    }
    {
        let err = wr128(stw.strs.length() as uint)
        if err != nil {
            return err
        }
    }
    for s in stw.strs {
        {
            let err = wr128(s.length() as uint)
            if err != nil {
                return err
            }
        }
        {
            let (nw, err) = w.write(s as [byte])
            if err != nil {
                return fmt::errorf("writing string table: %v", err)
            } else if nw != (s as [byte]).length() {
                return fmt::errorf("short write emitting stringtab")
            }
        }
    }
    return nil
}

// Writer.freeze sends a signal to the writer that no more additions are
// allowed, only lookups of existing strings (if a lookup triggers
// addition, a panic will result). Useful as a mechanism for
// "finalizing" a string table prior to writing it out.
export function (mutable stw: &Writer).freeze() {
    stw.frozen = true
}

// Reader is a helper for reading a string table previously
// serialized by a Writer.Write call.
export struct Reader {
    r: &slicereader::Reader,
    strs: [string],
}

// new_reader creates a stringtab.Reader to read the contents
// of a string table from 'r'.
export function new_reader(r: &slicereader::Reader) -> &Reader {
    let str = &Reader { r: r }
    return str
}

// Reader.read reads/decodes a string table using the reader provided.
export function (mutable str: &Reader).read() {
    let num_entries = str.r.read_uleb128() as integer
    str.strs = ([string])::with_capacity(num_entries)
    {
        let mutable idx = 0
        while idx < num_entries {
            let slen = str.r.read_uleb128()
            str.strs = str.strs.appending(str.r.read_string(slen as int64))
            idx += 1
        }
    }
}

// Reader.entries returns the number of decoded entries in a string table.
export function (str: &Reader).entries() -> integer {
    return str.strs.length()
}

// Reader.get returns string 'idx' within the string table.
export function (str: &Reader).get(idx: uint32) -> string {
    return str.strs[idx]
}
