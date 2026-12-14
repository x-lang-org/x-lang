// Copyright 2014 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/graph/dotgraph.go
module graph

import fmt
import io
import math
import path.filepath
import strings
import "github.com/google/pprof/internal/measurement"

// DotAttributes contains details about the graph itself, giving
// insight into how its elements should be rendered.
export struct DotAttributes {
    export nodes: {&Node: &DotNodeAttributes},
}

// DotNodeAttributes contains Node specific visualization options.
export struct DotNodeAttributes {
    export shape: string,
    export bold: boolean,
    export peripheries: integer,
    export url: string,
    export formatter: (&NodeInfo) -> string,
}

// DotConfig contains attributes about how a graph should be
// constructed and how it should look.
export struct DotConfig {
    export title: string,
    export legend_url: string,
    export labels: [string],
    export format_value: (int64) -> string,
    export total: int64,
}

const MAX_NODELETS = 4

// compose_dot creates and writes a in the DOT format to the writer, using
// the configurations given.
export function compose_dot(w: io::Writer, mutable g: &Graph, a: &DotAttributes, c: &DotConfig) {
    let mutable builder = &Builder { writer: w, attributes: a, config: c }
    builder.start()
    defer builder.finish()
    builder.add_legend()
    if g.nodes.length() == 0 {
        return
    }
    let mutable node_id_map = ({&Node: integer})::new()
    let mutable has_nodelets = ({&Node: boolean})::new()
    let mutable max_flat = abs64(g.nodes[0].flat_value()) as float
    for (i, n) in g.nodes {
        node_id_map[n] = i + 1
        if abs64(n.flat_value()) as float > max_flat {
            max_flat = abs64(n.flat_value()) as float
        }
    }
    let mutable edges = EdgeMap::new()
    for n in g.nodes {
        builder.add_node(n, node_id_map[n], max_flat)
        has_nodelets[n] = builder.add_nodelets(n, node_id_map[n])
        for e in n.out.values() {
            edges[&Node {}] = e
        }
    }
    for e in edges.sort() {
        builder.add_edge(e, node_id_map[e.src], node_id_map[e.dest], has_nodelets[e.src])
    }
}

// Builder wraps an io.Writer and understands how to compose DOT formatted elements.
struct Builder {
    export writer: io::Writer,
    attributes: &DotAttributes,
    config: &DotConfig,
}

export function (self_recv: Builder).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

// Builder.start generates a title and initial node in DOT format.
function (b: &Builder).start() {
    let mutable graphname = "unnamed"
    if b.config.title != "" {
        graphname = b.config.title
    }
    fmt::fprintln(b, "digraph \"" + graphname + "\" {")
    fmt::fprintln(b, "node [style=filled fillcolor=\"#f8f8f8\"]")
}

// Builder.finish closes the opening curly bracket in the constructed DOT buffer.
function (b: &Builder).finish() {
    fmt::fprintln(b, "}")
}

// Builder.add_legend generates a legend in DOT format.
function (b: &Builder).add_legend() {
    let labels = b.config.labels
    if labels.length() == 0 {
        return
    }
    let title = labels[0]
    fmt::fprintf(b, "subgraph cluster_L { \"%s\" [shape=box fontsize=16", escape_for_dot(title))
    fmt::fprintf(b, " label=\"%s\\l\"", strings::join(escape_all_for_dot(labels), "\\l"))
    if b.config.legend_url != "" {
        fmt::fprintf(b, " URL=\"%s\" target=\"_blank\"", b.config.legend_url)
    }
    if b.config.title != "" {
        fmt::fprintf(b, " tooltip=\"%s\"", b.config.title)
    }
    fmt::fprintf(b, "] }\n")
}

