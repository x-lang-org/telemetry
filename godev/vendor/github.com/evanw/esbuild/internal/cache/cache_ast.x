module cache

import sync
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_parser"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_parser"
import "github.com/evanw/esbuild/internal/logger"

export struct CSSCache {
    entries: {logger::Path: &CssCacheEntry},
    mutex: sync::Mutex,
}

struct CssCacheEntry {
    source: logger::Source,
    msgs: [logger::Msg],
    ast: css_ast::AST,
    options: css_parser::Options,
}

export function (mutable c: &CSSCache).parse(log: logger::Log, source: logger::Source, options: css_parser::Options) -> css_ast::AST {
    let mutable entry = function() -> &CssCacheEntry {
        c.mutex.lock()
        defer c.mutex.unlock()
        return c.entries[source.key_path]
    }()
    if (entry != nil) and (entry.source == source) and (entry.options == options) {
        for msg in entry.msgs {
            log.add_msg(msg)
        }
        return entry.ast
    }
    let temp_log = logger::new_defer_log(logger::DEFER_LOG_ALL, log.overrides)
    let ast = css_parser::parse(temp_log, source, options)
    let msgs = temp_log.done()
    for msg_1 in msgs {
        log.add_msg(msg_1)
    }
    entry = &CssCacheEntry { source: source, options: options, ast: ast, msgs: msgs }
    c.mutex.lock()
    defer c.mutex.unlock()
    c.entries[source.key_path] = entry
    return ast
}

export struct JSONCache {
    entries: {logger::Path: &JsonCacheEntry},
    mutex: sync::Mutex,
}

struct JsonCacheEntry {
    expr: js_ast::Expr,
    msgs: [logger::Msg],
    source: logger::Source,
    options: js_parser::JSONOptions,
    ok: boolean,
}

export function (mutable c: &JSONCache).parse(log: logger::Log, source: logger::Source, options: js_parser::JSONOptions) -> (js_ast::Expr, boolean) {
    let mutable entry = function() -> &JsonCacheEntry {
        c.mutex.lock()
        defer c.mutex.unlock()
        return c.entries[source.key_path]
    }()
    if (entry != nil) and (entry.source == source) and (entry.options == options) {
        for msg in entry.msgs {
            log.add_msg(msg)
        }
        return (entry.expr, entry.ok)
    }
    let temp_log = logger::new_defer_log(logger::DEFER_LOG_ALL, log.overrides)
    let (expr, ok) = js_parser::parse_json(temp_log, source, options)
    let msgs = temp_log.done()
    for msg_1 in msgs {
        log.add_msg(msg_1)
    }
    entry = &JsonCacheEntry { source: source, options: options, expr: expr, ok: ok, msgs: msgs }
    c.mutex.lock()
    defer c.mutex.unlock()
    c.entries[source.key_path] = entry
    return (expr, ok)
}

export struct JSCache {
    entries: {logger::Path: &JsCacheEntry},
    mutex: sync::Mutex,
}

struct JsCacheEntry {
    source: logger::Source,
    msgs: [logger::Msg],
    options: js_parser::Options,
    ast: js_ast::AST,
    ok: boolean,
}

export function (mutable c: &JSCache).parse(log: logger::Log, source: logger::Source, options: js_parser::Options) -> (js_ast::AST, boolean) {
    let mutable entry = function() -> &JsCacheEntry {
        c.mutex.lock()
        defer c.mutex.unlock()
        return c.entries[source.key_path]
    }()
    if (entry != nil) and (entry.source == source) and entry.options.equal(&options) {
        for msg in entry.msgs {
            log.add_msg(msg)
        }
        return (entry.ast, entry.ok)
    }
    let temp_log = logger::new_defer_log(logger::DEFER_LOG_ALL, log.overrides)
    let (ast, ok) = js_parser::parse(temp_log, source, options)
    let msgs = temp_log.done()
    for msg_1 in msgs {
        log.add_msg(msg_1)
    }
    entry = &JsCacheEntry { source: source, options: options, ast: ast, ok: ok, msgs: msgs }
    c.mutex.lock()
    defer c.mutex.unlock()
    c.entries[source.key_path] = entry
    return (ast, ok)
}
