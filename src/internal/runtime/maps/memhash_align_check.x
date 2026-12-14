// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 || 386

// X 0.0.1 — src/internal/runtime/maps/memhash_align_check.x
module maps

import unsafe as _

//x:linkname check_masks_and_shifts_alignment internal/runtime/maps.checkMasksAndShiftsAlignment
// stub for memhash_{386,amd64}.s
extern function check_masks_and_shifts_alignment() -> boolean
