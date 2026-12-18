module css_parser

import fmt
import math
import strconv
import strings
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"

function (p: &Parser).try_to_reduce_calc_expression(token: css_ast::Token) -> css_ast::Token {
    {
        let mutable term = try_to_parse_calc_term(*token.children)
        if term != nil {
            let mutable whitespace = css_ast::WHITESPACE_BEFORE | css_ast::WHITESPACE_AFTER
            if p.options.minify_whitespace {
                whitespace = 0
            }
            term = term.partially_simplify()
            {
                let (mutable result, ok) = term.convert_to_token(whitespace)
                if ok {
                    if result.kind == css_lexer::T_OPEN_PAREN {
                        result.kind = css_lexer::T_FUNCTION
                        result.text = "calc"
                    }
                    return result
                }
            }
        }
    }
    return token
}

// See: https://www.w3.org/TR/css-values-4/#calc-internal
interface CalcTerm {
    private function convert_to_token(whitespace: css_ast::WhitespaceFlags) -> (css_ast::Token, boolean)
    private function partially_simplify() -> CalcTerm
}

struct CalcSum {
    terms: [CalcTerm],
}

struct CalcProduct {
    terms: [CalcTerm],
}

struct CalcNegate {
    term: CalcTerm,
}

struct CalcInvert {
    term: CalcTerm,
}

struct CalcNumeric {
    unit: string,
    number: float,
}

struct CalcValue {
    token: css_ast::Token,
    is_invalid_plus_or_minus: boolean,
}

function float_to_string_for_calc(a: float) -> (string, boolean) {
    if math::is_nan(a) or math::is_inf(a, 0) {
        return ("", false)
    }
    let mutable text = fmt::sprintf("%.05f", a)
    while text[text.length() - 1] == '0' {
        text = text[..<text.length() - 1]
    }
    if text[text.length() - 1] == '.' {
        text = text[..<text.length() - 1]
    }
    if strings::has_prefix(text, "0.") {
        text = text[1..]
    } else if strings::has_prefix(text, "-0.") {
        text = "-" + text[2..]
    }
    {
        let (number, err) = strconv::parse_float(text, 64)
        if (err != nil) or (number != a) {
            return ("", false)
        }
    }
    return (text, true)
}

function (c: &CalcSum).convert_to_token(whitespace: css_ast::WhitespaceFlags) -> (css_ast::Token, boolean) {
    let mutable tokens = ([css_ast::Token])::with_capacity(c.terms.length() * 2)
    {
        let (product, ok) = try_as<&CalcProduct>(c.terms[0])
        if ok {
            let (token, ok_1) = product.convert_to_token(whitespace)
            if not ok_1 {
                return (css_ast::Token {}, false)
            }
            tokens = tokens.extend(*token.children)
        } else {
            let (token_1, ok_2) = c.terms[0].convert_to_token(whitespace)
            if not ok_2 {
                return (css_ast::Token {}, false)
            }
            tokens = tokens.appending(token_1)
        }
    }
    for term in c.terms[1..] {
        {
            let (negate, ok_3) = try_as<&CalcNegate>(term)
            if ok_3 {
                let (token_2, ok_4) = negate.term.convert_to_token(whitespace)
                if not ok_4 {
                    return (css_ast::Token {}, false)
                }
                tokens = tokens.appending_all([css_ast::Token { kind: css_lexer::T_DELIM_MINUS, text: "-", whitespace: css_ast::WHITESPACE_BEFORE | css_ast::WHITESPACE_AFTER }, token_2])
                continue
            }
        }
        {
            let (numeric, ok_5) = try_as<&CalcNumeric>(term)
            if ok_5 and (numeric.number < 0) {
                let mutable clone = *numeric
                clone.number = -clone.number
                let (token_3, ok_6) = clone.convert_to_token(whitespace)
                if not ok_6 {
                    return (css_ast::Token {}, false)
                }
                tokens = tokens.appending_all([css_ast::Token { kind: css_lexer::T_DELIM_MINUS, text: "-", whitespace: css_ast::WHITESPACE_BEFORE | css_ast::WHITESPACE_AFTER }, token_3])
                continue
            }
        }
        tokens = tokens.appending(css_ast::Token { kind: css_lexer::T_DELIM_PLUS, text: "+", whitespace: css_ast::WHITESPACE_BEFORE | css_ast::WHITESPACE_AFTER })
        {
            let (product_1, ok_7) = try_as<&CalcProduct>(term)
            if ok_7 {
                let (token_4, ok_8) = product_1.convert_to_token(whitespace)
                if not ok_8 {
                    return (css_ast::Token {}, false)
                }
                tokens = tokens.extend(*token_4.children)
            } else {
                let (token_5, ok_9) = term.convert_to_token(whitespace)
                if not ok_9 {
                    return (css_ast::Token {}, false)
                }
                tokens = tokens.appending(token_5)
            }
        }
    }
    return (css_ast::Token { kind: css_lexer::T_OPEN_PAREN, text: "(", children: &tokens }, true)
}

