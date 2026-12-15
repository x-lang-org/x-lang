// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package objectpath defines a naming scheme for types.Objects
// (that is, named entities in Go programs) relative to their enclosing
// package.
//
// Type-checker objects are canonical, so they are usually identified by
// their address in memory (a pointer), but a pointer has meaning only
// within one address space. By contrast, objectpath names allow the
// identity of an object to be sent from one program to another,
// establishing a correspondence between types.Object variables that are
// distinct but logically equivalent.
//
// A single object may have multiple paths. In this example,
//
//	type A struct{ X int }
//	type B A
//
// the field X has two paths due to its membership of both A and B.
// The For(obj) function always returns one of these paths, arbitrarily
// but consistently.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/types/objectpath/objectpath.x
module objectpath

import encoding.binary
import fmt
import go.types
import slices
import strconv
import strings
import "golang.org/x/tools/internal/typesinternal"

// A Path is an opaque name that identifies a types.Object
// relative to its package. Conceptually, the name consists of a
// sequence of destructuring operations applied to the package scope
// to obtain the original object.
// The name does not include the package itself.
export type Path = string

// object->type operators
const OP_TYPE = '.'

// type->type operators
const OP_ELEM = 'E'

const OP_KEY = 'K'

const OP_PARAMS = 'P'

const OP_RESULTS = 'R'

const OP_UNDERLYING = 'U'

const OP_TYPE_PARAM = 'T'

const OP_RECV_TYPE_PARAM = 'r'

const OP_CONSTRAINT = 'C'

const OP_RHS = 'a'

// type->object operators
const OP_AT = 'A'

const OP_FIELD = 'F'

const OP_METHOD = 'M'

const OP_OBJ = 'O'

// for_item is equivalent to new(Encoder).For(obj).
// It may be more efficient to reuse a single Encoder across several calls.
export function for_item(obj: types::Object) -> (Path, Error) {
    return (&Encoder {}).for(obj)
}

// An Encoder amortizes the cost of encoding the paths of multiple objects.
// The zero value of an Encoder is ready to use.
export struct Encoder {
    pkg_index: {&types::Package: &PkgIndex},
}

// A traversal encapsulates the state of a single traversal of the object/type graph.
struct Traversal {
    pkg: &types::Package,
    ix: &PkgIndex,
    target: types::Object,
    found: Path,
    seen_t_param_names: {&types::TypeName: boolean},
    seen_methods: {&types::Func: boolean},
}

// A pkgIndex holds a compressed index of objectpaths of all symbols
// (fields, methods, params) requiring search for an entire package.
// The first time a search for a given package is requested, we simply
// traverse the type graph for the target object, maintaining the
// current object path as a stack. If we find the target object, we
// save the path and terminate the main loop (but it's not worth
// breaking out of the current recursion).
// On the second search (a pkgIndex exists but its data is nil), we
// build an index of the traversal, which we use for all subsequent
// searches.
// The traversal index is encoded in the data field as a list of records,
// one per node, in preorder. Records are of two types:
// - A record for a package-level object consists of a pair
// (parent, nameIndex uvarint), where parent is zero and
// nameIndex is the index of the object's name in the sorted
// pkg.Scope().Names() slice.
// - A record for a nested node (a segment of an object path)
// consists of (parent uvarint, op byte, index uvarint), where
// parent is the index of the record for the parent node,
// op is the destructuring operator, and index (if op = [AFMTr])
// is its integer operand.
// Since data[0] = 0 all nodes have positive offsets. In effect the
// encoding is a trie in which each node stores one path segment
// and points to the node for its prefix.
// TODO(adonovan): opt: evaluate an only 2-level tree with nodes for
// package-level objects and the-rest-of-the-path. One calculation
// suggested that it might be similar speed but 30% more compact.
struct PkgIndex {
    pkg: &types::Package,
    data: [byte],
    scope_names: [string],
    offsets: {types::Object: uint32},
}

