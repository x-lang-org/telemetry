module css_parser

import strings
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"

function (p: &Parser).mangle_font_weight(mutable token: css_ast::Token) -> css_ast::Token {
    if token.kind != css_lexer::T_IDENT {
        return token
    }
    when strings::to_lower(token.text) is {
        "normal" => {
            token.text = "400"
            token.kind = css_lexer::T_NUMBER
        }
        "bold" => {
            token.text = "700"
            token.kind = css_lexer::T_NUMBER
        }
    }
    return token
}
