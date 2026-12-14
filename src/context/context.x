// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package context defines the Context type, which carries deadlines,
// cancellation signals, and other request-scoped values across API boundaries
// and between processes.
//
// Incoming requests to a server should create a [Context], and outgoing
// calls to servers should accept a Context. The chain of function
// calls between them must propagate the Context, optionally replacing
// it with a derived Context created using [WithCancel], [WithDeadline],
// [WithTimeout], or [WithValue].
//
// A Context may be canceled to indicate that work done on its behalf should stop.
// A Context with a deadline is canceled after the deadline passes.
// When a Context is canceled, all Contexts derived from it are also canceled.
//
// The [WithCancel], [WithDeadline], and [WithTimeout] functions take a
// Context (the parent) and return a derived Context (the child) and a
// [CancelFunc]. Calling the CancelFunc directly cancels the child and its
// children, removes the parent's reference to the child, and stops
// any associated timers. Failing to call the CancelFunc leaks the
// child and its children until the parent is canceled. The go vet tool
// checks that CancelFuncs are used on all control-flow paths.
//
// The [WithCancelCause] function returns a [CancelCauseFunc], which takes
// an error and records it as the cancellation cause. [WithDeadlineCause]
// and [WithTimeoutCause] take a cause to use when the deadline expires.
// Calling [Cause] on the canceled context or any of its children retrieves
// the cause. If no cause is specified, Cause(ctx) returns the same value
// as ctx.Err().
//
// Programs that use Contexts should follow these rules to keep interfaces
// consistent across packages and enable static analysis tools to check context
// propagation:
//
// Do not store Contexts inside a struct type; instead, pass a Context
// explicitly to each function that needs it. This is discussed further in
// https://go.dev/blog/context-and-structs. The Context should be the first
// parameter, typically named ctx:
//
//	func DoSomething(ctx context.Context, arg Arg) error {
//		// ... use ctx ...
//	}
//
// Do not pass a nil [Context], even if a function permits it. Pass [context.TODO]
// if you are unsure about which Context to use.
//
// Use context Values only for request-scoped data that transits processes and
// APIs, not for passing optional parameters to functions.
//
// The same Context may be passed to functions running in different goroutines;
// Contexts are safe for simultaneous use by multiple goroutines.
//
// See https://go.dev/blog/context for example code for a server that uses
// Contexts.

// Translated from go1.27.5 src/context/context.go
module context

import errors
import internal.reflectlite
import sync
import sync.atomic
import time

// A Context carries a deadline, a cancellation signal, and other values across
// API boundaries.
// Context's methods may be called by multiple tasks simultaneously.
export interface Context {
    function deadline() -> (time::Time, boolean)
    function done() -> Channel<struct {}>
    function err() -> Error
    function value(key: any) -> any
}

// canceled is the error returned by `Context.err` when the context is canceled
// for some reason other than its deadline passing.
export let canceled = errors::new("context canceled")

// deadline_exceeded is the error returned by `Context.err` when the context is canceled
// due to its deadline passing.
export let deadline_exceeded: Error = DeadlineExceededError {}

struct DeadlineExceededError {}

export function (DeadlineExceededError).error() -> string {
    return "context deadline exceeded"
}

export function (DeadlineExceededError).timeout() -> boolean {
    return true
}

export function (DeadlineExceededError).temporary() -> boolean {
    return true
}

// An emptyCtx is never canceled, has no values, and has no deadline.
// It is the common base of backgroundCtx and todoCtx.
struct EmptyCtx {}

export function (EmptyCtx).deadline() -> (time::Time, boolean) {
    let deadline = time::Time {}
    let ok: boolean = false
    return (deadline, ok)
}

export function (EmptyCtx).done() -> Channel<struct {}> {
    return nil
}

export function (EmptyCtx).err() -> Error {
    return nil
}

export function (EmptyCtx).value(key: any) -> any {
    return nil
}

struct BackgroundCtx {
    empty_ctx: EmptyCtx,
}

export function (self_recv: BackgroundCtx).deadline() -> (time::Time, boolean) {
    return self_recv.empty_ctx.deadline()
}

export function (self_recv: BackgroundCtx).done() -> Channel<struct {}> {
    return self_recv.empty_ctx.done()
}

