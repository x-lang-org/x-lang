// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// “Abstract” syntax representation.

// Translated from go1.27.5 src/cmd/compile/internal/ir/node.go
module ir

import fmt
import go.constant
import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.src

// A Node is the abstract interface to an IR node.
export interface Node {
    function format(s: fmt::State, verb: character)
    function pos() -> src::XPos
    function set_pos(x: src::XPos)
    private function copy() -> Node
    private function do_children(_: (Node) -> boolean) -> boolean
    private function do_children_with_hidden(_: (Node) -> boolean) -> boolean
    private function edit_children(_: (Node) -> Node)
    private function edit_children_with_hidden(_: (Node) -> Node)
    function op() -> Op
    function init() -> Nodes
    function type() -> &types::Type
    function set_type(t: &types::Type)
    function name() -> &Name
    function sym() -> &types::Sym
    function val() -> constant::Value
    function set_val(v: constant::Value)
    function esc() -> uint16
    function set_esc(x: uint16)
    function typecheck() -> uint8
    function set_typecheck(x: uint8)
    function non_nil() -> boolean
    function mark_non_nil()
}

//line returns n's position as a string. If n has been inlined,
// it uses the outermost position where n has been inlined.
export function line(n: Node) -> string {
    return base::fmt_pos(n.pos())
}

export function is_synthetic(n: Node) -> boolean {
    let name = n.sym().name
    return name[0] == '.' or name[0] == '~'
}

// is_auto_tmp indicates if n was created by the compiler as a temporary,
// based on the setting of the .AutoTemp flag in n's Name.
export function is_auto_tmp(n: Node) -> boolean {
    if n == nil or n.op() != ONAME {
        return false
    }
    return n.name().auto_temp()
}

// may_be_shared reports whether n may occur in multiple places in the AST.
// Extra care must be taken when mutating such a node.
export function may_be_shared(n: Node) -> boolean {
    when n.op() is {
        ONAME | OLITERAL | ONIL | OTYPE => {
            return true
        }
    }
    return false
}

export interface InitNode extends Node {
    function ptr_init() -> &Nodes
    function set_init(x: Nodes)
}

export function take_init(n: Node) -> Nodes {
    let init = n.init()
    if init.length() != 0 {
        (assert_as<InitNode>(n)).set_init(nil)
    }
    return init
}

export type Op = uint8

export const OXXX: Op = 0

// names
export const ONAME: Op = 1

// Unnamed arg or return value: f(int, string) (int, error) { etc }
// Also used for a qualified package identifier that hasn't been resolved yet.
export const ONONAME: Op = 2

export const OTYPE: Op = 3

export const OLITERAL: Op = 4

export const ONIL: Op = 5

// expressions
export const OADD: Op = 6

export const OSUB: Op = 7

export const OOR: Op = 8

export const OXOR: Op = 9

export const OADDSTR: Op = 10

export const OADDR: Op = 11

export const OANDAND: Op = 12

export const OAPPEND: Op = 13

export const OBYTES2_STR: Op = 14

export const OBYTES2_STRTMP: Op = 15

export const ORUNES2_STR: Op = 16

export const OSTR2_BYTES: Op = 17

export const OSTR2_BYTESTMP: Op = 18

export const OSTR2_RUNES: Op = 19

export const OSLICE2_ARR: Op = 20

export const OSLICE2_ARRPTR: Op = 21

// X = Y or (if Def=true) X := Y
// If Def, then Init includes a DCL node for X.
export const OAS: Op = 22

// Lhs = Rhs (x, y, z = a, b, c) or (if Def=true) Lhs := Rhs
// If Def, then Init includes DCL nodes for Lhs
export const OAS2: Op = 23

export const OAS2_DOTTYPE: Op = 24

export const OAS2_FUNC: Op = 25

export const OAS2_MAPR: Op = 26

export const OAS2_RECV: Op = 27

export const OASOP: Op = 28

export const OCALL: Op = 29

// OCALLFUNC, OCALLMETH, and OCALLINTER have the same structure.
// Prior to walk, they are: X(Args), where Args is all regular arguments.
// After walk, if any argument whose evaluation might requires temporary variable,
// that temporary variable will be pushed to Init, Args will contain an updated
// set of arguments.
export const OCALLFUNC: Op = 30

export const OCALLMETH: Op = 31

export const OCALLINTER: Op = 32

export const OCAP: Op = 33