// Encoder.for returns the path to an object relative to its package,
// or an error if the object is not accessible from the package's Scope.
// The For function guarantees to return a path only for the following objects:
// - package-level types
// - exported package-level non-types
// - methods
// - parameter and result variables
// - struct fields
// These objects are sufficient to define the API of their package.
// The objects described by a package's export data are drawn from this set.
// The set of objects accessible from a package's Scope depends on
// whether the package was produced by type-checking syntax, or
// reading export data; the latter may have a smaller Scope since
//export data trims objects that are not reachable from an exported
// declaration. For example, the For function will return a path for
// an exported method of an unexported type that is not reachable
// from any public declaration; this path will cause the Object
// function to fail if called on a package loaded from export data.
// TODO(adonovan): is this a bug or feature? Should this package
// compute accessibility in the same way?
// For does not return a path for predeclared names, imported package
// names, local names, and unexported package-level names (except
// types).
// Example: given this definition,
// package p
// type T interface {
// f() (a string, b struct{ X int })
// }
// For(X) would return a path that denotes the following sequence of operations:
// p.Scope().Lookup("T")				(TypeName T)
// .Type().Underlying().Method(0).			(method Func f)
// .Type().Results().At(1)				(field Var b)
// .Type().Field(0)					(field Var X)
// where p is the package (*types.Package) to which X belongs.
export function (mutable enc: &Encoder).for(obj: types::Object) -> (Path, Error) {
    let mutable pkg = obj.pkg()
    if pkg == nil {
        return ("", fmt::errorf("predeclared %s has no path", obj))
    }
    if pkg.scope().lookup(obj.name()) == obj {
        {
            let (_, ok) = try_as<&types::TypeName>(obj)
            if not ok and not obj.exported() {
                return ("", fmt::errorf("no path for non-exported %v", obj))
            }
        }
        return (obj.name() as Path, nil)
    }
    {
        let obj = obj
        when obj is {
            &types::TypeName as obj => {
                {
                    let (_, ok) = try_as<&types::TypeParam>(types::unalias(obj.type()))
                    if not ok {
                        return ("", fmt::errorf("no path for %v", obj))
                    }
                }
            }
            &types::Const | &types::Label | &types::PkgName as obj => {
                return ("", fmt::errorf("no path for %v", obj))
            }
            &types::Var as obj => {
                if obj.kind() == types::LOCAL_VAR {
                    return ("", fmt::errorf("no path for local %v", obj))
                }
            }
            &types::Func as obj => {
                {
                    let recv = obj.signature().recv()
                    if recv == nil {
                        return ("", fmt::errorf("func is not a method: %v", obj))
                    }
                }
                {
                    let (path, ok) = enc.concrete_method(obj)
                    if ok {
                        return (path, nil)
                    }
                }
            }
            _ => {
                panic(obj)
            }
        }
    }
    let (mutable ix, ok) = enc.pkg_index[pkg]
    if not ok {
        ix = &PkgIndex { pkg: pkg }
        if enc.pkg_index == nil {
            enc.pkg_index = ({&types::Package: &PkgIndex})::new()
        }
        enc.pkg_index[pkg] = ix
        let mutable f = Traversal { pkg: pkg, target: obj }
        f.traverse()
        if f.found != "" {
            return (f.found, nil)
        }
    } else {
        if ix.data == nil {
            ix.offsets = ({types::Object: uint32})::new()
            ix.data = [0]
            (&Traversal { pkg: pkg, ix: ix }).traverse()
        }
        {
            let (offset, ok) = ix.offsets[obj]
            if ok {
                return (ix.path(offset), nil)
            }
        }
    }
    return ("", fmt::errorf("can't find path for %v in %s", obj, pkg.path()))
}