// Builder.add_node generates a graph node in DOT format.
function (b: &Builder).add_node(mutable node: &Node, node_id: integer, max_flat: float) {
    let flat = node.flat_value()
    let cum = node.cum_value()
    let attrs = b.attributes.nodes[node]
    let mutable label: string = ""
    if attrs != nil and attrs.formatter != nil {
        label = attrs.formatter(&node.info)
    } else {
        label = multiline_printable_name(&node.info)
    }
    let flat_value = b.config.format_value(flat)
    if flat != 0 {
        label = label + fmt::sprintf("%s (%s)", flat_value, strings::trim_space(measurement::percentage(flat, b.config.total)))
    } else {
        label = label + "0"
    }
    let mutable cum_value = flat_value
    if cum != flat {
        if flat != 0 {
            label = label + "\\n"
        } else {
            label = label + " "
        }
        cum_value = b.config.format_value(cum)
        label = label + fmt::sprintf("of %s (%s)", cum_value, strings::trim_space(measurement::percentage(cum, b.config.total)))
    }
    let base_font_size = 8
    let max_font_growth = 16.0
    let mutable font_size = base_font_size
    if max_flat != 0 and flat != 0 and abs64(flat) as float <= max_flat {
        font_size += math::ceil(max_font_growth * math::sqrt((abs64(flat) as float) / max_flat)) as integer
    }
    let mutable shape = "box"
    if attrs != nil and attrs.shape != "" {
        shape = attrs.shape
    }
    let mutable attr = fmt::sprintf("label=\"%s\" id=\"node%d\" fontsize=%d shape=%s tooltip=\"%s (%s)\" color=\"%s\" fillcolor=\"%s\"", label, node_id, font_size, shape, escape_for_dot(node.info.printable_name()), cum_value, dot_color((node.cum_value() as float) / (abs64(b.config.total) as float), false), dot_color((node.cum_value() as float) / (abs64(b.config.total) as float), true))
    if attrs != nil {
        if attrs.bold {
            attr += " style=\"bold,filled\""
        }
        if attrs.peripheries != 0 {
            attr += fmt::sprintf(" peripheries=%d", attrs.peripheries)
        }
        if attrs.url != "" {
            attr += fmt::sprintf(" URL=\"%s\" target=\"_blank\"", attrs.url)
        }
    }
    fmt::fprintf(b, "N%d [%s]\n", node_id, attr)
}

// Builder.add_nodelets generates the DOT boxes for the node tags if they exist.
function (mutable b: &Builder).add_nodelets(node: &Node, node_id: integer) -> boolean {
    let mutable nodelets: string = ""
    let mutable ts: [&Tag] = nil
    let mutable lnts = ({string: [&Tag]})::new()
    for t in node.label_tags.values() {
        ts = ts.appending(t)
    }
    for (l, tm) in node.numeric_tags {
        for t in tm.values() {
            lnts[l] = lnts[l].appending(t)
        }
    }
    let flat_tags = node.out.length() > 0
    sort_tags(ts, flat_tags)
    if ts.length() > MAX_NODELETS {
        ts = ts[..<MAX_NODELETS]
    }
    for (i, t) in ts {
        let mutable w = t.cum_value()
        if flat_tags {
            w = t.flat_value()
        }
        if w == 0 {
            continue
        }
        let weight = b.config.format_value(w)
        nodelets += fmt::sprintf("N%d_%d [label = \"%s\" id=\"N%d_%d\" fontsize=8 shape=box3d tooltip=\"%s\"]" + "\n", node_id, i, t.name, node_id, i, weight)
        nodelets += fmt::sprintf("N%d -> N%d_%d [label=\" %s\" weight=100 tooltip=\"%s\" labeltooltip=\"%s\"]" + "\n", node_id, node_id, i, weight, weight, weight)
        {
            let nts = lnts[t.name]
            if nts != nil {
                nodelets += b.numeric_nodelets(nts, MAX_NODELETS, flat_tags, fmt::sprintf("N%d_%d", node_id, i))
            }
        }
    }
    {
        let nts = lnts[""]
        if nts != nil {
            nodelets += b.numeric_nodelets(nts, MAX_NODELETS, flat_tags, fmt::sprintf("N%d", node_id))
        }
    }
    fmt::fprint(b, nodelets)
    return nodelets != ""
}

