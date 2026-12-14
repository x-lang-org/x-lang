// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/export_test.go
module os

import unsafe as _

//go:linkname atime os.Atime
export let atime = atime_inner

//go:linkname err_write_at_in_append_mode os.ErrWriteAtInAppendMode
export let err_write_at_in_append_mode = err_write_at_in_append_mode_inner

//go:linkname err_pattern_has_separator os.ErrPatternHasSeparator
export let err_pattern_has_separator = err_pattern_has_separator_inner

//go:linkname err_path_escapes os.ErrPathEscapes
export let err_path_escapes = err_path_escapes_inner

function init() {
    check_wrap_err = true
}

//go:linkname export_read_file_contents os.ExportReadFileContents
export let export_read_file_contents = read_file_contents

// Cleanuper stands in for *testing.T, since we can't import testing in os.
interface Cleanuper {
    function cleanup(_: () -> unit)
}

//go:linkname set_stat_hook os.SetStatHook
export function set_stat_hook(t: Cleanuper, f: (&File, string) -> (FileInfo, Error)) {
    let oldstathook = stathook
    t.cleanup(function() {
        stathook = oldstathook
    })
    stathook = f
}
