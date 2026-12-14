// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/graph.x
module main

import errors
import fmt

// slice_equal reports whether two slices are equal: the same length and all
// elements equal. All floating point NaNs are considered equal.
function slice_equal<Elem: Comparable>(s1: [Elem], s2: [Elem]) -> boolean {
    if s1.length() != s2.length() {
        return false
    }
    for (i, v1) in s1 {
        let v2 = s2[i]
        if v1 != v2 {
            let is_nan = function(f: Elem) -> boolean {
                return f != f
            }
            if not is_nan(v1) or not is_nan(v2) {
                return false
            }
        }
    }
    return true
}

// A Graph is a collection of nodes. A node may have an arbitrary number
// of edges. An edge connects two nodes. Both nodes and edges must be
// comparable. This is an undirected simple graph.
struct Graph<Node: NodeC<Edge>, Edge: EdgeC<Node>> {
    nodes: [Node],
}

// NodeC is the constraints on a node in a graph, given the _Edge type.
interface NodeC<Edge> extends Comparable {
    function edges() -> [Edge]
}

// EdgeC is the constraints on an edge in a graph, given the _Node type.
interface EdgeC<Node> extends Comparable {
    function nodes() -> (Node, Node)
}

// new creates a new _Graph from a collection of Nodes.
function new<Node: NodeC<Edge>, Edge: EdgeC<Node>>(nodes: [Node]) -> &Graph<Node, Edge> {
    return &Graph<Node, Edge> { nodes: nodes }
}

// NodePath holds the path to a node during ShortestPath.
// This should ideally be a type defined inside ShortestPath,
// but the translator tool doesn't support that.
struct NodePath<Node: NodeC<Edge>, Edge: EdgeC<Node>> {
    node: Node,
    path: [Edge],
}

// Graph.shortest_path returns the shortest path between two nodes,
// as an ordered list of edges. If there are multiple shortest paths,
// which one is returned is unpredictable.
export function (g: &Graph<Node, Edge>).shortest_path(from: Node, to: Node) -> ([Edge], Error) {
    let mutable visited = ({Node: boolean})::new()
    visited[from] = true
    let mutable workqueue: [NodePath<Node, Edge>] = [NodePath<Node, Edge> { node: from, path: nil }]
    while workqueue.length() > 0 {
        let current = workqueue
        workqueue = nil
        for np in current {
            let edges = np.node.edges()
            for edge in edges {
                let (mutable a, b) = edge.nodes()
                if a == np.node {
                    a = b
                }
                if not visited[a] {
                    let mutable ve = (nil as [Edge]).extend(np.path)
                    ve = ve.appending(edge)
                    if a == to {
                        return (ve, nil)
                    }
                    workqueue = workqueue.appending(NodePath<Node, Edge> { node: a, path: ve })
                    visited[a] = true
                }
            }
        }
    }
    return (nil, errors::new("no path"))
}

type Direction = integer

const NORTH: Direction = 0

const NE: Direction = 1

const EAST: Direction = 2

const SE: Direction = 3

const SOUTH: Direction = 4

const SW: Direction = 5

const WEST: Direction = 6

const NW: Direction = 7

const UP: Direction = 8

const DOWN: Direction = 9

export function (dir: Direction).string() -> string {
    let strs = {
        NORTH: "north",
        NE: "ne",
        EAST: "east",
        SE: "se",
        SOUTH: "south",
        SW: "sw",
        WEST: "west",
        NW: "nw",
        UP: "up",
        DOWN: "down",
    }
    {
        let (str, ok) = strs[dir]
        if ok {
            return str
        }
    }
    return fmt::sprintf("direction %d", dir)
}

struct MazeRoom {
    index: integer,
    exits: [integer; 10],
}

struct MazeEdge {
    from: integer,
    to: integer,
    dir: Direction,
}

// MazeRoom.edges returns the exits from the room.
export function (m: MazeRoom).edges() -> [MazeEdge] {
    let mutable r: [MazeEdge] = nil
    for (i, exit) in m.exits {
        if exit != 0 {
            r = r.appending(MazeEdge { from: m.index, to: exit, dir: i as Direction })
        }
    }
    return r
}

