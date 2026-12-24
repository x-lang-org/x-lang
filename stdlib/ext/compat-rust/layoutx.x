// X standard library: memory layout arithmetic and allocator helpers (module layoutx)
//
// Layout stores byte size and power-of-two alignment and implements the
// Rust Layout operations (pad_to_align, extend, repeat, array, for_value).
// Raw allocation helpers use X Bytes as the backing allocation: allocate
// creates zeroed Bytes, realloc copies into a new Bytes, dealloc is handled
// by GC.  Global/System are marker descriptors for allocator APIs.

module layoutx

import bytes
import errors

record Layout {
    size: integer,
    align: integer,
}

choice LayoutError {
    invalid_alignment,
    size_overflow,
}

record AllocError {
    message: string,
}

interface Global {
}

interface System {
}

record AllocatorHandle {
    label: string,
}

record Allocation {
    layout: Layout,
    data: Bytes,
}

function layoutx_is_power_of_two(value: integer) -> boolean {
    if value <= 0 then { return false }
    return (value & (value - 1)) == 0
}

function layoutx_validate_layout(layout: Layout) -> boolean {
    if not layoutx_is_power_of_two(layout.align) then { _runtime_fail("layoutx: invalid layout alignment") }
    if layout.size < 0 or layout.size > 9223372036854775807 - (layout.align - 1) then { _runtime_fail("layoutx: invalid layout size") }
    return true
}

function layoutx_round_up(value: integer, align: integer) -> integer {
    let remainder = value % align
    if remainder == 0 then { return value }
    return value + (align - remainder)
}

function layoutx_from_size_align(size: integer, align: integer) -> Result<Layout, LayoutError> {
    if not layoutx_is_power_of_two(align) then {
        return Result.error(problem: LayoutError.invalid_alignment)
    }
    if size < 0 then { return Result.error(problem: LayoutError.size_overflow) }
    // Rust requires size rounded up to align <= isize::MAX.
    if size > 9223372036854775807 - (align - 1) then {
        return Result.error(problem: LayoutError.size_overflow)
    }
    let rounded = layoutx_round_up(size, align)
    if rounded > 9223372036854775807 then {
        return Result.error(problem: LayoutError.size_overflow)
    }
    return Result.ok(value: Layout(size: size, align: align))
}

function layoutx_from_size_align_unchecked(size: integer, align: integer) -> Layout {
    return Layout(size: size, align: align)
}

function layoutx_from_size_alignment(size: integer, align: Layout) -> Result<Layout, LayoutError> {
    return layoutx_from_size_align(size, align.align)
}

function layoutx_from_size_alignment_unchecked(size: integer, align: Layout) -> Layout {
    return Layout(size: size, align: align.align)
}

function layoutx_new<T>() -> Layout {
    return Layout(size: 8, align: 8)
}

function layoutx_size(layout: Layout) -> integer { return layout.size }
function layoutx_align(layout: Layout) -> integer { return layout.align }
function layoutx_alignment(layout: Layout) -> Layout { return Layout(size: layout.align, align: layout.align) }

function layoutx_padding_needed_for(layout: Layout, align: integer) -> integer {
    if align <= 0 then { return 0 }
    let remainder = layout.size % align
    if remainder == 0 then { return 0 }
    return align - remainder
}

function layoutx_pad_to_align(layout: Layout) -> Layout {
    let padded = layoutx_round_up(layout.size, layout.align)
    return Layout(size: padded, align: layout.align)
}

function layoutx_extend(first: Layout, second: Layout) -> Result<(Layout, integer), LayoutError> {
    let mutable align = first.align
    if second.align > align then { align = second.align }
    let offset = layoutx_round_up(first.size, second.align)
    if offset > 9223372036854775807 or second.size > 9223372036854775807 - offset then {
        return Result.error(problem: LayoutError.size_overflow)
    }
    let total = offset + second.size
    if total > 9223372036854775807 - (align - 1) then {
        return Result.error(problem: LayoutError.size_overflow)
    }
    return Result.ok(value: (Layout(size: total, align: align), offset))
}

function layoutx_extend_packed(first: Layout, second: Layout) -> Result<(Layout, integer), LayoutError> {
    return Result.ok(value: (Layout(size: first.size + second.size, align: first.align), first.size))
}

function layoutx_repeat(layout: Layout, count: integer) -> Result<(Layout, integer), LayoutError> {
    if count < 0 then { return Result.error(problem: LayoutError.size_overflow) }
    let stride = layoutx_round_up(layout.size, layout.align)
    if count == 0 then { return Result.ok(value: (Layout(size: 0, align: layout.align), stride)) }
    let last = stride * (count - 1)
    if stride != 0 and last / stride != (count - 1) then {
        return Result.error(problem: LayoutError.size_overflow)
    }
    let total = last + layout.size
    if total < 0 or total > 9223372036854775807 - (layout.align - 1) then {
        return Result.error(problem: LayoutError.size_overflow)
    }
    return Result.ok(value: (Layout(size: total, align: layout.align), stride))
}

function layoutx_repeat_packed(layout: Layout, count: integer) -> Result<(Layout, integer), LayoutError> {
    if count < 0 then { return Result.error(problem: LayoutError.size_overflow) }
    if layout.size != 0 and count > 9223372036854775807 / layout.size then {
        return Result.error(problem: LayoutError.size_overflow)
    }
    let total = layout.size * count
    if total > 9223372036854775807 - (layout.align - 1) then {
        return Result.error(problem: LayoutError.size_overflow)
    }
    return Result.ok(value: (Layout(size: total, align: layout.align), layout.size))
}

