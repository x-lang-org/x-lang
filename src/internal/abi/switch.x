// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/switch.go
module abi

import internal.goarch
import unsafe as _

export struct InterfaceSwitch {
    export cache: &InterfaceSwitchCache,
    export n_cases: integer,
    export cases: [&InterfaceType; 1],
}

export struct InterfaceSwitchCache {
    export mask: uintptr,
    export entries: [InterfaceSwitchCacheEntry; 1],
}

export struct InterfaceSwitchCacheEntry {
    export typ: uintptr,
    export case: integer,
    export itab: uintptr,
}

//go:linkname use_interface_switch_cache internal/abi.UseInterfaceSwitchCache
export function use_interface_switch_cache(arch: goarch::ArchFamilyType) -> boolean {
    when arch is {
        goarch::AMD64 | goarch::ARM64 | goarch::LOONG64 | goarch::MIPS | goarch::MIPS64 | goarch::PPC64 | goarch::RISCV64 | goarch::S390_X => {
            return true
        }
        _ => {
            return false
        }
    }
}

export struct TypeAssert {
    export cache: &TypeAssertCache,
    export inter: &InterfaceType,
    export can_fail: boolean,
}

export struct TypeAssertCache {
    export mask: uintptr,
    export entries: [TypeAssertCacheEntry; 1],
}

export struct TypeAssertCacheEntry {
    export typ: uintptr,
    export itab: uintptr,
}
