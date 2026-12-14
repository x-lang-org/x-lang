// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/transition_test.go
module template

import bytes
import strings
import testing

export function test_find_end_tag(mutable t: &testing::T) {
    let tests: [struct { s: string, tag: string, want: integer }] = [
        struct { s: string, tag: string, want: integer } { s: "", tag: "tag", want: -1 },
        struct { s: string, tag: string, want: integer } { s: "hello </textarea> hello", tag: "textarea", want: 6 },
        struct { s: string, tag: string, want: integer } { s: "hello </TEXTarea> hello", tag: "textarea", want: 6 },
        struct { s: string, tag: string, want: integer } { s: "hello </textAREA>", tag: "textarea", want: 6 },
        struct { s: string, tag: string, want: integer } { s: "hello </textarea", tag: "textareax", want: -1 },
        struct { s: string, tag: string, want: integer } { s: "hello </textarea>", tag: "tag", want: -1 },
        struct { s: string, tag: string, want: integer } { s: "hello tag </textarea", tag: "tag", want: -1 },
        struct { s: string, tag: string, want: integer } { s: "hello </tag> </other> </textarea> <other>", tag: "textarea", want: 22 },
        struct { s: string, tag: string, want: integer } { s: "</textarea> <other>", tag: "textarea", want: 0 },
        struct { s: string, tag: string, want: integer } { s: "<div> </div> </TEXTAREA>", tag: "textarea", want: 13 },
        struct { s: string, tag: string, want: integer } { s: "<div> </div> </TEXTAREA\t>", tag: "textarea", want: 13 },
        struct { s: string, tag: string, want: integer } { s: "<div> </div> </TEXTAREA >", tag: "textarea", want: 13 },
        struct { s: string, tag: string, want: integer } { s: "<div> </div> </TEXTAREAfoo", tag: "textarea", want: -1 },
        struct { s: string, tag: string, want: integer } { s: "</TEXTAREAfoo </textarea>", tag: "textarea", want: 14 },
        struct { s: string, tag: string, want: integer } { s: "<</script >", tag: "script", want: 1 },
        struct { s: string, tag: string, want: integer } { s: "</script>", tag: "textarea", want: -1 }
    ]
    for test in tests {
        {
            let got = index_tag_end(test.s as [byte], test.tag as [byte])
            if test.want != got {
                t.common.errorf("%q/%q: want\n\t%d\nbut got\n\t%d", test.s, test.tag, test.want, got)
            }
        }
    }
}

export function benchmark_template_special_tags(mutable b: &testing::B) {
    let r = struct { export name: string, export gift: string } { name: "Aunt Mildred", gift: "bone china tea set" }
    let h1 = "<textarea> Hello Hello Hello </textarea> "
    let h2 = "<textarea> <p> Dear {{.Name}},\n{{with .Gift}}Thank you for the lovely {{.}}. {{end}}\nBest wishes. </p>\n</textarea>"
    let html = strings::repeat(h1, 100) + h2 + strings::repeat(h1, 100) + h2
    let mutable buf = bytes::Buffer {}
    {
        let mutable i = 0
        while i < b.n {
            let mutable tmpl = must(new("foo").parse(html))
            {
                let err = tmpl.execute(&buf, r)
                if err != nil {
                    b.common.fatal(err)
                }
            }
            buf.reset()
            i += 1
        }
    }
}
