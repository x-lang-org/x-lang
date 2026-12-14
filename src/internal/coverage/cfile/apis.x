// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/cfile/apis.go
module cfile

import fmt
import internal.coverage
import internal.coverage.rtcov
import io
import sync.atomic
import unsafe

// write_meta_dir implements [runtime/coverage.WriteMetaDir].
export function write_meta_dir(dir: string) -> Error {
    if not final_hash_computed {
        return fmt::errorf("error: no meta-data available (binary not built with -cover?)")
    }
    return emit_meta_data_to_directory(dir, rtcov::meta.list)
}

// write_meta implements [runtime/coverage.WriteMeta].
export function write_meta(w: io::Writer) -> Error {
    if w == nil {
        return fmt::errorf("error: nil writer in WriteMeta")
    }
    if not final_hash_computed {
        return fmt::errorf("error: no meta-data available (binary not built with -cover?)")
    }
    let ml = rtcov::meta.list
    return write_meta_data(w, ml, cmode, cgran, final_hash)
}

// write_counters_dir implements [runtime/coverage.WriteCountersDir].
export function write_counters_dir(dir: string) -> Error {
    if cmode != coverage::CTR_MODE_ATOMIC {
        return fmt::errorf("WriteCountersDir invoked for program built with -covermode=%s (please use -covermode=atomic)", cmode.string())
    }
    return emit_counter_data_to_directory(dir)
}

// write_counters implements [runtime/coverage.WriteCounters].
export function write_counters(w: io::Writer) -> Error {
    if w == nil {
        return fmt::errorf("error: nil writer in WriteCounters")
    }
    if cmode != coverage::CTR_MODE_ATOMIC {
        return fmt::errorf("WriteCounters invoked for program built with -covermode=%s (please use -covermode=atomic)", cmode.string())
    }
    let cl = get_cov_counter_list()
    if cl.length() == 0 {
        return fmt::errorf("program not built with -cover")
    }
    if not final_hash_computed {
        return fmt::errorf("meta-data not written yet, unable to write counter data")
    }
    let pm = rtcov::meta.pkg_map
    let mutable s = &EmitState { counterlist: cl, pkgmap: pm }
    return s.emit_counter_data_to_writer(w)
}

// clear_counters implements [runtime/coverage.ClearCounters].
export function clear_counters() -> Error {
    let cl = get_cov_counter_list()
    if cl.length() == 0 {
        return fmt::errorf("program not built with -cover")
    }
    if cmode != coverage::CTR_MODE_ATOMIC {
        return fmt::errorf("ClearCounters invoked for program built with -covermode=%s (please use -covermode=atomic)", cmode.string())
    }
    for c in cl {
        let mutable sd = unsafe::slice(c.counters as unsafe::Pointer as &atomic::Uint32, c.len as integer)
        {
            let mutable i = 0
            while i < sd.length() {
                let sdi = sd[i].load()
                if sdi == 0 {
                    i += 1
                    continue
                }
                let n_ctrs = sdi
                {
                    let mutable j = 0
                    while j < n_ctrs as integer {
                        sd[i + coverage::FIRST_CTR_OFFSET + j].store(0)
                        j += 1
                    }
                }
                i += coverage::FIRST_CTR_OFFSET + (n_ctrs as integer) - 1
                i += 1
            }
        }
    }
    return nil
}
