// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/state.go
module jsontext

import errors
import iter
import math
import strconv
import strings
import unicode.utf8
import encoding.json.internal.jsonwire

// err_duplicate_name indicates that a JSON token could not be
// encoded or decoded because it results in a duplicate JSON object name.
// This error is directly wrapped within a `SyntacticError` when produced.
// The name of a duplicate JSON object member can be extracted as:
// err := ...
// serr, ok := errors.AsType[*jsontext.SyntacticError](err)
// if ok && serr.Err == jsontext.ErrDuplicateName {
// ptr := serr.JSONPointer // JSON pointer to duplicate name
// name := ptr.LastToken() // duplicate name itself
// ...
// }
// This error is only returned if `allow_duplicate_names` is false.
export let err_duplicate_name = errors::new("duplicate object member name")

// err_non_string_name indicates that a JSON token could not be
// encoded or decoded because it is not a string,
// as required for JSON object names according to RFC 8259, section 4.
// This error is directly wrapped within a `SyntacticError` when produced.
export let err_non_string_name = errors::new("object member name must be a string")

let err_missing_value = errors::new("missing value after object name")

let err_mismatch_delim = errors::new("mismatching structural token for object or array")

let err_max_depth = errors::new("exceeded max depth")

let err_invalid_namespace = errors::new("object namespace is in an invalid state")

// Per RFC 8259, section 9, implementations may enforce a maximum depth.
// Such a limit is necessary to prevent stack overflows.
const MAX_NESTING_DEPTH = 10000

struct State {
    export tokens: StateMachine,
    export names: ObjectNameStack,
    export namespaces: ObjectNamespaceStack,
}

// State.need_object_value reports whether the next token should be an object value.
// This method is used by `wrap_syntactic_error`.
function (s: &State).need_object_value() -> boolean {
    return s.tokens.last.need_object_value()
}

function (mutable s: &State).reset() {
    s.tokens.reset()
    s.names.reset()
    s.namespaces.reset()
}

// Pointer is a JSON Pointer (RFC 6901) that references a particular JSON value
// relative to the root of the top-level JSON value.
// A Pointer is a slash-separated list of tokens, where each token is
// either a JSON object name or an index to a JSON array element
// encoded as a base-10 integer value.
// It is impossible to distinguish between an array index and an object name
// (that happens to be a base-10 encoded integer) without also knowing
// the structure of the top-level JSON value that the pointer refers to.
// There is exactly one representation of a pointer to a particular value,
// so comparability of Pointer values is equivalent to checking whether
// they both point to the same value.
export type Pointer = string

// Pointer.is_valid reports whether p is a valid JSON Pointer according to RFC 6901.
// Note that the concatenation of two valid pointers produces a valid pointer.
export function (p: Pointer).is_valid() -> boolean {
    for (i, r) in p {
        when {
            r == '~' and (i + 1 == p.length() or (p[i + 1] != '0' and p[i + 1] != '1')) => {
                return false
            }
            r == '\ufffd' and not strings::has_prefix(p[i..] as string, "\ufffd") => {
                return false
            }
        }
    }
    return p.length() == 0 or p[0] == '/'
}

// Pointer.contains reports whether the JSON value that p points to
// is equal to or contains the JSON value that pc points to.
export function (p: Pointer).contains(pc: Pointer) -> boolean {
    let (suffix, ok) = strings::cut_prefix(pc as string, p as string)
    return ok and (suffix == "" or suffix[0] == '/')
}

// Pointer.parent strips off the last token and returns the remaining pointer.
// The parent of an empty Pointer is the empty string.
export function (p: Pointer).parent() -> Pointer {
    return p[..<max(strings::last_index_byte(p as string, '/'), 0)]
}

// Pointer.last_token returns the last token in the pointer.
// The last token of an empty Pointer is the empty string.
export function (p: Pointer).last_token() -> string {
    let last = p[max(strings::last_index_byte(p as string, '/'), 0)..]
    return unescape_pointer_token(strings::trim_prefix(last as string, "/"))
}

// Pointer.append_token appends a token to the end of p and returns the full pointer.
export function (p: Pointer).append_token(tok: string) -> Pointer {
    return append_escape_pointer_name((p + "/") as [byte], tok as [byte]) as Pointer
}

