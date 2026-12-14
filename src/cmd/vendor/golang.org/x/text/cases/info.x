// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/cases/info.go
module cases

function (c: Info).ccc_val() -> Info {
    if c & EXCEPTION_BIT != 0 {
        return (exceptions[c >> EXCEPTION_SHIFT] as Info) & CCC_MASK
    }
    return c & CCC_MASK
}

function (c: Info).ccc_type() -> Info {
    let ccc = c.ccc_val()
    if ccc <= CCC_ZERO {
        return CCC_ZERO
    }
    return ccc
}

// Info.is_break returns whether this character should introduce a break.
function (c: Info).is_break() -> boolean {
    return c.ccc_val() == CCC_BREAK
}

// Info.is_letter returns whether the character is of break type ALetter, Hebrew_Letter,
// Numeric, ExtendNumLet, or Extend.
function (c: Info).is_letter() -> boolean {
    let ccc = c.ccc_val()
    if ccc == CCC_ZERO {
        return not c.is_case_ignorable()
    }
    return ccc != CCC_BREAK
}
