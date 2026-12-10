// LangArena: Graph::AStar (port of graph_path.c, MIT).  The heuristic is
// target-v, which is not admissible here, so the reference returns 1172
// rather than the BFS optimum; 1000+200 runs give checksum 1406400.
import helper
import graph_common

function main() -> integer {
    let vertices = 500000
    let iterations = 1000
    gp_build(vertices, 20, 1000)
    let warmup = (iterations * 2) / 10
    let mutable total = 0
    let mutable run = 0
    while run < warmup + iterations {
        total = u32(total + gp_astar(0, vertices - 1))
        run = run + 1
    }
    print_checksum(total)
    return 0
}