// Pointer.tokens returns an iterator over the reference tokens in the JSON pointer,
// from first to last.
export function (mutable p: Pointer).tokens() -> iter::Seq<string> {
    return function(yield: (string) -> boolean) {
        while p.length() > 0 {
            p = strings::trim_prefix(p as string, "/") as Pointer
            let i = min(strings::index_byte(p as string, '/') as uint, p.length() as uint)
            if not yield(unescape_pointer_token((p as string)[..<i])) {
                return
            }
            p = p[i..]
        }
    }
}

function unescape_pointer_token(mutable token: string) -> string {
    if strings::contains(token, "~") {
        token = strings::replace_all(token, "~1", "/")
        token = strings::replace_all(token, "~0", "~")
    }
    return token
}

// State.append_stack_pointer appends a JSON Pointer (RFC 6901) to the current value.
// - If where is -1, then it points to the previously processed token.
// - If where is 0, then it points to the parent JSON object or array,
// or an object member if in-between an object member key and value.
// This is useful when the position is ambiguous whether
// we are interested in the previous or next token, or
// when we are uncertain whether the next token
// continues or terminates the current object or array.
// - If where is +1, then it points to the next expected value,
// assuming that it continues the current JSON object or array.
// As a special case, if the next token is a JSON object name,
// then it points to the parent JSON object.
// Invariant: Must call s.names.copyQuotedBuffer beforehand.
function (mutable s: State).append_stack_pointer(mutable b: [byte], where: integer) -> [byte] {
    let mutable object_depth: integer = 0
    {
        let mutable i = 1
        while i < s.tokens.depth() {
            let e = s.tokens.index(i)
            let mutable array_delta = -1
            {
                let is_last = i == s.tokens.depth() - 1
                if is_last {
                    when {
                        (where < 0 and e.length() == 0) or (where == 0 and not e.need_object_value()) or (where > 0 and e.need_object_name()) => {
                            return b
                        }
                        where > 0 and e.is_array() => {
                            array_delta = 0
                        }
                    }
                }
            }
            when {
                e.is_object() => {
                    b = append_escape_pointer_name(b.appending('/'), s.names.get_unquoted(object_depth))
                    object_depth += 1
                }
                e.is_array() => {
                    b = strconv::append_uint(b.appending('/'), (e.length() + (array_delta as int64)) as uint64, 10)
                }
            }
            i += 1
        }
    }
    return b
}

function append_escape_pointer_name(mutable b: [byte], name: [byte]) -> [byte] {
    for r in name as string {
        when r is {
            '~' => {
                b = b.extend("~0")
            }
            '/' => {
                b = b.extend("~1")
            }
            _ => {
                b = utf8::append_rune(b, r)
            }
        }
    }
    return b
}

// StateMachine is a push-down automaton that validates whether
// a sequence of tokens is valid or not according to the JSON grammar.
// It is useful for both encoding and decoding.
// It is a stack where each entry represents a nested JSON object or array.
// The stack has a minimum depth of 1 where the first level is a
// virtual JSON array to handle a stream of top-level JSON values.
// The top-level virtual JSON array is special in that it doesn't require commas
// between each JSON value.
// For performance, most methods are carefully written to be inlinable.
// The zero value is a valid state machine ready for use.
struct StateMachine {
    export stack: [StateEntry],
    export last: StateEntry,
}

// StateMachine.reset resets the state machine.
// The machine always starts with a minimum depth of 1.
function (mutable m: &StateMachine).reset() {
    m.stack = m.stack[..<0]
    if m.stack.capacity() > 1 << 10 {
        m.stack = nil
    }
    m.last = STATE_TYPE_ARRAY
}

// StateMachine.depth is the current nested depth of JSON objects and arrays.
// It is one-indexed (i.e., top-level values have a depth of 1).
export function (m: StateMachine).depth() -> integer {
    return m.stack.length() + 1
}

// StateMachine.index returns a reference to the ith entry.
// It is only valid until the next push method call.
function (mutable m: &StateMachine).index(i: integer) -> &StateEntry {
    if i == m.stack.length() {
        return &m.last
    }
    return &m.stack[i]
}

