//x:build !amd64
// +build !amd64

module p

import indirect

let in = ([Algo]) { Algo { indrt: indirect::F } }
