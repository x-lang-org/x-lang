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
// Package graph collects a set of samples into a directed graph.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/graph/graph.go
module graph

import fmt
import math
import path.filepath
import regexp
import sort
import strconv
import strings
import "github.com/google/pprof/profile"

// Removes package name and method arguments for Java method names.
// See tests for examples.
let java_reg_exp = regexp::must_compile("^(?:[a-z]\\w*\\.)*([A-Z][\\w\\$]*\\.(?:<init>|[a-z][\\w\\$]*(?:\\$\\d+)?))(?:(?:\\()|$)")

// Removes package name and method arguments for Go function names.
// See tests for examples.
let go_reg_exp = regexp::must_compile("^(?:[\\w\\-\\.]+\\/)+([^.]+\\..+)")

// Removes potential module versions in a package path.
let mutable go_ver_reg_exp = regexp::must_compile("^(.*?)/v(?:[2-9]|[1-9][0-9]+)([./].*)$")

// Strips C++ namespace prefix from a C++ function / method name.
// NOTE: Make sure to keep the template parameters in the name. Normally,
// template parameters are stripped from the C++ names but when
// -symbolize=demangle=templates flag is used, they will not be.
// See tests for examples.
let cpp_reg_exp = regexp::must_compile("^(?:[_a-zA-Z]\\w*::)+(_*[A-Z]\\w*::~?[_a-zA-Z]\\w*(?:<.*>)?)")

let mutable cpp_anonymous_prefix_reg_exp = regexp::must_compile("^\\(anonymous namespace\\)::")

// Graph summarizes a performance profile into a format that is
// suitable for visualization.
export struct Graph {
    export nodes: Nodes,
}

// Options encodes the options for constructing a graph
export struct Options {
    export sample_value: ([int64]) -> int64,
    export sample_mean_divisor: ([int64]) -> int64,
    export format_tag: (int64, string) -> string,
    export obj_names: boolean,
    export orig_fn_names: boolean,
    export call_tree: boolean,
    export drop_negative: boolean,
    export kept_nodes: NodeSet,
}

// Nodes is an ordered collection of graph nodes.
export type Nodes = [&Node]

// Node is an entry on a profiling report. It represents a unique
// program location.
export struct Node {
    export info: NodeInfo,
    export function: &Node,
    export flat: int64,
    export flat_div: int64,
    export cum: int64,
    export cum_div: int64,
    export in: EdgeMap,
    export out: EdgeMap,
    export label_tags: TagMap,
    export numeric_tags: {string: TagMap},
}

// Node.flat_value returns the exclusive value for this node, computing the
// mean if a divisor is available.
export function (n: &Node).flat_value() -> int64 {
    if n.flat_div == 0 {
        return n.flat
    }
    return n.flat / n.flat_div
}

// Node.cum_value returns the inclusive value for this node, computing the
// mean if a divisor is available.
export function (n: &Node).cum_value() -> int64 {
    if n.cum_div == 0 {
        return n.cum
    }
    return n.cum / n.cum_div
}

// Node.add_to_edge increases the weight of an edge between two nodes. If
// there isn't such an edge one is created.
export function (mutable n: &Node).add_to_edge(to: &Node, v: int64, residual: boolean, inline: boolean) {
    n.add_to_edge_div(to, 0, v, residual, inline)
}

// Node.add_to_edge_div increases the weight of an edge between two nodes. If
// there isn't such an edge one is created.
export function (mutable n: &Node).add_to_edge_div(mutable to: &Node, dv: int64, v: int64, residual: boolean, inline: boolean) {
    if n.out[to] != to.in[n] {
        panic(fmt::errorf("asymmetric edges %v %v", *n, *to))
    }
    {
        let mutable e = n.out[to]
        if e != nil {
            e.weight_div += dv
            e.weight += v
            if residual {
                e.residual = true
            }
            if not inline {
                e.inline = false
            }
            return
        }
    }
    let info = &Edge { src: n, dest: to, weight_div: dv, weight: v, residual: residual, inline: inline }
    n.out[to] = info
    to.in[n] = info
}

// NodeInfo contains the attributes for a node.
export struct NodeInfo {
    export name: string,
    export orig_name: string,
    export address: uint64,
    export file: string,
    export start_line: integer,
    export lineno: integer,
    export columnno: integer,
    export objfile: string,
}

// NodeInfo.printable_name calls the Node's Formatter function with a single space separator.
export function (mutable i: &NodeInfo).printable_name() -> string {
    return strings::join(i.name_components(), " ")
}

