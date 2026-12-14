// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package facts defines a serializable set of analysis.Fact.
//
// It provides a partial implementation of the Fact-related parts of the
// analysis.Pass interface for use in analysis drivers such as "go vet"
// and other build systems.
//
// The serial format is unspecified and may change, so the same version
// of this package must be used for reading and writing serialized facts.
//
// The handling of facts in the analysis system parallels the handling
// of type information in the compiler: during compilation of package P,
// the compiler emits an export data file that describes the type of
// every object (named thing) defined in package P, plus every object
// indirectly reachable from one of those objects. Thus the downstream
// compiler of package Q need only load one export data file per direct
// import of Q, and it will learn everything about the API of package P
// and everything it needs to know about the API of P's dependencies.
//
// Similarly, analysis of package P emits a fact set containing facts
// about all objects exported from P, plus additional facts about only
// those objects of P's dependencies that are reachable from the API of
// package P; the downstream analysis of Q need only load one fact set
// per direct import of Q.
//
// The notion of "exportedness" that matters here is that of the
// compiler. According to the language spec, a method pkg.T.f is
// unexported simply because its name starts with lowercase. But the
// compiler must nonetheless export f so that downstream compilations can
// accurately ascertain whether pkg.T implements an interface pkg.I
// defined as interface{f()}. Exported thus means "described in export
// data".

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/facts/facts.go
module facts

import bytes
import encoding.gob
import fmt
import go.types
import io
import log
import reflect
import sort
import sync
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/types/objectpath"

const DEBUG = false

// A Set is a set of analysis.Facts.
// Decode creates a Set of facts by reading from the imports of a given
// package, and Encode writes out the set. Between these operation,
// the Import and Export methods will query and update the set.
// All of Set's methods except String are safe to call concurrently.
export struct Set {
    pkg: &types::Package,
    mu: sync::Mutex,
    m: {Key: analysis::Fact},
}

struct Key {
    pkg: &types::Package,
    obj: types::Object,
    t: reflect::Type,
}

// Set.import_object_fact implements analysis.Pass.ImportObjectFact.
export function (mutable s: &Set).import_object_fact(obj: types::Object, ptr: analysis::Fact) -> boolean {
    if obj == nil {
        panic("nil object")
    }
    let key = Key { pkg: obj.pkg(), obj: obj, t: reflect::type_of(ptr) }
    s.mu.lock()
    defer s.mu.unlock()
    {
        let (v, ok) = s.m[key]
        if ok {
            reflect::value_of(ptr).elem().set(reflect::value_of(v).elem())
            return true
        }
    }
    return false
}

// Set.export_object_fact implements analysis.Pass.ExportObjectFact.
export function (mutable s: &Set).export_object_fact(obj: types::Object, fact: analysis::Fact) {
    if obj.pkg() != s.pkg {
        log::panicf("in package %s: ExportObjectFact(%s, %T): can't set fact on object belonging another package", s.pkg, obj, fact)
    }
    let key = Key { pkg: obj.pkg(), obj: obj, t: reflect::type_of(fact) }
    s.mu.lock()
    s.m[key] = fact
    s.mu.unlock()
}

export function (mutable s: &Set).all_object_facts(filter: {reflect::Type: boolean}) -> [analysis::ObjectFact] {
    let mutable facts: [analysis::ObjectFact] = nil
    s.mu.lock()
    for (k, v) in s.m {
        if k.obj != nil and filter[k.t] {
            facts = facts.appending(analysis::ObjectFact { object: k.obj, fact: v })
        }
    }
    s.mu.unlock()
    return facts
}

// Set.import_package_fact implements analysis.Pass.ImportPackageFact.
export function (mutable s: &Set).import_package_fact(pkg: &types::Package, ptr: analysis::Fact) -> boolean {
    if pkg == nil {
        panic("nil package")
    }
    let key = Key { pkg: pkg, t: reflect::type_of(ptr) }
    s.mu.lock()
    defer s.mu.unlock()
    {
        let (v, ok) = s.m[key]
        if ok {
            reflect::value_of(ptr).elem().set(reflect::value_of(v).elem())
            return true
        }
    }
    return false
}