// Traversal.traverse performs a complete traversal of all symbols reachable from the package.
function (mutable tr: &Traversal).traverse() {
    let mutable scope = tr.pkg.scope()
    let names = scope.names()
    if tr.ix != nil {
        tr.ix.scope_names = names
    }
    let empty = ([byte])::with_capacity(48)
    for (i, name) in names {
        if tr.found != "" {
            return
        }
        let obj = scope.lookup(name)
        {
            let (_, ok) = try_as<&types::TypeName>(obj)
            if not ok {
                continue
            }
        }
        let mutable path: [byte] = nil
        let mutable offset: uint32 = 0
        if tr.ix == nil {
            path = empty.extend(name)
            path = path.appending(OP_TYPE)
        } else {
            offset = tr.ix.emit_package_level(i)
            tr.ix.offsets[obj] = offset
            offset = tr.ix.emit_path_segment(offset, OP_TYPE, -1)
        }
        when obj.type() is {
            &types::Alias as t => {
                tr.tparams(t.type_params(), path, offset, OP_TYPE_PARAM)
                tr.typ(path, offset, OP_RHS, -1, t.rhs())
            }
            &types::Named as t => {
                tr.tparams(t.type_params(), path, offset, OP_TYPE_PARAM)
                tr.typ(path, offset, OP_UNDERLYING, -1, t.underlying())
            }
        }
    }
    for (i, name) in names {
        if tr.found != "" {
            return
        }
        let obj = scope.lookup(name)
        {
            let (mutable tname, ok) = try_as<&types::TypeName>(obj)
            if not ok {
                if obj.exported() {
                    let mutable path: [byte] = nil
                    let mutable offset: uint32 = 0
                    if tr.ix == nil {
                        path = empty.extend(name)
                    } else {
                        offset = tr.ix.emit_package_level(i)
                        tr.ix.offsets[obj] = offset
                    }
                    tr.typ(path, offset, OP_TYPE, -1, obj.type())
                }
            } else {
                {
                    let (mutable t_1, ok) = try_as<&types::Named>(types::unalias(tname.type()))
                    if ok {
                        let mutable path: [byte] = nil
                        let mutable offset: uint32 = 0
                        if tr.ix == nil {
                            path = empty.extend(name)
                            path = path.appending(OP_TYPE)
                        } else {
                            offset = tr.ix.emit_path_segment(tr.ix.offsets[obj], OP_TYPE, -1)
                        }
                        {
                            let mutable i = 0
                            while i < t_1.num_methods() {
                                let m = t_1.method(i)
                                tr.object(path, offset, OP_METHOD, i, m)
                                i += 1
                            }
                        }
                    }
                }
            }
        }
    }
}

function (mutable tr: &Traversal).visit_type(path: [byte], offset: uint32, t: types::Type) {
    when t is {
        &types::Alias as t => {
            tr.typ(path, offset, OP_RHS, -1, t.rhs())
        }
        &types::Basic | &types::Named => {
            return
        }
        &types::Pointer | &types::Slice | &types::Array | &types::Chan as t => {
            interface HasElem {
                function elem() -> types::Type
            }
            tr.typ(path, offset, OP_ELEM, -1, (assert_as<HasElem>(t)).elem())
        }
        &types::Map as t => {
            tr.typ(path, offset, OP_KEY, -1, t.key())
            tr.typ(path, offset, OP_ELEM, -1, t.elem())
        }
        &types::Signature as t => {
            tr.tparams(t.recv_type_params(), path, offset, OP_RECV_TYPE_PARAM)
            tr.tparams(t.type_params(), path, offset, OP_TYPE_PARAM)
            tr.typ(path, offset, OP_PARAMS, -1, t.params())
            tr.typ(path, offset, OP_RESULTS, -1, t.results())
        }
        &types::Struct as t => {
            {
                let mutable i = 0
                while i < t.num_fields() {
                    tr.object(path, offset, OP_FIELD, i, t.field(i))
                    i += 1
                }
            }
        }
        &types::Tuple as t => {
            {
                let mutable i = 0
                while i < t.len() {
                    tr.object(path, offset, OP_AT, i, t.at(i))
                    i += 1
                }
            }
        }
        &types::Interface as t => {
            {
                let mutable i = 0
                while i < t.num_methods() {
                    let mutable m = t.method(i)
                    if m.pkg() != nil and m.pkg() != tr.pkg {
                        i += 1
                        continue
                    }
                    if not tr.seen_methods[m] {
                        if tr.seen_methods == nil {
                            tr.seen_methods = ({&types::Func: boolean})::new()
                        }
                        tr.seen_methods[m] = true
                        tr.object(path, offset, OP_METHOD, i, m)
                    }
                    i += 1
                }
            }
        }
        &types::TypeParam as t => {
            let mutable tname = t.obj()
            if tname.pkg() != nil and tname.pkg() != tr.pkg {
                return
            }
            if not tr.seen_t_param_names[tname] {
                if tr.seen_t_param_names == nil {
                    tr.seen_t_param_names = ({&types::TypeName: boolean})::new()
                }
                tr.seen_t_param_names[tname] = true
                tr.object(path, offset, OP_OBJ, -1, tname)
                tr.typ(path, offset, OP_CONSTRAINT, -1, t.constraint())
            }
        }
    }
}

