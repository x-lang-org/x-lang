package reflectlite

import "reflect"

type GoType struct {
	t reflect.Type
}

func GoTypeOf(i any) *GoType {
	t := reflect.TypeOf(i)
	if t == nil {
		return nil
	}
	return &GoType{t: t}
}

func (g *GoType) Name() string    { return g.t.Name() }
func (g *GoType) PkgPath() string { return g.t.PkgPath() }
func (g *GoType) String() string  { return g.t.String() }
func (g *GoType) Kind() uint      { return uint(g.t.Kind()) }
func (g *GoType) Elem() *GoType {
	e := g.t.Elem()
	if e == nil {
		return nil
	}
	return &GoType{t: e}
}
func (g *GoType) Key() *GoType {
	k := g.t.Key()
	if k == nil {
		return nil
	}
	return &GoType{t: k}
}
func (g *GoType) Len() int           { return g.t.Len() }
func (g *GoType) NumField() int      { return g.t.NumField() }
func (g *GoType) NumMethod() int     { return g.t.NumMethod() }
func (g *GoType) NumIn() int         { return g.t.NumIn() }
func (g *GoType) NumOut() int        { return g.t.NumOut() }
func (g *GoType) In(i int) *GoType   { return &GoType{t: g.t.In(i)} }
func (g *GoType) Out(i int) *GoType  { return &GoType{t: g.t.Out(i)} }
func (g *GoType) Comparable() bool   { return g.t.Comparable() }
func (g *GoType) Implements(u *GoType) bool {
	if g == nil || u == nil {
		return false
	}
	return g.t.Implements(u.t)
}
func (g *GoType) AssignableTo(u *GoType) bool {
	if g == nil || u == nil {
		return false
	}
	return g.t.AssignableTo(u.t)
}

type GoValue struct {
	v reflect.Value
}

func GoValueOf(i any) GoValue {
	return GoValue{v: reflect.ValueOf(i)}
}

func (gv GoValue) IsValid() bool { return gv.v.IsValid() }
func (gv GoValue) IsNil() bool   { return gv.v.IsNil() }
func (gv GoValue) CanSet() bool  { return gv.v.CanSet() }
func (gv GoValue) Kind() uint    { return uint(gv.v.Kind()) }
func (gv GoValue) Len() int      { return gv.v.Len() }
func (gv GoValue) Elem() GoValue { return GoValue{v: gv.v.Elem()} }
func (gv GoValue) Set(x GoValue) { gv.v.Set(x.v) }
func (gv GoValue) Type() *GoType {
	t := gv.v.Type()
	if t == nil {
		return nil
	}
	return &GoType{t: t}
}

func GoSwapper(slice any) func(int, int) {
	return reflect.Swapper(slice)
}
