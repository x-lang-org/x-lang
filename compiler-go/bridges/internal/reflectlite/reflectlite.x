module std.internal.reflectlite

import std.internal.abi

export alias Kind = abi::Kind

export const PTR = abi::POINTER
export const INTERFACE = abi::INTERFACE
export const SLICE = abi::SLICE
export const STRING = abi::STRING
export const STRUCT = abi::STRUCT

export interface Type {
    function name() -> string
    function pkg_path() -> string
    function string() -> string
    function kind() -> Kind
    function elem() -> Type
    function key() -> Type
    function len() -> integer
    function num_field() -> integer
    function num_method() -> integer
    function num_in() -> integer
    function num_out() -> integer
    function in(i: integer) -> Type
    function out(i: integer) -> Type
    function implements(u: Type) -> boolean
    function assignable_to(u: Type) -> boolean
    function comparable() -> boolean
    function raw() -> &GoType
}

export struct Rtype {
    g: &GoType,
}

export function type_of(i: any) -> Type {
    let gt = GoTypeOf(i)
    if gt == nil {
        return nil
    }
    return Rtype { g: gt }
}

export function (t: Rtype).raw() -> &GoType { return t.g }
export function (t: Rtype).name() -> string { return t.g.Name() }
export function (t: Rtype).pkg_path() -> string { return t.g.PkgPath() }
export function (t: Rtype).string() -> string { return t.g.String() }
export function (t: Rtype).kind() -> Kind { return t.g.Kind() as Kind }
export function (t: Rtype).elem() -> Type {
    let e = t.g.Elem()
    if e == nil {
        return nil
    }
    return Rtype { g: e }
}
export function (t: Rtype).key() -> Type {
    let k = t.g.Key()
    if k == nil {
        return nil
    }
    return Rtype { g: k }
}
export function (t: Rtype).len() -> integer { return t.g.Len() }
export function (t: Rtype).num_field() -> integer { return t.g.NumField() }
export function (t: Rtype).num_method() -> integer { return t.g.NumMethod() }
export function (t: Rtype).num_in() -> integer { return t.g.NumIn() }
export function (t: Rtype).num_out() -> integer { return t.g.NumOut() }
export function (t: Rtype).in(i: integer) -> Type { return Rtype { g: t.g.In(i) } }
export function (t: Rtype).out(i: integer) -> Type { return Rtype { g: t.g.Out(i) } }
export function (t: Rtype).comparable() -> boolean { return t.g.Comparable() }
export function (t: Rtype).implements(u: Type) -> boolean {
    if u == nil {
        return false
    }
    return t.g.Implements(u.raw())
}
export function (t: Rtype).assignable_to(u: Type) -> boolean {
    if u == nil {
        return false
    }
    return t.g.AssignableTo(u.raw())
}

export struct Value {
    gv: GoValue,
}

export struct ValueError {
    export method: string,
    export kind: Kind,
}

export function (e: &ValueError).error() -> string {
    return "reflect: call of " + e.method + " on zero Value"
}

export function value_of(i: any) -> Value {
    return Value { gv: GoValueOf(i) }
}

export function (v: Value).is_valid() -> boolean { return v.gv.IsValid() }
export function (v: Value).is_nil() -> boolean { return v.gv.IsNil() }
export function (v: Value).can_set() -> boolean { return v.gv.CanSet() }
export function (v: Value).kind() -> Kind { return v.gv.Kind() as Kind }
export function (v: Value).len() -> integer { return v.gv.Len() }
export function (v: Value).elem() -> Value { return Value { gv: v.gv.Elem() } }
export function (v: Value).set(mutable x: Value) { v.gv.Set(x.gv) }
export function (v: Value).type() -> Type {
    let gt = v.gv.Type()
    if gt == nil {
        return nil
    }
    return Rtype { g: gt }
}

export function swapper(slice: any) -> (integer, integer) -> unit {
    return GoSwapper(slice)
}
