// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/internal/objabi/stack.x
module objabi

import internal.abi
import internal.buildcfg

export function stack_nosplit(race: boolean) -> integer {
    return abi::STACK_NOSPLIT_BASE * stack_guard_multiplier(race)
}

// stack_guard_multiplier returns a multiplier to apply to the default
// stack guard size. Larger multipliers are used for non-optimized
// builds that have larger stack frames or for specific targets.
function stack_guard_multiplier(race: boolean) -> integer {
    let mutable n = 1
    if buildcfg::goos == "aix" or buildcfg::goos == "openbsd" {
        n += 1
    }
    if race {
        n += 1
    }
    return n
}
