// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue7746.x
module main

const C0 = 1 << 100

const C1 = C0 * C0

const C2 = C1 * C1

const C3 = C2 * C2

const C4 = C3 * C3

const C5 = C4 * C4

const C6 = C5 * C5

const C7 = C6 * C6

const C8 = C7 * C7

const C9 = C8 * C8

const C10 = C9 * C9

const C11 = C10 * C10

const C12 = C11 * C11

const C13 = C12 * C12

const C14 = C13 * C13

const C15 = C14 * C14

const C16 = C15 * C15

const C17 = C16 * C16

const C18 = C17 * C17

const C19 = C18 * C18

const C20 = C19 * C19

const C21 = C20 * C20

const C22 = C21 * C21

const C23 = C22 * C22

const C24 = C23 * C23

const C25 = C24 * C24

const C26 = C25 * C25

const C27 = C26 * C26

const C28 = C27 * C27

const C29 = C28 * C28

const C30 = C29 * C29

const C31 = C30 * C30

const C32 = C31 * C31

const C33 = C32 * C32

const C34 = C33 * C33

const C35 = C34 * C34

const C36 = C35 * C35

const C37 = C36 * C36

const C38 = C37 * C37

const C39 = C38 * C38

const C40 = C39 * C39

const C41 = C40 * C40

const C42 = C41 * C41

const C43 = C42 * C42

const C44 = C43 * C43

const C45 = C44 * C44

const C46 = C45 * C45

const C47 = C46 * C46

const C48 = C47 * C47

const C49 = C48 * C48

const C50 = C49 * C49

const C51 = C50 * C50

const C52 = C51 * C51

const C53 = C52 * C52

const C54 = C53 * C53

const C55 = C54 * C54

const C56 = C55 * C55

const C57 = C56 * C56

const C58 = C57 * C57

const C59 = C58 * C58

const C60 = C59 * C59

const C61 = C60 * C60

const C62 = C61 * C61

const C63 = C62 * C62

const C64 = C63 * C63

const C65 = C64 * C64

const C66 = C65 * C65

const C67 = C66 * C66

const C68 = C67 * C67

const C69 = C68 * C68

const C70 = C69 * C69

const C71 = C70 * C70

const C72 = C71 * C71

const C73 = C72 * C72

const C74 = C73 * C73

const C75 = C74 * C74

const C76 = C75 * C75

const C77 = C76 * C76

const C78 = C77 * C77

const C79 = C78 * C78

const C80 = C79 * C79

const C81 = C80 * C80

const C82 = C81 * C81

const C83 = C82 * C82

const C84 = C83 * C83

const C85 = C84 * C84

const C86 = C85 * C85

const C87 = C86 * C86

const C88 = C87 * C87

const C89 = C88 * C88

const C90 = C89 * C89

const C91 = C90 * C90

const C92 = C91 * C91

const C93 = C92 * C92

const C94 = C93 * C93

const C95 = C94 * C94

const C96 = C95 * C95

const C97 = C96 * C96

const C98 = C97 * C97

const C99 = C98 * C98

const C100 = C99 * C99

function main() {
    println(C1 / C1)
    println(C2 / C2)
    println(C3 / C3)
    println(C4 / C4)
    println(C5 / C5)
    println(C6 / C6)
    println(C7 / C7)
    println(C8 / C8)
    println(C9 / C9)
    println(C10 / C10)
    println(C20 / C20)
    println(C30 / C30)
    println(C40 / C40)
    println(C50 / C50)
    println(C60 / C60)
    println(C70 / C70)
    println(C80 / C80)
    println(C90 / C90)
    println(C100 / C100)
}