export function (self_recv: BackgroundCtx).err() -> Error {
    return self_recv.empty_ctx.err()
}

export function (self_recv: BackgroundCtx).value(key: any) -> any {
    return self_recv.empty_ctx.value(key)
}

export function (BackgroundCtx).string() -> string {
    return "context.Background"
}

struct TodoCtx {
    empty_ctx: EmptyCtx,
}

export function (self_recv: TodoCtx).deadline() -> (time::Time, boolean) {
    return self_recv.empty_ctx.deadline()
}

export function (self_recv: TodoCtx).done() -> Channel<struct {}> {
    return self_recv.empty_ctx.done()
}

export function (self_recv: TodoCtx).err() -> Error {
    return self_recv.empty_ctx.err()
}

export function (self_recv: TodoCtx).value(key: any) -> any {
    return self_recv.empty_ctx.value(key)
}

export function (TodoCtx).string() -> string {
    return "context.TODO"
}

// background returns a non-nil, empty `Context`. It is never canceled, has no
// values, and has no deadline. It is typically used by the main function,
// initialization, and tests, and as the top-level Context for incoming
// requests.
export function background() -> Context {
    return BackgroundCtx {}
}

// todo returns a non-nil, empty `Context`. Code should use context.TODO when
// it's unclear which Context to use or it is not yet available (because the
// surrounding function has not yet been extended to accept a Context
// parameter).
export function todo() -> Context {
    return TodoCtx {}
}

// A CancelFunc tells an operation to abandon its work.
// A CancelFunc does not wait for the work to stop.
// A CancelFunc may be called by multiple tasks simultaneously.
// After the first call, subsequent calls to a CancelFunc do nothing.
export type CancelFunc = () -> unit

// with_cancel returns a derived context that points to the parent context
// but has a new Done channel. The returned context's Done channel is closed
// when the returned cancel function is called or when the parent context's
// Done channel is closed, whichever happens first.
// Canceling this context releases resources associated with it, so code should
// call cancel as soon as the operations running in this `Context` complete.
export function with_cancel(parent: Context) -> (Context, CancelFunc) {
    let mutable c = with_cancel_inner(parent)
    return (c, function() {
        c.cancel(true, canceled, nil)
    })
}

// A CancelCauseFunc behaves like a `CancelFunc` but additionally sets the cancellation cause.
// This cause can be retrieved by calling `cause` on the canceled Context or on
// any of its derived Contexts.
// If the context has already been canceled, CancelCauseFunc does not set the cause.
// For example, if childContext is derived from parentContext:
// - if parentContext is canceled with cause1 before childContext is canceled with cause2,
// then Cause(parentContext) == Cause(childContext) == cause1
// - if childContext is canceled with cause2 before parentContext is canceled with cause1,
// then Cause(parentContext) == cause1 and Cause(childContext) == cause2
export type CancelCauseFunc = (Error) -> unit

// with_cancel_cause behaves like `with_cancel` but returns a `CancelCauseFunc` instead of a `CancelFunc`.
// Calling cancel with a non-nil error (the "cause") records that error in ctx;
// it can then be retrieved using Cause(ctx).
// Calling cancel with nil sets the cause to Canceled.
// Example use:
// ctx, cancel := context.WithCancelCause(parent)
// cancel(myError)
// ctx.Err() // returns context.Canceled
// context.Cause(ctx) // returns myError
export function with_cancel_cause(parent: Context) -> (Context, CancelCauseFunc) {
    let mutable c = with_cancel_inner(parent)
    return (c, function(cause: Error) {
        c.cancel(true, canceled, cause)
    })
}

function with_cancel_inner(parent: Context) -> &CancelCtx {
    if parent == nil {
        panic("cannot create context from nil parent")
    }
    let mutable c = &CancelCtx {}
    c.propagate_cancel(parent, c)
    return c
}

// cause returns a non-nil error explaining why c was canceled.
// The first cancellation of c or one of its parents sets the cause.
// If that cancellation happened via a call to CancelCauseFunc(err),
// then `cause` returns err.
// Otherwise Cause(c) returns the same value as c.Err().
// Cause returns nil if c has not been canceled yet.
export function cause(c: Context) -> Error {
    let err = c.err()
    if err == nil {
        return nil
    }
    {
        let (mutable cc, ok) = try_as<&CancelCtx>(c.value(&cancel_ctx_key))
        if ok {
            cc.mu.lock()
            let cause = cc.cause
            cc.mu.unlock()
            if cause != nil {
                return cause
            }
        }
    }
    return err
}

