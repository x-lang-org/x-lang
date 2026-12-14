// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/pgo/serialize.go
module pgo

import bufio
import fmt
import io

const SERIALIZATION_HEADER = "GO PREPROFILE V1\n"

// Profile.write_to writes a serialized representation of Profile to w.
// FromSerialized can parse the format back to Profile.
// WriteTo implements io.WriterTo.Write.
export function (d: &Profile).write_to(w: io::Writer) -> (int64, Error) {
    let mutable bw = bufio::new_writer(w)
    let mutable written: int64 = 0
    let (mutable n, mutable err) = bw.write_string(SERIALIZATION_HEADER)
    written += n as int64
    if err != nil {
        return (written, err)
    }
    for edge in d.named_edge_map.by_weight {
        let weight = d.named_edge_map.weight[edge]
        (n, err) = fmt::fprintln(bw, edge.caller_name)
        written += n as int64
        if err != nil {
            return (written, err)
        }
        (n, err) = fmt::fprintln(bw, edge.callee_name)
        written += n as int64
        if err != nil {
            return (written, err)
        }
        (n, err) = fmt::fprintf(bw, "%d %d\n", edge.call_site_offset, weight)
        written += n as int64
        if err != nil {
            return (written, err)
        }
    }
    {
        let err = bw.flush()
        if err != nil {
            return (written, err)
        }
    }
    return (written, nil)
}
