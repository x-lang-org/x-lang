// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/errors/wrap.go
module errors

import internal.reflectlite

// unwrap returns the result of calling the Unwrap method on err, if err's
// type contains an Unwrap method returning error.
// Otherwise, Unwrap returns nil.
// Unwrap only calls a method of the form "Unwrap() error".
// In particular Unwrap does not unwrap errors returned by `join`.
export function unwrap(err: Error) -> Error {
    let (u, ok) = try_as<interface { function unwrap() -> Error }>(err)
    if not ok {
        return nil
    }
    return u.unwrap()
}

// is reports whether any error in err's tree matches target.
// The target must be comparable.
// The tree consists of err itself, followed by the errors obtained by repeatedly
// calling its Unwrap() error or Unwrap() []error method. When err wraps multiple
// errors, Is examines err followed by a depth-first traversal of its children.
// An error is considered to match a target if it is equal to that target or if
// it implements a method Is(error) bool such that Is(target) returns true.
// An error type might provide an Is method so it can be treated as equivalent
// to an existing error. For example, if MyError defines
// func (m MyError) Is(target error) bool { return target == fs.ErrExist }
// then Is(MyError{}, fs.ErrExist) returns true. See [syscall.Errno.Is] for
// an example in the standard library. An Is method should only shallowly
// compare err and the target and not call `unwrap` on either.
export function is(err: Error, target: Error) -> boolean {
    if err == nil or target == nil {
        return err == target
    }
    let is_comparable = reflectlite::type_of(target).comparable()
    return is_inner(err, target, is_comparable)
}

function is_inner(mutable err: Error, target: Error, target_comparable: boolean) -> boolean {
    loop {
        if target_comparable and err == target {
            return true
        }
        {
            let (x, ok) = try_as<interface { function is(_: Error) -> boolean }>(err)
            if ok and x.is(target) {
                return true
            }
        }
        when err is {
            interface { function unwrap() -> Error } as x => {
                err = x.unwrap()
                if err == nil {
                    return false
                }
            }
            interface { function unwrap() -> [Error] } as x => {
                for err in x.unwrap() {
                    if is_inner(err, target, target_comparable) {
                        return true
                    }
                }
                return false
            }
            _ => {
                return false
            }
        }
    }
}

// as finds the first error in err's tree that matches target, and if one is found, sets
// target to that error value and returns true. Otherwise, it returns false.
// For most uses, prefer `as_type`. As is equivalent to `as_type` but sets its target
// argument rather than returning the matching error and doesn't require its target
// argument to implement error.
// The tree consists of err itself, followed by the errors obtained by repeatedly
// calling its Unwrap() error or Unwrap() []error method. When err wraps multiple
// errors, As examines err followed by a depth-first traversal of its children.
// An error matches target if the error's concrete value is assignable to the value
// pointed to by target, or if the error has a method As(any) bool such that
// As(target) returns true. In the latter case, the As method is responsible for
// setting target.
// An error type might provide an As method so it can be treated as if it were a
// different error type.
// As panics if target is not a non-nil pointer to either a type that implements
// error, or to any interface type.
export function as(err: Error, target: any) -> boolean {
    if err == nil {
        return false
    }
    if target == nil {
        panic("errors: target cannot be nil")
    }
    let val = reflectlite::value_of(target)
    let typ = val.type()
    if typ.kind() != reflectlite::PTR or val.is_nil() {
        panic("errors: target must be a non-nil pointer")
    }
    let target_type = typ.elem()
    if target_type.kind() != reflectlite::INTERFACE and not target_type.implements(error_type) {
        panic("errors: *target must be interface or implement error")
    }
    return as_inner(err, target, val, target_type)
}

function as_inner(mutable err: Error, target: any, target_val: reflectlite::Value, target_type: reflectlite::Type) -> boolean {
    loop {
        if reflectlite::type_of(err).assignable_to(target_type) {
            target_val.elem().set(reflectlite::value_of(err))
            return true
        }
        {
            let (x, ok) = try_as<interface { function as(_: any) -> boolean }>(err)
            if ok and x.as(target) {
                return true
            }
        }
        when err is {
            interface { function unwrap() -> Error } as x => {
                err = x.unwrap()
                if err == nil {
                    return false
                }
            }
            interface { function unwrap() -> [Error] } as x => {
                for err in x.unwrap() {
                    if err == nil {
                        continue
                    }
                    if as_inner(err, target, target_val, target_type) {
                        return true
                    }
                }
                return false
            }
            _ => {
                return false
            }
        }
    }
}

let error_type = reflectlite::type_of(nil as &Error).elem()

// as_type finds the first error in err's tree that matches the type E, and
// if one is found, returns that error value and true. Otherwise, it
// returns the zero value of E and false.
// The tree consists of err itself, followed by the errors obtained by
// repeatedly calling its Unwrap() error or Unwrap() []error method. When
// err wraps multiple errors, AsType examines err followed by a
// depth-first traversal of its children.
// An error err matches the type E if the type assertion err.(E) holds,
// or if the error has a method As(any) bool such that err.As(target)
// returns true when target is a non-nil *E. In the latter case, the As
// method is responsible for setting target.
export function as_type<E: Error>(err: Error) -> (E, boolean) {
    if err == nil {
        let zero: E = E::zero()
        return (zero, false)
    }
    let mutable pe: &E = nil
    return as_type_inner(err, &pe)
}

function as_type_inner<E: Error>(mutable err: Error, mutable ppe: &&E) -> (E, boolean) {
    loop {
        {
            let (e, ok) = try_as<E>(err)
            if ok {
                return (e, true)
            }
        }
        {
            let (x, ok) = try_as<interface { function as(_: any) -> boolean }>(err)
            if ok {
                if *ppe == nil {
                    *ppe = &E::zero()
                }
                if x.as(*ppe) {
                    return (**ppe, true)
                }
            }
        }
        when err is {
            interface { function unwrap() -> Error } as x => {
                err = x.unwrap()
                if err == nil {
                    return (E::zero(), false)
                }
            }
            interface { function unwrap() -> [Error] } as x => {
                for err in x.unwrap() {
                    if err == nil {
                        continue
                    }
                    {
                        let (x, ok) = as_type_inner(err, ppe)
                        if ok {
                            return (x, true)
                        }
                    }
                }
                return (E::zero(), false)
            }
            _ => {
                return (E::zero(), false)
            }
        }
    }
}
