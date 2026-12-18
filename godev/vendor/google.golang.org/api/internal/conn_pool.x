// Copyright 2020 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module internal

import "google.golang.org/grpc"

// ConnPool is a pool of grpc.ClientConns.
export interface ConnPool extends grpc::ClientConnInterface {
    function conn() -> &grpc::ClientConn
    function num() -> integer
    function close() -> Error
}