// StateMachine.depth_length reports the current nested depth and
// the length of the last JSON object or array.
export function (m: StateMachine).depth_length() -> (integer, int64) {
    return (m.depth(), m.last.length())
}

// StateMachine.append_literal appends a JSON literal as the next token in the sequence.
// If an error is returned, the state is not mutated.
function (mutable m: &StateMachine).append_literal() -> Error {
    when {
        m.last.need_object_name() => {
            return err_non_string_name
        }
        not m.last.is_valid_namespace() => {
            return err_invalid_namespace
        }
        _ => {
            m.last.increment()
            return nil
        }
    }
}

// StateMachine.append_string appends a JSON string as the next token in the sequence.
// If an error is returned, the state is not mutated.
function (mutable m: &StateMachine).append_string() -> Error {
    when {
        not m.last.is_valid_namespace() => {
            return err_invalid_namespace
        }
        _ => {
            m.last.increment()
            return nil
        }
    }
}

// StateMachine.append_number appends a JSON number as the next token in the sequence.
// If an error is returned, the state is not mutated.
function (mutable m: &StateMachine).append_number() -> Error {
    return m.append_literal()
}

// StateMachine.push_object appends a JSON begin object token as next in the sequence.
// If an error is returned, the state is not mutated.
function (mutable m: &StateMachine).push_object() -> Error {
    when {
        m.last.need_object_name() => {
            return err_non_string_name
        }
        not m.last.is_valid_namespace() => {
            return err_invalid_namespace
        }
        m.stack.length() == MAX_NESTING_DEPTH => {
            return err_max_depth
        }
        _ => {
            m.last.increment()
            m.stack = m.stack.appending(m.last)
            m.last = STATE_TYPE_OBJECT
            return nil
        }
    }
}

// StateMachine.pop_object appends a JSON end object token as next in the sequence.
// If an error is returned, the state is not mutated.
function (mutable m: &StateMachine).pop_object() -> Error {
    when {
        not m.last.is_object() => {
            return err_mismatch_delim
        }
        m.last.need_object_value() => {
            return err_missing_value
        }
        not m.last.is_valid_namespace() => {
            return err_invalid_namespace
        }
        _ => {
            m.last = m.stack[m.stack.length() - 1]
            m.stack = m.stack[..<m.stack.length() - 1]
            return nil
        }
    }
}

// StateMachine.push_array appends a JSON begin array token as next in the sequence.
// If an error is returned, the state is not mutated.
function (mutable m: &StateMachine).push_array() -> Error {
    when {
        m.last.need_object_name() => {
            return err_non_string_name
        }
        not m.last.is_valid_namespace() => {
            return err_invalid_namespace
        }
        m.stack.length() == MAX_NESTING_DEPTH => {
            return err_max_depth
        }
        _ => {
            m.last.increment()
            m.stack = m.stack.appending(m.last)
            m.last = STATE_TYPE_ARRAY
            return nil
        }
    }
}

// StateMachine.pop_array appends a JSON end array token as next in the sequence.
// If an error is returned, the state is not mutated.
function (mutable m: &StateMachine).pop_array() -> Error {
    when {
        not m.last.is_array() or m.stack.length() == 0 => {
            return err_mismatch_delim
        }
        not m.last.is_valid_namespace() => {
            return err_invalid_namespace
        }
        _ => {
            m.last = m.stack[m.stack.length() - 1]
            m.stack = m.stack[..<m.stack.length() - 1]
            return nil
        }
    }
}

// StateMachine.need_indent reports whether indent whitespace should be injected.
// A zero value means that no whitespace should be injected.
// A positive value means '\n', indentPrefix, and (n-1) copies of indentBody
// should be appended to the output immediately before the next token.
export function (m: StateMachine).need_indent(next: Kind) -> integer {
    let will_end = next == '}' or next == ']'
    when {
        m.depth() == 1 => {
            return 0
        }
        m.last.length() == 0 and will_end => {
            return 0
        }
        m.last.length() == 0 or m.last.need_implicit_comma(next) => {
            return m.depth()
        }
        will_end => {
            return m.depth() - 1
        }
        _ => {
            return 0
        }
    }
}