// after_func arranges to call f in its own task after ctx is canceled.
// If ctx is already canceled, AfterFunc calls f immediately in its own task.
// Multiple calls to AfterFunc on a context operate independently;
// one does not replace another.
// Calling the returned stop function stops the association of ctx with f.
// It returns true if the call stopped f from being run.
// If stop returns false,
// either the context is canceled and f has been started in its own task;
// or f was already stopped.
// The stop function does not wait for f to complete before returning.
// If the caller needs to know whether f is completed,
// it must coordinate with f explicitly.
// If ctx has a "AfterFunc(func()) func() bool" method,
// AfterFunc will use it to schedule the call.
export function after_func(ctx: Context, f: () -> unit) -> () -> boolean {
    let mutable a = &AfterFuncCtx { f: f }
    a.cancel_ctx.propagate_cancel(ctx, a)
    return function() -> boolean {
        let mutable stopped = false
        a.once.do(function() {
            stopped = true
        })
        if stopped {
            a.cancel(true, canceled, nil)
        }
        return stopped
    }
}

interface AfterFuncer {
    function after_func(_: () -> unit) -> () -> boolean
}

struct AfterFuncCtx {
    export cancel_ctx: CancelCtx,
    once: sync::Once,
    f: () -> unit,
}

export function (self_recv: AfterFuncCtx).deadline() -> (time::Time, boolean) {
    return self_recv.cancel_ctx.context.deadline()
}

export function (self_recv: &AfterFuncCtx).done() -> Channel<struct {}> {
    return self_recv.cancel_ctx.done()
}

export function (self_recv: &AfterFuncCtx).err() -> Error {
    return self_recv.cancel_ctx.err()
}

export function (self_recv: &AfterFuncCtx).string() -> string {
    return self_recv.cancel_ctx.string()
}

export function (self_recv: &AfterFuncCtx).value(key: any) -> any {
    return self_recv.cancel_ctx.value(key)
}

function (self_recv: &AfterFuncCtx).propagate_cancel(parent: Context, child: Canceler) {
    self_recv.cancel_ctx.propagate_cancel(parent, child)
}

function (mutable a: &AfterFuncCtx).cancel(remove_from_parent: boolean, err: Error, cause: Error) {
    a.cancel_ctx.cancel(false, err, cause)
    if remove_from_parent {
        remove_child(a.cancel_ctx.context, a)
    }
    a.once.do(function() {
        concurrently { a.f() }
    })
}

// A stopCtx is used as the parent context of a cancelCtx when
// an AfterFunc has been registered with the parent.
// It holds the stop function used to unregister the AfterFunc.
struct StopCtx {
    export context: Context,
    stop: () -> boolean,
}

export function (self_recv: StopCtx).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (self_recv: StopCtx).done() -> Channel<struct {}> {
    return self_recv.context.done()
}

export function (self_recv: StopCtx).err() -> Error {
    return self_recv.context.err()
}

export function (self_recv: StopCtx).value(key: any) -> any {
    return self_recv.context.value(key)
}

// tasks counts the number of tasks ever created; for testing.
let mutable goroutines: atomic::Int32

// &cancelCtxKey is the key that a cancelCtx returns itself for.
let mutable cancel_ctx_key: integer

// parent_cancel_ctx returns the underlying *cancelCtx for parent.
// It does this by looking up parent.Value(&cancelCtxKey) to find
// the innermost enclosing *cancelCtx and then checking whether
// parent.Done() matches that *cancelCtx. (If not, the *cancelCtx
// has been wrapped in a custom implementation providing a
// different done channel, in which case we should not bypass it.)
function parent_cancel_ctx(parent: Context) -> (&CancelCtx, boolean) {
    let done = parent.done()
    if done == closedchan or done == nil {
        return (nil, false)
    }
    let (mutable p, ok) = try_as<&CancelCtx>(parent.value(&cancel_ctx_key))
    if not ok {
        return (nil, false)
    }
    let (pdone, _) = try_as<Channel<struct {}>>(p.done_field.load())
    if pdone != done {
        return (nil, false)
    }
    return (p, true)
}

