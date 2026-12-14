// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/mud_test.go
module trace

import math
import math.rand
import testing

export function test_mud(mutable t: &testing::T) {
    let mutable rnd = rand::new(rand::new_source(42))
    let mutable mass = 0.0
    let mutable mud = Mud {}
    {
        let mutable i = 0
        while i < 100 {
            let area = rnd.float64()
            let l = rnd.float64()
            let mutable r = rnd.float64()
            if rnd.intn(10) == 0 {
                r = l
            }
            t.common.log(l, r, area)
            mud.add(l, r, area)
            mass += area
            let mutable hmass = 0.0
            for val in mud.hist {
                hmass += val
            }
            if not aeq(mass, hmass) {
                t.common.fatalf("want mass %g, got %g", mass, hmass)
            }
            {
                let mutable j = 0.0
                while j < mass {
                    mud.set_track_mass(j)
                    let (l, u, ok) = mud.approx_inv_cumulative_sum()
                    let (inv, ok2) = mud.inv_cumulative_sum(j)
                    if not ok or not ok2 {
                        t.common.fatalf("inverse cumulative sum failed: approx %v, exact %v", ok, ok2)
                    }
                    if not (l <= inv and inv < u) {
                        t.common.fatalf("inverse(%g) = %g, not ∈ [%g, %g)", j, inv, l, u)
                    }
                    j += mass * 0.099
                }
            }
            i += 1
        }
    }
}

export function test_mud_tracking(mutable t: &testing::T) {
    let mutable rnd = rand::new(rand::new_source(42))
    const UNIFORMS = 100
    {
        let mutable track_mass = 0.0
        while track_mass < UNIFORMS {
            let mutable mud = Mud {}
            let mutable mass = 0.0
            mud.set_track_mass(track_mass)
            {
                let mutable i = 0
                while i < UNIFORMS {
                    let area = rnd.float64()
                    let mutable l = rnd.float64()
                    let r = rnd.float64()
                    mud.add(l, r, area)
                    mass += area
                    let mutable u: float = 0.0
                    let mutable ok: boolean = false
                    (l, u, ok) = mud.approx_inv_cumulative_sum()
                    let (inv, ok2) = mud.inv_cumulative_sum(track_mass)
                    if mass < track_mass {
                        if ok {
                            t.common.errorf("approx(%g) = [%g, %g), but mass = %g", track_mass, l, u, mass)
                        }
                        if ok2 {
                            t.common.errorf("exact(%g) = %g, but mass = %g", track_mass, inv, mass)
                        }
                    } else {
                        if not ok {
                            t.common.errorf("approx(%g) failed, but mass = %g", track_mass, mass)
                        }
                        if not ok2 {
                            t.common.errorf("exact(%g) failed, but mass = %g", track_mass, mass)
                        }
                        if ok and ok2 and not (l <= inv and inv < u) {
                            t.common.errorf("inverse(%g) = %g, not ∈ [%g, %g)", track_mass, inv, l, u)
                        }
                    }
                    i += 1
                }
            }
            track_mass += UNIFORMS / 50
        }
    }
}

// aeq returns true if x and y are equal up to 8 digits (1 part in 100
// million).
// TODO(amedee) dup of gc_test.go
function aeq(mutable x: float, mutable y: float) -> boolean {
    if x < 0 and y < 0 {
        (x, y) = (-x, -y)
    }
    const DIGITS = 8
    let factor = 1 - math::pow(10, -DIGITS + 1)
    return x * factor <= y and y * factor <= x
}
