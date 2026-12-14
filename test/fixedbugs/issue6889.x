// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6889: confusing error message: ovf in mpaddxx

// X 0.0.1 — test/fixedbugs/issue6889.x
module main

const F1 = 1

const F2 = F1 * 2

const F3 = F2 * 3

const F4 = F3 * 4

const F5 = F4 * 5

const F6 = F5 * 6

const F7 = F6 * 7

const F8 = F7 * 8

const F9 = F8 * 9

const F10 = F9 * 10

const F11 = F10 * 11

const F12 = F11 * 12

const F13 = F12 * 13

const F14 = F13 * 14

const F15 = F14 * 15

const F16 = F15 * 16

const F17 = F16 * 17

const F18 = F17 * 18

const F19 = F18 * 19

const F20 = F19 * 20

const F21 = F20 * 21

const F22 = F21 * 22

const F23 = F22 * 23

const F24 = F23 * 24

const F25 = F24 * 25

const F26 = F25 * 26

const F27 = F26 * 27

const F28 = F27 * 28

const F29 = F28 * 29

const F30 = F29 * 30

const F31 = F30 * 31

const F32 = F31 * 32

const F33 = F32 * 33

const F34 = F33 * 34

const F35 = F34 * 35

const F36 = F35 * 36

const F37 = F36 * 37

const F38 = F37 * 38

const F39 = F38 * 39

const F40 = F39 * 40

const F41 = F40 * 41

const F42 = F41 * 42

const F43 = F42 * 43

const F44 = F43 * 44

const F45 = F44 * 45

const F46 = F45 * 46

const F47 = F46 * 47

const F48 = F47 * 48

const F49 = F48 * 49

const F50 = F49 * 50

const F51 = F50 * 51

const F52 = F51 * 52

const F53 = F52 * 53

const F54 = F53 * 54

const F55 = F54 * 55

const F56 = F55 * 56

const F57 = F56 * 57

const F58 = F57 * 58

const F59 = F58 * 59

const F60 = F59 * 60

const F61 = F60 * 61

const F62 = F61 * 62

const F63 = F62 * 63

const F64 = F63 * 64

const F65 = F64 * 65

const F66 = F65 * 66

const F67 = F66 * 67

const F68 = F67 * 68

const F69 = F68 * 69

const F70 = F69 * 70

const F71 = F70 * 71

const F72 = F71 * 72

const F73 = F72 * 73

const F74 = F73 * 74

const F75 = F74 * 75

const F76 = F75 * 76

const F77 = F76 * 77

const F78 = F77 * 78

const F79 = F78 * 79

const F80 = F79 * 80

const F81 = F80 * 81

const F82 = F81 * 82

const F83 = F82 * 83

const F84 = F83 * 84

const F85 = F84 * 85

const F86 = F85 * 86

const F87 = F86 * 87

const F88 = F87 * 88

const F89 = F88 * 89

const F90 = F89 * 90

const F91 = F90 * 91

const F92 = F91 * 92

const F93 = F92 * 93

const F94 = F93 * 94

const F95 = F94 * 95

const F96 = F95 * 96

const F97 = F96 * 97

const F98 = F97 * 98

const F99 = F98 * 99
