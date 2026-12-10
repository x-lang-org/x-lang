// LangArena: Maze::BFS (port of maze.c, MIT).  One generated 1400x1400
// maze, 70+14 identical BFS runs from (1,1) to (h-2,w-2); checksum adds the
// middle path cell's x*y once.
import helper
import maze_common

function main() -> integer {
    let w = 1400
    let h = 1400
    mz_setup(w, h)
    mz_generate()
    mz_alloc_bfs()
    let start_cell = w + 1
    let finish_cell = (h - 2) * w + (w - 2)
    let iterations = 70
    let warmup = (iterations * 2) / 10
    let mutable total = 0
    let mutable run = 0
    while run < warmup + iterations {
        total = u32(total + mz_bfs(start_cell, finish_cell))
        run = run + 1
    }
    print_checksum(u32(total + mz_last_mid_xy))
    return 0
}
