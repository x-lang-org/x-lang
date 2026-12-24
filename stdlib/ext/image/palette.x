// X standard library: Go image/color/palette presets (module palette)
//
// WebSafe is the 216-color web-safe palette (6x6x6 RGB cube); Plan9 is the
// 15-color Plan 9 palette from Go's image/color/palette package with the
// historical duplicate cyan entry removed.

module palette

import image

function palette_web_safe() -> [PaletteColor] {
    let mutable out: [PaletteColor] = []
    let levels = [0, 51, 102, 153, 204, 255]
    let mutable r = 0
    while r < 6 {
        let mutable g = 0
        while g < 6 {
            let mutable b = 0
            while b < 6 {
                out.push(image.palette_entry(image.rgba_color(levels[r], levels[g], levels[b], 255)))
                b += 1
            }
            g += 1
        }
        r += 1
    }
    return out
}

function palette_plan9() -> [PaletteColor] {
    let raw = [
        [0, 0, 0], [0, 0, 238], [0, 238, 0], [0, 238, 238],
        [238, 0, 0], [238, 0, 238], [238, 238, 0], [238, 238, 238],
        [119, 119, 119], [51, 102, 204], [51, 187, 102],
        [238, 102, 102], [187, 85, 187], [238, 238, 119], [255, 255, 255]]
    let mutable out: [PaletteColor] = []
    let mutable i = 0
    while i < raw.length() {
        let c = raw[i]
        out.push(image.palette_entry(image.rgba_color(c[0], c[1], c[2], 255)))
        i += 1
    }
    return out
}
