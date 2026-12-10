// LangArena: Maze::Generator (port of maze.c, MIT).  1400x1400 maze; every
// run resets to walls and digs again, and the checksum adds the middle
// cell's kind (12 runs) plus FNV-1a over the final open cells.
import helper
import maze_common

function main() -> integer {
    let w = 1400
    let h = 1400
    mz_setup(w, h)
    let mid = (h / 2) * w + (w / 2)
    let iterations = 10
    let warmup = (iterations * 2) / 10
    let mutable total = 0
    let mutable run = 0
    while run < warmup + iterations {
        mz_reset()
        mz_generate()
        total = u32(total + mz_kind[mid])
        run = run + 1
    }
    print_checksum(u32(total + mz_checksum()))
    return 0
}
