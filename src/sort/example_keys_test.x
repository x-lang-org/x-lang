// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sort/example_keys_test.go
module sort_test

import fmt
import sort

// A couple of type definitions to make the units clear.
type EarthMass = float

type Au = float

// A Planet defines the properties of a solar system object.
export struct Planet {
    name: string,
    mass: EarthMass,
    distance: Au,
}

// By is the type of a "less" function that defines the ordering of its Planet arguments.
export type By = (&Planet, &Planet) -> boolean

// By.sort is a method on the function type, By, that sorts the argument slice according to the function.
export function (by: By).sort(planets: [Planet]) {
    let ps = &PlanetSorter { planets: planets, by: by }
    sort::sort(ps)
}

// PlanetSorter joins a By function and a slice of Planets to be sorted.
struct PlanetSorter {
    planets: [Planet],
    by: (&Planet, &Planet) -> boolean,
}

// PlanetSorter.len is part of sort.Interface.
export function (s: &PlanetSorter).len() -> integer {
    return s.planets.length()
}

// PlanetSorter.swap is part of sort.Interface.
export function (mutable s: &PlanetSorter).swap(i: integer, j: integer) {
    (s.planets[i], s.planets[j]) = (s.planets[j], s.planets[i])
}

// PlanetSorter.less is part of sort.Interface. It is implemented by calling the "by" closure in the sorter.
export function (mutable s: &PlanetSorter).less(i: integer, j: integer) -> boolean {
    return s.by(&s.planets[i], &s.planets[j])
}

let planets: [Planet] = [Planet { name: "Mercury", mass: 0.055, distance: 0.4 }, Planet { name: "Venus", mass: 0.815, distance: 0.7 }, Planet { name: "Earth", mass: 1.0, distance: 1.0 }, Planet { name: "Mars", mass: 0.107, distance: 1.5 }]

// example_sort_keys demonstrates a technique for sorting a struct type using programmable sort criteria.
export function example_sort_keys() {
    let name = function(p1: &Planet, p2: &Planet) -> boolean {
        return p1.name < p2.name
    }
    let mass = function(p1: &Planet, p2: &Planet) -> boolean {
        return p1.mass < p2.mass
    }
    let distance = function(p1: &Planet, p2: &Planet) -> boolean {
        return p1.distance < p2.distance
    }
    let decreasing_distance = function(p1: &Planet, p2: &Planet) -> boolean {
        return distance(p2, p1)
    }
    (name as By).sort(planets)
    fmt::println("By name:", planets)
    (mass as By).sort(planets)
    fmt::println("By mass:", planets)
    (distance as By).sort(planets)
    fmt::println("By distance:", planets)
    (decreasing_distance as By).sort(planets)
    fmt::println("By decreasing distance:", planets)
}
