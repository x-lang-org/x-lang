// errorcheck -t 10
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/initexp.x
module p

let x = f() + z()

function f() -> integer {
    return a1() + a2() + a3() + a4() + a5() + a6() + a7()
}

function z() -> integer {
    return x
}

function a1() -> integer {
    return b1() + b2() + b3() + b4() + b5() + b6() + b7()
}

function a2() -> integer {
    return b1() + b2() + b3() + b4() + b5() + b6() + b7()
}

function a3() -> integer {
    return b1() + b2() + b3() + b4() + b5() + b6() + b7()
}

function a4() -> integer {
    return b1() + b2() + b3() + b4() + b5() + b6() + b7()
}

function a5() -> integer {
    return b1() + b2() + b3() + b4() + b5() + b6() + b7()
}

function a6() -> integer {
    return b1() + b2() + b3() + b4() + b5() + b6() + b7()
}

function a7() -> integer {
    return b1() + b2() + b3() + b4() + b5() + b6() + b7()
}

function a8() -> integer {
    return b1() + b2() + b3() + b4() + b5() + b6() + b7()
}

function b1() -> integer {
    return a1() + a2() + a3() + a4() + a5() + a6() + a7()
}

function b2() -> integer {
    return a1() + a2() + a3() + a4() + a5() + a6() + a7()
}

function b3() -> integer {
    return a1() + a2() + a3() + a4() + a5() + a6() + a7()
}

function b4() -> integer {
    return a1() + a2() + a3() + a4() + a5() + a6() + a7()
}

function b5() -> integer {
    return a1() + a2() + a3() + a4() + a5() + a6() + a7()
}

function b6() -> integer {
    return a1() + a2() + a3() + a4() + a5() + a6() + a7()
}

function b7() -> integer {
    return a1() + a2() + a3() + a4() + a5() + a6() + a7()
}

function b8() -> integer {
    return a1() + a2() + a3() + a4() + a5() + a6() + a7()
}
