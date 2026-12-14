package main

import (
	"go/ast"
	"go/token"
	"go/types"
)

// collectMutatedObjects inspects a Go function body (or file) and returns every
// types.Object that is reassigned, modified via field/index/incdec, passed to `&`,
// or passed to a pointer-receiver method on an addressable value.
func collectMutatedObjects(node ast.Node, info *types.Info) map[types.Object]bool {
	mutated := make(map[types.Object]bool)
	if node == nil || info == nil {
		return mutated
	}

	ast.Inspect(node, func(n ast.Node) bool {
		switch s := n.(type) {
		case *ast.AssignStmt:
			if s.Tok == token.DEFINE {
				// In Go, `v, err := f()` can reassign an existing `err` (recorded in info.Uses).
				for _, l := range s.Lhs {
					if id, ok := l.(*ast.Ident); ok && id.Name != "_" {
						if obj := info.Uses[id]; obj != nil {
							mutated[obj] = true
						}
					}
				}
			} else {
				for _, l := range s.Lhs {
					markRootMutated(l, info, mutated)
				}
			}
		case *ast.IncDecStmt:
			markRootMutated(s.X, info, mutated)
		case *ast.UnaryExpr:
			if s.Op == token.AND {
				markRootMutated(s.X, info, mutated)
			}
		case *ast.CallExpr:
			// Check if calling a pointer-receiver method on a non-pointer addressable variable
			if sel, ok := s.Fun.(*ast.SelectorExpr); ok {
				if selection, hasSel := info.Selections[sel]; hasSel && selection.Kind() == types.MethodVal {
					if fn, isFn := selection.Obj().(*types.Func); isFn {
						sig := fn.Type().(*types.Signature)
						if sig.Recv() != nil {
							if _, isPtrRecv := sig.Recv().Type().(*types.Pointer); isPtrRecv {
								markRootMutated(sel.X, info, mutated)
							}
						}
					}
				}
			}
		}
		return true
	})

	return mutated
}

func markRootMutated(expr ast.Expr, info *types.Info, mutated map[types.Object]bool) {
	for expr != nil {
		switch e := expr.(type) {
		case *ast.ParenExpr:
			expr = e.X
		case *ast.Ident:
			if e.Name != "_" {
				if obj := info.Uses[e]; obj != nil {
					mutated[obj] = true
				} else if obj := info.Defs[e]; obj != nil {
					mutated[obj] = true
				}
			}
			return
		case *ast.SelectorExpr:
			expr = e.X
		case *ast.IndexExpr:
			expr = e.X
		case *ast.SliceExpr:
			expr = e.X
		case *ast.StarExpr:
			// Mutating through pointer deref `*p = v` mutates pointee; if `p` is receiver `self`,
			// marking root ensures `mutable self` is emitted.
			expr = e.X
		default:
			return
		}
	}
}

// RunPasses applies all X IR normalization passes in-place on a lowered Module.
func RunPasses(mod *Module) {
	if mod == nil {
		return
	}
	for i, d := range mod.Decls {
		mod.Decls[i] = passDecl(d)
	}
}

func passDecl(d Decl) Decl {
	switch dt := d.(type) {
	case *PlatformBlock:
		for i, sub := range dt.Decls {
			dt.Decls[i] = passDecl(sub)
		}
	case *FunctionDecl:
		if dt.Body != nil {
			dt.Body = passBlock(dt.Body)
		}
	case *ConstDecl:
		dt.Value = passExpr(dt.Value, false)
	case *VarDecl:
		if dt.Value != nil {
			dt.Value = passExpr(dt.Value, false)
		}
	}
	return d
}

func passBlock(b *BlockStmt) *BlockStmt {
	if b == nil {
		return nil
	}
	out := make([]Stmt, 0, len(b.Stmts))
	for _, st := range b.Stmts {
		ps := passStmt(st)
		if ps != nil {
			out = append(out, ps)
		}
	}
	b.Stmts = out
	return b
}

