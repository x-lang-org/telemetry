// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module externalaccount

import context

struct ProgrammaticRefreshCredentialSource {
    supplier_options: SupplierOptions,
    subject_token_supplier: SubjectTokenSupplier,
    ctx: context::Context,
}

function (cs: ProgrammaticRefreshCredentialSource).credential_source_type() -> string {
    return "programmatic"
}

function (cs: ProgrammaticRefreshCredentialSource).subject_token_1() -> (string, Error) {
    return cs.subject_token_supplier.subject_token(cs.ctx, cs.supplier_options)
}