function (mutable b: &Builder).numeric_nodelets(nts: [&Tag], max_num_nodelets: integer, flat_tags: boolean, source: string) -> string {
    let mutable nodelets = ""
    for (j, t) in b.collapsed_tags(nts, max_num_nodelets, flat_tags) {
        let mutable w = t.cum_value()
        let mutable attr = " style=\"dotted\""
        if flat_tags or t.flat_value() == t.cum_value() {
            (w, attr) = (t.flat_value(), "")
        }
        if w != 0 {
            let weight = b.config.format_value(w)
            nodelets += fmt::sprintf("N%s_%d [label = \"%s\" id=\"N%s_%d\" fontsize=8 shape=box3d tooltip=\"%s\"]" + "\n", source, j, t.name, source, j, weight)
            nodelets += fmt::sprintf("%s -> N%s_%d [label=\" %s\" weight=100 tooltip=\"%s\" labeltooltip=\"%s\"%s]" + "\n", source, source, j, weight, weight, weight, attr)
        }
    }
    return nodelets
}

// Builder.add_edge generates a graph edge in DOT format.
function (b: &Builder).add_edge(mutable edge: &Edge, from: integer, to: integer, has_nodelets: boolean) {
    let mutable inline: string = ""
    if edge.inline {
        inline = "\\n (inline)"
    }
    let w = b.config.format_value(edge.weight_value())
    let mutable attr = fmt::sprintf("label=\" %s%s\"", w, inline)
    if b.config.total != 0 {
        {
            let weight = 1 + (min64(abs64(edge.weight_value() * 100 / b.config.total), 100) as integer)
            if weight > 1 {
                attr = fmt::sprintf("%s weight=%d", attr, weight)
            }
        }
        {
            let width = 1 + (min64(abs64(edge.weight_value() * 5 / b.config.total), 5) as integer)
            if width > 1 {
                attr = fmt::sprintf("%s penwidth=%d", attr, width)
            }
        }
        attr = fmt::sprintf("%s color=\"%s\"", attr, dot_color((edge.weight_value() as float) / (abs64(b.config.total) as float), false))
    }
    let mutable arrow = "->"
    if edge.residual {
        arrow = "..."
    }
    let tooltip = fmt::sprintf("\"%s %s %s (%s)\"", escape_for_dot(edge.src.info.printable_name()), arrow, escape_for_dot(edge.dest.info.printable_name()), w)
    attr = fmt::sprintf("%s tooltip=%s labeltooltip=%s", attr, tooltip, tooltip)
    if edge.residual {
        attr = attr + " style=\"dotted\""
    }
    if has_nodelets {
        attr = attr + " minlen=2"
    }
    fmt::fprintf(b, "N%d -> N%d [%s]\n", from, to, attr)
}

// dot_color returns a color for the given score (between -1.0 and
// 1.0), with -1.0 colored green, 0.0 colored grey, and 1.0 colored
// red. If isBackground is true, then a light (low-saturation)
// color is returned (suitable for use as a background color);
// otherwise, a darker color is returned (suitable for use as a
// foreground color).
function dot_color(mutable score: float, is_background: boolean) -> string {
    // A float between 0.0 and 1.0, indicating the extent to which
    // colors should be shifted away from grey (to make positive and
    // negative values easier to distinguish, and to make more use of
    // the color range.)
    const SHIFT = 0.7
    // Saturation and value (in hsv colorspace) for background colors.
    const BG_SATURATION = 0.1
    const BG_VALUE = 0.93
    // Saturation and value (in hsv colorspace) for foreground colors.
    const FG_SATURATION = 1.0
    const FG_VALUE = 0.7
    let mutable saturation: float = 0.0
    let mutable value: float = 0.0
    if is_background {
        saturation = BG_SATURATION
        value = BG_VALUE
    } else {
        saturation = FG_SATURATION
        value = FG_VALUE
    }
    score = math::max(-1.0, math::min(1.0, score))
    if math::abs(score) < 0.2 {
        saturation *= math::abs(score) / 0.2
    }
    if score > 0.0 {
        score = math::pow(score, 1.0 - SHIFT)
    }
    if score < 0.0 {
        score = -math::pow(-score, 1.0 - SHIFT)
    }
    let mutable r: float = 0.0
    let mutable g: float = 0.0
    let mutable b: float = 0.0
    if score < 0.0 {
        g = value
        r = value * (1 + saturation * score)
    } else {
        r = value
        g = value * (1 - saturation * score)
    }
    b = value * (1 - saturation)
    return fmt::sprintf("#%02x%02x%02x", (r * 255.0) as uint8, (g * 255.0) as uint8, (b * 255.0) as uint8)
}