func passStmt(st Stmt) Stmt {
	switch s := st.(type) {
	case *BlockStmt:
		return passBlock(s)
	case *LetStmt:
		if s.Value != nil {
			s.Value = passExpr(s.Value, false)
		}
	case *AssignStmt:
		for i := range s.Left {
			s.Left[i] = passExpr(s.Left[i], false)
		}
		for i := range s.Right {
			s.Right[i] = passExpr(s.Right[i], false)
		}
	case *IncDecStmt:
		s.Target = passExpr(s.Target, false)
	case *ExprStmt:
		s.Expr = passExpr(s.Expr, false)
	case *ReturnStmt:
		for i := range s.Values {
			s.Values[i] = passExpr(s.Values[i], false)
		}
	case *IfStmt:
		s.Cond = passExpr(s.Cond, false)
		s.Then = passBlock(s.Then)
		if s.Else != nil {
			s.Else = passStmt(s.Else)
			if eb, ok := s.Else.(*BlockStmt); ok && len(eb.Stmts) == 0 {
				s.Else = nil
			}
		}
	case *WhenStmt:
		if s.Value != nil {
			s.Value = passExpr(s.Value, false)
		}
		for i := range s.Cases {
			for j := range s.Cases[i].Patterns {
				s.Cases[i].Patterns[j] = passExpr(s.Cases[i].Patterns[j], false)
			}
			s.Cases[i].Body = passBlock(s.Cases[i].Body)
		}
	case *WhileStmt:
		s.Cond = passExpr(s.Cond, false)
		s.Body = passBlock(s.Body)
		if lit, ok := s.Cond.(*LitExpr); ok && lit.Raw == "true" {
			return &LoopStmt{Body: s.Body}
		}
	case *LoopStmt:
		s.Body = passBlock(s.Body)
	case *ForInStmt:
		s.Iter = passExpr(s.Iter, false)
		s.Body = passBlock(s.Body)
	case *ForClassicStmt:
		if s.Init != nil {
			s.Init = passStmt(s.Init)
		}
		if s.Cond != nil {
			s.Cond = passExpr(s.Cond, false)
		}
		if s.Post != nil {
			s.Post = passStmt(s.Post)
		}
		s.Body = passBlock(s.Body)
		if s.Post != nil && s.Body != nil {
			s.Body = injectPostBeforeContinue(s.Body, s.Post)
		}
	case *DeferStmt:
		s.Call = passExpr(s.Call, false)
	case *GoSpawnStmt:
		s.Call = passExpr(s.Call, false)
	case *ChanSendStmt:
		s.Chan = passExpr(s.Chan, false)
		s.Val = passExpr(s.Val, false)
	case *SelectStmt:
		for i := range s.Cases {
			if s.Cases[i].Comm != nil {
				s.Cases[i].Comm = passStmt(s.Cases[i].Comm)
			}
			s.Cases[i].Body = passBlock(s.Cases[i].Body)
		}
	case *LocalTypeStmt:
		s.Decl = passDecl(s.Decl)
	}
	return st
}

