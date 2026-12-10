// meteor -- The Computer Language Benchmarks Game
//
// Port of Christian Vosteen's canonical bitboard solver (meteor.gcc).
// The 50-cell hexagonal board is a 50-bit integer; every legal rotation
// of every piece at every cell is precomputed together with an island
// test, then a depth-first search places the ten pieces.  Because the
// 180-degree rotation of a solution is also a solution, the search only
// keeps three rotations of piece 3 and records both orientations at
// once, so 1049 searches produce 2098 solutions.

constant E: integer = 0
constant ESE: integer = 1
constant SE: integer = 2
constant S: integer = 3
constant SW: integer = 4
constant WSW: integer = 5
constant W: integer = 6
constant WNW: integer = 7
constant NW: integer = 8
constant N: integer = 9
constant NE: integer = 10
constant ENE: integer = 11
constant PIVOT: integer = 12

function shift_cell(cell: integer, dir: integer) -> integer {
    let odd: boolean = ((cell / 5) % 2) == 1
    if dir == E {
        cell + 1
    } else if dir == ESE {
        if odd { cell + 7 } else { cell + 6 }
    } else if dir == SE {
        if odd { cell + 6 } else { cell + 5 }
    } else if dir == S {
        cell + 10
    } else if dir == SW {
        if odd { cell + 5 } else { cell + 4 }
    } else if dir == WSW {
        if odd { cell + 4 } else { cell + 3 }
    } else if dir == W {
        cell - 1
    } else if dir == WNW {
        if odd { cell - 6 } else { cell - 7 }
    } else if dir == NW {
        if odd { cell - 5 } else { cell - 6 }
    } else if dir == N {
        cell - 10
    } else if dir == NE {
        if odd { cell - 4 } else { cell - 5 }
    } else if dir == ENE {
        if odd { cell - 3 } else { cell - 4 }
    } else {
        cell
    }
}

function out_of_bounds(cell: integer, dir: integer) -> boolean {
    if dir == E {
        cell % 5 == 4
    } else if dir == ESE {
        let i: integer = cell % 10
        i == 4 || i == 8 || i == 9 || cell >= 45
    } else if dir == SE {
        cell % 10 == 9 || cell >= 45
    } else if dir == S {
        cell >= 40
    } else if dir == SW {
        cell % 10 == 0 || cell >= 45
    } else if dir == WSW {
        let i: integer = cell % 10
        i == 0 || i == 1 || i == 5 || cell >= 45
    } else if dir == W {
        cell % 5 == 0
    } else if dir == WNW {
        let i: integer = cell % 10
        i == 0 || i == 1 || i == 5 || cell < 5
    } else if dir == NW {
        cell % 10 == 0 || cell < 5
    } else if dir == N {
        cell < 10
    } else if dir == NE {
        cell % 10 == 9 || cell < 5
    } else if dir == ENE {
        let i: integer = cell % 10
        i == 4 || i == 8 || i == 9 || cell < 5
    } else {
        false
    }
}

function rotate_piece(def: [integer], piece: integer) -> unit {
    let base: integer = piece * 4
    let mutable i: integer = 0
    while i < 4 {
        def[base + i] = (def[base + i] + 2) % PIVOT
        i += 1
    }
}

function flip_piece(def: [integer], piece: integer) -> unit {
    let base: integer = piece * 4
    let mutable i: integer = 0
    while i < 4 {
        def[base + i] = (PIVOT - def[base + i]) % PIVOT
        i += 1
    }
}

function calc_cell_indices(cell: [integer], def: [integer], piece: integer, index: integer) -> unit {
    let base: integer = piece * 4
    cell[0] = index
    let mutable i: integer = 0
    while i < 4 {
        cell[i + 1] = shift_cell(cell[i], def[base + i])
        i += 1
    }
}

function cells_fit_on_board(cell: [integer], def: [integer], piece: integer) -> boolean {
    let base: integer = piece * 4
    !out_of_bounds(cell[0], def[base]) && !out_of_bounds(cell[1], def[base + 1]) && !out_of_bounds(cell[2], def[base + 2]) && !out_of_bounds(cell[3], def[base + 3])
}