// StateMachine.may_append_delim appends a colon or comma that may precede the next token.
export function (m: StateMachine).may_append_delim(b: [byte], next: Kind) -> [byte] {
    when {
        m.last.need_implicit_colon() => {
            return b.appending(':')
        }
        m.last.need_implicit_comma(next) and m.stack.length() != 0 => {
            return b.appending(',')
        }
        _ => {
            return b
        }
    }
}

// StateMachine.need_delim reports whether a colon or comma token should be implicitly emitted
// before the next token of the specified kind.
// A zero value means no delimiter should be emitted.
function (m: StateMachine).need_delim(next: Kind) -> byte {
    when {
        m.last.need_implicit_colon() => {
            return ':'
        }
        m.last.need_implicit_comma(next) and m.stack.length() != 0 => {
            return ','
        }
        _ => {
            return 0
        }
    }
}

// StateMachine.invalidate_disabled_namespaces marks all disabled namespaces as invalid.
// For efficiency, Marshal and Unmarshal may disable namespaces since there are
// more efficient ways to track duplicate names. However, if an error occurs,
// the namespaces in Encoder or Decoder will be left in an inconsistent state.
// Mark the namespaces as invalid so that future method calls on
// Encoder or Decoder will return an error.
export function (mutable m: &StateMachine).invalidate_disabled_namespaces() {
    for i in 0..<m.depth() {
        let mutable e = m.index(i)
        if not e.is_active_namespace() {
            e.invalidate_namespace()
        }
    }
}

// StateEntry encodes several artifacts within a single unsigned integer:
// - whether this represents a JSON object or array,
// - whether this object should check for duplicate names, and
// - how many elements are in this JSON object or array.
type StateEntry = uint64

// The type mask (1 bit) records whether this is a JSON object or array.
const STATE_TYPE_MASK: StateEntry = 0x8000_0000_0000_0000

const STATE_TYPE_OBJECT: StateEntry = 0x8000_0000_0000_0000

const STATE_TYPE_ARRAY: StateEntry = 0x0000_0000_0000_0000

// The name check mask (2 bits) records whether to update
// the namespaces for the current JSON object and
// whether the namespace is valid.
const STATE_NAMESPACE_MASK: StateEntry = 0x6000_0000_0000_0000

const STATE_DISABLE_NAMESPACE: StateEntry = 0x4000_0000_0000_0000

const STATE_INVALID_NAMESPACE: StateEntry = 0x2000_0000_0000_0000

// The count mask (61 bits) records the number of elements.
const STATE_COUNT_MASK: StateEntry = 0x1fff_ffff_ffff_ffff

const STATE_COUNT_LSB_MASK: StateEntry = 0x0000_0000_0000_0001

const STATE_COUNT_ODD: StateEntry = 0x0000_0000_0000_0001

const STATE_COUNT_EVEN: StateEntry = 0x0000_0000_0000_0000

// StateEntry.length reports the number of elements in the JSON object or array.
// Each name and value in an object entry is treated as a separate element.
export function (e: StateEntry).length() -> int64 {
    return (e & STATE_COUNT_MASK) as int64
}

// StateEntry.is_object reports whether this is a JSON object.
function (e: StateEntry).is_object() -> boolean {
    return e & STATE_TYPE_MASK == STATE_TYPE_OBJECT
}

// StateEntry.is_array reports whether this is a JSON array.
function (e: StateEntry).is_array() -> boolean {
    return e & STATE_TYPE_MASK == STATE_TYPE_ARRAY
}

// StateEntry.need_object_name reports whether the next token must be a JSON string,
// which is necessary for JSON object names.
export function (e: StateEntry).need_object_name() -> boolean {
    return e & (STATE_TYPE_MASK | STATE_COUNT_LSB_MASK) == STATE_TYPE_OBJECT | STATE_COUNT_EVEN
}

// StateEntry.need_implicit_colon reports whether a colon should occur next,
// which always occurs after JSON object names.
function (e: StateEntry).need_implicit_colon() -> boolean {
    return e.need_object_value()
}