function (c: &CalcProduct).convert_to_token(whitespace: css_ast::WhitespaceFlags) -> (css_ast::Token, boolean) {
    let mutable tokens = ([css_ast::Token])::with_capacity(c.terms.length() * 2)
    let (token, ok) = c.terms[0].convert_to_token(whitespace)
    if not ok {
        return (css_ast::Token {}, false)
    }
    tokens = tokens.appending(token)
    for term in c.terms[1..] {
        {
            let (invert, ok_1) = try_as<&CalcInvert>(term)
            if ok_1 {
                let (token_1, ok_2) = invert.term.convert_to_token(whitespace)
                if not ok_2 {
                    return (css_ast::Token {}, false)
                }
                tokens = tokens.appending_all([css_ast::Token { kind: css_lexer::T_DELIM_SLASH, text: "/", whitespace: whitespace }, token_1])
                continue
            }
        }
        let (token_2, ok_3) = term.convert_to_token(whitespace)
        if not ok_3 {
            return (css_ast::Token {}, false)
        }
        tokens = tokens.appending_all([css_ast::Token { kind: css_lexer::T_DELIM_ASTERISK, text: "*", whitespace: whitespace }, token_2])
    }
    return (css_ast::Token { kind: css_lexer::T_OPEN_PAREN, text: "(", children: &tokens }, true)
}

function (c: &CalcNegate).convert_to_token(whitespace: css_ast::WhitespaceFlags) -> (css_ast::Token, boolean) {
    let (token, ok) = c.term.convert_to_token(whitespace)
    if not ok {
        return (css_ast::Token {}, false)
    }
    return (css_ast::Token { kind: css_lexer::T_OPEN_PAREN, text: "(", children: (function() -> &[css_ast::Token] { let mutable v = ([css_ast::Token]) { css_ast::Token { kind: css_lexer::T_NUMBER, text: "-1" }, css_ast::Token { kind: css_lexer::T_DELIM_SLASH, text: "*", whitespace: css_ast::WHITESPACE_BEFORE | css_ast::WHITESPACE_AFTER }, token }; return &v })() }, true)
}

function (c: &CalcInvert).convert_to_token(whitespace: css_ast::WhitespaceFlags) -> (css_ast::Token, boolean) {
    let (token, ok) = c.term.convert_to_token(whitespace)
    if not ok {
        return (css_ast::Token {}, false)
    }
    return (css_ast::Token { kind: css_lexer::T_OPEN_PAREN, text: "(", children: (function() -> &[css_ast::Token] { let mutable v = ([css_ast::Token]) { css_ast::Token { kind: css_lexer::T_NUMBER, text: "1" }, css_ast::Token { kind: css_lexer::T_DELIM_SLASH, text: "/", whitespace: css_ast::WHITESPACE_BEFORE | css_ast::WHITESPACE_AFTER }, token }; return &v })() }, true)
}

