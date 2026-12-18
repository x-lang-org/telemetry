module js_parser

import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_lexer"
import "github.com/evanw/esbuild/internal/logger"

export function parse_global_name(log: logger::Log, source: logger::Source) -> ([string], boolean) {
    let mutable result: [string] = nil
    let mutable ok: boolean = false
    function() {
        ok = true
        defer function() {
            let r = recover()
            {
                let (_, is_lexer_panic) = try_as<js_lexer::LexerPanic>(r)
                if is_lexer_panic {
                    ok = false
                } else if r != nil {
                    panic(r)
                }
            }
        }()
        let lexer = js_lexer::new_lexer_global_name(log, source)
        result = result.appending(lexer.identifier.string)
        lexer.expect(js_lexer::T_IDENTIFIER)
        while lexer.token != js_lexer::T_END_OF_FILE {
            when lexer.token is {
                js_lexer::T_DOT => {
                    lexer.next()
                    if not lexer.is_identifier_or_keyword() {
                        lexer.expect(js_lexer::T_IDENTIFIER)
                    }
                    result = result.appending(lexer.identifier.string)
                    lexer.next()
                }
                js_lexer::T_OPEN_BRACKET => {
                    lexer.next()
                    result = result.appending(helpers::utf16_to_string(lexer.string_literal()))
                    lexer.expect(js_lexer::T_STRING_LITERAL)
                    lexer.expect(js_lexer::T_CLOSE_BRACKET)
                }
                _ => {
                    lexer.expect(js_lexer::T_DOT)
                }
            }
        }
        return
    }()
    return (result, ok)
}
