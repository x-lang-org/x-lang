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
// Package profile represents a pprof profile as a directed graph.
//
// This package is a simplified fork of github.com/google/pprof/internal/graph.

// Translated from go1.27.5 src/internal/profile/graph.go
module profile

import fmt
import sort
import strings

// Options encodes the options for constructing a graph
export struct Options {
    export sample_value: ([int64]) -> int64,
    export sample_mean_divisor: ([int64]) -> int64,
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
}

// Graph summarizes a performance profile into a format that is
// suitable for visualization.
export struct Graph {
    export nodes: Nodes,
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
    {
        let mutable e = n.out.find_to(to)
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
    n.out.add(info)
    to.in.add(info)
}

// NodeInfo contains the attributes for a node.
export struct NodeInfo {
    export name: string,
    export address: uint64,
    export start_line: integer,
    export lineno: integer,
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
            name = name.appending(fmt::sprintf(":%d", i.lineno))
        }
        i.name != "" => {
        }
        _ => {
            name = name.appending("<unknown>")
        }
    }
    return name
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
    let mutable n = &Node { info: info }
    nm[info] = n
    if info.address == 0 and info.lineno == 0 {
        n.function = n
        return n
    }
    info.address = 0
    info.lineno = 0
    n.function = nm.find_or_insert_node(info, nil)
    return n
}

// EdgeMap is used to represent the incoming/outgoing edges from a node.
export type EdgeMap = [&Edge]

export function (em: EdgeMap).find_to(n: &Node) -> &Edge {
    for e in em {
        if e.dest == n {
            return e
        }
    }
    return nil
}

export function (mutable em: &EdgeMap).add(e: &Edge) {
    *em = (*em).appending(e)
}

export function (mutable em: &EdgeMap).delete(e: &Edge) {
    for (i, edge) in *em {
        if edge == e {
            (*em)[i] = (*em)[(*em).length() - 1]
            *em = (*em)[..<(*em).length() - 1]
            return
        }
    }
}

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

// new_graph computes a graph from a profile.
export function new_graph(prof: &Profile, o: &Options) -> &Graph {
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
        let mutable i = 1
        {
            let last = sample.location.length() - 1
            if last < i {
                i = last
            }
        }
        while i >= 0 {
            let l = sample.location[i]
            let loc_nodes = location_map.get(l.id)
            {
                let mutable ni = loc_nodes.length() - 1
                while ni >= 0 {
                    let mutable n = loc_nodes[ni]
                    if n == nil {
                        residual = true
                        ni -= 1
                        continue
                    }
                    let (_, saw_node) = seen_node[n]
                    if not saw_node {
                        seen_node[n] = true
                        n.add_sample(dw, w, false)
                    }
                    if (not saw_node or not seen_edge[NodePair { src: n, dest: parent }]) and parent != nil and n != parent {
                        seen_edge[NodePair { src: n, dest: parent }] = true
                        parent.add_to_edge_div(n, dw, w, residual, ni != loc_nodes.length() - 1)
                    }
                    parent = n
                    residual = false
                    ni -= 1
                }
            }
            i -= 1
        }
        if parent != nil and not residual {
            parent.add_sample(dw, w, true)
        }
    }
    return select_nodes_for_graph(nodes, o.drop_negative)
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

struct LocationMap {
    s: [Nodes],
    m: {uint64: Nodes},
}

function (mutable l: &LocationMap).add(id: uint64, n: Nodes) {
    if id < l.s.length() as uint64 {
        l.s[id] = n
    } else {
        l.m[id] = n
    }
}

function (l: LocationMap).get(id: uint64) -> Nodes {
    if id < l.s.length() as uint64 {
        return l.s[id]
    } else {
        return l.m[id]
    }
}

// create_nodes creates graph nodes for all locations in a profile. It
// returns set of all nodes, plus a mapping of each location to the
// set of corresponding nodes (one per location.Line).
export function create_nodes(prof: &Profile, o: &Options) -> (Nodes, LocationMap) {
    let mutable locations = LocationMap { s: ([Nodes])::with_length(prof.location.length() + 1), m: ({uint64: Nodes})::new() }
    let nm = NodeMap::with_capacity(prof.location.length())
    for l in prof.location {
        let mutable lines = l.line
        if lines.length() == 0 {
            lines = [Line {}]
        }
        let mutable nodes = Nodes::with_length(lines.length())
        for ln in 0..<lines.length() {
            nodes[ln] = nm.find_or_insert_line(l, lines[ln], o)
        }
        locations.add(l.id, nodes)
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

function (nm: NodeMap).find_or_insert_line(l: &Location, li: Line, o: &Options) -> &Node {
    let mutable objfile: string = ""
    {
        let m = l.mapping
        if m != nil and m.file != "" {
            objfile = m.file
        }
    }
    {
        let ni = node_info(l, li, objfile, o)
        if ni != nil {
            return nm.find_or_insert_node(*ni, o.kept_nodes)
        }
    }
    return nil
}

function node_info(l: &Location, line: Line, objfile: string, o: &Options) -> &NodeInfo {
    if line.function == nil {
        return &NodeInfo { address: l.address }
    }
    let mutable ni = &NodeInfo { address: l.address, lineno: line.line as integer, name: line.function.name }
    ni.start_line = line.function.start_line as integer
    return ni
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

function (mutable n: &Node).add_sample(dw: int64, w: int64, flat: boolean) {
    if flat {
        n.flat_div += dw
        n.flat += w
    } else {
        n.cum_div += dw
        n.cum += w
    }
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
        for from in n.in {
            in = in.appending(node_index[from.src])
        }
        for to in n.out {
            out = out.appending(node_index[to.dest])
        }
        s = s.appending(fmt::sprintf("%d: %s[flat=%d cum=%d] %x -> %v ", i + 1, name, n.flat, n.cum, in, out))
    }
    return strings::join(s, "\n")
}

// EdgeMap.sort returns a slice of the edges in the map, in a consistent
// order. The sort order is first based on the edge weight
// (higher-to-lower) and then by the node names to avoid flakiness.
export function (em: EdgeMap).sort() -> [&Edge] {
    let mutable el = EdgeList::with_capacity(em.length())
    for w in em {
        el = el.appending(w)
    }
    sort::sort(el)
    return el
}

// EdgeMap.sum returns the total weight for a set of nodes.
export function (em: EdgeMap).sum() -> int64 {
    let mutable ret: int64 = 0
    for edge in em {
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