// NodeInfo.name_components returns the components of the printable name to be used for a node.
export function (i: &NodeInfo).name_components() -> [string] {
    let mutable name: [string] = nil
    if i.address != 0 {
        name = name.appending(fmt::sprintf("%016x", i.address))
    }
    {
        let fun = i.name
        if fun != "" {
            name = name.appending(fun)
        }
    }
    when {
        i.lineno != 0 => {
            let mutable s = fmt::sprintf("%s:%d", i.file, i.lineno)
            if i.columnno != 0 {
                s += fmt::sprintf(":%d", i.columnno)
            }
            name = name.appending(s)
        }
        i.file != "" => {
            name = name.appending(i.file)
        }
        i.name != "" => {
        }
        i.objfile != "" => {
            name = name.appending("[" + filepath::base(i.objfile) + "]")
        }
        _ => {
            name = name.appending("<unknown>")
        }
    }
    return name
}

// NodeInfo.compare_printable_name compares NodeInfo lexicographically the same way as `i.PrintableName() < right.PrintableName()`, but much more performant.
function (mutable i: &NodeInfo).compare_printable_name(mutable right: NodeInfo) -> (boolean, boolean) {
    if right == *i {
        return (true, false)
    }
    if i.address != 0 and right.address != 0 and i.address != right.address {
        return (false, i.address < right.address)
    }
    return (false, i.printable_name() < right.printable_name())
}

// NodeMap maps from a node info struct to a node. It is used to merge
// report entries with the same info.
export type NodeMap = {NodeInfo: &Node}

// NodeSet is a collection of node info structs.
export type NodeSet = {NodeInfo: boolean}

// NodePtrSet is a collection of nodes. Trimming a graph or tree requires a set
// of objects which uniquely identify the nodes to keep. In a graph, NodeInfo
// works as a unique identifier; however, in a tree multiple nodes may share
// identical NodeInfos. A *Node does uniquely identify a node so we can use that
// instead. Though a *Node also uniquely identifies a node in a graph,
// currently, during trimming, graphs are rebuilt from scratch using only the
// NodeSet, so there would not be the required context of the initial graph to
// allow for the use of *Node.
export type NodePtrSet = {&Node: boolean}

// NodeMap.find_or_insert_node takes the info for a node and either returns a matching node
// from the node map if one exists, or adds one to the map if one does not.
// If kept is non-nil, nodes are only added if they can be located on it.
export function (mutable nm: NodeMap).find_or_insert_node(mutable info: NodeInfo, kept: NodeSet) -> &Node {
    if kept != nil {
        {
            let (_, ok) = kept[info]
            if not ok {
                return nil
            }
        }
    }
    {
        let (n, ok) = nm[info]
        if ok {
            return n
        }
    }
    let mutable n = &Node {
        info: info,
        in: EdgeMap::new(),
        out: EdgeMap::new(),
        label_tags: TagMap::new(),
        numeric_tags: ({string: TagMap})::new(),
    }
    nm[info] = n
    if info.address == 0 and info.lineno == 0 {
        n.function = n
        return n
    }
    info.address = 0
    info.lineno = 0
    info.columnno = 0
    n.function = nm.find_or_insert_node(info, nil)
    return n
}

// EdgeMap is used to represent the incoming/outgoing edges from a node.
export type EdgeMap = {&Node: &Edge}

// Edge contains any attributes to be represented about edges in a graph.
export struct Edge {
    export src: &Node,
    export dest: &Node,
    export weight: int64,
    export weight_div: int64,
    export residual: boolean,
    export inline: boolean,
}

// Edge.weight_value returns the weight value for this edge, normalizing if a
// divisor is available.
export function (e: &Edge).weight_value() -> int64 {
    if e.weight_div == 0 {
        return e.weight
    }
    return e.weight / e.weight_div
}

// Tag represent sample annotations
export struct Tag {
    export name: string,
    export unit: string,
    export value: int64,
    export flat: int64,
    export flat_div: int64,
    export cum: int64,
    export cum_div: int64,
}

// Tag.flat_value returns the exclusive value for this tag, computing the
// mean if a divisor is available.
export function (t: &Tag).flat_value() -> int64 {
    if t.flat_div == 0 {
        return t.flat
    }
    return t.flat / t.flat_div
}

// Tag.cum_value returns the inclusive value for this tag, computing the
// mean if a divisor is available.
export function (t: &Tag).cum_value() -> int64 {
    if t.cum_div == 0 {
        return t.cum
    }
    return t.cum / t.cum_div
}

// TagMap is a collection of tags, classified by their name.
export type TagMap = {string: &Tag}

// sort_tags sorts a slice of tags based on their weight.
export function sort_tags(t: [&Tag], flat: boolean) -> [&Tag] {
    let ts = Tags { t: t, flat: flat }
    sort::sort(ts)
    return ts.t
}