// StateEntry.need_object_value reports whether the next token must be a JSON value,
// which is necessary after every JSON object name.
function (e: StateEntry).need_object_value() -> boolean {
    return e & (STATE_TYPE_MASK | STATE_COUNT_LSB_MASK) == STATE_TYPE_OBJECT | STATE_COUNT_ODD
}

// StateEntry.need_implicit_comma reports whether a comma should occur next,
// which always occurs after a value in a JSON object or array
// before the next value (or name).
function (e: StateEntry).need_implicit_comma(next: Kind) -> boolean {
    return not e.need_object_value() and e.length() > 0 and next != '}' and next != ']'
}

// StateEntry.increment increments the number of elements for the current object or array.
// This assumes that overflow won't practically be an issue since
// 1<<bits.OnesCount(stateCountMask) is sufficiently large.
export function (mutable e: &StateEntry).increment() {
    *e += 1
}

// StateEntry.decrement decrements the number of elements for the current object or array.
// It is the caller's responsibility to ensure that e.length > 0.
function (mutable e: &StateEntry).decrement() {
    *e -= 1
}

// StateEntry.disable_namespace disables the JSON object namespace such that the
// Encoder or Decoder no longer updates the namespace.
export function (mutable e: &StateEntry).disable_namespace() {
    *e |= STATE_DISABLE_NAMESPACE
}

// StateEntry.is_active_namespace reports whether the JSON object namespace is actively
// being updated and used for duplicate name checks.
function (e: StateEntry).is_active_namespace() -> boolean {
    return e & STATE_DISABLE_NAMESPACE == 0
}

// StateEntry.invalidate_namespace marks the JSON object namespace as being invalid.
function (mutable e: &StateEntry).invalidate_namespace() {
    *e |= STATE_INVALID_NAMESPACE
}

// StateEntry.is_valid_namespace reports whether the JSON object namespace is valid.
function (e: StateEntry).is_valid_namespace() -> boolean {
    return e & STATE_INVALID_NAMESPACE == 0
}

// ObjectNameStack is a stack of names when descending into a JSON object.
// In contrast to objectNamespaceStack, this only has to remember a single name
// per JSON object.
// This data structure may contain offsets to encodeBuffer or decodeBuffer.
// It violates clean abstraction of layers, but is significantly more efficient.
// This ensures that popping and pushing in the common case is a trivial
// push/pop of an offset integer.
// The zero value is an empty names stack ready for use.
struct ObjectNameStack {
    offsets: [integer],
    unquoted_names: [byte],
}

function (mutable ns: &ObjectNameStack).reset() {
    ns.offsets = ns.offsets[..<0]
    ns.unquoted_names = ns.unquoted_names[..<0]
    if ns.offsets.capacity() > 1 << 6 {
        ns.offsets = nil
    }
    if ns.unquoted_names.capacity() > 1 << 10 {
        ns.unquoted_names = nil
    }
}

function (ns: &ObjectNameStack).length() -> integer {
    return ns.offsets.length()
}

// ObjectNameStack.get_unquoted retrieves the ith unquoted name in the stack.
// It returns an empty string if the last object is empty.
// Invariant: Must call copyQuotedBuffer beforehand.
function (mutable ns: &ObjectNameStack).get_unquoted(i: integer) -> [byte] {
    ns.ensure_copied_buffer()
    if i == 0 {
        return ns.unquoted_names[..<ns.offsets[0]]
    } else {
        return ns.unquoted_names[ns.offsets[i - 1]..<ns.offsets[i]]
    }
}

// INVALID_OFFSET indicates that the last JSON object currently has no name.
const INVALID_OFFSET = math::MIN_INT

// ObjectNameStack.push descends into a nested JSON object.
function (mutable ns: &ObjectNameStack).push() {
    ns.offsets = ns.offsets.appending(INVALID_OFFSET)
}

// ObjectNameStack.replace_last_quoted_offset replaces the last name with the starting offset
// to the quoted name in some remote buffer. All offsets provided must be
// relative to the same buffer until copyQuotedBuffer is called.
export function (mutable ns: &ObjectNameStack).replace_last_quoted_offset(i: integer) {
    ns.offsets[ns.offsets.length() - 1] = ~i
}

