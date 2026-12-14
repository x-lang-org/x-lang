// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/report/package.go
module report

import regexp

// pkg_re extracts package name, It looks for the first "." or "::" that occurs
// after the last "/". (Searching after the last / allows us to correctly handle
// names that look like "some.url.com/foo.bar".)
let mutable pkg_re = regexp::must_compile("^((.*/)?[\\w\\d_]+)(\\.|::)([^/]*)$")

// package_name returns the package name of the named symbol, or "" if not found.
function package_name(name: string) -> string {
    let m = pkg_re.find_string_submatch(name)
    if m == nil {
        return ""
    }
    return m[1]
}
