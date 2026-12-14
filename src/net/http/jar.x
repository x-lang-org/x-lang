// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/jar.go
module http

import net.url

// A CookieJar manages storage and use of cookies in HTTP requests.
// Implementations of CookieJar must be safe for concurrent use by multiple
// tasks.
// The net/http/cookiejar package provides a CookieJar implementation.
export interface CookieJar {
    function set_cookies(u: &url::URL, cookies: [&Cookie])
    function cookies(u: &url::URL) -> [&Cookie]
}
