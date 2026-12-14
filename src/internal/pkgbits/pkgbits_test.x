// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/pkgbits/pkgbits_test.go
module pkgbits_test

import internal.pkgbits
import strings
import testing

export function test_round_trip(mutable t: &testing::T) {
    for version in [pkgbits::V0, pkgbits::V1, pkgbits::V2, pkgbits::V3, pkgbits::V4, pkgbits::V5, pkgbits::V6] {
        let mutable pw = pkgbits::new_pkg_encoder(version, -1)
        let mutable w = pw.new_encoder(pkgbits::SECTION_META, pkgbits::SYNC_PUBLIC)
        w.flush()
        let mutable b = strings::Builder {}
        _ = pw.dump_to(&b)
        let input = b.string()
        let mutable pr = pkgbits::new_pkg_decoder("package_id", input)
        let mutable r = pr.new_decoder(pkgbits::SECTION_META, pkgbits::PUBLIC_ROOT_IDX, pkgbits::SYNC_PUBLIC)
        if r.version() != w.version() {
            t.common.errorf("Expected reader version %d to be the writer version %d", r.version(), w.version())
        }
    }
}

export function test_versions(mutable t: &testing::T) {
    struct Vfpair {
        v: pkgbits::Version,
        f: pkgbits::Field,
    }
    for c in [
        Vfpair { v: pkgbits::V1, f: pkgbits::FLAGS }, Vfpair { v: pkgbits::V2, f: pkgbits::FLAGS },
        Vfpair { v: pkgbits::V0, f: pkgbits::HAS_INIT },
        Vfpair { v: pkgbits::V1, f: pkgbits::HAS_INIT },
        Vfpair { v: pkgbits::V0, f: pkgbits::DERIVED_FUNC_INSTANCE },
        Vfpair { v: pkgbits::V1, f: pkgbits::DERIVED_FUNC_INSTANCE },
        Vfpair { v: pkgbits::V0, f: pkgbits::DERIVED_INFO_NEEDED },
        Vfpair { v: pkgbits::V1, f: pkgbits::DERIVED_INFO_NEEDED },
        Vfpair { v: pkgbits::V2, f: pkgbits::ALIAS_TYPE_PARAM_NAMES },
        Vfpair { v: pkgbits::V3, f: pkgbits::COMPACT_COMP_LITERALS },
        Vfpair { v: pkgbits::V4, f: pkgbits::GENERIC_METHODS },
        Vfpair { v: pkgbits::V5, f: pkgbits::PRESERVE_METHOD_ORDER },
        Vfpair { v: pkgbits::V6, f: pkgbits::EXPLICIT_EXPORT }
    ] {
        if not c.v.has(c.f) {
            t.common.errorf("Expected version %v to have field %v", c.v, c.f)
        }
    }
    for c in [
        Vfpair { v: pkgbits::V0, f: pkgbits::FLAGS },
        Vfpair { v: pkgbits::V2, f: pkgbits::HAS_INIT },
        Vfpair { v: pkgbits::V2, f: pkgbits::DERIVED_FUNC_INSTANCE },
        Vfpair { v: pkgbits::V2, f: pkgbits::DERIVED_INFO_NEEDED },
        Vfpair { v: pkgbits::V0, f: pkgbits::ALIAS_TYPE_PARAM_NAMES },
        Vfpair { v: pkgbits::V1, f: pkgbits::ALIAS_TYPE_PARAM_NAMES },
        Vfpair { v: pkgbits::V0, f: pkgbits::COMPACT_COMP_LITERALS },
        Vfpair { v: pkgbits::V1, f: pkgbits::COMPACT_COMP_LITERALS },
        Vfpair { v: pkgbits::V2, f: pkgbits::COMPACT_COMP_LITERALS },
        Vfpair { v: pkgbits::V0, f: pkgbits::GENERIC_METHODS },
        Vfpair { v: pkgbits::V1, f: pkgbits::GENERIC_METHODS },
        Vfpair { v: pkgbits::V2, f: pkgbits::GENERIC_METHODS },
        Vfpair { v: pkgbits::V3, f: pkgbits::GENERIC_METHODS },
        Vfpair { v: pkgbits::V0, f: pkgbits::PRESERVE_METHOD_ORDER },
        Vfpair { v: pkgbits::V1, f: pkgbits::PRESERVE_METHOD_ORDER },
        Vfpair { v: pkgbits::V2, f: pkgbits::PRESERVE_METHOD_ORDER },
        Vfpair { v: pkgbits::V3, f: pkgbits::PRESERVE_METHOD_ORDER },
        Vfpair { v: pkgbits::V4, f: pkgbits::PRESERVE_METHOD_ORDER }
    ] {
        if c.v.has(c.f) {
            t.common.errorf("Expected version %v to not have field %v", c.v, c.f)
        }
    }
}