// passExpr enforces unambiguous operator precedence (Pass 4) so Go bitwise/shift/arithmetic
// expressions NEVER silently change meaning under X's C-like parser precedence.
func passExpr(e Expr, inUnsafe bool) Expr {
	if e == nil {
		return nil
	}
	switch x := e.(type) {
	case *ParenExpr:
		return passExpr(x.Inner, inUnsafe)
	case *UnaryExpr:
		x.Operand = passExpr(x.Operand, inUnsafe)
		switch u := x.Operand.(type) {
		case *BinaryExpr, *CastExpr:
			x.Operand = &ParenExpr{Inner: x.Operand}
		case *UnaryExpr:
			if !(x.Op == "*" && u.Op == "*") {
				x.Operand = &ParenExpr{Inner: x.Operand}
			}
		}
		return x
	case *BinaryExpr:
		x.Left = passExpr(x.Left, inUnsafe)
		x.Right = passExpr(x.Right, inUnsafe)
		if lb, ok := x.Left.(*BinaryExpr); ok && needsParenChild(x.Op, lb.Op, true) {
			x.Left = &ParenExpr{Inner: lb}
		} else if _, isCast := x.Left.(*CastExpr); isCast && (isArithOp(x.Op) || isBitwiseOp(x.Op)) {
			x.Left = &ParenExpr{Inner: x.Left}
		}
		if rb, ok := x.Right.(*BinaryExpr); ok && needsParenChild(x.Op, rb.Op, false) {
			x.Right = &ParenExpr{Inner: rb}
		} else if _, isCast := x.Right.(*CastExpr); isCast && (isArithOp(x.Op) || isBitwiseOp(x.Op)) {
			x.Right = &ParenExpr{Inner: x.Right}
		}
		return x
	case *CallExpr:
		x.Func = passExpr(x.Func, inUnsafe)
		switch x.Func.(type) {
		case *BinaryExpr, *UnaryExpr, *AssertAsExpr, *TryAsExpr, *CastExpr:
			x.Func = &ParenExpr{Inner: x.Func}
		}
		for i := range x.Args {
			x.Args[i] = passExpr(x.Args[i], inUnsafe)
		}
		return x
	case *MemberExpr:
		x.Base = passExpr(x.Base, inUnsafe)
		switch x.Base.(type) {
		case *BinaryExpr, *UnaryExpr, *AssertAsExpr, *TryAsExpr, *CastExpr:
			x.Base = &ParenExpr{Inner: x.Base}
		}
		return x
	case *TypeMethodCallExpr:
		for i := range x.Args {
			x.Args[i] = passExpr(x.Args[i], inUnsafe)
		}
		return x
	case *IndexExpr:
		x.Base = passExpr(x.Base, inUnsafe)
		switch x.Base.(type) {
		case *BinaryExpr, *UnaryExpr, *CastExpr:
			x.Base = &ParenExpr{Inner: x.Base}
		}
		x.Index = passExpr(x.Index, inUnsafe)
		return x
	case *SliceExpr:
		x.Base = passExpr(x.Base, inUnsafe)
		switch x.Base.(type) {
		case *BinaryExpr, *UnaryExpr, *CastExpr:
			x.Base = &ParenExpr{Inner: x.Base}
		}
		if x.Low != nil {
			x.Low = passExpr(x.Low, inUnsafe)
		}
		if x.High != nil {
			x.High = passExpr(x.High, inUnsafe)
		}
		if x.Max != nil {
			x.Max = passExpr(x.Max, inUnsafe)
		}
		return x
	case *RangeExpr:
		x.Start = passExpr(x.Start, inUnsafe)
		x.End = passExpr(x.End, inUnsafe)
		return x
	case *RecordLitExpr:
		for i := range x.Fields {
			x.Fields[i].Value = passExpr(x.Fields[i].Value, inUnsafe)
		}
		for i := range x.Elems {
			x.Elems[i] = passExpr(x.Elems[i], inUnsafe)
		}
		return x
	case *ArrayLitExpr:
		for i := range x.Elems {
			x.Elems[i] = passExpr(x.Elems[i], inUnsafe)
		}
		return x
	case *MapLitExpr:
		for i := range x.Entries {
			x.Entries[i].Key = passExpr(x.Entries[i].Key, inUnsafe)
			x.Entries[i].Value = passExpr(x.Entries[i].Value, inUnsafe)
		}
		return x
	case *TupleExpr:
		for i := range x.Elems {
			x.Elems[i] = passExpr(x.Elems[i], inUnsafe)
		}
		return x
	case *LambdaExpr:
		x.Body = passBlock(x.Body)
		return x
	case *CastExpr:
		x.Expr = passExpr(x.Expr, inUnsafe)
		switch x.Expr.(type) {
		case *BinaryExpr, *UnaryExpr:
			x.Expr = &ParenExpr{Inner: x.Expr}
		}
		return x
	case *TryAsExpr:
		x.Expr = passExpr(x.Expr, inUnsafe)
		return x
	case *AssertAsExpr:
		x.Expr = passExpr(x.Expr, inUnsafe)
		return x
	case *UnsafeExpr:
		inner := passExpr(x.Expr, true)
		if inUnsafe {
			return inner
		}
		x.Expr = inner
		return x
	case *GenericInstExpr:
		x.Base = passExpr(x.Base, inUnsafe)
		return x
	}
	return e
}