// Set.export_package_fact implements analysis.Pass.ExportPackageFact.
export function (mutable s: &Set).export_package_fact(fact: analysis::Fact) {
    let key = Key { pkg: s.pkg, t: reflect::type_of(fact) }
    s.mu.lock()
    s.m[key] = fact
    s.mu.unlock()
}

export function (mutable s: &Set).all_package_facts(filter: {reflect::Type: boolean}) -> [analysis::PackageFact] {
    let mutable facts: [analysis::PackageFact] = nil
    s.mu.lock()
    for (k, v) in s.m {
        if k.obj == nil and filter[k.t] {
            facts = facts.appending(analysis::PackageFact { package: k.pkg, fact: v })
        }
    }
    s.mu.unlock()
    return facts
}

// GobFact is the Gob declaration of a serialized fact.
struct GobFact {
    export pkg_path: string,
    export object: objectpath::Path,
    export fact: analysis::Fact,
}

// A Decoder decodes the facts from the direct imports of the package
// provided to NewEncoder. A single decoder may be used to decode
// multiple fact sets (e.g. each for a different set of fact types)
// for the same package. Each call to Decode returns an independent
// fact set.
export struct Decoder {
    pkg: &types::Package,
    get_package: GetPackageFunc,
}

// new_decoder returns a fact decoder for the specified package.
// It uses a brute-force recursive approach to enumerate all objects
// defined by dependencies of pkg, so that it can learn the set of
// package paths that may be mentioned in the fact encoding. This does
// not scale well; use `new_decoder_func` where possible.
export function new_decoder(mutable pkg: &types::Package) -> &Decoder {
    let m = import_map(pkg.imports())
    let get_package_func = function(path: string) -> &types::Package {
        return m[path]
    }
    return new_decoder_func(pkg, get_package_func)
}

// new_decoder_func returns a fact decoder for the specified package.
// It calls the getPackage function for the package path string of
// each dependency (perhaps indirect) that it encounters in the
// encoding. If the function returns nil, the fact is discarded.
// This function is preferred over `new_decoder` when the client is
// capable of efficient look-up of packages by package path.
export function new_decoder_func(pkg: &types::Package, get_package: GetPackageFunc) -> &Decoder {
    return &Decoder { pkg: pkg, get_package: get_package }
}

// A GetPackageFunc function returns the package denoted by a package path.
export alias GetPackageFunc = (string) -> &types::Package

// Decoder.decode decodes all the facts relevant to the analysis of package
// pkgPath. The read function reads serialized fact data from an external
// source for one of pkg's direct imports, identified by package path.
// The empty file is a valid encoding of an empty fact set.
// It is the caller's responsibility to call gob.Register on all
// necessary fact types.
// Concurrent calls to Decode are safe, so long as the
// `GetPackageFunc` (if any) is also concurrency-safe.
export function (mutable d: &Decoder).decode(read: (string) -> ([byte], Error)) -> (&Set, Error) {
    let mutable m = ({Key: analysis::Fact})::new()
    for imp in d.pkg.imports() {
        let logf = function(format: string, args: [any]...) {
            if DEBUG {
                let prefix = fmt::sprintf("in %s, importing %s: ", d.pkg.path(), imp.path())
                log::print(prefix, fmt::sprintf(format, args...))
            }
        }
        let (data, err) = read(imp.path())
        if err != nil {
            return (nil, fmt::errorf("in %s, can't import facts for package %q: %v", d.pkg.path(), imp.path(), err))
        }
        if data.length() == 0 {
            continue
        }
        let mutable gob_facts: [GobFact] = nil
        {
            let err = gob::new_decoder(bytes::new_reader(data)).decode(&gob_facts)
            if err != nil {
                return (nil, fmt::errorf("decoding facts for %q: %v", imp.path(), err))
            }
        }
        logf("decoded %d facts: %v", gob_facts.length(), gob_facts)
        for f in gob_facts {
            let fact_pkg = d.get_package(f.pkg_path)
            if fact_pkg == nil {
                logf("no package %q; discarding %v", f.pkg_path, f.fact)
                continue
            }
            let mutable key = Key { pkg: fact_pkg, t: reflect::type_of(f.fact) }
            if f.object != "" {
                let (obj, err) = objectpath::object(fact_pkg, f.object)
                if err != nil {
                    logf("no object for path: %v; discarding %s", err, f.fact)
                    continue
                }
                key.obj = obj
                logf("read %T fact %s for %v", f.fact, f.fact, key.obj)
            } else {
                logf("read %T fact %s for %v", f.fact, f.fact, fact_pkg)
            }
            m[key] = f.fact
        }
    }
    return (&Set { pkg: d.pkg, m: m }, nil)
}