function (c: &CalcNumeric).convert_to_token(whitespace: css_ast::WhitespaceFlags) -> (css_ast::Token, boolean) {
    let (text, ok) = float_to_string_for_calc(c.number)
    if not ok {
        return (css_ast::Token {}, false)
    }
    if c.unit == "" {
        return (css_ast::Token { kind: css_lexer::T_NUMBER, text: text }, true)
    } else if c.unit == "%" {
        return (css_ast::Token { kind: css_lexer::T_PERCENTAGE, text: text + "%" }, true)
    } else {
        return (css_ast::Token { kind: css_lexer::T_DIMENSION, text: text + c.unit, unit_offset: (text.length() as uint16) }, true)
    }
}

function (c: &CalcValue).convert_to_token(whitespace: css_ast::WhitespaceFlags) -> (css_ast::Token, boolean) {
    let mutable t = c.token
    t.whitespace = 0
    return (t, true)
}

function (mutable c: &CalcSum).partially_simplify() -> CalcTerm {
    let mutable terms = ([CalcTerm])::with_capacity(c.terms.length())
    for term in c.terms {
        term = term.partially_simplify()
        {
            let (sum, ok) = try_as<&CalcSum>(term)
            if ok {
                terms = terms.extend(sum.terms)
            } else {
                terms = terms.appending(term)
            }
        }
    }
    {
        let mutable i = 0
        while i < terms.length() {
            let mutable term_1 = terms[i]
            {
                let (mutable numeric, ok_1) = try_as<&CalcNumeric>(term_1)
                if ok_1 {
                    let mutable end = i + 1
                    {
                        let mutable j = end
                        while j < terms.length() {
                            let term2 = terms[j]
                            {
                                let (numeric2, ok_2) = try_as<&CalcNumeric>(term2)
                                if ok_2 and (numeric2.unit == numeric.unit) {
                                    numeric.number += numeric2.number
                                } else {
                                    terms[end] = term2
                                    end += 1
                                }
                            }
                            j += 1
                        }
                    }
                    terms = terms[..<end]
                }
            }
            i += 1
        }
    }
    if terms.length() == 1 {
        return terms[0]
    }
    c.terms = terms
    return c
}

function (mutable c: &CalcProduct).partially_simplify() -> CalcTerm {
    let mutable terms = ([CalcTerm])::with_capacity(c.terms.length())
    for term in c.terms {
        term = term.partially_simplify()
        {
            let (product, ok) = try_as<&CalcProduct>(term)
            if ok {
                terms = terms.extend(product.terms)
            } else {
                terms = terms.appending(term)
            }
        }
    }
    for (i, term_1) in terms {
        {
            let (mutable numeric, ok_1) = try_as<&CalcNumeric>(term_1)
            if ok_1 and (numeric.unit == "") {
                let mutable end = i + 1
                {
                    let mutable j = end
                    while j < terms.length() {
                        let term2 = terms[j]
                        {
                            let (numeric2, ok_2) = try_as<&CalcNumeric>(term2)
                            if ok_2 and (numeric2.unit == "") {
                                numeric.number *= numeric2.number
                            } else {
                                terms[end] = term2
                                end += 1
                            }
                        }
                        j += 1
                    }
                }
                terms = terms[..<end]
                break
            }
        }
    }
    if terms.length() == 2 {
        {
            let (mutable first, ok_3) = try_as<&CalcNumeric>(terms[0])
            if ok_3 {
                {
                    let (mutable second, ok_4) = try_as<&CalcNumeric>(terms[1])
                    if ok_4 {
                        if first.unit == "" {
                            second.number *= first.number
                            return second
                        }
                        if second.unit == "" {
                            first.number *= second.number
                            return first
                        }
                    }
                }
            }
        }
    }
    {
        let mutable i_1 = 1
        while i_1 < terms.length() {
            {
                let (mutable numeric_1, ok_5) = try_as<&CalcNumeric>(terms[i_1])
                if ok_5 {
                    let reciprocal = 1 / numeric_1.number
                    {
                        let (multiply, ok_6) = float_to_string_for_calc(numeric_1.number)
                        if ok_6 {
                            {
                                let (divide, ok_7) = float_to_string_for_calc(reciprocal)
                                if ok_7 and (divide.length() < multiply.length()) {
                                    numeric_1.number = reciprocal
                                    terms[i_1] = &CalcInvert { term: numeric_1 }
                                }
                            }
                        }
                    }
                }
            }
            i_1 += 1
        }
    }
    if terms.length() == 1 {
        return terms[0]
    }
    c.terms = terms
    return c
}

