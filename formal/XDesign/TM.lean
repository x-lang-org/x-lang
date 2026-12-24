/-
  XDesign.TM
  ----------
  A minimal Turing-machine model using a two-part tape encoding.

  Configuration:
    - `state : Nat`
    - `left`  : tape cells to the left of the head, base-`k` digits,
                least significant digit = cell immediately left of the head.
    - `right` : tape cells from the head rightwards, base-`k` digits,
                least significant digit = current head cell.

  The transition table is a finite list; the first matching transition
  (fromState, fromSym) is taken.  If no transition matches, the machine halts.
-/
namespace XDesign

inductive Dir where
  | left
  | right
  deriving Repr, DecidableEq, BEq

structure Transition where
  fromState : Nat
  fromSym : Nat
  toState : Nat
  writeSym : Nat
  move : Dir
  deriving Repr, DecidableEq, BEq

structure TM where
  k : Nat
  numStates : Nat
  startState : Nat
  transitions : List Transition
  deriving Repr

/-- First matching transition in table order; `none` means halt. -/
def findTrans : List Transition → Nat → Nat → Option Transition
  | [], _, _ => none
  | t :: rest, st, sym =>
      if st = t.fromState ∧ sym = t.fromSym then some t else findTrans rest st sym

structure Config where
  state : Nat
  left : Nat
  right : Nat
  deriving Repr, DecidableEq, BEq

/-- One Turing-machine step, including the halting check. -/
def TM.step (tm : TM) (c : Config) : Option Config :=
  match findTrans tm.transitions c.state (c.right % tm.k) with
  | none => none
  | some tr =>
      let rightW := (c.right / tm.k) * tm.k + tr.writeSym
      match tr.move with
      | .right =>
          some { state := tr.toState
                 left := c.left * tm.k + tr.writeSym
                 right := rightW / tm.k }
      | .left =>
          some { state := tr.toState
                 left := c.left / tm.k
                 right := (c.left % tm.k) + tm.k * rightW }

/-- Halting big-step relation for a Turing machine. -/
inductive TMHalts (tm : TM) : Config → Config → Prop
  | stop {c} : tm.step c = none → TMHalts tm c c
  | step {c c' cf} : tm.step c = some c' → TMHalts tm c' cf → TMHalts tm c cf

end XDesign
