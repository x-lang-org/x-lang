// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/match_test.go
module testing

import fmt
import reflect
import regexp
import strings
import unicode

function init() {
    testing_testing = true
}

// Verify that our IsSpace agrees with unicode.IsSpace.
export function test_is_space(mutable t: &T) {
    let mutable n = 0
    {
        let mutable r = 0 as character
        while r <= unicode::MAX_RUNE {
            if is_space(r) != unicode::is_space(r) {
                t.common.errorf("IsSpace(%U)=%t incorrect", r, is_space(r))
                n += 1
                if n > 10 {
                    return
                }
            }
            r += 1
        }
    }
}

export function test_split_regexp(mutable t: &T) {
    let res = function(s: [string]...) -> FilterMatch {
        return s as SimpleMatch
    }
    let alt = function(m: [FilterMatch]...) -> FilterMatch {
        return m as AlternationMatch
    }
    let test_cases: [struct { pattern: string, result: FilterMatch }] = [
        struct { pattern: string, result: FilterMatch } { pattern: "", result: res("") },
        struct { pattern: string, result: FilterMatch } { pattern: "/", result: res("", "") },
        struct { pattern: string, result: FilterMatch } { pattern: "//", result: res("", "", "") },
        struct { pattern: string, result: FilterMatch } { pattern: "A", result: res("A") },
        struct { pattern: string, result: FilterMatch } { pattern: "A/B", result: res("A", "B") },
        struct { pattern: string, result: FilterMatch } { pattern: "A/B/", result: res("A", "B", "") },
        struct { pattern: string, result: FilterMatch } { pattern: "/A/B/", result: res("", "A", "B", "") },
        struct { pattern: string, result: FilterMatch } { pattern: "[A]/(B)", result: res("[A]", "(B)") },
        struct { pattern: string, result: FilterMatch } { pattern: "[/]/[/]", result: res("[/]", "[/]") },
        struct { pattern: string, result: FilterMatch } { pattern: "[/]/[:/]", result: res("[/]", "[:/]") },
        struct { pattern: string, result: FilterMatch } { pattern: "/]", result: res("", "]") },
        struct { pattern: string, result: FilterMatch } { pattern: "]/", result: res("]", "") },
        struct { pattern: string, result: FilterMatch } { pattern: "]/[/]", result: res("]", "[/]") },
        struct { pattern: string, result: FilterMatch } { pattern: "([)/][(])", result: res("([)/][(])") },
        struct { pattern: string, result: FilterMatch } { pattern: "[(]/[)]", result: res("[(]", "[)]") },
        struct { pattern: string, result: FilterMatch } { pattern: "A/B|C/D", result: alt(res("A", "B"), res("C", "D")) },
        struct { pattern: string, result: FilterMatch } { pattern: ")/", result: res(")/") },
        struct { pattern: string, result: FilterMatch } { pattern: ")/(/)", result: res(")/(", ")") },
        struct { pattern: string, result: FilterMatch } { pattern: "a[/)b", result: res("a[/)b") },
        struct { pattern: string, result: FilterMatch } { pattern: "(/]", result: res("(/]") },
        struct { pattern: string, result: FilterMatch } { pattern: "(/", result: res("(/") },
        struct { pattern: string, result: FilterMatch } { pattern: "[/]/[/", result: res("[/]", "[/") },
        struct { pattern: string, result: FilterMatch } { pattern: "\\p{/}", result: res("\\p{", "}") },
        struct { pattern: string, result: FilterMatch } { pattern: "\\p/", result: res("\\p", "") },
        struct { pattern: string, result: FilterMatch } { pattern: "[[:/:]]", result: res("[[:/:]]") }
    ]
    for tc in test_cases {
        let a = split_regexp(tc.pattern)
        if not reflect::deep_equal(a, tc.result) {
            t.common.errorf("splitRegexp(%q) = %#v; want %#v", tc.pattern, a, tc.result)
        }
        {
            let (_, err) = regexp::compile(tc.pattern)
            if err != nil {
                let mutable ok = true
                {
                    let err = a.verify("", regexp::match_string)
                    if err != nil {
                        ok = false
                    }
                }
                if ok {
                    t.common.errorf("%s: expected error in any of %q", tc.pattern, a)
                }
            }
        }
    }
}

