// Copyright 2016 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package iterator provides support for standard Google API iterators.
// See https://github.com/GoogleCloudPlatform/gcloud-golang/wiki/Iterator-Guidelines.

module iterator

import errors
import fmt
import reflect

// Done is returned by an iterator's Next method when the iteration is
// complete; when there are no more items to return.
export let done = errors::new("no more items in iterator")

// We don't support mixed calls to Next and NextPage because they play
// with the paging state in incompatible ways.
let err_mixed = errors::new("iterator: Next and NextPage called on same iterator")

// PageInfo contains information about an iterator's paging state.
export struct PageInfo {
    export token: string `json:"Token" xml:"Token,xdefault"`,
    export max_size: integer `json:"MaxSize" xml:"MaxSize,xdefault"`,
    err: Error,
    at_end: boolean,
    fetch: (page_size: integer, page_token: string) -> (string, Error),
    buf_len: () -> integer,
    take_buf: () -> any,
    next_called: boolean,
    next_page_called: boolean,
}

// NewPageInfo exposes internals for iterator implementations.
// It is not a stable interface.
export let new_page_info_1 = new_page_info

// newPageInfo creates and returns a PageInfo and a next func. If an iterator can
// support paging, its iterator-creating method should call this. Each time the
// iterator's Next is called, it should call the returned next fn to determine
// whether a next item exists, and if so it should pop an item from the buffer.
//
// The fetch, bufLen and takeBuf arguments provide access to the iterator's
// internal slice of buffered items. They behave as described in PageInfo, above.
//
// The return value is the PageInfo.next method bound to the returned PageInfo value.
// (Returning it avoids exporting PageInfo.next.)
//
// Note: the returned PageInfo and next fn do not remove items from the buffer.
// It is up to the iterator using these to remove items from the buffer:
// typically by performing a pop in its Next. If items are not removed from the
// buffer, memory may grow unbounded.
function new_page_info(fetch: (integer, string) -> (string, Error), buf_len: () -> integer, take_buf: () -> any) -> (&PageInfo, () -> Error) {
    let mutable pi: &PageInfo = nil
    _ = pi
    pi = &PageInfo { fetch: fetch, buf_len: buf_len, take_buf: take_buf }
    return (pi, pi.next)
}

// Remaining returns the number of items available before the iterator makes another API call.
export function (pi: &PageInfo).remaining() -> integer {
    return pi.buf_len()
}

// next provides support for an iterator's Next function. An iterator's Next
// should return the error returned by next if non-nil; else it can assume
// there is at least one item in its buffer, and it should return that item and
// remove it from the buffer.
function (mutable pi: &PageInfo).next() -> Error {
    pi.next_called = true
    if pi.err != nil {
        return pi.err
    }
    if pi.next_page_called {
        pi.err = err_mixed
        return pi.err
    }
    while (pi.buf_len() == 0) and not pi.at_end {
        {
            let err = pi.fill(pi.max_size)
            if err != nil {
                pi.err = err
                return pi.err
            }
        }
        if pi.token == "" {
            pi.at_end = true
        }
    }
    if pi.buf_len() == 0 {
        pi.err = done
    }
    return pi.err
}

// Call the service to fill the buffer, using size and pi.Token. Set pi.Token to the
// next-page token returned by the call.
// If fill returns a non-nil error, the buffer will be empty.
function (mutable pi: &PageInfo).fill(size: integer) -> Error {
    let (tok, err) = pi.fetch(size, pi.token)
    if err != nil {
        pi.take_buf()
        return err
    }
    pi.token = tok
    return nil
}

// Pageable is implemented by iterators that support paging.
export interface Pageable {
    function page_info() -> &PageInfo
}

// Pager supports retrieving iterator items a page at a time.
export struct Pager {
    page_info: &PageInfo,
    page_size: integer,
}

// NewPager returns a pager that uses iter. Calls to its NextPage method will
// obtain exactly pageSize items, unless fewer remain. The pageToken argument
// indicates where to start the iteration. Pass the empty string to start at
// the beginning, or pass a token retrieved from a call to Pager.NextPage.
//
// If you use an iterator with a Pager, you must not call Next on the iterator.
export function new_pager(iter: Pageable, page_size: integer, page_token: string) -> &Pager {
    let mutable p = &Pager { page_info: iter.page_info(), page_size: page_size }
    p.page_info.token = page_token
    if page_size <= 0 {
        p.page_info.err = errors::new("iterator: page size must be positive")
    }
    return p
}

// NextPage retrieves a sequence of items from the iterator and appends them
// to slicep, which must be a pointer to a slice of the iterator's item type.
// Exactly p.pageSize items will be appended, unless fewer remain.
//
// The first return value is the page token to use for the next page of items.
// If empty, there are no more pages. Aside from checking for the end of the
// iteration, the returned page token is only needed if the iteration is to be
// resumed a later time, in another context (possibly another process).
//
// The second return value is non-nil if an error occurred. It will never be
// the special iterator sentinel value Done. To recognize the end of the
// iteration, compare nextPageToken to the empty string.
//
// It is possible for NextPage to return a single zero-length page along with
// an empty page token when there are no more items in the iteration.
export function (mutable p: &Pager).next_page(slicep: any) -> (string, Error) {
    p.page_info.next_page_called = true
    if p.page_info.err != nil {
        return ("", p.page_info.err)
    }
    if p.page_info.next_called {
        p.page_info.err = err_mixed
        return ("", p.page_info.err)
    }
    if p.page_info.buf_len() > 0 {
        return ("", errors::new("must call NextPage with an empty buffer"))
    }
    let want_slice_type = reflect::ptr_to(reflect::value_of(p.page_info.take_buf()).type())
    if slicep == nil {
        return ("", errors::new("nil passed to Pager.NextPage"))
    }
    let vslicep = reflect::value_of(slicep)
    if vslicep.type() != want_slice_type {
        return ("", fmt::errorf("slicep should be of type %s, got %T", want_slice_type, slicep))
    }
    while p.page_info.buf_len() < p.page_size {
        {
            let err_1 = p.page_info.fill(p.page_size - p.page_info.buf_len())
            if err_1 != nil {
                p.page_info.err = err_1
                return ("", p.page_info.err)
            }
        }
        if p.page_info.token == "" {
            break
        }
    }
    let e = vslicep.elem()
    e.set(reflect::append_slice(e, reflect::value_of(p.page_info.take_buf())))
    return (p.page_info.token, nil)
}