function (mutable tr: &Traversal).tparams(mutable list: &types::TypeParamList, path: [byte], offset: uint32, op: byte) {
    {
        let mutable i = 0
        while i < list.len() {
            tr.typ(path, offset, op, i, list.at(i))
            i += 1
        }
    }
}

// Traversal.typ descends the type graph edge (op, index), then proceeds to traverse type t.
function (mutable tr: &Traversal).typ(mutable path: [byte], mutable offset: uint32, op: byte, index: integer, t: types::Type) {
    if tr.ix == nil {
        path = append_op_arg(path, op, index)
    } else {
        offset = tr.ix.emit_path_segment(offset, op, index)
    }
    tr.visit_type(path, offset, t)
}

// Traversal.object descends the type graph edge (op, index), records object
// obj, then proceeds to traverse its type.
function (mutable tr: &Traversal).object(mutable path: [byte], mutable offset: uint32, op: byte, index: integer, obj: types::Object) {
    if tr.ix == nil {
        path = append_op_arg(path, op, index)
        if obj == tr.target and tr.found == "" {
            tr.found = path as Path
        }
        path = path.appending(OP_TYPE)
    } else {
        offset = tr.ix.emit_path_segment(offset, op, index)
        {
            let (_, ok) = tr.ix.offsets[obj]
            if not ok {
                tr.ix.offsets[obj] = offset
            }
        }
        offset = tr.ix.emit_path_segment(offset, OP_TYPE, -1)
    }
    tr.visit_type(path, offset, obj.type())
}

// PkgIndex.emit_package_level encodes a record for a package-level symbol,
// identified by its index in ix.scopeNames.
function (mutable p: &PkgIndex).emit_package_level(index: integer) -> uint32 {
    let off = p.data.length() as uint32
    p.data = p.data.appending(0)
    p.data = binary::append_uvarint(p.data, index as uint64)
    return off
}

// PkgIndex.emit_path_segment emits a record for a non-initial object path segment.
function (mutable p: &PkgIndex).emit_path_segment(parent: uint32, op: byte, index: integer) -> uint32 {
    let off = p.data.length() as uint32
    p.data = binary::append_uvarint(p.data, parent as uint64)
    p.data = p.data.appending(op)
    when op is {
        OP_AT | OP_FIELD | OP_METHOD | OP_TYPE_PARAM | OP_RECV_TYPE_PARAM => {
            p.data = binary::append_uvarint(p.data, index as uint64)
        }
    }
    return off
}

// PkgIndex.path returns the Path for the encoded node at the specified offset.
function (p: &PkgIndex).path(mutable offset: uint32) -> Path {
    let mutable elems: [string] = nil
    loop {
        let (parent, n) = binary::uvarint(p.data[offset..])
        offset += n as uint32
        if parent == 0 {
            break
        }
        let op = p.data[offset]
        offset += 1
        when op is {
            OP_AT | OP_FIELD | OP_METHOD | OP_TYPE_PARAM | OP_RECV_TYPE_PARAM => {
                let (val, n) = binary::uvarint(p.data[offset..])
                offset += n as uint32
                elems = elems.appending(strconv::itoa(val as integer))
            }
        }
        elems = elems.appending(([byte]) { op } as string)
        offset = parent as uint32
    }
    let (idx, _) = binary::uvarint(p.data[offset..])
    let name = p.scope_names[idx]
    let mutable sz = name.length()
    for elem in elems {
        sz += elem.length()
    }
    let mutable buf = strings::Builder {}
    buf.grow(sz)
    buf.write_string(name)
    for (_, elem) in slices::backward(elems) {
        buf.write_string(elem)
    }
    return buf.string() as Path
}

