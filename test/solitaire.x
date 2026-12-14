// build
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test general operation by solving a peg solitaire game.
// A version of this is in the Go playground.
// Don't run it - produces too much output.
// This program solves the (English) peg solitaire board game.
// See also: http://en.wikipedia.org/wiki/Peg_solitaire

// X 0.0.1 — test/solitaire.x
module main

export const N = 11 + 1

// The board must be surrounded by 2 illegal fields in each direction
// so that move() doesn't need to check the board boundaries. Periods
// represent illegal fields, ● are pegs, and ○ are holes.
let board = "...........\n...........\n....●●●....\n....●●●....\n..●●●●●●●..\n..●●●○●●●..\n..●●●●●●●..\n....●●●....\n....●●●....\n...........\n...........\n" as [character]

// center is the position of the center hole if there is a single one;
// otherwise it is -1.
let mutable center: integer

function init() {
    let mutable n = 0
    for (pos, field) in board {
        if field == '○' {
            center = pos
            n += 1
        }
    }
    if n != 1 {
        center = -1
    }
}

let mutable moves: integer

// move tests if there is a peg at position pos that can jump over another peg
// in direction dir. If the move is valid, it is executed and move returns true.
// Otherwise, move returns false.
function move(pos: integer, dir: integer) -> boolean {
    moves += 1
    if board[pos] == '●' and board[pos + dir] == '●' and board[pos + 2 * dir] == '○' {
        board[pos] = '○'
        board[pos + dir] = '○'
        board[pos + 2 * dir] = '●'
        return true
    }
    return false
}

// unmove reverts a previously executed valid move.
function unmove(pos: integer, dir: integer) {
    board[pos] = '●'
    board[pos + dir] = '●'
    board[pos + 2 * dir] = '○'
}

// solve tries to find a sequence of moves such that there is only one peg left
// at the end; if center is >= 0, that last peg must be in the center position.
// If a solution is found, solve prints the board after each move in a backward
// fashion (i.e., the last board position is printed first, all the way back to
// the starting board position).
function solve() -> boolean {
    let mutable last: integer = 0
    let mutable n: integer = 0
    for (pos, field) in board {
        if field == '●' {
            for dir in ([integer; 4]) { -1, -N, +1, +N } {
                if move(pos, dir) {
                    if solve() {
                        unmove(pos, dir)
                        println(board as string)
                        return true
                    }
                    unmove(pos, dir)
                }
            }
            last = pos
            n += 1
        }
    }
    if n == 1 and (center < 0 or last == center) {
        println(board as string)
        return true
    }
    return false
}

function main() {
    if not solve() {
        println("no solution found")
    }
    println(moves, "moves tried")
}
