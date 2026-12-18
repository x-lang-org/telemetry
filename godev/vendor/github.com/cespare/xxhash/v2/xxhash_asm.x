//x:build (amd64 || arm64) && !appengine && gc && !purego

module xxhash

// Sum64 computes the 64-bit xxHash digest of b with a zero seed.
//
//x:noescape
export extern function sum64(b: [byte]) -> uint64

//x:noescape
extern function write_blocks(d: &Digest, b: [byte]) -> integer