// new summarizes performance data from a profile into a graph.
export function new(prof: &profile::Profile, o: &Options) -> &Graph {
    if o.call_tree {
        return new_tree(prof, o)
    }
    let (g, _) = new_graph(prof, o)
    return g
}

// new_graph computes a graph from a profile. It returns the graph, and
// a map from the profile location indices to the corresponding graph
// nodes.
function new_graph(prof: &profile::Profile, o: &Options) -> (&Graph, {uint64: Nodes}) {
    let (nodes, location_map) = create_nodes(prof, o)
    let mutable seen_node = ({&Node: boolean})::new()
    let mutable seen_edge = ({NodePair: boolean})::new()
    for sample in prof.sample {
        let mutable w: int64 = 0
        let mutable dw: int64 = 0
        w = o.sample_value(sample.value)
        if o.sample_mean_divisor != nil {
            dw = o.sample_mean_divisor(sample.value)
        }
        if dw == 0 and w == 0 {
            continue
        }
        seen_node.clear()
        seen_edge.clear()
        let mutable parent: &Node = nil
        let mutable residual = false
        let labels = join_labels(sample)
        {
            let mutable i = sample.location.length() - 1
            while i >= 0 {
                let l = sample.location[i]
                let loc_nodes = location_map[l.id]
                {
                    let mutable ni = loc_nodes.length() - 1
                    while ni >= 0 {
                        let mutable n = loc_nodes[ni]
                        if n == nil {
                            residual = true
                            ni -= 1
                            continue
                        }
                        {
                            let (_, ok) = seen_node[n]
                            if not ok {
                                seen_node[n] = true
                                n.add_sample(dw, w, labels, sample.num_label, sample.num_unit, o.format_tag, false)
                            }
                        }
                        {
                            let (_, ok) = seen_edge[NodePair { src: n, dest: parent }]
                            if not ok and parent != nil and n != parent {
                                seen_edge[NodePair { src: n, dest: parent }] = true
                                parent.add_to_edge_div(n, dw, w, residual, ni != loc_nodes.length() - 1)
                            }
                        }
                        parent = n
                        residual = false
                        ni -= 1
                    }
                }
                i -= 1
            }
        }
        if parent != nil and not residual {
            parent.add_sample(dw, w, labels, sample.num_label, sample.num_unit, o.format_tag, true)
        }
    }
    return (select_nodes_for_graph(nodes, o.drop_negative), location_map)
}

function select_nodes_for_graph(nodes: Nodes, drop_negative: boolean) -> &Graph {
    let mutable g_nodes = Nodes::with_capacity(nodes.length())
    for n in nodes {
        if n == nil {
            continue
        }
        if n.cum == 0 and n.flat == 0 {
            continue
        }
        if drop_negative and is_negative(n) {
            continue
        }
        g_nodes = g_nodes.appending(n)
    }
    return &Graph { nodes: g_nodes }
}

struct NodePair {
    src: &Node,
    dest: &Node,
}

function new_tree(prof: &profile::Profile, o: &Options) -> &Graph {
    let mutable parent_node_map = ({&Node: NodeMap})::with_capacity(prof.sample.length())
    for sample in prof.sample {
        let mutable w: int64 = 0
        let mutable dw: int64 = 0
        w = o.sample_value(sample.value)
        if o.sample_mean_divisor != nil {
            dw = o.sample_mean_divisor(sample.value)
        }
        if dw == 0 and w == 0 {
            continue
        }
        let mutable parent: &Node = nil
        let labels = join_labels(sample)
        {
            let mutable i = sample.location.length() - 1
            while i >= 0 {
                let l = sample.location[i]
                let mutable lines = l.line
                if lines.length() == 0 {
                    lines = [profile::Line {}]
                }
                {
                    let mutable lidx = lines.length() - 1
                    while lidx >= 0 {
                        let mutable node_map = parent_node_map[parent]
                        if node_map == nil {
                            node_map = NodeMap::new()
                            parent_node_map[parent] = node_map
                        }
                        let mutable n = node_map.find_or_insert_line(l, lines[lidx], o)
                        if n == nil {
                            lidx -= 1
                            continue
                        }
                        n.add_sample(dw, w, labels, sample.num_label, sample.num_unit, o.format_tag, false)
                        if parent != nil {
                            parent.add_to_edge_div(n, dw, w, false, lidx != lines.length() - 1)
                        }
                        parent = n
                        lidx -= 1
                    }
                }
                i -= 1
            }
        }
        if parent != nil {
            parent.add_sample(dw, w, labels, sample.num_label, sample.num_unit, o.format_tag, true)
        }
    }
    let mutable nodes = Nodes::with_capacity(prof.location.length())
    for nm in parent_node_map.values() {
        nodes = nodes.extend(nm.nodes())
    }
    return select_nodes_for_graph(nodes, o.drop_negative)
}

