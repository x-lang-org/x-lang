// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/http/cookiejar/dummy_publicsuffix_test.x
module cookiejar_test

import net.http.cookiejar

struct Dummypsl {
    export list: cookiejar::PublicSuffixList,
}

export function (Dummypsl).public_suffix(domain: string) -> string {
    return domain
}

export function (Dummypsl).string() -> string {
    return "dummy"
}

let publicsuffix = Dummypsl {}