export function test_matcher(mutable t: &T) {
    let test_cases: [struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean }] = [struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "",
        skip: "",
        parent: "",
        sub: "TestFoo",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo",
        skip: "",
        parent: "",
        sub: "TestFoo",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/",
        skip: "",
        parent: "",
        sub: "TestFoo",
        ok: true,
        partial: true,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "",
        parent: "",
        sub: "TestFoo",
        ok: true,
        partial: true,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo",
        skip: "",
        parent: "",
        sub: "TestBar",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/",
        skip: "",
        parent: "",
        sub: "TestBar",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "",
        parent: "",
        sub: "TestBar/bar/baz",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "",
        skip: "TestBar",
        parent: "",
        sub: "TestFoo",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "",
        skip: "TestBar",
        parent: "",
        sub: "TestBar",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "",
        skip: "TestFoo/skipped",
        parent: "",
        sub: "TestFoo",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo",
        skip: "TestFoo/skipped",
        parent: "",
        sub: "TestFoo",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/",
        skip: "TestFoo/skipped",
        parent: "",
        sub: "TestFoo",
        ok: true,
        partial: true,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "TestFoo/skipped",
        parent: "",
        sub: "TestFoo",
        ok: true,
        partial: true,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo",
        skip: "TestFoo/skipped",
        parent: "",
        sub: "TestBar",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/",
        skip: "TestFoo/skipped",
        parent: "",
        sub: "TestBar",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "TestFoo/skipped",
        parent: "",
        sub: "TestBar/bar/baz",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "",
        skip: "",
        parent: "TestFoo",
        sub: "x",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo",
        skip: "",
        parent: "TestFoo",
        sub: "x",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/",
        skip: "",
        parent: "TestFoo",
        sub: "x",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "",
        parent: "TestFoo",
        sub: "bar",
        ok: true,
        partial: true,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "",
        skip: "TestFoo/skipped",
        parent: "TestFoo",
        sub: "x",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo",
        skip: "TestFoo/skipped",
        parent: "TestFoo",
        sub: "x",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo",
        skip: "TestFoo/skipped",
        parent: "TestFoo",
        sub: "skipped",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/",
        skip: "TestFoo/skipped",
        parent: "TestFoo",
        sub: "x",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "TestFoo/skipped",
        parent: "TestFoo",
        sub: "bar",
        ok: true,
        partial: true,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "",
        parent: "TestFoo",
        sub: "bar/baz",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "TestFoo/bar/baz",
        parent: "TestFoo",
        sub: "bar/baz",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "TestFoo/bar/baz/skip",
        parent: "TestFoo",
        sub: "bar/baz",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "",
        parent: "TestFoo/bar",
        sub: "baz",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "",
        parent: "TestFoo",
        sub: "x",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo",
        skip: "",
        parent: "TestBar",
        sub: "x",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/",
        skip: "",
        parent: "TestBar",
        sub: "x",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "TestFoo/bar/baz",
        skip: "",
        parent: "TestBar",
        sub: "x/bar/baz",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "A/B|C/D",
        skip: "",
        parent: "TestA",
        sub: "B",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "A/B|C/D",
        skip: "",
        parent: "TestC",
        sub: "D",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "A/B|C/D",
        skip: "",
        parent: "TestA",
        sub: "C",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "",
        skip: "",
        parent: "TestFoo",
        sub: "x",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "/",
        skip: "",
        parent: "TestFoo",
        sub: "x",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "./",
        skip: "",
        parent: "TestFoo",
        sub: "x",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "./.",
        skip: "",
        parent: "TestFoo",
        sub: "x",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "/bar/baz",
        skip: "",
        parent: "TestFoo",
        sub: "bar",
        ok: true,
        partial: true,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "/bar/baz",
        skip: "",
        parent: "TestFoo",
        sub: "bar/baz",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "//baz",
        skip: "",
        parent: "TestFoo",
        sub: "bar/baz",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "//",
        skip: "",
        parent: "TestFoo",
        sub: "bar/baz",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "/bar/baz",
        skip: "",
        parent: "TestFoo/bar",
        sub: "baz",
        ok: true,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "//foo",
        skip: "",
        parent: "TestFoo",
        sub: "bar/baz",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "/bar/baz",
        skip: "",
        parent: "TestFoo",
        sub: "x",
        ok: false,
        partial: false,
    }, struct { pattern: string, skip: string, parent: string, sub: string, ok: boolean, partial: boolean } {
        pattern: "/bar/baz",
        skip: "",
        parent: "TestBar",
        sub: "x/bar/baz",
        ok: false,
        partial: false,
    }]
    for tc in test_cases {
        let mutable m = new_matcher(regexp::match_string, tc.pattern, "-test.run", tc.skip)
        let mutable parent = &Common { name_field: tc.parent }
        if tc.parent != "" {
            parent.level = 1
        }
        {
            let (n, ok, partial) = m.full_name(parent, tc.sub)
            if ok != tc.ok or partial != tc.partial {
                t.common.errorf("for pattern %q, fullName(parent=%q, sub=%q) = %q, ok %v partial %v; want ok %v partial %v", tc.pattern, tc.parent, tc.sub, n, ok, partial, tc.ok, tc.partial)
            }
        }
    }
}