function (mutable c: &CalcNegate).partially_simplify() -> CalcTerm {
    c.term = c.term.partially_simplify()
    {
        let (mutable numeric, ok) = try_as<&CalcNumeric>(c.term)
        if ok {
            numeric.number = -numeric.number
            return numeric
        }
    }
    {
        let (negate, ok_1) = try_as<&CalcNegate>(c.term)
        if ok_1 {
            return negate.term
        }
    }
    return c
}

function (mutable c: &CalcInvert).partially_simplify() -> CalcTerm {
    c.term = c.term.partially_simplify()
    {
        let (mutable numeric, ok) = try_as<&CalcNumeric>(c.term)
        if ok and (numeric.unit == "") {
            numeric.number = 1 / numeric.number
            return numeric
        }
    }
    {
        let (invert, ok_1) = try_as<&CalcInvert>(c.term)
        if ok_1 {
            return invert.term
        }
    }
    return c
}

function (c: &CalcNumeric).partially_simplify() -> CalcTerm {
    return c
}

function (c: &CalcValue).partially_simplify() -> CalcTerm {
    return c
}

function try_to_parse_calc_term(tokens: [css_ast::Token]) -> CalcTerm {
    let mutable terms = ([CalcTerm])::with_length(tokens.length())
    for (i, token) in tokens {
        let mutable term: CalcTerm = nil
        if (token.kind == css_lexer::T_FUNCTION) and (token.text == "var") {
            return nil
        } else if (token.kind == css_lexer::T_OPEN_PAREN) or ((token.kind == css_lexer::T_FUNCTION) and (token.text == "calc")) {
            term = try_to_parse_calc_term(*token.children)
            if term == nil {
                return nil
            }
        } else if token.kind == css_lexer::T_NUMBER {
            {
                let (number, err) = strconv::parse_float(token.text, 64)
                if err == nil {
                    term = &CalcNumeric { number: number }
                } else {
                    term = &CalcValue { token: token }
                }
            }
        } else if token.kind == css_lexer::T_PERCENTAGE {
            {
                let (number_1, err_1) = strconv::parse_float(token.percentage_value(), 64)
                if err_1 == nil {
                    term = &CalcNumeric { number: number_1, unit: "%" }
                } else {
                    term = &CalcValue { token: token }
                }
            }
        } else if token.kind == css_lexer::T_DIMENSION {
            {
                let (number_2, err_2) = strconv::parse_float(token.dimension_value(), 64)
                if err_2 == nil {
                    term = &CalcNumeric { number: number_2, unit: token.dimension_unit() }
                } else {
                    term = &CalcValue { token: token }
                }
            }
        } else if (token.kind == css_lexer::T_IDENT) and strings::equal_fold(token.text, "Infinity") {
            term = &CalcNumeric { number: math::inf(1) }
        } else if (token.kind == css_lexer::T_IDENT) and strings::equal_fold(token.text, "-Infinity") {
            term = &CalcNumeric { number: math::inf(-1) }
        } else if (token.kind == css_lexer::T_IDENT) and strings::equal_fold(token.text, "NaN") {
            term = &CalcNumeric { number: math::nan() }
        } else {
            term = &CalcValue { token: token, is_invalid_plus_or_minus: (i > 0) and ((i + 1) < tokens.length()) and ((token.kind == css_lexer::T_DELIM_PLUS) or (token.kind == css_lexer::T_DELIM_MINUS)) and ((((token.whitespace & css_ast::WHITESPACE_BEFORE) == 0) and ((tokens[i - 1].whitespace & css_ast::WHITESPACE_AFTER) == 0)) or (((token.whitespace & css_ast::WHITESPACE_AFTER) == 0) and ((tokens[i + 1].whitespace & css_ast::WHITESPACE_BEFORE) == 0))) }
        }
        terms[i] = term
    }
    let mutable first = 1
    while (first + 1) < terms.length() {
        {
            let (value, ok) = try_as<&CalcValue>(terms[first])
            if ok and ((value.token.kind == css_lexer::T_DELIM_ASTERISK) or (value.token.kind == css_lexer::T_DELIM_SLASH)) {
                let mutable last = first
                while (last + 3) < terms.length() {
                    {
                        let (value_1, ok_1) = try_as<&CalcValue>(terms[last + 2])
                        if ok_1 and ((value_1.token.kind == css_lexer::T_DELIM_ASTERISK) or (value_1.token.kind == css_lexer::T_DELIM_SLASH)) {
                            last += 2
                        } else {
                            break
                        }
                    }
                }
                let mutable product = CalcProduct { terms: ([CalcTerm])::with_length(((last - first) / 2) + 2) }
                for i_1 in 0..<product.terms.length() {
                    let mutable term_1 = terms[(first + (i_1 * 2)) - 1]
                    if (i_1 > 0) and (assert_as<&CalcValue>(terms[(first + (i_1 * 2)) - 2]).token.kind == css_lexer::T_DELIM_SLASH) {
                        term_1 = &CalcInvert { term: term_1 }
                    }
                    product.terms[i_1] = term_1
                }
                terms[first - 1] = &product
                terms = terms[..<first].extend(terms[last + 2..])
                continue
            }
        }
        first += 1
    }
    first = 1
    while (first + 1) < terms.length() {
        {
            let (value_2, ok_2) = try_as<&CalcValue>(terms[first])
            if ok_2 and not value_2.is_invalid_plus_or_minus and ((value_2.token.kind == css_lexer::T_DELIM_PLUS) or (value_2.token.kind == css_lexer::T_DELIM_MINUS)) {
                let mutable last_1 = first
                while (last_1 + 3) < terms.length() {
                    {
                        let (value_3, ok_3) = try_as<&CalcValue>(terms[last_1 + 2])
                        if ok_3 and not value_3.is_invalid_plus_or_minus and ((value_3.token.kind == css_lexer::T_DELIM_PLUS) or (value_3.token.kind == css_lexer::T_DELIM_MINUS)) {
                            last_1 += 2
                        } else {
                            break
                        }
                    }
                }
                let mutable sum = CalcSum { terms: ([CalcTerm])::with_length(((last_1 - first) / 2) + 2) }
                for i_2 in 0..<sum.terms.length() {
                    let mutable term_2 = terms[(first + (i_2 * 2)) - 1]
                    if (i_2 > 0) and (assert_as<&CalcValue>(terms[(first + (i_2 * 2)) - 2]).token.kind == css_lexer::T_DELIM_MINUS) {
                        term_2 = &CalcNegate { term: term_2 }
                    }
                    sum.terms[i_2] = term_2
                }
                terms[first - 1] = &sum
                terms = terms[..<first].extend(terms[last_1 + 2..])
                continue
            }
        }
        first += 1
    }
    if terms.length() == 1 {
        return terms[0]
    }
    return nil
}
