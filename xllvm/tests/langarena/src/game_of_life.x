// LangArena: Etc::GameOfLife (port of game_of_life.c, MIT).  500x500
// toroidal grid, 10% of cells alive from the RNG, then 500+100 Conway
// generations; checksum is FNV-1a over the final alive flags plus the
// alive count.
import helper

let gol_w = 500
let gol_h = 500
let gol_n = 250000
let mutable gol_alive = array_filled_int(250000, 0)
let mutable gol_next = array_filled_int(250000, 0)

function gol_init() -> unit {
    let w = gol_w
    let h = gol_h
    let mutable y = 0
    while y < h {
        let mutable x = 0
        while x < w {
            if helper_next_float(1.0) < 0.1 {
                gol_alive[y * w + x] = 1
            }
            x = x + 1
        }
        y = y + 1
    }
    return
}

function gol_step() -> unit {
    let w = gol_w
    let h = gol_h
    let mutable y = 0
    while y < h {
        let ym = (y + h - 1) % h
        let yp = (y + 1) % h
        let mutable x = 0
        while x < w {
            let xm = (x + w - 1) % w
            let xp = (x + 1) % w
            let v = y * w + x
            let mutable cnt = 0
            if gol_alive[ym * w + xm] == 1 { cnt = cnt + 1 }
            if gol_alive[ym * w + x] == 1 { cnt = cnt + 1 }
            if gol_alive[ym * w + xp] == 1 { cnt = cnt + 1 }
            if gol_alive[y * w + xm] == 1 { cnt = cnt + 1 }
            if gol_alive[y * w + xp] == 1 { cnt = cnt + 1 }
            if gol_alive[yp * w + xm] == 1 { cnt = cnt + 1 }
            if gol_alive[yp * w + x] == 1 { cnt = cnt + 1 }
            if gol_alive[yp * w + xp] == 1 { cnt = cnt + 1 }
            if gol_alive[v] == 1 {
                if cnt == 2 || cnt == 3 { gol_next[v] = 1 }
                else { gol_next[v] = 0 }
            } else {
                if cnt == 3 { gol_next[v] = 1 }
                else { gol_next[v] = 0 }
            }
            x = x + 1
        }
        y = y + 1
    }
    let tmp = gol_alive
    gol_alive = gol_next
    gol_next = tmp
    return
}

function main() -> integer {
    gol_init()
    let iterations = 500
    let warmup = (iterations * 2) / 10
    let mutable run = 0
    while run < warmup + iterations {
        gol_step()
        run = run + 1
    }
    let mut alive = 0
    let mut hash = 0
    let mut v = 0
    while v < gol_n {
        let a = gol_alive[v]
        alive = alive + a
        if hash == 0 { hash = 2166136261 }
        hash = ((hash ^ a) * 16777619) & 4294967295
        v = v + 1
    }
    print_checksum(u32(hash + alive))
    return 0
}
