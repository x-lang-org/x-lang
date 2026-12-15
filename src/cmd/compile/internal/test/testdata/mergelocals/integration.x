// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

// This type and the following one will share the same GC shape and size.
export struct Pointery {
    p: &Pointery,
    x: [integer; 1024],
}

export struct Pointery2 {
    p: &Pointery2,
    x: [integer; 1024],
}

// This type and the following one will have the same size.
export struct Vanilla {
    np: uintptr,
    x: [integer; 1024],
}

export struct Vanilla2 {
    np: uintptr,
    x: [integer; 1023],
    y: integer,
}

export struct Single {
    np: uintptr,
    x: [integer; 1023],
}

export let mutable g: integer

//x:noinline
function clobber() {
    g += 1
}

export function abc(mutable i: integer, mutable j: integer) -> integer {
    let mutable r = 0
    clobber()
    if i < 101 {
        let mutable v2: Vanilla = Vanilla {}
        v2.x[i] = j
        r += v2.x[j]
    }
    if j != 303 {
        let mutable v3: Vanilla2 = Vanilla2 {}
        v3.x[i] = j
        r += v3.x[j]
    }
    clobber()
    let mutable s: Single = Single {}
    s.x[i] = j
    r += s.x[j]
    let mutable p1: Pointery = Pointery {}
    let mutable p2: Pointery = Pointery {}
    p1.x[i] = j
    r += p1.x[j]
    p2.x[i] = j
    r += p2.x[j]
    if j != 505 {
        let mutable xp3: Pointery2 = Pointery2 {}
        xp3.x[i] = j
        r += xp3.x[j]
    }
    if i == (j * 2) {
        p2.x[i] += j
        r += p2.x[j]
    } else {
        let mutable xp4: Pointery2 = Pointery2 {}
        xp4.x[i] = j
        r += xp4.x[j]
    }
    return r + g
}