// shorten_function_name returns a shortened version of a function's name.
export function shorten_function_name(mutable f: string) -> string {
    f = cpp_anonymous_prefix_reg_exp.replace_all_string(f, "")
    f = go_ver_reg_exp.replace_all_string(f, "${1}${2}")
    for re in [go_reg_exp, java_reg_exp, cpp_reg_exp] {
        {
            let matches = re.find_string_submatch(f)
            if matches.length() >= 2 {
                return strings::join(matches[1..], "")
            }
        }
    }
    return f
}

// Graph.trim_tree trims a Graph in forest form, keeping only the nodes in kept. This
// will not work correctly if even a single node has multiple parents.
export function (mutable g: &Graph).trim_tree(kept: NodePtrSet) {
    let old_nodes = g.nodes
    g.nodes = Nodes::with_capacity(kept.length())
    for cur in old_nodes {
        if cur.in.length() > 1 {
            panic("TrimTree only works on trees")
        }
        {
            let (_, ok) = kept[cur]
            if ok {
                g.nodes = g.nodes.appending(cur)
                continue
            }
        }
        if cur.in.length() == 0 {
            for out_edge in cur.out.values() {
                out_edge.dest.in.remove(cur)
            }
            continue
        }
        if cur.in.length() != 1 {
            panic("Get parent assertion failed. cur.In expected to be of length 1.")
        }
        let mutable parent: &Node = nil
        for edge in cur.in.values() {
            parent = edge.src
        }
        let parent_edge_inline = parent.out[cur].inline
        parent.out.remove(cur)
        for out_edge in cur.out.values() {
            let mutable child = out_edge.dest
            child.in.remove(cur)
            child.in[parent] = out_edge
            parent.out[child] = out_edge
            out_edge.src = parent
            out_edge.residual = true
            out_edge.inline = parent_edge_inline and out_edge.inline
        }
    }
    g.remove_redundant_edges()
}

function join_labels(s: &profile::Sample) -> string {
    if s.label.length() == 0 {
        return ""
    }
    let mutable labels: [string] = nil
    for (key, vals) in s.label {
        for v in vals {
            labels = labels.appending(key + ":" + v)
        }
    }
    sort::strings(labels)
    return strings::join(labels, "\\n")
}

// is_negative returns true if the node is considered as "negative" for the
// purposes of drop_negative.
function is_negative(n: &Node) -> boolean {
    when {
        n.flat < 0 => {
            return true
        }
        n.flat == 0 and n.cum < 0 => {
            return true
        }
        _ => {
            return false
        }
    }
}

// create_nodes creates graph nodes for all locations in a profile. It
// returns set of all nodes, plus a mapping of each location to the
// set of corresponding nodes (one per location.Line).
export function create_nodes(prof: &profile::Profile, o: &Options) -> (Nodes, {uint64: Nodes}) {
    let mutable locations = ({uint64: Nodes})::with_capacity(prof.location.length())
    let nm = NodeMap::with_capacity(prof.location.length())
    for l in prof.location {
        let mutable lines = l.line
        if lines.length() == 0 {
            lines = [profile::Line {}]
        }
        let mutable nodes = Nodes::with_length(lines.length())
        for ln in 0..<lines.length() {
            nodes[ln] = nm.find_or_insert_line(l, lines[ln], o)
        }
        locations[l.id] = nodes
    }
    return (nm.nodes(), locations)
}

function (nm: NodeMap).nodes() -> Nodes {
    let mutable nodes = Nodes::with_capacity(nm.length())
    for n in nm.values() {
        nodes = nodes.appending(n)
    }
    return nodes
}

function (nm: NodeMap).find_or_insert_line(l: &profile::Location, li: profile::Line, o: &Options) -> &Node {
    let mutable objfile: string = ""
    {
        let m = l.mapping
        if m != nil and m.file != "" {
            objfile = m.file
        }
    }
    let ni = node_info(l, li, objfile, o)
    return nm.find_or_insert_node(ni, o.kept_nodes)
}

function node_info(l: &profile::Location, line: profile::Line, objfile: string, o: &Options) -> NodeInfo {
    if line.function == nil {
        return NodeInfo { address: l.address, objfile: objfile }
    }
    let mutable ni = NodeInfo {
        address: l.address,
        lineno: line.line as integer,
        columnno: line.column as integer,
        name: line.function.name,
    }
    {
        let fname = line.function.filename
        if fname != "" {
            ni.file = filepath::clean(fname)
        }
    }
    if o.orig_fn_names {
        ni.orig_name = line.function.system_name
    }
    if o.obj_names or (ni.name == "" and ni.orig_name == "") {
        ni.objfile = objfile
        ni.start_line = line.function.start_line as integer
    }
    return ni
}

