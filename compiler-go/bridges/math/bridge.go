package math

import gmath "math"

func GoMax(x, y float64) float64   { return gmath.Max(x, y) }
func GoMin(x, y float64) float64   { return gmath.Min(x, y) }
func GoExp(x float64) float64      { return gmath.Exp(x) }
func GoFloor(x float64) float64    { return gmath.Floor(x) }
func GoCeil(x float64) float64     { return gmath.Ceil(x) }
func GoTrunc(x float64) float64    { return gmath.Trunc(x) }
func GoExp2(x float64) float64     { return gmath.Exp2(x) }
func GoHypot(p, q float64) float64 { return gmath.Hypot(p, q) }
func GoLog(x float64) float64      { return gmath.Log(x) }