// remove_child removes a context from its parent.
function remove_child(parent: Context, child: Canceler) {
    {
        let (s, ok) = try_as<StopCtx>(parent)
        if ok {
            s.stop()
            return
        }
    }
    let (mutable p, ok) = parent_cancel_ctx(parent)
    if not ok {
        return
    }
    p.mu.lock()
    if p.children != nil {
        p.children.remove(child)
    }
    p.mu.unlock()
}

// A canceler is a context type that can be canceled directly. The
// implementations are *cancelCtx and *timerCtx.
interface Canceler {
    private function cancel(remove_from_parent: boolean, err: Error, cause: Error)
    function done() -> Channel<struct {}>
}

// closedchan is a reusable closed channel.
let closedchan = Channel<struct {}>::new()

function init() {
    closedchan.close()
}

// A cancelCtx can be canceled. When canceled, it also cancels any children
// that implement canceler.
struct CancelCtx {
    export context: Context,
    mu: sync::Mutex,
    done_field: atomic::Value,
    children: {Canceler: struct {}},
    err_field: atomic::Value,
    cause: Error,
}

export function (self_recv: CancelCtx).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (c: &CancelCtx).value(key: any) -> any {
    if key == &cancel_ctx_key {
        return c
    }
    return value(c.context, key)
}

export function (mutable c: &CancelCtx).done() -> Channel<struct {}> {
    let mutable d = c.done_field.load()
    if d != nil {
        return assert_as<Channel<struct {}>>(d)
    }
    c.mu.lock()
    defer c.mu.unlock()
    d = c.done_field.load()
    if d == nil {
        d = Channel<struct {}>::new()
        c.done_field.store(d)
    }
    return assert_as<Channel<struct {}>>(d)
}

export function (mutable c: &CancelCtx).err() -> Error {
    {
        let err = c.err_field.load()
        if err != nil {
            c.done().receive()
            return assert_as<Error>(err)
        }
    }
    return nil
}

// CancelCtx.propagate_cancel arranges for child to be canceled when parent is.
// It sets the parent context of cancelCtx.
function (mutable c: &CancelCtx).propagate_cancel(parent: Context, child: Canceler) {
    c.context = parent
    let done = parent.done()
    if done == nil {
        return
    }
    wait race {
        done.receive() => {
            child.cancel(false, parent.err(), cause(parent))
            return
        }
        _ => {
        }
    }
    {
        let (mutable p, ok) = parent_cancel_ctx(parent)
        if ok {
            p.mu.lock()
            {
                let err = p.err_field.load()
                if err != nil {
                    child.cancel(false, assert_as<Error>(err), p.cause)
                } else {
                    if p.children == nil {
                        p.children = ({Canceler: struct {}})::new()
                    }
                    p.children[child] = struct {}
                }
            }
            p.mu.unlock()
            return
        }
    }
    {
        let (a, ok) = try_as<AfterFuncer>(parent)
        if ok {
            c.mu.lock()
            let stop = a.after_func(function() {
                child.cancel(false, parent.err(), cause(parent))
            })
            c.context = StopCtx { context: parent, stop: stop }
            c.mu.unlock()
            return
        }
    }
    goroutines.add(1)
    concurrently { function() {
        wait race {
            parent.done().receive() => {
                child.cancel(false, parent.err(), cause(parent))
            }
            child.done().receive() => {
            }
        }
    }() }
}

interface Stringer {
    function string() -> string
}

function context_name(c: Context) -> string {
    {
        let (s, ok) = try_as<Stringer>(c)
        if ok {
            return s.string()
        }
    }
    return reflectlite::type_of(c).string()
}

export function (c: &CancelCtx).string() -> string {
    return context_name(c.context) + ".WithCancel"
}

// CancelCtx.cancel closes c.done, cancels each of c's children, and, if
// removeFromParent is true, removes c from its parent's children.
// cancel sets c.cause to cause if this is the first time c is canceled.
function (mutable c: &CancelCtx).cancel(remove_from_parent: boolean, err: Error, mutable cause: Error) {
    if err == nil {
        panic("context: internal error: missing cancel error")
    }
    if cause == nil {
        cause = err
    }
    c.mu.lock()
    if c.err_field.load() != nil {
        c.mu.unlock()
        return
    }
    c.err_field.store(err)
    c.cause = cause
    let (d, _) = try_as<Channel<struct {}>>(c.done_field.load())
    if d == nil {
        c.done_field.store(closedchan)
    } else {
        d.close()
    }
    for child in c.children.keys() {
        child.cancel(false, err, cause)
    }
    c.children = nil
    c.mu.unlock()
    if remove_from_parent {
        remove_child(c.context, c)
    }
}