struct Tags {
    t: [&Tag],
    flat: boolean,
}

export function (t: Tags).len() -> integer {
    return t.t.length()
}

export function (mutable t: Tags).swap(i: integer, j: integer) {
    (t.t[i], t.t[j]) = (t.t[j], t.t[i])
}

export function (t: Tags).less(i: integer, j: integer) -> boolean {
    if not t.flat {
        if t.t[i].cum != t.t[j].cum {
            return abs64(t.t[i].cum) > abs64(t.t[j].cum)
        }
    }
    if t.t[i].flat != t.t[j].flat {
        return abs64(t.t[i].flat) > abs64(t.t[j].flat)
    }
    return t.t[i].name < t.t[j].name
}

// Nodes.sum adds the flat and cum values of a set of nodes.
export function (ns: Nodes).sum() -> (int64, int64) {
    let mutable flat: int64 = 0
    let mutable cum: int64 = 0
    for n in ns {
        flat += n.flat
        cum += n.cum
    }
    return (flat, cum)
}

function (mutable n: &Node).add_sample(dw: int64, w: int64, labels: string, num_label: {string: [int64]}, num_unit: {string: [string]}, mutable format: (int64, string) -> string, flat: boolean) {
    if flat {
        n.flat_div += dw
        n.flat += w
    } else {
        n.cum_div += dw
        n.cum += w
    }
    if labels != "" {
        let mutable t = n.label_tags.find_or_add_tag(labels, "", 0)
        if flat {
            t.flat_div += dw
            t.flat += w
        } else {
            t.cum_div += dw
            t.cum += w
        }
    }
    let mutable numeric_tags = n.numeric_tags[labels]
    if numeric_tags == nil {
        numeric_tags = TagMap::new()
        n.numeric_tags[labels] = numeric_tags
    }
    if format == nil {
        format = default_label_format
    }
    for (k, nvals) in num_label {
        let units = num_unit[k]
        for (i, v) in nvals {
            let mutable t: &Tag = nil
            if units.length() > 0 {
                t = numeric_tags.find_or_add_tag(format(v, units[i]), units[i], v)
            } else {
                t = numeric_tags.find_or_add_tag(format(v, k), k, v)
            }
            if flat {
                t.flat_div += dw
                t.flat += w
            } else {
                t.cum_div += dw
                t.cum += w
            }
        }
    }
}

function default_label_format(v: int64, key: string) -> string {
    return strconv::format_int(v, 10)
}

function (mutable m: TagMap).find_or_add_tag(label: string, unit_val: string, value: int64) -> &Tag {
    let mutable l = m[label]
    if l == nil {
        l = &Tag { name: label, unit: unit_val, value: value }
        m[label] = l
    }
    return l
}

// Graph.string returns a text representation of a graph, for debugging purposes.
export function (g: &Graph).string() -> string {
    let mutable s: [string] = nil
    let mutable node_index = ({&Node: integer})::with_capacity(g.nodes.length())
    for (i, n) in g.nodes {
        node_index[n] = i + 1
    }
    for (i, n) in g.nodes {
        let name = n.info.printable_name()
        let mutable in: [integer] = nil
        let mutable out: [integer] = nil
        for from in n.in.values() {
            in = in.appending(node_index[from.src])
        }
        for to in n.out.values() {
            out = out.appending(node_index[to.dest])
        }
        s = s.appending(fmt::sprintf("%d: %s[flat=%d cum=%d] %x -> %v ", i + 1, name, n.flat, n.cum, in, out))
    }
    return strings::join(s, "\n")
}

// Graph.discard_low_frequency_nodes returns a set of the nodes at or over a
// specific cum value cutoff.
export function (g: &Graph).discard_low_frequency_nodes(node_cutoff: int64) -> NodeSet {
    return make_node_set(g.nodes, node_cutoff)
}

// Graph.discard_low_frequency_node_ptrs returns a NodePtrSet of nodes at or over a
// specific cum value cutoff.
export function (g: &Graph).discard_low_frequency_node_ptrs(node_cutoff: int64) -> NodePtrSet {
    let cut_nodes = get_nodes_above_cum_cutoff(g.nodes, node_cutoff)
    let mutable kept = NodePtrSet::with_capacity(cut_nodes.length())
    for n in cut_nodes {
        kept[n] = true
    }
    return kept
}