export const OCLEAR: Op = 34

export const OCLOSE: Op = 35

export const OCLOSURE: Op = 36

export const OCOMPLIT: Op = 37

export const OMAPLIT: Op = 38

export const OSTRUCTLIT: Op = 39

export const OARRAYLIT: Op = 40

export const OSLICELIT: Op = 41

export const OPTRLIT: Op = 42

export const OCONV: Op = 43

export const OCONVIFACE: Op = 44

export const OCONVNOP: Op = 45

export const OCOPY: Op = 46

export const ODCL: Op = 47

// Used during parsing but don't last.
export const ODCLFUNC: Op = 48

export const ODELETE: Op = 49

export const ODOT: Op = 50

export const ODOTPTR: Op = 51

export const ODOTMETH: Op = 52

export const ODOTINTER: Op = 53

export const OXDOT: Op = 54

export const ODOTTYPE: Op = 55

export const ODOTTYPE2: Op = 56

export const OEQ: Op = 57

export const ONE: Op = 58

export const OLT: Op = 59

export const OLE: Op = 60

export const OGE: Op = 61

export const OGT: Op = 62

export const ODEREF: Op = 63

export const OINDEX: Op = 64

export const OINDEXMAP: Op = 65

export const OKEY: Op = 66

export const OSTRUCTKEY: Op = 67

export const OLEN: Op = 68

export const OMAKE: Op = 69

export const OMAKECHAN: Op = 70

export const OMAKEMAP: Op = 71

export const OMAKESLICE: Op = 72

export const OMAKESLICECOPY: Op = 73

// OMAKESLICECOPY is created by the order pass and corresponds to:
// s = make(Type, Len); copy(s, Cap)
// Bounded can be set on the node when Len == Cap.length() is known at compile time.
// This node is created so the walk pass can optimize this pattern which would
// otherwise be hard to detect after the order pass.
export const OMUL: Op = 74

export const ODIV: Op = 75

export const OMOD: Op = 76

export const OLSH: Op = 77

export const ORSH: Op = 78

export const OAND: Op = 79

export const OANDNOT: Op = 80

export const ONEW: Op = 81

export const ONOT: Op = 82

export const OBITNOT: Op = 83

export const OPLUS: Op = 84

export const ONEG: Op = 85

export const OOROR: Op = 86

export const OPANIC: Op = 87

export const OPRINT: Op = 88

export const OPRINTLN: Op = 89

export const OPAREN: Op = 90

export const OSEND: Op = 91

export const OSLICE: Op = 92

export const OSLICEARR: Op = 93

export const OSLICESTR: Op = 94

export const OSLICE3: Op = 95

export const OSLICE3_ARR: Op = 96

export const OSLICEHEADER: Op = 97

export const OSTRINGHEADER: Op = 98

export const ORECOVER: Op = 99

export const ORECV: Op = 100

export const ORUNESTR: Op = 101

export const OSELRECV2: Op = 102

export const OMIN: Op = 103

export const OMAX: Op = 104

export const OREAL: Op = 105

export const OIMAG: Op = 106

export const OCOMPLEX: Op = 107

export const OUNSAFEADD: Op = 108

export const OUNSAFESLICE: Op = 109

export const OUNSAFESLICEDATA: Op = 110

export const OUNSAFESTRING: Op = 111

export const OUNSAFESTRINGDATA: Op = 112

export const OMETHEXPR: Op = 113

export const OMETHVALUE: Op = 114

// statements
export const OBLOCK: Op = 115

export const OBREAK: Op = 116

// OCASE:  case List: Body (List==nil means default)
// For OTYPESW, List is a OTYPE node for the specified type (or OLITERAL
// for nil) or an ODYNAMICTYPE indicating a runtime type for generics.
// If a type-switch variable is specified, Var is an
// ONAME for the version of the type-switch variable with the specified
// type.
export const OCASE: Op = 117

export const OCONTINUE: Op = 118

export const ODEFER: Op = 119

export const OFALL: Op = 120

export const OFOR: Op = 121

export const OGOTO: Op = 122

export const OIF: Op = 123

export const OLABEL: Op = 124

export const OGO: Op = 125

export const ORANGE: Op = 126

export const ORETURN: Op = 127

export const OSELECT: Op = 128

export const OSWITCH: Op = 129

// OTYPESW:  X := Y.(type) (appears as .Tag of OSWITCH)
// X is nil if there is no type-switch variable
export const OTYPESW: Op = 130