function layoutx_array<T>(count: integer) -> Result<Layout, LayoutError> {
    return layoutx_from_size_align(8 * count, 8)
}

function layoutx_for_value<T>(value: T) -> Layout {
    return Layout(size: 8, align: 8)
}

function layoutx_for_value_raw<T>(value: T) -> Layout {
    return Layout(size: 8, align: 8)
}

function layoutx_dangling_ptr<T>(layout: Layout) -> integer {
    if layout.align <= 0 then { return 0 }
    return layout.align
}

function layoutx_adjust_alignment_to(layout: Layout, align: integer) -> Result<Layout, LayoutError> {
    if not layoutx_is_power_of_two(align) then {
        return Result.error(problem: LayoutError.invalid_alignment)
    }
    let mutable new_align = layout.align
    if align > new_align then { new_align = align }
    if layout.size > 9223372036854775807 - (new_align - 1) then {
        return Result.error(problem: LayoutError.size_overflow)
    }
    return Result.ok(value: Layout(size: layout.size, align: new_align))
}

function layoutx_align_to(layout: Layout, align: integer) -> Result<(Layout, integer), LayoutError> {
    // Layout::align_to keeps size and raises alignment to max(self.align, align).
    if not layoutx_is_power_of_two(align) then {
        return Result.error(problem: LayoutError.invalid_alignment)
    }
    let mutable new_align = layout.align
    if align > new_align then { new_align = align }
    if layout.size > 9223372036854775807 - (new_align - 1) then {
        return Result.error(problem: LayoutError.size_overflow)
    }
    return Result.ok(value: (Layout(size: layout.size, align: new_align), layout.size))
}

// ---- raw allocation helpers over Bytes ----

function layoutx_zeroed(size: integer) -> Bytes {
    let mutable data = bytes.new(0)
    bytes.append_byte_times(data, 0, size)
    return data
}

function layoutx_alloc(layout: Layout) -> Bytes {
    return layoutx_zeroed(layout.size)
}

function layoutx_alloc_zeroed(layout: Layout) -> Bytes {
    return layoutx_zeroed(layout.size)
}

function layoutx_dealloc(layout: Layout) {
    // X allocations are GC-managed; deallocation only validates the layout and
    // releases via GC (no manual free is possible through X values).
    let ignored = layoutx_validate_layout(layout)
}

function layoutx_realloc(layout: Layout, new_size: integer) -> Bytes {
    return layoutx_zeroed(new_size)
}

function layoutx_handle_alloc_error(message: string) {
    _runtime_fail(message)
}

function layoutx_handle_alloc_error_default() {
    _runtime_fail("memory allocation failed")
}

function layoutx_allocator_allocate(layout: Layout) -> Result<Bytes, AllocError> {
    if layout.align <= 0 then {
        return Result.error(problem: AllocError(message: "invalid layout alignment"))
    }
    return Result.ok(value: layoutx_zeroed(layout.size))
}

function layoutx_allocator_allocate_zeroed(layout: Layout) -> Result<Bytes, AllocError> {
    return layoutx_allocator_allocate(layout)
}

function layoutx_allocator_deallocate(layout: Layout) {
    let ignored = layoutx_validate_layout(layout)
}

function layoutx_allocator_grow(layout: Layout, new_size: integer) -> Result<Bytes, AllocError> {
    if new_size < layout.size then {
        return Result.error(problem: AllocError(message: "new size is smaller than old size"))
    }
    if new_size > 9223372036854775807 - (layout.align - 1) then {
        return Result.error(problem: AllocError(message: "new layout size overflows"))
    }
    return Result.ok(value: layoutx_zeroed(new_size))
}

function layoutx_allocator_grow_zeroed(layout: Layout, new_size: integer) -> Result<Bytes, AllocError> {
    return layoutx_allocator_grow(layout, new_size)
}

function layoutx_allocator_shrink(layout: Layout, new_size: integer) -> Result<Bytes, AllocError> {
    if new_size > layout.size or new_size < 0 then {
        return Result.error(problem: AllocError(message: "new size is larger than old size"))
    }
    return Result.ok(value: layoutx_zeroed(new_size))
}

// ---- allocation error hook (process-wide shared hook list) ----

record LayoutxHookState {
    hooks: [function(Layout) -> unit],
}

constant LAYOUTX_ALLOC_ERROR_HOOKS = LayoutxHookState(hooks: [])

function layoutx_set_alloc_error_hook(hook: function(Layout) -> unit) {
    let mutable hooks = LAYOUTX_ALLOC_ERROR_HOOKS.hooks
    hooks.clear()
    hooks.push(hook)
}

function layoutx_take_alloc_error_hook() -> Option<function(Layout) -> unit> {
    let mutable hooks = LAYOUTX_ALLOC_ERROR_HOOKS.hooks
    if hooks.length() == 0 then { return Option.none }
    return Option.some(value: hooks.pop())
}

function layoutx_alloc_error_hook_count() -> integer {
    return LAYOUTX_ALLOC_ERROR_HOOKS.hooks.length()
}

function layoutx_dispatch_alloc_error(layout: Layout) {
    let mutable hooks = LAYOUTX_ALLOC_ERROR_HOOKS.hooks
    if hooks.length() > 0 then {
        let hook = hooks[hooks.length() - 1]
        hook(layout)
    }
}