function make_node_set(nodes: Nodes, node_cutoff: int64) -> NodeSet {
    let cut_nodes = get_nodes_above_cum_cutoff(nodes, node_cutoff)
    let mutable kept = NodeSet::with_capacity(cut_nodes.length())
    for n in cut_nodes {
        kept[n.info] = true
    }
    return kept
}

// get_nodes_above_cum_cutoff returns all the nodes which have a Cum value greater
// than or equal to cutoff.
function get_nodes_above_cum_cutoff(nodes: Nodes, node_cutoff: int64) -> Nodes {
    let mutable cutoff_nodes = Nodes::with_capacity(nodes.length())
    for n in nodes {
        if abs64(n.cum) < node_cutoff {
            continue
        }
        cutoff_nodes = cutoff_nodes.appending(n)
    }
    return cutoff_nodes
}

// Graph.trim_low_frequency_tags removes tags that have less than
// the specified weight.
export function (g: &Graph).trim_low_frequency_tags(tag_cutoff: int64) {
    for n in g.nodes {
        n.label_tags = trim_low_freq_tags(n.label_tags, tag_cutoff)
        for (s, nt) in n.numeric_tags {
            n.numeric_tags[s] = trim_low_freq_tags(nt, tag_cutoff)
        }
    }
}

function trim_low_freq_tags(tags: TagMap, min_value: int64) -> TagMap {
    let mutable kept = TagMap::new()
    for (s, t) in tags {
        if abs64(t.flat) >= min_value or abs64(t.cum) >= min_value {
            kept[s] = t
        }
    }
    return kept
}

// Graph.trim_low_frequency_edges removes edges that have less than
// the specified weight. Returns the number of edges removed
export function (g: &Graph).trim_low_frequency_edges(edge_cutoff: int64) -> integer {
    let mutable dropped_edges: integer = 0
    for n in g.nodes {
        for (src, e) in n.in {
            if abs64(e.weight) < edge_cutoff {
                n.in.remove(src)
                src.out.remove(n)
                dropped_edges += 1
            }
        }
    }
    return dropped_edges
}

// Graph.sort_nodes sorts the nodes in a graph based on a specific heuristic.
export function (g: &Graph).sort_nodes(cum: boolean, visual_mode: boolean) {
    when {
        visual_mode => {
            g.nodes.sort(ENTROPY_ORDER)
        }
        cum => {
            g.nodes.sort(CUM_NAME_ORDER)
        }
        _ => {
            g.nodes.sort(FLAT_NAME_ORDER)
        }
    }
}

// Graph.select_top_node_ptrs returns a set of the top maxNodes *Node in a graph.
export function (mutable g: &Graph).select_top_node_ptrs(max_nodes: integer, visual_mode: boolean) -> NodePtrSet {
    let mutable set = NodePtrSet::new()
    for node in g.select_top_nodes_inner(max_nodes, visual_mode) {
        set[node] = true
    }
    return set
}

// Graph.select_top_nodes returns a set of the top maxNodes nodes in a graph.
export function (mutable g: &Graph).select_top_nodes(max_nodes: integer, visual_mode: boolean) -> NodeSet {
    return make_node_set(g.select_top_nodes_inner(max_nodes, visual_mode), 0)
}

// Graph.select_top_nodes_inner returns a slice of the top maxNodes nodes in a graph.
function (g: &Graph).select_top_nodes_inner(mutable max_nodes: integer, visual_mode: boolean) -> Nodes {
    if max_nodes > 0 {
        if visual_mode {
            let mutable count: integer = 0
            for (i, n) in g.nodes {
                let tags = min(count_tags(n), MAX_NODELETS)
                {
                    count += tags + 1
                    if count >= max_nodes {
                        max_nodes = i + 1
                        break
                    }
                }
            }
        }
    }
    if max_nodes > g.nodes.length() {
        max_nodes = g.nodes.length()
    }
    return g.nodes[..<max_nodes]
}

// count_tags counts the tags with flat count. This underestimates the
// number of tags being displayed, but in practice is close enough.
function count_tags(n: &Node) -> integer {
    let mutable count = 0
    for e in n.label_tags.values() {
        if e.flat != 0 {
            count += 1
        }
    }
    for t in n.numeric_tags.values() {
        for e in t.values() {
            if e.flat != 0 {
                count += 1
            }
        }
    }
    return count
}

// Graph.remove_redundant_edges removes residual edges if the destination can
// be reached through another path. This is done to simplify the graph
// while preserving connectivity.
export function (g: &Graph).remove_redundant_edges() {
    {
        let mutable i = g.nodes.length()
        while i > 0 {
            let n = g.nodes[i - 1]
            let in = n.in.sort()
            {
                let mutable j = in.length()
                while j > 0 {
                    let e = in[j - 1]
                    if not e.residual {
                        break
                    }
                    if is_redundant_edge(e) {
                        e.src.out.remove(e.dest)
                        e.dest.in.remove(e.src)
                    }
                    j -= 1
                }
            }
            i -= 1
        }
    }
}