function minimum_of_cells(cell: [integer]) -> integer {
    let mutable m: integer = cell[0]
    let mutable i: integer = 1
    while i < 5 {
        if cell[i] < m {
            m = cell[i]
        }
        i += 1
    }
    m
}

function first_empty_cell(cell: [integer], minimum: integer) -> integer {
    let mutable f: integer = minimum
    while f == cell[0] || f == cell[1] || f == cell[2] || f == cell[3] || f == cell[4] {
        f += 1
    }
    f
}

function bitmask_from_cells(cell: [integer]) -> integer {
    let mutable mask: integer = 0
    let mutable i: integer = 0
    while i < 5 {
        mask = mask | (1 << cell[i])
        i += 1
    }
    mask
}

function record_piece(pieces: [integer], next_cells: [integer], counts: [integer], piece: integer, minimum: integer, first_empty: integer, mask: integer) -> unit {
    let key: integer = piece * 50 + minimum
    let n: integer = counts[key]
    let idx: integer = key * 12 + n
    pieces[idx] = mask
    next_cells[idx] = first_empty
    counts[key] = n + 1
}

function fill_contiguous_space(board: [integer], index: integer) -> unit {
    if board[index] != 1 {
        board[index] = 1
        if !out_of_bounds(index, E) {
            fill_contiguous_space(board, shift_cell(index, E))
        }
        if !out_of_bounds(index, SE) {
            fill_contiguous_space(board, shift_cell(index, SE))
        }
        if !out_of_bounds(index, SW) {
            fill_contiguous_space(board, shift_cell(index, SW))
        }
        if !out_of_bounds(index, W) {
            fill_contiguous_space(board, shift_cell(index, W))
        }
        if !out_of_bounds(index, NW) {
            fill_contiguous_space(board, shift_cell(index, NW))
        }
        if !out_of_bounds(index, NE) {
            fill_contiguous_space(board, shift_cell(index, NE))
        }
    }
}

function has_island(cell: [integer], piece: integer) -> boolean {
    let temp: [integer] = array_filled_int(50, 0)
    let mutable i: integer = 0
    while i < 5 {
        temp[cell[i]] = 1
        i += 1
    }
    let mutable j: integer = 49
    while temp[j] == 1 {
        j -= 1
    }
    fill_contiguous_space(temp, j)
    let mutable c: integer = 0
    i = 0
    while i < 50 {
        if temp[i] == 0 {
            c += 1
        }
        i += 1
    }
    !(c == 0 || (c == 5 && piece == 8) || (c == 40 && piece == 8) || (c % 5 == 0 && piece == 0))
}

function calc_six_rotations(def: [integer], pieces: [integer], next_cells: [integer], counts: [integer], piece: integer, index: integer) -> unit {
    let cell: [integer] = array_filled_int(5, 0)
    let mutable rotation: integer = 0
    while rotation < 6 {
        if piece != 3 || rotation < 3 {
            calc_cell_indices(cell, def, piece, index)
            if cells_fit_on_board(cell, def, piece) && !has_island(cell, piece) {
                let minimum: integer = minimum_of_cells(cell)
                let first_empty: integer = first_empty_cell(cell, minimum)
                let mask: integer = bitmask_from_cells(cell)
                record_piece(pieces, next_cells, counts, piece, minimum, first_empty, mask)
            }
        }
        rotate_piece(def, piece)
        rotation += 1
    }
}

function calc_pieces(def: [integer], pieces: [integer], next_cells: [integer], counts: [integer]) -> unit {
    let mutable piece: integer = 0
    while piece < 10 {
        let mutable index: integer = 0
        while index < 50 {
            calc_six_rotations(def, pieces, next_cells, counts, piece, index)
            flip_piece(def, piece)
            calc_six_rotations(def, pieces, next_cells, counts, piece, index)
            index += 1
        }
        piece += 1
    }
}

function rows_bad(row1: integer, row2: integer, even: boolean) -> boolean {
    let mutable row2_shift: integer = 0
    if even {
        row2_shift = ((row2 << 1) & 31) | 1
    } else {
        row2_shift = (row2 >> 1) | 16
    }
    let block: integer = ((row1 ^ row2) & row2) & ((row1 ^ row2_shift) & row2_shift)
    let mutable in_zeroes: boolean = false
    let mutable group_okay: boolean = false
    let mutable i: integer = 0
    while i < 5 {
        if ((row1 >> i) & 1) == 1 {
            if in_zeroes {
                if !group_okay {
                    return true
                }
                in_zeroes = false
                group_okay = false
            }
        } else {
            if !in_zeroes {
                in_zeroes = true
            }
            if ((block >> i) & 1) == 0 {
                group_okay = true
            }
        }
        i += 1
    }
    if in_zeroes {
        !group_okay
    } else {
        false
    }
}

