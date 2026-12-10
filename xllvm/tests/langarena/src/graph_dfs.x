// LangArena: Graph::DFS (port of graph_path.c, MIT).  Same 500,000-vertex
// graph; the reference DFS marks vertices visited when popped and returns
// 1233 per run; 15+3 runs give checksum 22194.
import helper
import graph_common

function main() -> integer {
    let vertices = 500000
    let iterations = 15
    gp_build(vertices, 20, 1000)
    let warmup = (iterations * 2) / 10
    let mutable total = 0
    let mutable run = 0
    while run < warmup + iterations {
        total = u32(total + gp_dfs(0, vertices - 1))
        run = run + 1
    }
    print_checksum(total)
    return 0
}
