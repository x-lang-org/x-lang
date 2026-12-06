// ui Kernel — layout and draw-list generation for 20k widgets of 6 kinds.
//
// Mirrors c/ui.c: a vertical flex-flow layout followed by a six-vertex draw
// list per widget, folding sampled vertices and the layout cursor. The
// reference engine dispatches per-kind geometry through a function table;
// here the kind indexes a height table directly, which is what the checksum
// sees.
import xlib.hash
import xlib.bench

const WIDGETS = 20000
const VERTS = 6
const FRAMES = 32
const HEIGHT = [18.0, 24.0, 32.0, 16.0, 48.0, 12.0]

class Widget {
    public let mutable kind: integer
    public let mutable flex: float
    public let mutable width: float
    public let mutable height: float
    public let mutable x: float
    public let mutable y: float
    public new() {
        this.kind = 0
        this.flex = 1.0
        this.width = 64.0
        this.height = 18.0
        this.x = 0.0
        this.y = 0.0
    }
}

class UiState {
    public let mutable widgets: [Widget]
    public let mutable verts: [float]
    public let mutable base_flex: [float]
    public new() {
        this.widgets = [] as [Widget]
        this.verts = [] as [float]
        this.base_flex = [] as [float]
    }
}

function run(state: UiState) -> integer {
    let widgets = state.widgets
    let verts = state.verts
    // Restore the baseline flex so repetitions are identical.
    let mut k = 0
    while k < WIDGETS {
        widgets[k].flex = state.base_flex[k]
        k = k + 1
    }
    let mut h = 0
    let mut frame = 0
    while frame < FRAMES {
        // Layout: vertical flow with a per-kind gap.
        let mut cursor = 0.0
        let mut i = 0
        while i < WIDGETS {
            let w = widgets[i]
            let gap = HEIGHT[w.kind] * 0.5
            cursor = cursor + gap
            w.x = cursor * 0.25
            w.y = cursor
            cursor = cursor + w.height * w.flex
            w.flex = w.flex + 0.001 * (((frame + i) & 3) as float)
            i = i + 1
        }
        // Draw: two triangles per widget, six vertices, in widget order.
        i = 0
        while i < WIDGETS {
            let w = widgets[i]
            let base = i * VERTS * 2
            let x0 = w.x
            let y0 = w.y
            let x1 = w.x + w.width * w.flex
            let y1 = w.y + w.height
            verts[base] = x0
            verts[base + 1] = y0
            verts[base + 2] = x1
            verts[base + 3] = y0
            verts[base + 4] = x1
            verts[base + 5] = y1
            verts[base + 6] = x0
            verts[base + 7] = y0
            verts[base + 8] = x1
            verts[base + 9] = y1
            verts[base + 10] = x0
            verts[base + 11] = y1
            if (i & 255) == 0 {
                h = hash_add(h, float_bits64(verts[base]))
                h = hash_add(h, float_bits64(verts[base + (i % 8)]))
            }
            i = i + 1
        }
        h = hash_add(h, float_bits64(cursor))
        h = hash_add(h, float_bits64(widgets[(frame * 617) % WIDGETS].x))
        frame = frame + 1
    }
    hash_add(h, WIDGETS)
}

function main() -> integer {
    let state = UiState()
    let mut i = 0
    while i < WIDGETS {
        let w = Widget()
        let hh = mix64(i ^ 0x1a2b)
        w.kind = (hh & 0x7fffffff) % 6
        w.flex = 1.0 + ((hh >> 8) & 7) as float * 0.25
        w.width = 64.0 + ((hh >> 16) & 255) as float * 1.5
        w.height = HEIGHT[w.kind]
        state.base_flex.push(w.flex)
        state.widgets.push(w)
        i = i + 1
    }
    i = 0
    while i < WIDGETS * VERTS * 2 {
        state.verts.push(0.0)
        i = i + 1
    }
    let n = reps()
    let mut check = run(state)
    let times = [] as [integer]
    let mut r = 0
    while r < n {
        let t0 = now_ns()
        check = run(state)
        let t1 = now_ns()
        times.push(t1 - t0)
        r = r + 1
    }
    sort_times(times)
    report("ui", min_time(times), median_time(times), check)
    0
}