// append_op_arg appends (op, index) to the object path.
// A negative index is ignored.
function append_op_arg(mutable path: [byte], op: byte, index: integer) -> [byte] {
    path = path.appending(op)
    if index >= 0 {
        path = strconv::append_int(path, index as int64, 10)
    }
    return path
}

// Encoder.concrete_method returns the path for meth, which must have a non-nil receiver.
// The second return value indicates success and may be false if the method is
// an interface method or if it is an instantiated method.
// This function is just an optimization that avoids the general scope walking
// approach. You are expected to fall back to the general approach if this
// function fails.
function (enc: &Encoder).concrete_method(mutable meth: &types::Func) -> (Path, boolean) {
    if meth.origin() != meth {
        return ("", false)
    }
    let (_, mutable named) = typesinternal::receiver_named(meth.signature().recv())
    if named == nil {
        return ("", false)
    }
    if types::is_interface(named) {
        return ("", false)
    }
    let name = named.obj().name()
    let mutable path = ([byte])::with_capacity(name.length() + 8)
    path = path.extend(name)
    path = path.appending(OP_TYPE)
    {
        let mutable i = 0
        while i < named.num_methods() {
            if named.method(i) == meth {
                path = append_op_arg(path, OP_METHOD, i)
                return (path as Path, true)
            }
            i += 1
        }
    }
    return ("", false)
}