// misc
// intermediate representation of an inlined call.  Uses Init (assignments
// for the captured variables, parameters, retvars, & INLMARK op),
// Body (body of the inlined function), and ReturnVars (list of
// return values)
export const OINLCALL: Op = 131

export const OMAKEFACE: Op = 132

export const OITAB: Op = 133

export const OIDATA: Op = 134

export const OSPTR: Op = 135

export const OCFUNC: Op = 136

export const OCHECKNIL: Op = 137

export const ORESULT: Op = 138

export const OINLMARK: Op = 139

export const OLINKSYMOFFSET: Op = 140

export const OJUMPTABLE: Op = 141

export const OINTERFACESWITCH: Op = 142

export const OMOVE2_HEAP: Op = 143

// opcodes for generics
export const ODYNAMICDOTTYPE: Op = 144

export const ODYNAMICDOTTYPE2: Op = 145

export const ODYNAMICTYPE: Op = 146

// arch-specific opcodes
export const OTAILCALL: Op = 147

export const OGETG: Op = 148

export const OGETCALLERSP: Op = 149

export const OEND: Op = 150

// Op.is_cmp reports whether op is a comparison operation (==, !=, <, <=,
// >, or >=).
export function (op: Op).is_cmp() -> boolean {
    when op is {
        OEQ | ONE | OLT | OLE | OGT | OGE => {
            return true
        }
    }
    return false
}

// Nodes is a slice of Node.
export type Nodes = [Node]

// to_nodes returns s as a slice of Nodes.
export function to_nodes<T: Node>(s: [T]) -> Nodes {
    let mutable res = Nodes::with_length(s.length())
    for (i, n) in s {
        res[i] = n
    }
    return res
}

// Nodes.append appends entries to Nodes.
export function (mutable n: &Nodes).append(a: [Node]...) {
    if a.length() == 0 {
        return
    }
    *n = (*n).extend(a)
}

// Nodes.prepend prepends entries to Nodes.
// If a slice is passed in, this will take ownership of it.
export function (mutable n: &Nodes).prepend(a: [Node]...) {
    if a.length() == 0 {
        return
    }
    *n = a.extend(*n)
}

// Nodes.take clears n, returning its former contents.
export function (mutable n: &Nodes).take() -> [Node] {
    let ret = *n
    *n = nil
    return ret
}

// Nodes.copy returns a copy of the content of the slice.
export function (n: Nodes).copy() -> Nodes {
    if n == nil {
        return nil
    }
    let c = Nodes::with_length(n.length())
    c.copy_from(n)
    return c
}

// NameQueue is a FIFO queue of *Name. The zero value of NameQueue is
// a ready-to-use empty queue.
export struct NameQueue {
    ring: [&Name],
    head: integer,
    tail: integer,
}

// NameQueue.empty reports whether q contains no Names.
export function (q: &NameQueue).empty() -> boolean {
    return q.head == q.tail
}

// NameQueue.push_right appends n to the right of the queue.
export function (mutable q: &NameQueue).push_right(n: &Name) {
    if q.ring.length() == 0 {
        q.ring = ([&Name])::with_length(16)
    } else if q.head + q.ring.length() == q.tail {
        let nring = ([&Name])::with_length(q.ring.length() * 2)
        let mutable part = q.ring[q.head % q.ring.length()..]
        if q.tail - q.head <= part.length() {
            part = part[..<q.tail - q.head]
            nring.copy_from(part)
        } else {
            let pos = nring.copy_from(part)
            nring[pos..].copy_from(q.ring[..<q.tail % q.ring.length()])
        }
        (q.ring, q.head, q.tail) = (nring, 0, q.tail - q.head)
    }
    q.ring[q.tail % q.ring.length()] = n
    q.tail += 1
}

// NameQueue.pop_left pops a Name from the left of the queue. It panics if q is
// empty.
export function (mutable q: &NameQueue).pop_left() -> &Name {
    if q.empty() {
        panic("dequeue empty")
    }
    let n = q.ring[q.head % q.ring.length()]
    q.head += 1
    return n
}

// NameSet is a set of Names.
export type NameSet = {&Name: struct {}}

// NameSet.has reports whether s contains n.
export function (s: NameSet).has(n: &Name) -> boolean {
    let (_, is_present) = s[n]
    return is_present
}