function multiline_printable_name(info: &NodeInfo) -> string {
    let mutable info_copy = *info
    info_copy.name = escape_for_dot(shorten_function_name(info_copy.name))
    info_copy.name = strings::replace_all(info_copy.name, "::", "\\n")
    info_copy.name = strings::replace_all(info_copy.name, "[...]", "[…]")
    info_copy.name = strings::replace_all(info_copy.name, ".", "\\n")
    if info_copy.file != "" {
        info_copy.file = filepath::base(info_copy.file)
    }
    return strings::join(info_copy.name_components(), "\\n") + "\\n"
}

// Builder.collapsed_tags trims and sorts a slice of tags.
function (mutable b: &Builder).collapsed_tags(mutable ts: [&Tag], count: integer, flat_tags: boolean) -> [&Tag] {
    ts = sort_tags(ts, flat_tags)
    if ts.length() <= count {
        return ts
    }
    let mutable tag_groups = ([[&Tag]])::with_length(count)
    for (i, t) in ts[..<count] {
        tag_groups[i] = [t]
    }
    for t in ts[count..] {
        let mutable g = 0
        let mutable d = tag_distance(t, tag_groups[0][0])
        {
            let mutable i = 1
            while i < count {
                {
                    let nd = tag_distance(t, tag_groups[i][0])
                    if nd < d {
                        (g, d) = (i, nd)
                    }
                }
                i += 1
            }
        }
        tag_groups[g] = tag_groups[g].appending(t)
    }
    let mutable nts: [&Tag] = nil
    for g in tag_groups {
        let (l, w, c) = b.tag_group_label(g)
        nts = nts.appending(&Tag { name: l, flat: w, cum: c })
    }
    return sort_tags(nts, flat_tags)
}

function tag_distance(t: &Tag, u: &Tag) -> float {
    let (v, _) = measurement::scale(u.value, u.unit, t.unit)
    if v < t.value as float {
        return (t.value as float) - v
    }
    return v - (t.value as float)
}

function (b: &Builder).tag_group_label(g: [&Tag]) -> (string, int64, int64) {
    if g.length() == 1 {
        let mutable t = g[0]
        return (measurement::label(t.value, t.unit), t.flat_value(), t.cum_value())
    }
    let mutable min = g[0]
    let mutable max = g[0]
    let mutable df = min.flat_div
    let mutable f = min.flat
    let mutable dc = min.cum_div
    let mutable c = min.cum
    for t in g[1..] {
        {
            let (v, _) = measurement::scale(t.value, t.unit, min.unit)
            if v as int64 < min.value {
                min = t
            }
        }
        {
            let (v, _) = measurement::scale(t.value, t.unit, max.unit)
            if v as int64 > max.value {
                max = t
            }
        }
        f += t.flat
        df += t.flat_div
        c += t.cum
        dc += t.cum_div
    }
    if df != 0 {
        f = f / df
    }
    if dc != 0 {
        c = c / dc
    }
    return (measurement::label(min.value, min.unit) + ".." + measurement::label(max.value, max.unit), f, c)
}

function min64(a: int64, b: int64) -> int64 {
    if a < b {
        return a
    }
    return b
}

// escape_all_for_dot applies escapeForDot to all strings in the given slice.
function escape_all_for_dot(in: [string]) -> [string] {
    let mutable out = ([string])::with_length(in.length())
    for i in 0..<in.length() {
        out[i] = escape_for_dot(in[i])
    }
    return out
}

// escape_for_dot escapes double quotes and backslashes, and replaces Graphviz's
// "center" character (\n) with a left-justified character.
// See https://graphviz.org/docs/attr-types/escString/ for more info.
function escape_for_dot(str: string) -> string {
    return strings::replace_all(strings::replace_all(strings::replace_all(str, "\\", "\\\\"), "\"", "\\\""), "\n", "\\l")
}
