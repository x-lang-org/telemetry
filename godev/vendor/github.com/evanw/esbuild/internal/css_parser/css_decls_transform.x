module css_parser

import strings
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"

function turn_percent_into_number_if_shorter(mutable t: &css_ast::Token) {
    if t.kind == css_lexer::T_PERCENTAGE {
        {
            let (shifted, ok) = shift_dot(t.percentage_value(), -2)
            if ok and (shifted.length() < t.text.length()) {
                t.kind = css_lexer::T_NUMBER
                t.text = shifted
            }
        }
    }
}

// https://www.w3.org/TR/css-transforms-1/#two-d-transform-functions
// https://drafts.csswg.org/css-transforms-2/#transform-functions
function (p: &Parser).mangle_transforms(tokens: [css_ast::Token]) -> [css_ast::Token] {
    for i in 0..<tokens.length() {
        {
            let mutable token = &tokens[i]
            if token.kind == css_lexer::T_FUNCTION {
                {
                    let mutable args = *token.children
                    if css_ast::tokens_are_comma_separated(args) {
                        let n = args.length()
                        when strings::to_lower(token.text) is {
                            "matrix" => {
                                if n == 11 {
                                    let (a, b, c, d, e, f) = (args[0], args[2], args[4], args[6], args[8], args[10])
                                    if b.is_zero() and c.is_zero() and e.is_zero() and f.is_zero() {
                                        if a.equal_ignoring_whitespace(d) {
                                            token.text = "scale"
                                            *token.children = args[..<1]
                                        } else if d.is_one() {
                                            token.text = "scaleX"
                                            *token.children = args[..<1]
                                        } else if a.is_one() {
                                            token.text = "scaleY"
                                            *token.children = args[6..<7]
                                        } else {
                                            token.text = "scale"
                                            *token.children = args[..<2].appending(d)
                                        }
                                    }
                                }
                            }
                            "translate" => {
                                if n == 1 {
                                    args[0].turn_length_or_percentage_into_number_if_zero()
                                } else if n == 3 {
                                    let (tx, ty) = (&args[0], &args[2])
                                    tx.turn_length_or_percentage_into_number_if_zero()
                                    ty.turn_length_or_percentage_into_number_if_zero()
                                    if ty.is_zero() {
                                        *token.children = args[..<1]
                                    } else if tx.is_zero() {
                                        token.text = "translateY"
                                        *token.children = args[2..]
                                    }
                                }
                            }
                            "translatex" => {
                                if n == 1 {
                                    token.text = "translate"
                                    args[0].turn_length_or_percentage_into_number_if_zero()
                                }
                            }
                            "translatey" => {
                                if n == 1 {
                                    args[0].turn_length_or_percentage_into_number_if_zero()
                                }
                            }
                            "scale" => {
                                if n == 1 {
                                    turn_percent_into_number_if_shorter(&args[0])
                                } else if n == 3 {
                                    let (sx, sy) = (&args[0], &args[2])
                                    turn_percent_into_number_if_shorter(sx)
                                    turn_percent_into_number_if_shorter(sy)
                                    if sx.equal_ignoring_whitespace(*sy) {
                                        *token.children = args[..<1]
                                    } else if sy.is_one() {
                                        token.text = "scaleX"
                                        *token.children = args[..<1]
                                    } else if sx.is_one() {
                                        token.text = "scaleY"
                                        *token.children = args[2..]
                                    }
                                }
                            }
                            "scalex" => {
                                if n == 1 {
                                    turn_percent_into_number_if_shorter(&args[0])
                                }
                            }
                            "scaley" => {
                                if n == 1 {
                                    turn_percent_into_number_if_shorter(&args[0])
                                }
                            }
                            "rotate" => {
                                if n == 1 {
                                    args[0].turn_length_into_number_if_zero()
                                }
                            }
                            "rotatez" => {
                                if n == 1 {
                                    token.text = "rotate"
                                    args[0].turn_length_into_number_if_zero()
                                }
                            }
                            "skew" => {
                                if n == 1 {
                                    args[0].turn_length_into_number_if_zero()
                                } else if n == 3 {
                                    let (ax, ay) = (&args[0], &args[2])
                                    ax.turn_length_into_number_if_zero()
                                    ay.turn_length_into_number_if_zero()
                                    if ay.is_zero() {
                                        *token.children = args[..<1]
                                    }
                                }
                            }
                            "skewx" => {
                                if n == 1 {
                                    token.text = "skew"
                                    args[0].turn_length_into_number_if_zero()
                                }
                            }
                            "skewy" => {
                                if n == 1 {
                                    args[0].turn_length_into_number_if_zero()
                                }
                            }
                            "matrix3d" => {
                                if n == 31 {
                                    let mutable mask = (0 as uint32)
                                    {
                                        let mutable i_1 = 0
                                        while i_1 < 16 {
                                            {
                                                let arg = args[i_1 * 2]
                                                if arg.is_zero() {
                                                    mask |= 1 << i_1
                                                } else if arg.is_one() {
                                                    mask |= (1 << 16) << i_1
                                                }
                                            }
                                            i_1 += 1
                                        }
                                    }
                                    const ONLY_SCALE = 0b1000_0000_0000_0000_0111_1011_1101_1110
                                    if (mask & ONLY_SCALE) == ONLY_SCALE {
                                        let (sx_1, sy_1) = (args[0], args[10])
                                        if sx_1.is_one() and sy_1.is_one() {
                                            token.text = "scaleZ"
                                            *token.children = args[20..<21]
                                        } else {
                                            token.text = "scale3d"
                                            *token.children = args[0..<2].extend(args[10..<12]).appending(args[20])
                                        }
                                    }
                                }
                            }
                            "translate3d" => {
                                if n == 5 {
                                    let (tx_1, ty_1, tz) = (&args[0], &args[2], &args[4])
                                    tx_1.turn_length_or_percentage_into_number_if_zero()
                                    ty_1.turn_length_or_percentage_into_number_if_zero()
                                    tz.turn_length_into_number_if_zero()
                                    if tx_1.is_zero() and ty_1.is_zero() {
                                        token.text = "translateZ"
                                        *token.children = args[4..]
                                    }
                                }
                            }
                            "translatez" => {
                                if n == 1 {
                                    args[0].turn_length_into_number_if_zero()
                                }
                            }
                            "scale3d" => {
                                if n == 5 {
                                    let (sx_2, sy_2, sz) = (&args[0], &args[2], &args[4])
                                    turn_percent_into_number_if_shorter(sx_2)
                                    turn_percent_into_number_if_shorter(sy_2)
                                    turn_percent_into_number_if_shorter(sz)
                                    if sx_2.is_one() and sy_2.is_one() {
                                        token.text = "scaleZ"
                                        *token.children = args[4..]
                                    }
                                }
                            }
                            "scalez" => {
                                if n == 1 {
                                    turn_percent_into_number_if_shorter(&args[0])
                                }
                            }
                            "rotate3d" => {
                                if n == 7 {
                                    let (x, y, z, angle) = (&args[0], &args[2], &args[4], &args[6])
                                    angle.turn_length_into_number_if_zero()
                                    if x.is_one() and y.is_zero() and z.is_zero() {
                                        token.text = "rotateX"
                                        *token.children = args[6..]
                                    } else if x.is_zero() and y.is_one() and z.is_zero() {
                                        token.text = "rotateY"
                                        *token.children = args[6..]
                                    }
                                }
                            }
                            "rotatex" => {
                                if n == 1 {
                                    args[0].turn_length_into_number_if_zero()
                                }
                            }
                            "rotatey" => {
                                if n == 1 {
                                    args[0].turn_length_into_number_if_zero()
                                }
                            }
                            "perspective" => {
                                if n == 1 {
                                    args[0].turn_length_into_number_if_zero()
                                }
                            }
                        }
                        {
                            let mutable args_1 = *token.children
                            if args_1.length() > 0 {
                                args_1[0].whitespace &= ~css_ast::WHITESPACE_BEFORE
                                args_1[args_1.length() - 1].whitespace &= ~css_ast::WHITESPACE_AFTER
                            }
                        }
                    }
                }
            }
        }
    }
    return tokens
}
