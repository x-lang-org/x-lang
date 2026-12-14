// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/html.go
module unify

import fmt
import html
import io
import strings

function (t: &Tracer).write_html(w: io::Writer) {
    if not t.save_tree {
        panic("writeHTML called without tracer.saveTree")
    }
    fmt::fprintf(w, "<html><head><style>%s</style></head>", HTML_CSS)
    for root in t.trees {
        let dot = new_dot_encoder()
        let mutable html = HtmlTracer { w: w, dot: dot }
        html.write_tree(root)
    }
    fmt::fprintf(w, "</html>\n")
}

const HTML_CSS = "\n.unify {\n\tdisplay: grid;\n\tgrid-auto-columns: min-content;\n\ttext-align: center;\n}\n\n.header {\n\tgrid-row: 1;\n\tfont-weight: bold;\n\tpadding: 0.25em;\n\tposition: sticky;\n\ttop: 0;\n\tbackground: white;\n}\n\n.envFactor {\n\tdisplay: grid;\n\tgrid-auto-rows: min-content;\n\tgrid-template-columns: subgrid;\n\ttext-align: center;\n}\n"

struct HtmlTracer {
    w: io::Writer,
    dot: &DotEncoder,
    svgs: {any: string},
}

function (mutable t: &HtmlTracer).write_tree(node: &TraceTree) {
    t.emit([node.v, node.w], ["v", "w"], node.env_in)
    for (i, child) in node.children {
        if i >= 10 {
            fmt::fprintf(t.w, "<div style=\"margin-left: 4em\">...</div>")
            break
        }
        fmt::fprintf(t.w, "<details style=\"margin-left: 4em\"><summary>%s</summary>", html::escape_string(child.label))
        t.write_tree(child)
        fmt::fprintf(t.w, "</details>\n")
    }
    if node.err != nil {
        fmt::fprintf(t.w, "Error: %s\n", html::escape_string(node.err.error()))
    } else {
        t.emit([node.res], ["res"], node.env)
    }
}

function html_svg<Key: Comparable>(mutable t: &HtmlTracer, f: (Key) -> unit, arg: Key) -> string {
    {
        let (s, ok) = t.svgs[arg]
        if ok {
            return s
        }
    }
    let mutable buf = strings::Builder {}
    f(arg)
    t.dot.write_svg(&buf)
    t.dot.clear()
    let svg = buf.string()
    if t.svgs == nil {
        t.svgs = ({any: string})::new()
    }
    t.svgs[arg] = svg
    buf.reset()
    return svg
}

function (t: &HtmlTracer).emit(vs: [&Value], labels: [string], env: EnvSet) {
    fmt::fprintf(t.w, "<div class=\"unify\">")
    for (i, v) in vs {
        fmt::fprintf(t.w, "<div class=\"header\" style=\"grid-column: %d\">%s</div>", i + 1, html::escape_string(labels[i]))
        fmt::fprintf(t.w, "<div style=\"grid-area: 2 / %d\">%s</div>", i + 1, html_svg(t, t.dot.value_subgraph, v))
    }
    let col = vs.length()
    fmt::fprintf(t.w, "<div class=\"header\" style=\"grid-column: %d\">in</div>", col + 1)
    fmt::fprintf(t.w, "<div style=\"grid-area: 2 / %d\">%s</div>", col + 1, html_svg(t, t.dot.env_subgraph, env))
    fmt::fprintf(t.w, "</div>")
}