// without_cancel returns a derived context that points to the parent context
// and is not canceled when parent is canceled.
// The returned context returns no Deadline or Err, and its Done channel is nil.
// Calling `cause` on the returned context returns nil.
export function without_cancel(parent: Context) -> Context {
    if parent == nil {
        panic("cannot create context from nil parent")
    }
    return WithoutCancelCtx { c: parent }
}

struct WithoutCancelCtx {
    c: Context,
}

export function (WithoutCancelCtx).deadline() -> (time::Time, boolean) {
    let deadline = time::Time {}
    let ok: boolean = false
    return (deadline, ok)
}

export function (WithoutCancelCtx).done() -> Channel<struct {}> {
    return nil
}

export function (WithoutCancelCtx).err() -> Error {
    return nil
}

export function (c: WithoutCancelCtx).value(key: any) -> any {
    return value(c, key)
}

export function (c: WithoutCancelCtx).string() -> string {
    return context_name(c.c) + ".WithoutCancel"
}

// with_deadline returns a derived context that points to the parent context
// but has the deadline adjusted to be no later than d. If the parent's
// deadline is already earlier than d, WithDeadline(parent, d) is semantically
// equivalent to parent. The returned `Context.done` channel is closed when
// the deadline expires, when the returned cancel function is called,
// or when the parent context's Done channel is closed, whichever happens first.
// Canceling this context releases resources associated with it, so code should
// call cancel as soon as the operations running in this `Context` complete.
export function with_deadline(parent: Context, d: time::Time) -> (Context, CancelFunc) {
    return with_deadline_cause(parent, d, nil)
}

// with_deadline_cause behaves like `with_deadline` but also sets the cause of the
// returned Context when the deadline is exceeded. The returned `CancelFunc` does
// not set the cause.
export function with_deadline_cause(parent: Context, d: time::Time, cause: Error) -> (Context, CancelFunc) {
    if parent == nil {
        panic("cannot create context from nil parent")
    }
    {
        let (cur, ok) = parent.deadline()
        if ok and cur.before(d) {
            return with_cancel(parent)
        }
    }
    let mutable c = &TimerCtx { deadline_field: d }
    c.cancel_ctx.propagate_cancel(parent, c)
    let dur = time::until(d)
    if dur <= 0 {
        c.cancel(true, deadline_exceeded, cause)
        return (c, function() {
            c.cancel(false, canceled, nil)
        })
    }
    c.cancel_ctx.mu.lock()
    defer c.cancel_ctx.mu.unlock()
    if c.cancel_ctx.err_field.load() == nil {
        c.timer = time::after_func(dur, function() {
            c.cancel(true, deadline_exceeded, cause)
        })
    }
    return (c, function() {
        c.cancel(true, canceled, nil)
    })
}

// A timerCtx carries a timer and a deadline. It embeds a cancelCtx to
// implement Done and Err. It implements cancel by stopping its timer then
// delegating to cancelCtx.cancel.
struct TimerCtx {
    export cancel_ctx: CancelCtx,
    timer: &time::Timer,
    deadline_field: time::Time,
}

export function (self_recv: &TimerCtx).done() -> Channel<struct {}> {
    return self_recv.cancel_ctx.done()
}

export function (self_recv: &TimerCtx).err() -> Error {
    return self_recv.cancel_ctx.err()
}

export function (self_recv: &TimerCtx).value(key: any) -> any {
    return self_recv.cancel_ctx.value(key)
}

function (self_recv: &TimerCtx).propagate_cancel(parent: Context, child: Canceler) {
    self_recv.cancel_ctx.propagate_cancel(parent, child)
}

export function (c: &TimerCtx).deadline() -> (time::Time, boolean) {
    return (c.deadline_field, true)
}

