module std.types

// Source: rust-lang/rust @ core/src/option.rs, core/src/result.rs
// Also: swiftlang/swift @ stdlib/public/core/Optional.swift, Result.swift
// API map: Rust Option::map/and_then/or_else/ok_or/flatten -> map_option/
//          and_then_option/or_else_option/ok_or_option/flatten_option;
//          Rust Result::map/map_err/and_then/or_else -> map_result/
//          map_err_result/and_then_result/or_else_result
// Deviations: methods are UFCS free functions with a distinct suffix per
//          receiver (X has no method overloading); `replace`/`take` need
//          `&mut` receivers (not supported yet) and are omitted.

/// Presence or absence of a value (Swift Optional / Kotlin T?).
export enum Option<T> {
    None,
    Some(T),
}

/// Success or failure (Swift Result / Kotlin Result).
export enum Result<T, E> {
    Ok(T),
    Err(E),
}

/// True when `opt` is `Some`.
export function is_some<T>(opt: Option<T>) -> boolean {
    match opt {
        Some(_) => true,
        None => false,
    }
}

/// True when `opt` is `None`.
export function is_none<T>(opt: Option<T>) -> boolean {
    match opt {
        Some(_) => false,
        None => true,
    }
}

/// Unwrap or return `default` (Kotlin `getOrDefault` / Swift `??`).
export function unwrap_or<T>(opt: Option<T>, default: T) -> T {
    match opt {
        Some(v) => v,
        None => default,
    }
}

/// True when `res` is `Ok`.
export function is_ok<T, E>(res: Result<T, E>) -> boolean {
    match res {
        Ok(_) => true,
        Err(_) => false,
    }
}

/// True when `res` is `Err`.
export function is_err<T, E>(res: Result<T, E>) -> boolean {
    match res {
        Ok(_) => false,
        Err(_) => true,
    }
}

/// Apply `f` to the contained value, or propagate `None` (`Option.map`).
export function map_option<T, U>(opt: Option<T>, f: function(T) -> U) -> Option<U> {
    match opt {
        Some(v) => Some(f(v)),
        None => None,
    }
}

/// Chain an `Option`-returning computation (`Option.and_then` / `flat_map`).
export function and_then_option<T, U>(
    opt: Option<T>,
    f: function(T) -> Option<U>,
) -> Option<U> {
    match opt {
        Some(v) => f(v),
        None => None,
    }
}

/// Return `opt` when `Some`, otherwise evaluate `fallback` (`Option.or_else`).
export function or_else_option<T>(opt: Option<T>, fallback: function() -> Option<T>) -> Option<T> {
    match opt {
        Some(v) => Some(v),
        None => fallback(),
    }
}

/// Convert an `Option` into a `Result` with `err` for `None` (`Option.ok_or`).
export function ok_or_option<T, E>(opt: Option<T>, err: E) -> Result<T, E> {
    match opt {
        Some(v) => Ok(v),
        None => Err(err),
    }
}

/// Flatten a nested `Option<Option<T>>` (`Option.flatten`).
export function flatten_option<T>(opt: Option<Option<T>>) -> Option<T> {
    match opt {
        Some(inner) => inner,
        None => None,
    }
}

/// Apply `f` to the `Ok` value, leaving `Err` untouched (`Result.map`).
export function map_result<T, U, E>(res: Result<T, E>, f: function(T) -> U) -> Result<U, E> {
    match res {
        Ok(v) => Ok(f(v)),
        Err(e) => Err(e),
    }
}

/// Apply `f` to the `Err` value, leaving `Ok` untouched (`Result.map_err`).
export function map_err_result<T, E, F>(
    res: Result<T, E>,
    f: function(E) -> F,
) -> Result<T, F> {
    match res {
        Ok(v) => Ok(v),
        Err(e) => Err(f(e)),
    }
}

/// Chain a `Result`-returning computation (`Result.and_then`).
export function and_then_result<T, U, E>(
    res: Result<T, E>,
    f: function(T) -> Result<U, E>,
) -> Result<U, E> {
    match res {
        Ok(v) => f(v),
        Err(e) => Err(e),
    }
}

/// Return `res` when `Ok`, otherwise evaluate `fallback` (`Result.or_else`).
export function or_else_result<T, E, F>(
    res: Result<T, E>,
    fallback: function(E) -> Result<T, F>,
) -> Result<T, F> {
    match res {
        Ok(v) => Ok(v),
        Err(e) => fallback(e),
    }
}
