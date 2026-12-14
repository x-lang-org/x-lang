// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/build/relnote/dump.go
module relnote

import fmt
import strings
import "rsc.io/markdown" as md

// dump_markdown writes the internal structure of a markdown
// document to standard output.
// It is intended for debugging.
export function dump_markdown(d: &md::Document) {
    dump_blocks(d.blocks, 0)
}

function dump_blocks(bs: [md::Block], depth: integer) {
    for b in bs {
        dump_block(b, depth)
    }
}

function dump_block(b: md::Block, depth: integer) {
    let type_name = strings::trim_prefix(fmt::sprintf("%T", b), "*markdown.")
    dprintf(depth, "%s\n", type_name)
    when b is {
        &md::Paragraph as b => {
            dump_inlines(b.text.inline, depth + 1)
        }
        &md::Heading as b => {
            dump_inlines(b.text.inline, depth + 1)
        }
        &md::List as b => {
            dump_blocks(b.items, depth + 1)
        }
        &md::Item as b => {
            dump_blocks(b.blocks, depth + 1)
        }
        _ => {
        }
    }
}

function dump_inlines(ins: [md::Inline], depth: integer) {
    for in in ins {
        {
            let in = in
            when in is {
                &md::Plain as in => {
                    dprintf(depth, "Plain(%q)\n", in.text)
                }
                &md::Code as in => {
                    dprintf(depth, "Code(%q)\n", in.text)
                }
                &md::Link as in => {
                    dprintf(depth, "Link:\n")
                    dump_inlines(in.inner, depth + 1)
                    dprintf(depth + 1, "URL: %q\n", in.url)
                }
                &md::Strong as in => {
                    dprintf(depth, "Strong(%q):\n", in.marker)
                    dump_inlines(in.inner, depth + 1)
                }
                &md::Emph as in => {
                    dprintf(depth, "Emph(%q):\n", in.marker)
                    dump_inlines(in.inner, depth + 1)
                }
                &md::Del as in => {
                    dprintf(depth, "Del(%q):\n", in.marker)
                    dump_inlines(in.inner, depth + 1)
                }
                _ => {
                    fmt::printf("%*s%#v\n", depth * 4, "", in)
                }
            }
        }
    }
}

function dprintf(depth: integer, format: string, args: [any]...) {
    fmt::printf("%*s%s", depth * 4, "", fmt::sprintf(format, args...))
}
