// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/draw/example_test.go
module draw_test

import fmt
import image
import image.color
import image.draw
import math

export function example_drawer_floyd_steinberg() {
    const WIDTH = 130
    const HEIGHT = 50
    let mutable im = image::new_gray(image::Rectangle { max: image::Point { x: WIDTH, y: HEIGHT } })
    {
        let mutable x = 0
        while x < WIDTH {
            {
                let mutable y = 0
                while y < HEIGHT {
                    let dist = math::sqrt(math::pow((x - WIDTH / 2) as float, 2) / 3 + math::pow((y - HEIGHT / 2) as float, 2)) / (HEIGHT / 1.5) * 255
                    let mutable gray: uint8 = 0
                    if dist > 255 {
                        gray = 255
                    } else {
                        gray = dist as uint8
                    }
                    im.set_gray(x, y, color::Gray { y: 255 - gray })
                    y += 1
                }
            }
            x += 1
        }
    }
    let pi = image::new_paletted(im.bounds(), [
        color::Gray { y: 255 }, color::Gray { y: 160 }, color::Gray { y: 70 },
        color::Gray { y: 35 }, color::Gray { y: 0 }
    ])
    draw::floyd_steinberg.draw(pi, im.bounds(), im, image::Point {})
    let shade = [" ", "░", "▒", "▓", "█"]
    for (i, p) in pi.pix {
        fmt::print(shade[p])
        if (i + 1) % WIDTH == 0 {
            fmt::print("\n")
        }
    }
}
