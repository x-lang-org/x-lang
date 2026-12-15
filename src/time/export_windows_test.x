// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/time/export_windows_test.x
module time

import unsafe as _

//x:linkname force_aus_from_tzi_for_testing time.ForceAusFromTZIForTesting
export function force_aus_from_tzi_for_testing() {
    reset_local_once_for_test()
    local_once.do(function() {
        init_local_from_tzi(&aus)
    })
}

//x:linkname force_us_pacific_from_tzi_for_testing time.ForceUSPacificFromTZIForTesting
export function force_us_pacific_from_tzi_for_testing() {
    reset_local_once_for_test()
    local_once.do(function() {
        init_local_from_tzi(&us_pacific)
    })
}

//x:linkname to_english_name time.ToEnglishName
export function to_english_name(stdname: string, dstname: string) -> (string, Error) {
    return to_english_name_inner(stdname, dstname)
}