// ObjectNameStack.replace_last_unquoted_name replaces the last name with the provided name.
// Invariant: Must call copyQuotedBuffer beforehand.
function (mutable ns: &ObjectNameStack).replace_last_unquoted_name(s: string) {
    ns.ensure_copied_buffer()
    let mutable start_offset: integer = 0
    if ns.offsets.length() > 1 {
        start_offset = ns.offsets[ns.offsets.length() - 2]
    }
    ns.unquoted_names = ns.unquoted_names[..<start_offset].extend(s)
    ns.offsets[ns.offsets.length() - 1] = ns.unquoted_names.length()
}

// ObjectNameStack.clear_last removes any name in the last JSON object.
// It is semantically equivalent to ns.push followed by ns.pop.
function (mutable ns: &ObjectNameStack).clear_last() {
    ns.offsets[ns.offsets.length() - 1] = INVALID_OFFSET
}

// ObjectNameStack.pop ascends out of a nested JSON object.
function (mutable ns: &ObjectNameStack).pop() {
    ns.offsets = ns.offsets[..<ns.offsets.length() - 1]
}

// ObjectNameStack.copy_quoted_buffer copies names from the remote buffer into the local names
// buffer so that there are no more offset references into the remote buffer.
// This allows the remote buffer to change contents without affecting
// the names that this data structure is trying to remember.
function (mutable ns: &ObjectNameStack).copy_quoted_buffer(b: [byte]) {
    let mutable i: integer = 0
    {
        i = ns.offsets.length() - 1
        while i >= 0 and ns.offsets[i] < 0 {
            i -= 1
            continue
            i -= 1
        }
    }
    {
        i = i + 1
        while i < ns.offsets.length() {
            if i == ns.offsets.length() - 1 and ns.offsets[i] == INVALID_OFFSET {
                if i == 0 {
                    ns.offsets[i] = 0
                } else {
                    ns.offsets[i] = ns.offsets[i - 1]
                }
                break
            }
            let mutable quoted_name = b[~ns.offsets[i]..]
            if quoted_name[0] == INVALIDATE_BUFFER_BYTE {
                quoted_name[0] = '"'
            }
            let mutable start_offset: integer = 0
            if i > 0 {
                start_offset = ns.offsets[i - 1]
            }
            {
                let n = jsonwire::consume_simple_string(quoted_name)
                if n > 0 {
                    ns.unquoted_names = ns.unquoted_names[..<start_offset].extend(quoted_name["\"".length()..<n - "\"".length()])
                } else {
                    (ns.unquoted_names, _) = jsonwire::append_unquote(ns.unquoted_names[..<start_offset], quoted_name)
                }
            }
            ns.offsets[i] = ns.unquoted_names.length()
            i += 1
        }
    }
}

function (ns: &ObjectNameStack).ensure_copied_buffer() {
    if ns.offsets.length() > 0 and ns.offsets[ns.offsets.length() - 1] < 0 {
        panic("BUG: copyQuotedBuffer not called beforehand")
    }
}

// ObjectNamespaceStack is a stack of object namespaces.
// This data structure assists in detecting duplicate names.
type ObjectNamespaceStack = [ObjectNamespace]

// ObjectNamespaceStack.reset resets the object namespace stack.
function (mutable nss: &ObjectNamespaceStack).reset() {
    if (*nss).capacity() > 1 << 10 {
        *nss = nil
    }
    *nss = (*nss)[..<0]
}

// ObjectNamespaceStack.push starts a new namespace for a nested JSON object.
function (mutable nss: &ObjectNamespaceStack).push() {
    if (*nss).capacity() > (*nss).length() {
        *nss = (*nss)[..<(*nss).length() + 1]
        nss.last().reset()
    } else {
        *nss = (*nss).appending(ObjectNamespace {})
    }
}

// ObjectNamespaceStack.last returns a pointer to the last JSON object namespace.
export function (mutable nss: ObjectNamespaceStack).last() -> &ObjectNamespace {
    return &nss[nss.length() - 1]
}

// ObjectNamespaceStack.pop terminates the namespace for a nested JSON object.
function (mutable nss: &ObjectNamespaceStack).pop() {
    *nss = (*nss)[..<(*nss).length() - 1]
}