// MazeEdge.nodes returns the rooms connected by an edge.
//x:noinline
export function (e: MazeEdge).nodes() -> (MazeRoom, MazeRoom) {
    let (m1, mutable ok) = zork[e.from]
    if not ok {
        panic("bad edge")
    }
    let mutable m2 = MazeRoom {}
    (m2, ok) = zork[e.to]
    if not ok {
        panic("bad edge")
    }
    return (m1, m2)
}

// The first maze in Zork. Room indexes based on original Fortran data file.
// You are in a maze of twisty little passages, all alike.
let zork = {
    11: MazeRoom { exits: ([integer; 10]) { 11, 0, 14, 0, 12, 0, 0, 0, 0, 0 } },
    12: MazeRoom { exits: ([integer; 10]) { 14, 0, 13, 0, 11, 0, 0, 0, 0, 0 } },
    13: MazeRoom { exits: ([integer; 10]) { 14, 0, 0, 0, 0, 0, 12, 0, 16, 0 } },
    14: MazeRoom { exits: ([integer; 10]) { 11, 0, 15, 0, 0, 0, 13, 0, 0, 0 } },
    15: MazeRoom { exits: ([integer; 10]) { 0, 0, 0, 0, 14, 0, 0, 0, 0, 0 } },
    16: MazeRoom { exits: ([integer; 10]) { 13, 0, 17, 0, 0, 18, 0, 0, 0, 0 } },
    17: MazeRoom { exits: ([integer; 10]) { 0, 0, 0, 0, 0, 0, 16, 0, 0, 0 } },
    18: MazeRoom { exits: ([integer; 10]) { 0, 0, 19, 0, 0, 0, 18, 0, 22, 16 } },
    19: MazeRoom { exits: ([integer; 10]) { 0, 15, 20, 0, 30, 0, 18, 0, 29, 0 } },
    20: MazeRoom { exits: ([integer; 10]) { 0, 19, 0, 21, 0, 0, 20, 0, 0, 0 } },
    21: MazeRoom { exits: ([integer; 10]) { 20, 0, 0, 0, 0, 0, 0, 0, 0, 0 } },
    22: MazeRoom { exits: ([integer; 10]) { 18, 0, 24, 0, 28, 0, 26, 22, 0, 23 } },
    23: MazeRoom { exits: ([integer; 10]) { 0, 0, 22, 0, 0, 0, 28, 0, 24, 0 } },
    24: MazeRoom { exits: ([integer; 10]) { 0, 25, 0, 0, 0, 26, 0, 28, 0, 23 } },
    25: MazeRoom { exits: ([integer; 10]) { 0, 0, 0, 0, 0, 24, 0, 0, 0, 0 } },
    26: MazeRoom { exits: ([integer; 10]) { 27, 0, 28, 0, 0, 24, 16, 0, 22, 0 } },
    27: MazeRoom { exits: ([integer; 10]) { 0, 0, 0, 0, 26, 0, 0, 0, 0, 0 } },
    28: MazeRoom { exits: ([integer; 10]) { 0, 0, 22, 0, 23, 0, 24, 0, 0, 26 } },
    29: MazeRoom { exits: ([integer; 10]) { 0, 19, 0, 0, 19, 0, 30, 29, 0, 0 } },
    30: MazeRoom { exits: ([integer; 10]) { 0, 0, 0, 0, 19, 0, 29, 0, 0, 0 } },
}

export function test_shortest_path() {
    for k in zork.keys() {
        let mutable r = zork[k]
        r.index = k
        zork[k] = r
    }
    let mutable nodes: [MazeRoom] = nil
    for (idx, room) in zork {
        let mutable mridx = room
        mridx.index = idx
        nodes = nodes.appending(mridx)
    }
    let mutable g = new<MazeRoom, MazeEdge>(nodes)
    let (path, err) = g.shortest_path(zork[11], zork[30])
    if err != nil {
        panic(fmt::sprintf("%v", err))
    }
    let mutable steps: [Direction] = nil
    for edge in path {
        steps = steps.appending(edge.dir)
    }
    let want: [Direction] = [EAST, WEST, UP, SW, EAST, SOUTH]
    if not slice_equal(steps, want) {
        panic(fmt::sprintf("ShortestPath returned %v, want %v", steps, want))
    }
}

function main() {
    test_shortest_path()
}
