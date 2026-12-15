// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import unsafe

//x:noinline
function convert(mutable s: string) -> [byte] {
    return (s as [byte])
}

function issue12225() {
    println(*(((&convert("")[0]) as unsafe::Pointer) as (&integer)))
    println(*(((&("" as [byte])[0]) as unsafe::Pointer) as (&integer)))
}