let naming_test_cases: [struct { name: string, want: string }] = [
    struct { name: string, want: string } { name: "", want: "x/#00" },
    struct { name: string, want: string } { name: "", want: "x/#01" },
    struct { name: string, want: string } { name: "#0", want: "x/#0" },
    struct { name: string, want: string } { name: "#00", want: "x/#00#01" },
    struct { name: string, want: string } { name: "#", want: "x/#" },
    struct { name: string, want: string } { name: "#", want: "x/##01" },
    struct { name: string, want: string } { name: "t", want: "x/t" },
    struct { name: string, want: string } { name: "t", want: "x/t#01" },
    struct { name: string, want: string } { name: "t", want: "x/t#02" },
    struct { name: string, want: string } { name: "t#00", want: "x/t#00" },
    struct { name: string, want: string } { name: "a#01", want: "x/a#01" },
    struct { name: string, want: string } { name: "a", want: "x/a" },
    struct { name: string, want: string } { name: "a", want: "x/a#02" },
    struct { name: string, want: string } { name: "a", want: "x/a#03" },
    struct { name: string, want: string } { name: "a#02", want: "x/a#02#01" },
    struct { name: string, want: string } { name: "b#00", want: "x/b#00" },
    struct { name: string, want: string } { name: "b", want: "x/b" },
    struct { name: string, want: string } { name: "b", want: "x/b#01" },
    struct { name: string, want: string } { name: "b#9223372036854775807", want: "x/b#9223372036854775807" },
    struct { name: string, want: string } { name: "b", want: "x/b#02" },
    struct { name: string, want: string } { name: "b", want: "x/b#03" },
    struct { name: string, want: string } { name: "A:1 B:2", want: "x/A:1_B:2" },
    struct { name: string, want: string } { name: "s\t\r\u00a0", want: "x/s___" },
    struct { name: string, want: string } { name: "\x01", want: "x/\\x01" },
    struct { name: string, want: string } { name: "\U0010ffff", want: "x/\\U0010ffff" }
]

export function test_naming(mutable t: &T) {
    let mutable m = new_matcher(regexp::match_string, "", "", "")
    let parent = &Common { name_field: "x", level: 1 }
    for (i, tc) in naming_test_cases {
        {
            let (got, _, _) = m.full_name(parent, tc.name)
            if got != tc.want {
                t.common.errorf("%d:%s: got %q; want %q", i, tc.name, got, tc.want)
            }
        }
    }
}

export function fuzz_naming(mutable f: &F) {
    for tc in naming_test_cases {
        f.add(tc.name)
    }
    let parent = &Common { name_field: "x", level: 1 }
    let mutable m: &Matcher = nil
    let mutable seen: {string: string} = nil
    let reset = function() {
        m = all_matcher()
        seen = ({string: string})::new()
    }
    reset()
    f.fuzz(function(mutable t: &T, subname: string) {
        if subname.length() > 10 {
            t.common.skip()
        }
        let name = m.unique(parent.name_field, subname)
        if not strings::contains(name, "/" + subname) {
            t.common.errorf("name %q does not contain subname %q", name, subname)
        }
        {
            let (prev, ok) = seen[name]
            if ok {
                t.common.errorf("name %q generated by both %q and %q", name, prev, subname)
            }
        }
        if seen.length() > 1e6 {
            reset()
        }
        seen[name] = subname
    })
}

// AlternationMatch.go_string returns a string that is more readable than the default, which makes
// it easier to read test errors.
export function (m: AlternationMatch).go_string() -> string {
    let mutable s = ([string])::with_length(m.length())
    for (i, m) in m {
        s[i] = fmt::sprintf("%#v", m)
    }
    return fmt::sprintf("(%s)", strings::join(s, " | "))
}
