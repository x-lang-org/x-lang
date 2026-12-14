// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51219b.dir/a.x
module a

export struct Interaction<DataT: InteractionDataConstraint> {}

export interface InteractionDataConstraint = [byte] | UserCommandInteractionData

export struct UserCommandInteractionData {
    export resolved_interaction_with_options: ResolvedInteractionWithOptions,
}

struct ResolvedInteractionWithOptions {
    export resolved: Resolved,
}

export struct Resolved {
    export users: ResolvedData<User>,
}

export type ResolvedData<T: ResolvedDataConstraint> = {uint64: T}

export interface ResolvedDataConstraint = User | Message

export struct User {}

export struct Message {
    export interaction: &Interaction<[byte]>,
}