function triple_is_okay(row1: integer, row2: integer, row3: integer, even: boolean) -> boolean {
    if even {
        (row1 == 0x03 && row2 == 0x0B && (row3 & 0x1C) == 0x0C) || (row1 == 0x01 && row2 == 0x05 && row3 == 0x06) || (row1 == 0x19 && row2 == 0x11) || (row1 == 0x15 && row2 == 0x11)
    } else {
        (row1 == 0x13 && row2 == 0x11) || (row1 == 0x15 && row2 == 0x11)
    }
}

function calc_rows(bad_even_rows: [integer], bad_odd_rows: [integer], bad_even_triple: [integer], bad_odd_triple: [integer]) -> unit {
    let mutable row1: integer = 0
    while row1 < 32 {
        let mutable row2: integer = 0
        while row2 < 32 {
            if rows_bad(row1, row2, true) {
                bad_even_rows[row1 * 32 + row2] = 1
            } else {
                bad_even_rows[row1 * 32 + row2] = 0
            }
            if rows_bad(row1, row2, false) {
                bad_odd_rows[row1 * 32 + row2] = 1
            } else {
                bad_odd_rows[row1 * 32 + row2] = 0
            }
            row2 += 1
        }
        row1 += 1
    }
    row1 = 0
    while row1 < 32 {
        let mutable row2: integer = 0
        while row2 < 32 {
            let mutable row3: integer = 0
            while row3 < 32 {
                let index: integer = row1 + row2 * 32 + row3 * 1024
                let r1e: integer = bad_even_rows[row1 * 32 + row2]
                let r2o: integer = bad_odd_rows[row2 * 32 + row3]
                if r1e == 0 && r2o == 1 && triple_is_okay(row1, row2, row3, true) {
                    bad_even_triple[index] = 0
                } else if r1e == 1 || r2o == 1 {
                    bad_even_triple[index] = 1
                } else {
                    bad_even_triple[index] = 0
                }
                let r1o: integer = bad_odd_rows[row1 * 32 + row2]
                let r2e: integer = bad_even_rows[row2 * 32 + row3]
                if r1o == 0 && r2e == 1 && triple_is_okay(row1, row2, row3, false) {
                    bad_odd_triple[index] = 0
                } else if r1o == 1 || r2e == 1 {
                    bad_odd_triple[index] = 1
                } else {
                    bad_odd_triple[index] = 0
                }
                row3 += 1
            }
            row2 += 1
        }
        row1 += 1
    }
}

function board_has_islands(board: integer, cell: integer, bad_even_triple: [integer], bad_odd_triple: [integer]) -> boolean {
    if cell >= 40 {
        false
    } else {
        let triple: integer = (board >> ((cell / 5) * 5)) & 0x7FFF
        if ((cell / 5) % 2) == 1 {
            bad_odd_triple[triple] != 0
        } else {
            bad_even_triple[triple] != 0
        }
    }
}

function record_solution(sol_nums: [integer], sol_masks: [integer], solutions: [integer], count: [integer]) -> unit {
    let base: integer = count[0] * 50
    let twin: integer = (count[0] + 1) * 50
    let mutable sol_no: integer = 0
    while sol_no < 10 {
        let mutable mask: integer = sol_masks[sol_no]
        let mutable index: integer = 0
        while index < 50 {
            if (mask & 1) == 1 {
                solutions[base + index] = sol_nums[sol_no]
                solutions[twin + (49 - index)] = sol_nums[sol_no]
            }
            mask = mask >> 1
            index += 1
        }
        sol_no += 1
    }
    count[0] = count[0] + 2
}

