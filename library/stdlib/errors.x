module std.errors

// Package errors implements functions to manipulate errors.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c src/errors/errors.go
// API map:
//   error (interface)          -> class errors_Error (no traits in X)
//   New(text)                  -> errors.new_error(text)   [New -> new_error: `new` is reserved]
//   Is(err, target)            -> errors.is_error(err, target)
//                                 (renamed: `is` is a reserved word in X; the
//                                  folded name is `errors_is`, unusable after '.')
//   As(err, target)            -> deferred (needs `any` / interfaces)
//   Unwrap(err)                -> errors.unwrap(err)
//   Join(errs ...error)        -> errors.join(errs)        [variadic -> [errors_Error]]
//   ErrUnsupported             -> errors.ErrUnsupported (global errors_Error)
//
// Deviations:
//   - Go's `error` is an interface; X has no traits, so the concrete class
//     errors_Error plays that role. Custom error types are not supported by
//     Is/Unwrap (Go calls their Is/Unwrap methods); only errors_Error chains work.
//   - `Is` uses class identity (pointer equality), matching Go's `==` fast path.
//   - `As` is deferred until the language has a dynamic `any`.

/// The concrete error type standing in for Go's `error` interface.
export class errors_Error {
    /// The message reported by error().
    public let mutable message: string
    /// True when produced by errors.join; then errs holds the joined errors.
    public let mutable joined: boolean
    /// Errors combined by errors.join (empty for ordinary errors).
    public let mutable errs: [errors_Error]
    /// The error wrapped by this one (null when unwrapped).
    public let mutable wrap_err: errors_Error

    public new(text: string) {
        this.message = text
        this.joined = false
        let none: [errors_Error] = []
        this.errs = none
        this.wrap_err = null
    }

    /// Implement Go's `Error() string`.
    function error() -> string {
        if !this.joined {
            return this.message
        }
        let out = ""
        let first = true
        let i = 0
        while i < this.errs.length() {
            let e = this.errs[i]
            if e != null {
                if !first {
                    out = out + "\n"
                }
                out = out + e.error()
                first = false
            }
            i = i + 1
        }
        return out
    }

    /// Wrap this error with additional context, like fmt.Errorf("...: %w", err).
    function wrap_with(e: errors_Error) -> errors_Error {
        let w = errors_Error(this.message)
        w.wrap_err = e
        return w
    }
}

/// ErrUnsupported indicates that a requested operation cannot be performed,
/// because it is unsupported. Functions and methods should not return this
/// error directly but wrap it, for example via fmt.Errorf("...: %w").
export let errors_ErrUnsupported = errors_Error("unsupported operation")

/// New returns an error that formats as the given text.
/// Each call to New returns a distinct error value even if the text is identical.
export function errors_new_error(text: string) -> errors_Error {
    return errors_Error(text)
}

/// Is reports whether any error in err's tree matches target.
/// (Named is_error because `is` is a keyword.)
export function errors_is_error(err: errors_Error, target: errors_Error) -> boolean {
    if err == null {
        return false
    }
    if target == null {
        return false
    }
    let cur = err
    while cur != null {
        if cur == target {
            return true
        }
        if cur.joined {
            return false
        }
        cur = cur.wrap_err
    }
    return false
}

/// Unwrap returns the result of calling the Unwrap method on err, if err's
/// type contains an Unwrap method returning error. Otherwise, Unwrap returns null.
export function errors_unwrap(err: errors_Error) -> errors_Error {
    if err == null {
        return null
    }
    if err.joined {
        return null
    }
    return err.wrap_err
}

/// Join returns an error that wraps the given errors, discarding nulls.
/// Join returns null if every error in the list is null.
export function errors_join(errs: [errors_Error]) -> errors_Error {
    let kept: [errors_Error] = []
    let i = 0
    while i < errs.length() {
        if errs[i] != null {
            kept.push(errs[i])
        }
        i = i + 1
    }
    if kept.length() == 0 {
        return null
    }
    let e = errors_Error("")
    e.joined = true
    e.errs = kept
    return e
}

/// Wrapf-style helper: return a new error whose message is prefix and whose
/// unwrapped error is err (the `%w` idiom). Named `wrap` because fmt's
/// Errorf is not available as a variadic function in X.
export function errors_wrap(text: string, err: errors_Error) -> errors_Error {
    let e = errors_Error(text)
    e.wrap_err = err
    return e
}