// Set.encode encodes a set of facts to a memory buffer.
// It may fail if one of the Facts could not be gob-encoded, but this is
// a sign of a bug in an Analyzer.
export function (mutable s: &Set).encode() -> [byte] {
    let mutable encoder = &objectpath::Encoder {}
    let mutable gob_facts: [GobFact] = nil
    s.mu.lock()
    for (k, fact) in s.m {
        if DEBUG {
            log::printf("%v => %s\n", k, fact)
        }
        if k.pkg != s.pkg {
            if k.obj == nil {
                continue
            }
            {
                let (_, is_type) = try_as<&types::TypeName>(k.obj)
                if not is_type and k.obj.parent() == k.obj.pkg().scope() {
                    continue
                }
            }
        }
        let mutable object: objectpath::Path = ""
        if k.obj != nil {
            let (path, err) = encoder.for(k.obj)
            if err != nil {
                if DEBUG {
                    log::printf("discarding fact %s about %s\n", fact, k.obj)
                }
                continue
            }
            object = path
        }
        gob_facts = gob_facts.appending(GobFact { pkg_path: k.pkg.path(), object: object, fact: fact })
    }
    s.mu.unlock()
    sort::slice(gob_facts, function(i: integer, j: integer) -> boolean {
        let x = gob_facts[i]
        let y = gob_facts[j]
        if x.pkg_path != y.pkg_path {
            return x.pkg_path < y.pkg_path
        }
        if x.object != y.object {
            return x.object < y.object
        }
        let tx = reflect::type_of(x.fact)
        let ty = reflect::type_of(y.fact)
        if tx != ty {
            return tx.string() < ty.string()
        }
        return false
    })
    let mutable buf = bytes::Buffer {}
    if gob_facts.length() > 0 {
        {
            let err = gob::new_encoder(&buf).encode(gob_facts)
            if err != nil {
                for gf in gob_facts {
                    {
                        let err = gob::new_encoder(io::discard).encode(gf)
                        if err != nil {
                            let fact = gf.fact
                            let pkgpath = reflect::type_of(fact).elem().pkg_path()
                            log::panicf("internal error: gob encoding of analysis fact %s failed: %v; please report a bug against fact %T in package %q", fact, err, fact, pkgpath)
                        }
                    }
                }
            }
        }
    }
    if DEBUG {
        log::printf("package %q: encode %d facts, %d bytes\n", s.pkg.path(), gob_facts.length(), buf.len())
    }
    return buf.bytes()
}

// Set.string is provided only for debugging, and must not be called
// concurrent with any Import/Export method.
export function (s: &Set).string() -> string {
    let mutable buf = bytes::Buffer {}
    buf.write_string("{")
    for (k, f) in s.m {
        if buf.len() > 1 {
            buf.write_string(", ")
        }
        if k.obj != nil {
            buf.write_string(k.obj.string())
        } else {
            buf.write_string(k.pkg.path())
        }
        fmt::fprintf(&buf, ": %v", f)
    }
    buf.write_string("}")
    return buf.string()
}