function solve(depth: integer, cell: integer, board: integer, avail: integer, sol_nums: [integer], sol_masks: [integer], solutions: [integer], count: [integer], max_solutions: integer, pieces: [integer], next_cells: [integer], counts: [integer], bad_even_triple: [integer], bad_odd_triple: [integer]) -> unit {
    if count[0] >= max_solutions {
        return
    }
    let mutable c: integer = cell
    while ((board >> c) & 1) == 1 {
        c += 1
    }
    let mutable piece: integer = 0
    while piece < 10 {
        let piece_bit: integer = 1 << piece
        if (avail & piece_bit) != 0 {
            let na: integer = avail ^ piece_bit
            let max_rots: integer = counts[piece * 50 + c]
            let mutable rotation: integer = 0
            while rotation < max_rots {
                let idx: integer = (piece * 50 + c) * 12 + rotation
                let mask: integer = pieces[idx]
                if (board & mask) == 0 {
                    sol_nums[depth] = piece
                    sol_masks[depth] = mask
                    if depth == 9 {
                        record_solution(sol_nums, sol_masks, solutions, count)
                        return
                    } else {
                        let nb: integer = board | mask
                        let nc: integer = next_cells[idx]
                        if !board_has_islands(nb, nc, bad_even_triple, bad_odd_triple) {
                            solve(depth + 1, nc, nb, na, sol_nums, sol_masks, solutions, count, max_solutions, pieces, next_cells, counts, bad_even_triple, bad_odd_triple)
                        }
                    }
                }
                rotation += 1
            }
        }
        piece += 1
    }
}

function solution_less(solutions: [integer], a: integer, b: integer) -> boolean {
    let abase: integer = a * 50
    let bbase: integer = b * 50
    let mutable i: integer = 0
    while i < 50 {
        let x: integer = solutions[abase + i]
        let y: integer = solutions[bbase + i]
        if x != y {
            return x < y
        }
        i += 1
    }
    false
}

function pretty(solutions: [integer], base: integer) -> unit {
    let mutable i: integer = 0
    while i < 50 {
        let mutable line1: string = ""
        let mutable j: integer = 0
        while j < 5 {
            line1 = line1 + format_int(solutions[base + i + j]) + " "
            j += 1
        }
        println(line1)
        let mutable line2: string = " "
        j = 5
        while j < 10 {
            line2 = line2 + format_int(solutions[base + i + j]) + " "
            j += 1
        }
        println(line2)
        i += 10
    }
    println("")
}

// Initial board: cells 50..63 are set as a sentinel so cell scans stop.
let max_solutions: integer = if arg_count() > 0 { parse_int(arg_at(1)) } else { 2100 }

let def: [integer] = [0, 0, 0, 2, 2, 0, 10, 0, 0, 0, 2, 4, 0, 0, 4, 2, 2, 0, 10, 3, 0, 0, 4, 0, 0, 2, 2, 10, 0, 2, 2, 6, 0, 2, 0, 0, 0, 0, 0, 4]
let pieces: [integer] = array_filled_int(6000, 0)
let next_cells: [integer] = array_filled_int(6000, 0)
let counts: [integer] = array_filled_int(500, 0)
calc_pieces(def, pieces, next_cells, counts)

let bad_even_rows: [integer] = array_filled_int(1024, 0)
let bad_odd_rows: [integer] = array_filled_int(1024, 0)
let bad_even_triple: [integer] = array_filled_int(32768, 0)
let bad_odd_triple: [integer] = array_filled_int(32768, 0)
calc_rows(bad_even_rows, bad_odd_rows, bad_even_triple, bad_odd_triple)

let sol_nums: [integer] = array_filled_int(10, 0)
let sol_masks: [integer] = array_filled_int(10, 0)
let solutions: [integer] = array_filled_int(105000, 0)
let count: [integer] = array_filled_int(1, 0)
let board: integer = 0 - (1 << 50)
solve(0, 0, board, 0x03FF, sol_nums, sol_masks, solutions, count, max_solutions, pieces, next_cells, counts, bad_even_triple, bad_odd_triple)

println(format_int(count[0]) + " solutions found")
println("")

let mutable min_i: integer = 0
let mutable max_i: integer = 0
let mutable k: integer = 1
while k < count[0] {
    if solution_less(solutions, k, min_i) {
        min_i = k
    }
    if solution_less(solutions, max_i, k) {
        max_i = k
    }
    k += 1
}
pretty(solutions, min_i * 50)
pretty(solutions, max_i * 50)
