// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package coverage contains APIs for writing coverage profile data at runtime
// from long-running and/or server programs that do not terminate via [os.Exit].

// Translated from go1.27.5 src/runtime/coverage/coverage.go
module coverage

import internal.coverage.cfile
import io
import unsafe as _

//go:linkname init_hook runtime/coverage.initHook
// init_hook is invoked from main.init in programs built with -cover.
// The call is emitted by the compiler.
function init_hook(istest: boolean) {
    cfile::init_hook(istest)
}

//go:linkname write_meta_dir runtime/coverage.WriteMetaDir
// write_meta_dir writes a coverage meta-data file for the currently
// running program to the directory specified in 'dir'. An error will
// be returned if the operation can't be completed successfully (for
// example, if the currently running program was not built with
// "-cover", or if the directory does not exist).
export function write_meta_dir(dir: string) -> Error {
    return cfile::write_meta_dir(dir)
}

//go:linkname write_meta runtime/coverage.WriteMeta
// write_meta writes the meta-data content (the payload that would
// normally be emitted to a meta-data file) for the currently running
// program to the writer 'w'. An error will be returned if the
// operation can't be completed successfully (for example, if the
// currently running program was not built with "-cover", or if a
// write fails).
export function write_meta(w: io::Writer) -> Error {
    return cfile::write_meta(w)
}

//go:linkname write_counters_dir runtime/coverage.WriteCountersDir
// write_counters_dir writes a coverage counter-data file for the
// currently running program to the directory specified in 'dir'. An
// error will be returned if the operation can't be completed
// successfully (for example, if the currently running program was not
// built with "-cover", or if the directory does not exist). The
// counter data written will be a snapshot taken at the point of the
// call.
export function write_counters_dir(dir: string) -> Error {
    return cfile::write_counters_dir(dir)
}

//go:linkname write_counters runtime/coverage.WriteCounters
// write_counters writes coverage counter-data content for the
// currently running program to the writer 'w'. An error will be
// returned if the operation can't be completed successfully (for
// example, if the currently running program was not built with
// "-cover", or if a write fails). The counter data written will be a
// snapshot taken at the point of the invocation.
export function write_counters(w: io::Writer) -> Error {
    return cfile::write_counters(w)
}

//go:linkname clear_counters runtime/coverage.ClearCounters
// clear_counters clears/resets all coverage counter variables in the
// currently running program. It returns an error if the program in
// question was not built with the "-cover" flag. Clearing of coverage
// counters is also not supported for programs not using atomic
// counter mode (see more detailed comments below for the rationale
// here).
export function clear_counters() -> Error {
    return cfile::clear_counters()
}
