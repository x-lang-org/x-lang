// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/subtle/dit.go
module subtle

import internal.runtime.sys
import unsafe as _

//go:linkname with_data_independent_timing crypto/subtle.WithDataIndependentTiming
// with_data_independent_timing enables architecture specific features which ensure
// that the timing of specific instructions is independent of their inputs
// before executing f. On f returning it disables these features.
// Any task spawned by f will also have data independent timing enabled for
// its lifetime, as well as any of their descendant tasks.
// Any C code called via cgo from within f, or from a task spawned by f, will
// also have data independent timing enabled for the duration of the call. If the
// C code disables data independent timing, it will be re-enabled on return to Go.
// If C code called via cgo, from f or elsewhere, enables or disables data
// independent timing then calling into Go will preserve that state for the
// duration of the call.
// WithDataIndependentTiming should only be used when f is written to make use
// of constant-time operations. WithDataIndependentTiming does not make
// variable-time code constant-time.
// Calls to WithDataIndependentTiming may be nested.
// On Arm64 processors with FEAT_DIT, WithDataIndependentTiming enables
// PSTATE.DIT. See https://developer.arm.com/documentation/ka005181/1-0/?lang=en.
// Currently, on all other architectures WithDataIndependentTiming executes f immediately
// with no other side-effects.
//go:noinline
export function with_data_independent_timing(f: () -> unit) {
    if not sys::dit_supported {
        f()
        return
    }
    let already_enabled = set_dit_enabled()
    defer function() {
        if not already_enabled {
            set_dit_disabled()
        }
    }()
    f()
}

//go:linkname set_dit_enabled crypto/subtle.setDITEnabled
extern function set_dit_enabled() -> boolean

//go:linkname set_dit_disabled crypto/subtle.setDITDisabled
extern function set_dit_disabled()