// ObjectNamespace is the namespace for a JSON object.
// In contrast to objectNameStack, this needs to remember all names
// per JSON object.
// The zero value is an empty namespace ready for use.
struct ObjectNamespace {
    end_offsets: [uint],
    all_unquoted_names: [byte],
    map_names: {string: struct {}},
}

// ObjectNamespace.reset resets the namespace to be empty.
function (mutable ns: &ObjectNamespace).reset() {
    ns.end_offsets = ns.end_offsets[..<0]
    ns.all_unquoted_names = ns.all_unquoted_names[..<0]
    ns.map_names = nil
    if ns.end_offsets.capacity() > 1 << 6 {
        ns.end_offsets = nil
    }
    if ns.all_unquoted_names.capacity() > 1 << 10 {
        ns.all_unquoted_names = nil
    }
}

// ObjectNamespace.length reports the number of names in the namespace.
function (ns: &ObjectNamespace).length() -> integer {
    return ns.end_offsets.length()
}

// ObjectNamespace.get_unquoted retrieves the ith unquoted name in the namespace.
function (ns: &ObjectNamespace).get_unquoted(i: integer) -> [byte] {
    if i == 0 {
        return ns.all_unquoted_names[..<ns.end_offsets[0]]
    } else {
        return ns.all_unquoted_names[ns.end_offsets[i - 1]..<ns.end_offsets[i]]
    }
}

// ObjectNamespace.last_unquoted retrieves the last name in the namespace.
function (mutable ns: &ObjectNamespace).last_unquoted() -> [byte] {
    return ns.get_unquoted(ns.length() - 1)
}

// ObjectNamespace.insert_quoted inserts a name and reports whether it was inserted,
// which only occurs if name is not already in the namespace.
// The provided name must be a valid JSON string.
function (mutable ns: &ObjectNamespace).insert_quoted(mutable name: [byte], is_verbatim: boolean) -> boolean {
    if is_verbatim {
        name = name["\"".length()..<name.length() - "\"".length()]
    }
    return ns.insert(name, not is_verbatim)
}

export function (mutable ns: &ObjectNamespace).insert_unquoted(name: [byte]) -> boolean {
    return ns.insert(name, false)
}

function (mutable ns: &ObjectNamespace).insert(mutable name: [byte], quoted: boolean) -> boolean {
    let mutable all_names: [byte] = nil
    if quoted {
        (all_names, _) = jsonwire::append_unquote(ns.all_unquoted_names, name)
    } else {
        all_names = ns.all_unquoted_names.extend(name)
    }
    name = all_names[ns.all_unquoted_names.length()..]
    if ns.map_names == nil and (ns.length() > 64 or ns.all_unquoted_names.length() > 1024) {
        ns.map_names = ({string: struct {}})::new()
        let mutable start_offset: uint = 0
        for end_offset in ns.end_offsets {
            let name = ns.all_unquoted_names[start_offset..<end_offset]
            ns.map_names[name as string] = struct {}
            start_offset = end_offset
        }
    }
    if ns.map_names == nil {
        let mutable start_offset: uint = 0
        for end_offset in ns.end_offsets {
            if ns.all_unquoted_names[start_offset..<end_offset] as string == name as string {
                return false
            }
            start_offset = end_offset
        }
    } else {
        {
            let (_, ok) = ns.map_names[name as string]
            if ok {
                return false
            }
        }
        ns.map_names[name as string] = struct {}
    }
    ns.all_unquoted_names = all_names
    ns.end_offsets = ns.end_offsets.appending(ns.all_unquoted_names.length() as uint)
    return true
}

// ObjectNamespace.remove_last removes the last name in the namespace.
function (mutable ns: &ObjectNamespace).remove_last() {
    if ns.map_names != nil {
        ns.map_names.remove(ns.last_unquoted() as string)
    }
    if ns.length() - 1 == 0 {
        ns.end_offsets = ns.end_offsets[..<0]
        ns.all_unquoted_names = ns.all_unquoted_names[..<0]
    } else {
        ns.end_offsets = ns.end_offsets[..<ns.length() - 1]
        ns.all_unquoted_names = ns.all_unquoted_names[..<ns.end_offsets[ns.length() - 1]]
    }
}
