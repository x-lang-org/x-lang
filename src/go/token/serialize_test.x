// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/token/serialize_test.go
module token

import bytes
import encoding.gob
import fmt
import slices
import testing

// equal returns nil if p and q describe the same file set;
// otherwise it returns an error describing the discrepancy.
function equal(mutable p: &FileSet, mutable q: &FileSet) -> Error {
    if p == q {
        return nil
    }
    p.mutex.lock()
    q.mutex.lock()
    defer q.mutex.unlock()
    defer p.mutex.unlock()
    if p.base_field != q.base_field {
        return fmt::errorf("different bases: %d != %d", p.base_field, q.base_field)
    }
    let pfiles = slices::collect(p.tree.all())
    let qfiles = slices::collect(q.tree.all())
    if pfiles.length() != qfiles.length() {
        return fmt::errorf("different number of files: %d != %d", pfiles.length(), qfiles.length())
    }
    for (i, f) in pfiles {
        let g = qfiles[i]
        if f.name_field != g.name_field {
            return fmt::errorf("different filenames: %q != %q", f.name_field, g.name_field)
        }
        if f.base_field != g.base_field {
            return fmt::errorf("different base for %q: %d != %d", f.name_field, f.base_field, g.base_field)
        }
        if f.size_field != g.size_field {
            return fmt::errorf("different size for %q: %d != %d", f.name_field, f.size_field, g.size_field)
        }
        for (j, l) in f.lines_field {
            let m = g.lines_field[j]
            if l != m {
                return fmt::errorf("different offsets for %q", f.name_field)
            }
        }
        for (j, l) in f.infos {
            let m = g.infos[j]
            if l.offset != m.offset or l.filename != m.filename or l.line != m.line {
                return fmt::errorf("different infos for %q", f.name_field)
            }
        }
    }
    return nil
}

function check_serialize(mutable t: &testing::T, mutable p: &FileSet) {
    let mutable buf = bytes::Buffer {}
    let encode = function(x: any) -> Error {
        return gob::new_encoder(&buf).encode(x)
    }
    {
        let err = p.write(encode)
        if err != nil {
            t.common.errorf("writing fileset failed: %s", err)
            return
        }
    }
    let mutable q = new_file_set()
    let decode = function(x: any) -> Error {
        return gob::new_decoder(&buf).decode(x)
    }
    {
        let err = q.read(decode)
        if err != nil {
            t.common.errorf("reading fileset failed: %s", err)
            return
        }
    }
    {
        let err = equal(p, q)
        if err != nil {
            t.common.errorf("filesets not identical: %s", err)
        }
    }
}

export function test_serialization(t: &testing::T) {
    let mutable p = new_file_set()
    check_serialize(t, p)
    for i in 0..<10 {
        let mutable f = p.add_file(fmt::sprintf("file%d", i), p.base() + i, i * 100)
        check_serialize(t, p)
        let mutable line = 1000
        {
            let mutable offs = 0
            while offs < f.size() {
                f.add_line(offs)
                if offs % 7 == 0 {
                    f.add_line_info(offs, fmt::sprintf("file%d", offs), line)
                    line += 33
                }
                offs += 40 + i
            }
        }
        check_serialize(t, p)
    }
}