// is_redundant_edge determines if there is a path that allows e.Src
// to reach e.Dest after removing e.
function is_redundant_edge(e: &Edge) -> boolean {
    let src = e.src
    let n = e.dest
    let mutable seen = { n: true }
    let mutable queue: Nodes = [n]
    while queue.length() > 0 {
        let n = queue[0]
        queue = queue[1..]
        for ie in n.in.values() {
            if e == ie or seen[ie.src] {
                continue
            }
            if ie.src == src {
                return true
            }
            seen[ie.src] = true
            queue = queue.appending(ie.src)
        }
    }
    return false
}

// NodeSorter is a mechanism used to allow a report to be sorted
// in different ways.
struct NodeSorter {
    rs: Nodes,
    less_field: (&Node, &Node) -> boolean,
}

export function (s: NodeSorter).len() -> integer {
    return s.rs.length()
}

export function (mutable s: NodeSorter).swap(i: integer, j: integer) {
    (s.rs[i], s.rs[j]) = (s.rs[j], s.rs[i])
}

export function (s: NodeSorter).less(i: integer, j: integer) -> boolean {
    return s.less_field(s.rs[i], s.rs[j])
}

// Nodes.sort reorders a slice of nodes based on the specified ordering
// criteria. The result is sorted in decreasing order for (absolute)
// numeric quantities, alphabetically for text, and increasing for
// addresses.
export function (ns: Nodes).sort(o: NodeOrder) -> Error {
    let mutable s = NodeSorter {}
    when o is {
        FLAT_NAME_ORDER => {
            s = NodeSorter { rs: ns, less_field: function(mutable l: &Node, r: &Node) -> boolean {
                {
                    let iv = abs64(l.flat)
                    let jv = abs64(r.flat)
                    if iv != jv {
                        return iv > jv
                    }
                }
                let (equal, left_less) = l.info.compare_printable_name(r.info)
                if not equal {
                    return left_less
                }
                {
                    let iv = abs64(l.cum)
                    let jv = abs64(r.cum)
                    if iv != jv {
                        return iv > jv
                    }
                }
                return compare_nodes(l, r)
            } }
        }
        FLAT_CUM_NAME_ORDER => {
            s = NodeSorter { rs: ns, less_field: function(mutable l: &Node, r: &Node) -> boolean {
                {
                    let iv = abs64(l.flat)
                    let jv = abs64(r.flat)
                    if iv != jv {
                        return iv > jv
                    }
                }
                {
                    let iv = abs64(l.cum)
                    let jv = abs64(r.cum)
                    if iv != jv {
                        return iv > jv
                    }
                }
                let (equal, left_less) = l.info.compare_printable_name(r.info)
                if not equal {
                    return left_less
                }
                return compare_nodes(l, r)
            } }
        }
        NAME_ORDER => {
            s = NodeSorter { rs: ns, less_field: function(l: &Node, r: &Node) -> boolean {
                {
                    let iv = l.info.name
                    let jv = r.info.name
                    if iv != jv {
                        return iv < jv
                    }
                }
                return compare_nodes(l, r)
            } }
        }
        FILE_ORDER => {
            s = NodeSorter { rs: ns, less_field: function(l: &Node, r: &Node) -> boolean {
                {
                    let iv = l.info.file
                    let jv = r.info.file
                    if iv != jv {
                        return iv < jv
                    }
                }
                {
                    let iv = l.info.start_line
                    let jv = r.info.start_line
                    if iv != jv {
                        return iv < jv
                    }
                }
                return compare_nodes(l, r)
            } }
        }
        ADDRESS_ORDER => {
            s = NodeSorter { rs: ns, less_field: function(l: &Node, r: &Node) -> boolean {
                {
                    let iv = l.info.address
                    let jv = r.info.address
                    if iv != jv {
                        return iv < jv
                    }
                }
                return compare_nodes(l, r)
            } }
        }
        CUM_NAME_ORDER | ENTROPY_ORDER => {
            let mutable score: {&Node: int64} = nil
            let score_order = function(mutable l: &Node, r: &Node) -> boolean {
                {
                    let iv = abs64(score[l])
                    let jv = abs64(score[r])
                    if iv != jv {
                        return iv > jv
                    }
                }
                let (equal, left_less) = l.info.compare_printable_name(r.info)
                if not equal {
                    return left_less
                }
                {
                    let iv = abs64(l.flat)
                    let jv = abs64(r.flat)
                    if iv != jv {
                        return iv > jv
                    }
                }
                return compare_nodes(l, r)
            }
            when o is {
                CUM_NAME_ORDER => {
                    score = ({&Node: int64})::with_capacity(ns.length())
                    for n in ns {
                        score[n] = n.cum
                    }
                    s = NodeSorter { rs: ns, less_field: score_order }
                }
                ENTROPY_ORDER => {
                    score = ({&Node: int64})::with_capacity(ns.length())
                    for n in ns {
                        score[n] = entropy_score(n)
                    }
                    s = NodeSorter { rs: ns, less_field: score_order }
                }
            }
        }
        _ => {
            return fmt::errorf("report: unrecognized sort ordering: %d", o)
        }
    }
    sort::sort(s)
    return nil
}

