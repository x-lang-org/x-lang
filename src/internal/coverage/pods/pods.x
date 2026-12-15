// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/coverage/pods/pods.x
module pods

import cmp
import fmt
import internal.coverage
import os
import path.filepath
import regexp
import slices
import strconv
import strings

// Pod encapsulates a set of files emitted during the executions of a
// coverage-instrumented binary. Each pod contains a single meta-data
// file, and then 0 or more counter data files that refer to that
// meta-data file. Pods are intended to simplify processing of
// coverage output files in the case where we have several coverage
// output directories containing output files derived from more
// than one instrumented executable. In the case where the files that
// make up a pod are spread out across multiple directories, each
// element of the "Origins" field below will be populated with the
// index of the originating directory for the corresponding counter
// data file (within the slice of input dirs handed to CollectPods).
// The ProcessIDs field will be populated with the process ID of each
// data file in the CounterDataFiles slice.
export struct Pod {
    export meta_file: string,
    export counter_data_files: [string],
    export origins: [integer],
    export process_i_ds: [integer],
}

// collect_pods visits the files contained within the directories in
// the list 'dirs', collects any coverage-related files, partitions
// them into pods, and returns a list of the pods to the caller, along
// with an error if something went wrong during directory/file
// reading.
// CollectPods skips over any file that is not related to coverage
// (e.g. avoids looking at things that are not meta-data files or
// counter-data files). CollectPods also skips over 'orphaned' counter
// data files (e.g. counter data files for which we can't find the
// corresponding meta-data file). If "warn" is true, CollectPods will
// issue warnings to stderr when it encounters non-fatal problems (for
// orphans or a directory with no meta-data files).
export function collect_pods(dirs: [string], warn: boolean) -> ([Pod], Error) {
    let mutable files = ([string])::with_length(0)
    let mutable dir_indices = ([integer])::with_length(0)
    for (k, dir) in dirs {
        let (dents, err) = os::read_dir(dir)
        if err != nil {
            return (nil, err)
        }
        for e in dents {
            if e.is_dir() {
                continue
            }
            files = files.appending(filepath::join(dir, e.name()))
            dir_indices = dir_indices.appending(k)
        }
    }
    return (collect_pods_impl(files, dir_indices, warn), nil)
}

// collect_pods_from_files functions the same as "CollectPods" but
// operates on an explicit list of files instead of a directory.
export function collect_pods_from_files(files: [string], warn: boolean) -> [Pod] {
    return collect_pods_impl(files, nil, warn)
}

struct FileWithAnnotations {
    file: string,
    origin: integer,
    pid: integer,
}

struct ProtoPod {
    mf: string,
    elements: [FileWithAnnotations],
}

// collect_pods_impl examines the specified list of files and picks out
// subsets that correspond to coverage pods. The first stage in this
// process is collecting a set { M1, M2, ... MN } where each M_k is a
// distinct coverage meta-data file. We then create a single pod for
// each meta-data file M_k, then find all of the counter data files
// that refer to that meta-data file (recall that the counter data
// file name incorporates the meta-data hash), and add the counter
// data file to the appropriate pod.
// This process is complicated by the fact that we need to keep track
// of directory indices for counter data files. Here is an example to
// motivate:
// directory 1:
// M1   covmeta.9bbf1777f47b3fcacb05c38b035512d6
// C1   covcounters.9bbf1777f47b3fcacb05c38b035512d6.1677673.1662138360208416486
// C2   covcounters.9bbf1777f47b3fcacb05c38b035512d6.1677637.1662138359974441782
// directory 2:
// M2   covmeta.9bbf1777f47b3fcacb05c38b035512d6
// C3   covcounters.9bbf1777f47b3fcacb05c38b035512d6.1677445.1662138360208416480
// C4   covcounters.9bbf1777f47b3fcacb05c38b035512d6.1677677.1662138359974441781
// M3   covmeta.a723844208cea2ae80c63482c78b2245
// C5   covcounters.a723844208cea2ae80c63482c78b2245.3677445.1662138360208416480
// C6   covcounters.a723844208cea2ae80c63482c78b2245.1877677.1662138359974441781
// In these two directories we have three meta-data files, but only
// two are distinct, meaning that we'll wind up with two pods. The
// first pod (with meta-file M1) will have four counter data files
// (C1, C2, C3, C4) and the second pod will have two counter data files
// (C5, C6).
function collect_pods_impl(files: [string], dir_indices: [integer], warn: boolean) -> [Pod] {
    let mutable meta_re = regexp::must_compile(fmt::sprintf("^%s\\.(\\S+)$", coverage::META_FILE_PREF))
    let mutable mm = ({string: ProtoPod})::new()
    for f in files {
        let base = filepath::base(f)
        {
            let m = meta_re.find_string_submatch(base)
            if m != nil {
                let tag = m[1]
                {
                    let (_, ok) = mm[tag]
                    if not ok {
                        mm[tag] = ProtoPod { mf: f }
                    }
                }
            }
        }
    }
    let mutable counter_re = regexp::must_compile(fmt::sprintf(coverage::COUNTER_FILE_REGEXP, coverage::COUNTER_FILE_PREF))
    for (k, f) in files {
        let base = filepath::base(f)
        {
            let m = counter_re.find_string_submatch(base)
            if m != nil {
                let tag = m[1]
                let (pid, err) = strconv::atoi(m[2])
                if err != nil {
                    continue
                }
                {
                    let (mutable v, ok) = mm[tag]
                    if ok {
                        let mutable idx = -1
                        if dir_indices != nil {
                            idx = dir_indices[k]
                        }
                        let fo = FileWithAnnotations { file: f, origin: idx, pid: pid }
                        v.elements = v.elements.appending(fo)
                        mm[tag] = v
                    } else {
                        if warn {
                            warning("skipping orphaned counter file: %s", f)
                        }
                    }
                }
            }
        }
    }
    if mm.length() == 0 {
        if warn {
            warning("no coverage data files found")
        }
        return nil
    }
    let mutable pods = ([Pod])::with_capacity(mm.length())
    for p in mm.values() {
        slices::sort_func(p.elements, function(a: FileWithAnnotations, b: FileWithAnnotations) -> integer {
            {
                let r = cmp::compare(a.origin, b.origin)
                if r != 0 {
                    return r
                }
            }
            return strings::compare(a.file, b.file)
        })
        let mutable pod = Pod {
            meta_file: p.mf,
            counter_data_files: ([string])::with_capacity(p.elements.length()),
            origins: ([integer])::with_capacity(p.elements.length()),
            process_i_ds: ([integer])::with_capacity(p.elements.length()),
        }
        for e in p.elements {
            pod.counter_data_files = pod.counter_data_files.appending(e.file)
            pod.origins = pod.origins.appending(e.origin)
            pod.process_i_ds = pod.process_i_ds.appending(e.pid)
        }
        pods = pods.appending(pod)
    }
    slices::sort_func(pods, function(a: Pod, b: Pod) -> integer {
        return strings::compare(a.meta_file, b.meta_file)
    })
    return pods
}

function warning(s: string, a: [any]...) {
    fmt::fprintf(os::stderr, "warning: ")
    fmt::fprintf(os::stderr, s, a...)
    fmt::fprintf(os::stderr, "\n")
}
