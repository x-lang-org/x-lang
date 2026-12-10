// LangArena: Graph::BFS (port of graph_path.c, MIT).  500,000 vertices,
// 20 jumps of up to +/-500 per vertex; distance from 0 to n-1 is 1050 and
// the checksum over 40+8 runs is 50400.
import helper
import graph_common

function main() -> integer {
    let vertices = 500000
    let iterations = 40
    gp_build(vertices, 20, 1000)
    let warmup = (iterations * 2) / 10
    let mutable total = 0
    let mutable run = 0
    while run < warmup + iterations {
        total = u32(total + gp_bfs(0, vertices - 1))
        run = run + 1
    }
    print_checksum(total)
    return 0
}