// compare_nodes compares two nodes to provide a deterministic ordering
// between them. Two nodes cannot have the same Node.Info value.
function compare_nodes(l: &Node, r: &Node) -> boolean {
    return fmt::sprint(l.info) < fmt::sprint(r.info)
}

// entropy_score computes a score for a node representing how important
// it is to include this node on a graph visualization. It is used to
// sort the nodes and select which ones to display if we have more
// nodes than desired in the graph. This number is computed by looking
// at the flat and cum weights of the node and the incoming/outgoing
// edges. The fundamental idea is to penalize nodes that have a simple
// fallthrough from their incoming to the outgoing edge.
function entropy_score(n: &Node) -> int64 {
    let mutable score = 0 as float
    if n.in.length() == 0 {
        score += 1
    } else {
        score += edge_entropy_score(n, n.in, 0)
    }
    if n.out.length() == 0 {
        score += 1
    } else {
        score += edge_entropy_score(n, n.out, n.flat)
    }
    return ((score * (n.cum as float)) as int64) + n.flat
}

// edge_entropy_score computes the entropy value for a set of edges
// coming in or out of a node. Entropy (as defined in information
// theory) refers to the amount of information encoded by the set of
// edges. A set of edges that have a more interesting distribution of
// samples gets a higher score.
function edge_entropy_score(n: &Node, edges: EdgeMap, self: int64) -> float {
    let mutable score = 0 as float
    let mutable total = self
    for e in edges.values() {
        if e.weight > 0 {
            total += abs64(e.weight)
        }
    }
    if total != 0 {
        for e in edges.values() {
            let frac = (abs64(e.weight) as float) / (total as float)
            score += -frac * math::log2(frac)
        }
        if self > 0 {
            let frac = (abs64(self) as float) / (total as float)
            score += -frac * math::log2(frac)
        }
    }
    return score
}

// NodeOrder sets the ordering for a Sort operation
export type NodeOrder = integer

export const FLAT_NAME_ORDER: NodeOrder = 0

export const FLAT_CUM_NAME_ORDER: NodeOrder = 1

export const CUM_NAME_ORDER: NodeOrder = 2

export const NAME_ORDER: NodeOrder = 3

export const FILE_ORDER: NodeOrder = 4

export const ADDRESS_ORDER: NodeOrder = 5

export const ENTROPY_ORDER: NodeOrder = 6

// EdgeMap.sort returns a slice of the edges in the map, in a consistent
// order. The sort order is first based on the edge weight
// (higher-to-lower) and then by the node names to avoid flakiness.
export function (e: EdgeMap).sort() -> [&Edge] {
    let mutable el = EdgeList::with_capacity(e.length())
    for w in e.values() {
        el = el.appending(w)
    }
    sort::sort(el)
    return el
}

// EdgeMap.sum returns the total weight for a set of nodes.
export function (e: EdgeMap).sum() -> int64 {
    let mutable ret: int64 = 0
    for edge in e.values() {
        ret += edge.weight
    }
    return ret
}

type EdgeList = [&Edge]

export function (el: EdgeList).len() -> integer {
    return el.length()
}

export function (mutable el: EdgeList).less(i: integer, j: integer) -> boolean {
    if el[i].weight != el[j].weight {
        return abs64(el[i].weight) > abs64(el[j].weight)
    }
    let from1 = el[i].src.info.printable_name()
    let from2 = el[j].src.info.printable_name()
    if from1 != from2 {
        return from1 < from2
    }
    let to1 = el[i].dest.info.printable_name()
    let to2 = el[j].dest.info.printable_name()
    return to1 < to2
}

export function (mutable el: EdgeList).swap(i: integer, j: integer) {
    (el[i], el[j]) = (el[j], el[i])
}

function abs64(i: int64) -> int64 {
    if i < 0 {
        return -i
    }
    return i
}