func isBitwiseOp(op string) bool {
	return op == "<<" || op == ">>" || op == "&" || op == "|" || op == "^"
}

func isArithOp(op string) bool {
	return op == "+" || op == "-" || op == "*" || op == "/" || op == "%"
}

func opPrec(op string) int {
	switch op {
	case "or":
		return 1
	case "and":
		return 2
	case "==", "!=", "<", "<=", ">", ">=":
		return 3
	case "|":
		return 4
	case "^":
		return 5
	case "&":
		return 6
	case "<<", ">>":
		return 7
	case "+", "-":
		return 8
	case "*", "/", "%":
		return 9
	default:
		return 10
	}
}

func needsParenChild(parentOp, childOp string, isLeft bool) bool {
	// 1. Always parenthesize whenever bitwise/shift mixes with arithmetic in EITHER order!
	//    In Go, `<<` and `&` bind tighter than `+`/`-`, whereas in X `+`/`-` binds tighter than `<<` and `&`.
	//    Explicit parens make both Go and X agree 100% and make human reading effortless.
	if (isBitwiseOp(parentOp) && isArithOp(childOp)) || (isArithOp(parentOp) && isBitwiseOp(childOp)) {
		return true
	}
	// 2. Always parenthesize when different bitwise operators mix (`a & b | c`, `a ^ b & c`, `a << b | c`).
	if isBitwiseOp(parentOp) && isBitwiseOp(childOp) && parentOp != childOp {
		return true
	}
	// 3. Always parenthesize `and` inside `or` (and vice versa), or nested comparisons inside `==`/`!=`.
	if (parentOp == "or" && childOp == "and") || (parentOp == "and" && childOp == "or") {
		return true
	}
	if (parentOp == "==" || parentOp == "!=") && opPrec(childOp) == 3 {
		return true
	}
	// 4. Standard precedence + non-associativity on RHS.
	pp := opPrec(parentOp)
	cp := opPrec(childOp)
	if cp < pp {
		return true
	}
	if cp == pp && !isLeft {
		if parentOp == "-" || parentOp == "/" || parentOp == "%" || parentOp == "<<" || parentOp == ">>" || parentOp == "&" || parentOp == "|" || parentOp == "^" {
			return true
		}
	}
	return false
}

func injectPostBeforeContinue(b *BlockStmt, post Stmt) *BlockStmt {
	if b == nil || post == nil {
		return b
	}
	var out []Stmt
	for _, st := range b.Stmts {
		switch s := st.(type) {
		case *ContinueStmt:
			if s.Label == "" {
				if bs, ok := post.(*BlockStmt); ok {
					out = append(out, bs.Stmts...)
				} else {
					out = append(out, post)
				}
			}
			out = append(out, s)
		case *BlockStmt:
			out = append(out, injectPostBeforeContinue(s, post))
		case *IfStmt:
			if s.Then != nil {
				s.Then = injectPostBeforeContinue(s.Then, post)
			}
			if s.Else != nil {
				switch eb := s.Else.(type) {
				case *BlockStmt:
					s.Else = injectPostBeforeContinue(eb, post)
				case *IfStmt:
					wrap := injectPostBeforeContinue(&BlockStmt{Stmts: []Stmt{eb}}, post)
					s.Else = wrap.Stmts[0]
				}
			}
			out = append(out, s)
		case *WhenStmt:
			for i := range s.Cases {
				if s.Cases[i].Body != nil {
					s.Cases[i].Body = injectPostBeforeContinue(s.Cases[i].Body, post)
				}
			}
			out = append(out, s)
		default:
			out = append(out, st)
		}
	}
	b.Stmts = out
	return b
}