// NameSet.add adds n to s.
export function (mutable s: &NameSet).add(n: &Name) {
    if *s == nil {
        *s = ({&Name: struct {}})::new()
    }
    (*s)[n] = struct {}
}

export type PragmaFlag = uint16

// Func pragmas.
export const NOINTERFACE: PragmaFlag = 1

export const NOESCAPE: PragmaFlag = 2

export const NORACE: PragmaFlag = 4

export const NOSPLIT: PragmaFlag = 8

export const NOINLINE: PragmaFlag = 16

export const NO_CHECK_PTR: PragmaFlag = 32

export const CGO_UNSAFE_ARGS: PragmaFlag = 64

export const UINTPTR_KEEP_ALIVE: PragmaFlag = 128

export const UINTPTR_ESCAPES: PragmaFlag = 256

// Runtime-only func pragmas.
// See ../../../../runtime/HACKING.md for detailed descriptions.
export const SYSTEMSTACK: PragmaFlag = 512

export const NOWRITEBARRIER: PragmaFlag = 1024

export const NOWRITEBARRIERREC: PragmaFlag = 2048

export const YESWRITEBARRIERREC: PragmaFlag = 4096

// Go command pragmas
export const GO_BUILD_PRAGMA: PragmaFlag = 8192

export const REGISTER_PARAMS: PragmaFlag = 16384

export let mutable blank_node: &Name

export function is_const(n: Node, ct: constant::Kind) -> boolean {
    return const_type(n) == ct
}

// is_nil reports whether n represents the universal untyped zero value "nil".
export function is_nil(n: Node) -> boolean {
    return n != nil and n.op() == ONIL
}

export function is_blank(n: Node) -> boolean {
    if n == nil {
        return false
    }
    return n.sym().is_blank()
}

// is_method reports whether n is a method.
// n must be a function or a method.
export function is_method(n: Node) -> boolean {
    return n.type().recv() != nil
}

// has_unique_pos reports whether n has a unique position that can be
// used for reporting error messages.
// It's primarily used to distinguish references to named objects,
// whose Pos will point back to their declaration position rather than
// their usage position.
export function has_unique_pos(n: Node) -> boolean {
    when n.op() is {
        ONAME => {
            return false
        }
        OLITERAL | ONIL | OTYPE => {
            if n.sym() != nil {
                return false
            }
        }
    }
    if not n.pos().is_known() {
        if base::flag.k != 0 {
            base::warn("setlineno: unknown position (line 0)")
        }
        return false
    }
    return true
}

export function set_pos(n: Node) -> src::XPos {
    let lno = base::pos
    if n != nil and has_unique_pos(n) {
        base::pos = n.pos()
    }
    return lno
}

// The result of InitExpr MUST be assigned back to n, e.g.
// n.X = InitExpr(init, n.X)
export function init_expr(init: [Node], expr: Node) -> Node {
    if init.length() == 0 {
        return expr
    }
    let (mutable n, ok) = try_as<InitNode>(expr)
    if not ok or may_be_shared(n) {
        n = new_conv_expr(base::pos, OCONVNOP, nil, expr)
        n.set_type(expr.type())
        n.set_typecheck(1)
    }
    n.ptr_init().prepend(init...)
    return n
}

// what's the outer value that a write to n affects?
// outer value means containing struct or array.
export function outer_value(mutable n: Node) -> Node {
    loop {
        {
            let nn = n
            when nn.op() is {
                OXDOT => {
                    base::fatalf_at(n.pos(), "OXDOT in OuterValue: %v", n)
                }
                ODOT => {
                    let nn = assert_as<&SelectorExpr>(nn)
                    n = nn.x
                    continue
                }
                OPAREN => {
                    let nn = assert_as<&ParenExpr>(nn)
                    n = nn.x
                    continue
                }
                OCONVNOP => {
                    let nn = assert_as<&ConvExpr>(nn)
                    n = nn.x
                    continue
                }
                OINDEX => {
                    let nn = assert_as<&IndexExpr>(nn)
                    if nn.x.type() == nil {
                        base::fatalf("OuterValue needs type for %v", nn.x)
                    }
                    if nn.x.type().is_array() {
                        n = nn.x
                        continue
                    }
                }
            }
        }
        return n
    }
}

export const ESC_UNKNOWN = 0

export const ESC_NONE = 1

export const ESC_HEAP = 2

export const ESC_NEVER = 3