export function (c: &TimerCtx).string() -> string {
    return context_name(c.cancel_ctx.context) + ".WithDeadline(" + c.deadline_field.string() + " [" + time::until(c.deadline_field).string() + "])"
}

function (mutable c: &TimerCtx).cancel(remove_from_parent: boolean, err: Error, cause: Error) {
    c.cancel_ctx.cancel(false, err, cause)
    if remove_from_parent {
        remove_child(c.cancel_ctx.context, c)
    }
    c.cancel_ctx.mu.lock()
    if c.timer != nil {
        c.timer.stop()
        c.timer = nil
    }
    c.cancel_ctx.mu.unlock()
}

// with_timeout returns WithDeadline(parent, time.Now().Add(timeout)).
// Canceling this context releases resources associated with it, so code should
// call cancel as soon as the operations running in this `Context` complete:
// func slowOperationWithTimeout(ctx context.Context) (Result, error) {
// ctx, cancel := context.WithTimeout(ctx, 100*time.Millisecond)
// defer cancel()  // releases resources if slowOperation completes before timeout elapses
// return slowOperation(ctx)
// }
export function with_timeout(parent: Context, timeout: time::Duration) -> (Context, CancelFunc) {
    return with_deadline(parent, time::now().add(timeout))
}

// with_timeout_cause behaves like `with_timeout` but also sets the cause of the
// returned Context when the timeout expires. The returned `CancelFunc` does
// not set the cause.
export function with_timeout_cause(parent: Context, timeout: time::Duration, cause: Error) -> (Context, CancelFunc) {
    return with_deadline_cause(parent, time::now().add(timeout), cause)
}

// with_value returns a derived context that points to the parent Context.
// In the derived context, the value associated with key is val.
// Use context Values only for request-scoped data that transits processes and
// APIs, not for passing optional parameters to functions.
// The provided key must be comparable and should not be of type
// string or any other built-in type to avoid collisions between
// packages using context. Users of WithValue should define their own
// types for keys. To avoid allocating when assigning to an
// interface{}, context keys often have concrete type
// struct{}. Alternatively, exported context key variables' static
// type should be a pointer or interface.
export function with_value(parent: Context, key: any, val: any) -> Context {
    if parent == nil {
        panic("cannot create context from nil parent")
    }
    if key == nil {
        panic("nil key")
    }
    if not reflectlite::type_of(key).comparable() {
        panic("key is not comparable")
    }
    return &ValueCtx { context: parent, key: key, val: val }
}

// A valueCtx carries a key-value pair. It implements Value for that key and
// delegates all other calls to the embedded Context.
struct ValueCtx {
    export context: Context,
    key: any,
    val: any,
}

export function (self_recv: ValueCtx).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (self_recv: ValueCtx).done() -> Channel<struct {}> {
    return self_recv.context.done()
}

export function (self_recv: ValueCtx).err() -> Error {
    return self_recv.context.err()
}

// stringify tries a bit to stringify v, without using fmt, since we don't
// want context depending on the unicode tables. This is only used by
// *valueCtx.String().
function stringify(v: any) -> string {
    when v is {
        Stringer as s => {
            return s.string()
        }
        string as s => {
            return s
        }
        nil => {
            return "<nil>"
        }
    }
    return reflectlite::type_of(v).string()
}

export function (c: &ValueCtx).string() -> string {
    return context_name(c.context) + ".WithValue(" + stringify(c.key) + ", " + stringify(c.val) + ")"
}

export function (c: &ValueCtx).value(key: any) -> any {
    if c.key == key {
        return c.val
    }
    return value(c.context, key)
}

function value(mutable c: Context, key: any) -> any {
    loop {
        when c is {
            &ValueCtx as ctx => {
                if key == ctx.key {
                    return ctx.val
                }
                c = ctx.context
            }
            &CancelCtx as ctx => {
                if key == &cancel_ctx_key {
                    return c
                }
                c = ctx.context
            }
            WithoutCancelCtx as ctx => {
                if key == &cancel_ctx_key {
                    return nil
                }
                c = ctx.c
            }
            &TimerCtx as ctx => {
                if key == &cancel_ctx_key {
                    return &ctx.cancel_ctx
                }
                c = ctx.cancel_ctx.context
            }
            BackgroundCtx | TodoCtx => {
                return nil
            }
            _ => {
                return c.value(key)
            }
        }
    }
}
