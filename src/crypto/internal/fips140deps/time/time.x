// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !windows

// X 0.0.2 — src/crypto/internal/fips140deps/time/time.x
module time

import unsafe as _

//x:linkname high_precision_now crypto/internal/fips140deps/time.HighPrecisionNow
// high_precision_now returns a high-resolution timestamp suitable for measuring
// small time differences. It uses the time package's monotonic clock.
// Its unit, epoch, and resolution are unspecified, and may change, but can be
// assumed to be sufficiently precise to measure time differences on the order
// of tens to hundreds of nanoseconds.
export function high_precision_now() -> int64 {
    return mono_time()
}

//x:linkname mono_time crypto/internal/fips140deps/time.monoTime
extern function mono_time() -> int64
