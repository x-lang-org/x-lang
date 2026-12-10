// LangArena: Maze::AStar (port of maze.c, MIT).  Same maze and endpoints
// as Maze::BFS with a Manhattan heuristic; 70+14 runs give the same
// checksum 2906799.
import helper
import maze_common

function main() -> integer {
    let w = 1400
    let h = 1400
    mz_setup(w, h)
    mz_generate()
    mz_alloc_astar()
    let start_cell = w + 1
    let finish_cell = (h - 2) * w + (w - 2)
    let iterations = 70
    let warmup = (iterations * 2) / 10
    let mutable total = 0
    let mutable run = 0
    while run < warmup + iterations {
        total = u32(total + mz_astar(start_cell, finish_cell))
        run = run + 1
    }
    print_checksum(u32(total + mz_last_mid_xy))
    return 0
}
