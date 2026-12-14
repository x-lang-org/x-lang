// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/protomem.go
module pprof

import internal.profilerecord
import io
import math
import runtime
import strings
import unsafe as _

//go:linkname write_heap_proto runtime/pprof.writeHeapProto
// write_heap_proto writes the current heap profile in protobuf format to w.
function write_heap_proto(w: io::Writer, p: [profilerecord::MemProfileRecord], rate: int64, default_sample_type: string) -> Error {
    let mutable b = new_profile_builder(w)
    b.pb_value_type(TAG_PROFILE_PERIOD_TYPE, "space", "bytes")
    b.pb.int64_opt(TAG_PROFILE_PERIOD, rate)
    b.pb_value_type(TAG_PROFILE_SAMPLE_TYPE, "alloc_objects", "count")
    b.pb_value_type(TAG_PROFILE_SAMPLE_TYPE, "alloc_space", "bytes")
    b.pb_value_type(TAG_PROFILE_SAMPLE_TYPE, "inuse_objects", "count")
    b.pb_value_type(TAG_PROFILE_SAMPLE_TYPE, "inuse_space", "bytes")
    if default_sample_type != "" {
        b.pb.int64_opt(TAG_PROFILE_DEFAULT_SAMPLE_TYPE, b.string_index(default_sample_type))
    }
    let mutable values: [int64] = [0, 0, 0, 0]
    let mutable locs: [uint64] = nil
    for r in p {
        let mutable hide_runtime = true
        {
            let mutable tries = 0
            while tries < 2 {
                let mutable stk = r.stack
                if hide_runtime {
                    for (i, addr) in stk {
                        {
                            let mutable f = runtime::func_for_pc(addr)
                            if f != nil and (strings::has_prefix(f.name(), "runtime.") or strings::has_prefix(f.name(), "internal/runtime/")) {
                                continue
                            }
                        }
                        stk = stk[i..]
                        break
                    }
                }
                locs = b.append_locs_for_stack(locs[..<0], stk)
                if locs.length() > 0 {
                    break
                }
                hide_runtime = false
                tries += 1
            }
        }
        (values[0], values[1]) = scale_heap_sample(r.alloc_objects, r.object_size, rate)
        (values[2], values[3]) = scale_heap_sample(r.in_use_objects(), r.object_size, rate)
        b.pb_sample(values, locs, function() {
            b.pb_label(TAG_SAMPLE_LABEL, "bytes", "", r.object_size)
        })
    }
    return b.build()
}

//go:linkname scale_heap_sample runtime/pprof.scaleHeapSample
// scale_heap_sample adjusts the data from a heap Sample to
// account for its probability of appearing in the collected
// data. heap profiles are a sampling of the memory allocations
// requests in a program. We estimate the unsampled value by dividing
// each collected sample by its probability of appearing in the
// profile. heap profiles rely on a poisson process to determine
// which samples to collect, based on the desired average collection
// rate R. The probability of a sample of size S to appear in that
// profile is 1-exp(-S/R).
function scale_heap_sample(count: int64, avg_size: int64, rate: int64) -> (int64, int64) {
    if count == 0 or avg_size == 0 {
        return (0, 0)
    }
    if rate <= 1 {
        return (count, count * avg_size)
    }
    let scale = 1 / (1 - math::exp(-(avg_size as float) / (rate as float)))
    return (((count as float) * scale) as int64, (((count * avg_size) as float) * scale) as int64)
}