// object returns the object denoted by path p within the package pkg.
export function object(mutable pkg: &types::Package, p: Path) -> (types::Object, Error) {
    let pathstr = p as string
    if pathstr == "" {
        return (nil, fmt::errorf("empty path"))
    }
    let mutable pkgobj: string = ""
    let mutable suffix: string = ""
    {
        let dot = strings::index_byte(pathstr, OP_TYPE)
        if dot < 0 {
            pkgobj = pathstr
        } else {
            pkgobj = pathstr[..<dot]
            suffix = pathstr[dot..]
        }
    }
    let mutable obj = pkg.scope().lookup(pkgobj)
    if obj == nil {
        return (nil, fmt::errorf("package %s does not contain %q", pkg.path(), pkgobj))
    }
    // abstraction of *types.{Pointer,Slice,Array,Chan,Map}
    interface HasElem {
        function elem() -> types::Type
    }
    // abstraction of *types.{Named,Signature}
    interface HasTypeParams {
        function type_params() -> &types::TypeParamList
    }
    // abstraction of *types.{Alias,Named,TypeParam}
    interface HasObj {
        function obj() -> &types::TypeName
    }
    let mutable t: types::Type = nil
    while suffix != "" {
        let code = suffix[0]
        suffix = suffix[1..]
        let mutable index: integer = 0
        when code is {
            OP_AT | OP_FIELD | OP_METHOD | OP_TYPE_PARAM | OP_RECV_TYPE_PARAM => {
                let rest = strings::trim_left(suffix, "0123456789")
                let numerals = suffix[..<suffix.length() - rest.length()]
                suffix = rest
                let (i, err) = strconv::atoi(numerals)
                if err != nil {
                    return (nil, fmt::errorf("invalid path: bad numeric operand %q for code %q", numerals, code))
                }
                index = i as integer
            }
            OP_OBJ => {
            }
            _ => {
                if suffix == "" {
                    return (nil, fmt::errorf("invalid path: ends with %q, want [AFMO]", code))
                }
            }
        }
        if code == OP_TYPE {
            if t != nil {
                return (nil, fmt::errorf("invalid path: unexpected %q in type context", OP_TYPE))
            }
            t = obj.type()
            obj = nil
            continue
        }
        if t == nil {
            return (nil, fmt::errorf("invalid path: code %q in object context", code))
        }
        t = types::unalias(t)
        when code is {
            OP_ELEM => {
                let (has_elem, ok) = try_as<HasElem>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want pointer, slice, array, chan or map)", code, t, t))
                }
                t = has_elem.elem()
            }
            OP_KEY => {
                let (mutable map_type, ok) = try_as<&types::Map>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want map)", code, t, t))
                }
                t = map_type.key()
            }
            OP_PARAMS => {
                let (mutable sig, ok) = try_as<&types::Signature>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want signature)", code, t, t))
                }
                t = sig.params()
            }
            OP_RESULTS => {
                let (mutable sig, ok) = try_as<&types::Signature>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want signature)", code, t, t))
                }
                t = sig.results()
            }
            OP_UNDERLYING => {
                let (mutable named, ok) = try_as<&types::Named>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want named)", code, t, t))
                }
                t = named.underlying()
            }
            OP_RHS => {
                {
                    let (mutable alias, ok) = try_as<&types::Alias>(t)
                    if ok {
                        t = alias.rhs()
                    } else if false {
                        return (nil, fmt::errorf("cannot apply %q to %s (got %T, want alias)", code, t, t))
                    }
                }
            }
            OP_TYPE_PARAM => {
                let (has_type_params, ok) = try_as<HasTypeParams>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want named or signature)", code, t, t))
                }
                let mutable tparams = has_type_params.type_params()
                {
                    let n = tparams.len()
                    if index >= n {
                        return (nil, fmt::errorf("type parameter index %d out of range [0-%d)", index, n))
                    }
                }
                t = tparams.at(index)
            }
            OP_RECV_TYPE_PARAM => {
                let (mutable sig, ok) = try_as<&types::Signature>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want signature)", code, t, t))
                }
                let mutable rtparams = sig.recv_type_params()
                {
                    let n = rtparams.len()
                    if index >= n {
                        return (nil, fmt::errorf("receiver type parameter index %d out of range [0-%d)", index, n))
                    }
                }
                t = rtparams.at(index)
            }
            OP_CONSTRAINT => {
                let (mutable tparam, ok) = try_as<&types::TypeParam>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want type parameter)", code, t, t))
                }
                t = tparam.constraint()
            }
            OP_AT => {
                let (mutable tuple, ok) = try_as<&types::Tuple>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want tuple)", code, t, t))
                }
                {
                    let n = tuple.len()
                    if index >= n {
                        return (nil, fmt::errorf("tuple index %d out of range [0-%d)", index, n))
                    }
                }
                obj = tuple.at(index)
                t = nil
            }
            OP_FIELD => {
                let (mutable struct_type, ok) = try_as<&types::Struct>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want struct)", code, t, t))
                }
                {
                    let n = struct_type.num_fields()
                    if index >= n {
                        return (nil, fmt::errorf("field index %d out of range [0-%d)", index, n))
                    }
                }
                obj = struct_type.field(index)
                t = nil
            }
            OP_METHOD => {
                {
                    let t = t
                    when t is {
                        &types::Interface as t => {
                            if index >= t.num_methods() {
                                return (nil, fmt::errorf("method index %d out of range [0-%d)", index, t.num_methods()))
                            }
                            obj = t.method(index)
                        }
                        &types::Named as t => {
                            if index >= t.num_methods() {
                                return (nil, fmt::errorf("method index %d out of range [0-%d)", index, t.num_methods()))
                            }
                            obj = t.method(index)
                        }
                        _ => {
                            return (nil, fmt::errorf("cannot apply %q to %s (got %T, want interface or named)", code, t, t))
                        }
                    }
                }
                t = nil
            }
            OP_OBJ => {
                let (has_obj, ok) = try_as<HasObj>(t)
                if not ok {
                    return (nil, fmt::errorf("cannot apply %q to %s (got %T, want named or type param)", code, t, t))
                }
                obj = has_obj.obj()
                t = nil
            }
            _ => {
                return (nil, fmt::errorf("invalid path: unknown code %q", code))
            }
        }
    }
    if obj == nil {
        panic(p)
    }
    if obj.pkg() != pkg {
        return (nil, fmt::errorf("path denotes %s, which belongs to a different package", obj))
    }
    return (obj, nil)
}
