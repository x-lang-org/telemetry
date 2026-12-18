module css_parser

import fmt
import math
import strconv
import strings
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"

// These names are shorter than their hex codes
let short_color_name = ({uint32: string}) { 0x000080ff: "navy", 0x008000ff: "green", 0x008080ff: "teal", 0x4b0082ff: "indigo", 0x800000ff: "maroon", 0x800080ff: "purple", 0x808000ff: "olive", 0x808080ff: "gray", 0xa0522dff: "sienna", 0xa52a2aff: "brown", 0xc0c0c0ff: "silver", 0xcd853fff: "peru", 0xd2b48cff: "tan", 0xda70d6ff: "orchid", 0xdda0ddff: "plum", 0xee82eeff: "violet", 0xf0e68cff: "khaki", 0xf0ffffff: "azure", 0xf5deb3ff: "wheat", 0xf5f5dcff: "beige", 0xfa8072ff: "salmon", 0xfaf0e6ff: "linen", 0xff0000ff: "red", 0xff6347ff: "tomato", 0xff7f50ff: "coral", 0xffa500ff: "orange", 0xffc0cbff: "pink", 0xffd700ff: "gold", 0xffe4c4ff: "bisque", 0xfffafaff: "snow", 0xfffff0ff: "ivory" }

let color_name_to_hex = ({string: uint32}) { "black": 0x000000ff, "silver": 0xc0c0c0ff, "gray": 0x808080ff, "white": 0xffffffff, "maroon": 0x800000ff, "red": 0xff0000ff, "purple": 0x800080ff, "fuchsia": 0xff00ffff, "green": 0x008000ff, "lime": 0x00ff00ff, "olive": 0x808000ff, "yellow": 0xffff00ff, "navy": 0x000080ff, "blue": 0x0000ffff, "teal": 0x008080ff, "aqua": 0x00ffffff, "orange": 0xffa500ff, "aliceblue": 0xf0f8ffff, "antiquewhite": 0xfaebd7ff, "aquamarine": 0x7fffd4ff, "azure": 0xf0ffffff, "beige": 0xf5f5dcff, "bisque": 0xffe4c4ff, "blanchedalmond": 0xffebcdff, "blueviolet": 0x8a2be2ff, "brown": 0xa52a2aff, "burlywood": 0xdeb887ff, "cadetblue": 0x5f9ea0ff, "chartreuse": 0x7fff00ff, "chocolate": 0xd2691eff, "coral": 0xff7f50ff, "cornflowerblue": 0x6495edff, "cornsilk": 0xfff8dcff, "crimson": 0xdc143cff, "cyan": 0x00ffffff, "darkblue": 0x00008bff, "darkcyan": 0x008b8bff, "darkgoldenrod": 0xb8860bff, "darkgray": 0xa9a9a9ff, "darkgreen": 0x006400ff, "darkgrey": 0xa9a9a9ff, "darkkhaki": 0xbdb76bff, "darkmagenta": 0x8b008bff, "darkolivegreen": 0x556b2fff, "darkorange": 0xff8c00ff, "darkorchid": 0x9932ccff, "darkred": 0x8b0000ff, "darksalmon": 0xe9967aff, "darkseagreen": 0x8fbc8fff, "darkslateblue": 0x483d8bff, "darkslategray": 0x2f4f4fff, "darkslategrey": 0x2f4f4fff, "darkturquoise": 0x00ced1ff, "darkviolet": 0x9400d3ff, "deeppink": 0xff1493ff, "deepskyblue": 0x00bfffff, "dimgray": 0x696969ff, "dimgrey": 0x696969ff, "dodgerblue": 0x1e90ffff, "firebrick": 0xb22222ff, "floralwhite": 0xfffaf0ff, "forestgreen": 0x228b22ff, "gainsboro": 0xdcdcdcff, "ghostwhite": 0xf8f8ffff, "gold": 0xffd700ff, "goldenrod": 0xdaa520ff, "greenyellow": 0xadff2fff, "grey": 0x808080ff, "honeydew": 0xf0fff0ff, "hotpink": 0xff69b4ff, "indianred": 0xcd5c5cff, "indigo": 0x4b0082ff, "ivory": 0xfffff0ff, "khaki": 0xf0e68cff, "lavender": 0xe6e6faff, "lavenderblush": 0xfff0f5ff, "lawngreen": 0x7cfc00ff, "lemonchiffon": 0xfffacdff, "lightblue": 0xadd8e6ff, "lightcoral": 0xf08080ff, "lightcyan": 0xe0ffffff, "lightgoldenrodyellow": 0xfafad2ff, "lightgray": 0xd3d3d3ff, "lightgreen": 0x90ee90ff, "lightgrey": 0xd3d3d3ff, "lightpink": 0xffb6c1ff, "lightsalmon": 0xffa07aff, "lightseagreen": 0x20b2aaff, "lightskyblue": 0x87cefaff, "lightslategray": 0x778899ff, "lightslategrey": 0x778899ff, "lightsteelblue": 0xb0c4deff, "lightyellow": 0xffffe0ff, "limegreen": 0x32cd32ff, "linen": 0xfaf0e6ff, "magenta": 0xff00ffff, "mediumaquamarine": 0x66cdaaff, "mediumblue": 0x0000cdff, "mediumorchid": 0xba55d3ff, "mediumpurple": 0x9370dbff, "mediumseagreen": 0x3cb371ff, "mediumslateblue": 0x7b68eeff, "mediumspringgreen": 0x00fa9aff, "mediumturquoise": 0x48d1ccff, "mediumvioletred": 0xc71585ff, "midnightblue": 0x191970ff, "mintcream": 0xf5fffaff, "mistyrose": 0xffe4e1ff, "moccasin": 0xffe4b5ff, "navajowhite": 0xffdeadff, "oldlace": 0xfdf5e6ff, "olivedrab": 0x6b8e23ff, "orangered": 0xff4500ff, "orchid": 0xda70d6ff, "palegoldenrod": 0xeee8aaff, "palegreen": 0x98fb98ff, "paleturquoise": 0xafeeeeff, "palevioletred": 0xdb7093ff, "papayawhip": 0xffefd5ff, "peachpuff": 0xffdab9ff, "peru": 0xcd853fff, "pink": 0xffc0cbff, "plum": 0xdda0ddff, "powderblue": 0xb0e0e6ff, "rosybrown": 0xbc8f8fff, "royalblue": 0x4169e1ff, "saddlebrown": 0x8b4513ff, "salmon": 0xfa8072ff, "sandybrown": 0xf4a460ff, "seagreen": 0x2e8b57ff, "seashell": 0xfff5eeff, "sienna": 0xa0522dff, "skyblue": 0x87ceebff, "slateblue": 0x6a5acdff, "slategray": 0x708090ff, "slategrey": 0x708090ff, "snow": 0xfffafaff, "springgreen": 0x00ff7fff, "steelblue": 0x4682b4ff, "tan": 0xd2b48cff, "thistle": 0xd8bfd8ff, "tomato": 0xff6347ff, "turquoise": 0x40e0d0ff, "violet": 0xee82eeff, "wheat": 0xf5deb3ff, "whitesmoke": 0xf5f5f5ff, "yellowgreen": 0x9acd32ff, "rebeccapurple": 0x663399ff }

function parse_hex(text: string) -> (uint32, boolean) {
    let mutable hex = (0 as uint32)
    for c in text {
        hex <<= 4
        when {
            ((c >= '0') and (c <= '9')) => {
                hex |= (c as uint32) - '0'
            }
            ((c >= 'a') and (c <= 'f')) => {
                hex |= (c as uint32) - ('a' - 10)
            }
            ((c >= 'A') and (c <= 'F')) => {
                hex |= (c as uint32) - ('A' - 10)
            }
            _ => {
                return (0, false)
            }
        }
    }
    return (hex, true)
}

// 0xAABBCCDD => 0xABCD
function compact_hex(v: uint32) -> uint32 {
    return ((v & 0x0FF00000) >> 12) | ((v & 0x00000FF0) >> 4)
}

// 0xABCD => 0xAABBCCDD
function expand_hex(v: uint32) -> uint32 {
    return ((v & 0xF000) << 16) | ((v & 0xFF00) << 12) | ((v & 0x0FF0) << 8) | ((v & 0x00FF) << 4) | (v & 0x000F)
}

function hex_r(v: uint32) -> integer {
    return ((v >> 24) as integer)
}

function hex_g(v: uint32) -> integer {
    return (((v >> 16) & 255) as integer)
}

function hex_b(v: uint32) -> integer {
    return (((v >> 8) & 255) as integer)
}

function hex_a(v: uint32) -> integer {
    return ((v & 255) as integer)
}

function float_to_string_for_color(a: float) -> string {
    let mutable text = fmt::sprintf("%.03f", a)
    while text[text.length() - 1] == '0' {
        text = text[..<text.length() - 1]
    }
    if text[text.length() - 1] == '.' {
        text = text[..<text.length() - 1]
    }
    return text
}

function degrees_for_angle(token: css_ast::Token) -> (float, boolean) {
    when token.kind is {
        css_lexer::T_NUMBER => {
            {
                let (value, err) = strconv::parse_float(token.text, 64)
                if err == nil {
                    return (value, true)
                }
            }
        }
        css_lexer::T_DIMENSION => {
            {
                let (value_1, err_1) = strconv::parse_float(token.dimension_value(), 64)
                if err_1 == nil {
                    when token.dimension_unit() is {
                        "deg" => {
                            return (value_1, true)
                        }
                        "grad" => {
                            return (value_1 * (360.0 / 400.0), true)
                        }
                        "rad" => {
                            return (value_1 * (180.0 / math::PI), true)
                        }
                        "turn" => {
                            return (value_1 * 360.0, true)
                        }
                    }
                }
            }
        }
    }
    return (0, false)
}

function lower_alpha_percentage_to_number(mutable token: css_ast::Token) -> css_ast::Token {
    if token.kind == css_lexer::T_PERCENTAGE {
        {
            let (value, err) = strconv::parse_float(token.text[..<token.text.length() - 1], 64)
            if err == nil {
                token.kind = css_lexer::T_NUMBER
                token.text = float_to_string_for_color(value / 100.0)
            }
        }
    }
    return token
}

// Convert newer color syntax to older color syntax for older browsers
function (p: &Parser).lower_color(mutable token: css_ast::Token) -> css_ast::Token {
    let text = token.text
    when token.kind is {
        css_lexer::T_HASH => {
            if p.options.unsupported_css_features.has(compat::HEX_RGBA) {
                when text.length() is {
                    4 => {
                        {
                            let (mutable hex, ok) = parse_hex(text)
                            if ok {
                                hex = expand_hex(hex)
                                token.kind = css_lexer::T_FUNCTION
                                token.text = "rgba"
                                let comma_token = p.comma_token()
                                token.children = (function() -> &[css_ast::Token] { let mutable v = ([css_ast::Token]) { css_ast::Token { kind: css_lexer::T_NUMBER, text: strconv::itoa(hex_r(hex)) }, comma_token, css_ast::Token { kind: css_lexer::T_NUMBER, text: strconv::itoa(hex_g(hex)) }, comma_token, css_ast::Token { kind: css_lexer::T_NUMBER, text: strconv::itoa(hex_b(hex)) }, comma_token, css_ast::Token { kind: css_lexer::T_NUMBER, text: float_to_string_for_color((hex_a(hex) as float) / 255) } }; return &v })()
                            }
                        }
                    }
                    8 => {
                        {
                            let (mutable hex_1, ok_1) = parse_hex(text)
                            if ok_1 {
                                token.kind = css_lexer::T_FUNCTION
                                token.text = "rgba"
                                let comma_token_1 = p.comma_token()
                                token.children = (function() -> &[css_ast::Token] { let mutable v = ([css_ast::Token]) { css_ast::Token { kind: css_lexer::T_NUMBER, text: strconv::itoa(hex_r(hex_1)) }, comma_token_1, css_ast::Token { kind: css_lexer::T_NUMBER, text: strconv::itoa(hex_g(hex_1)) }, comma_token_1, css_ast::Token { kind: css_lexer::T_NUMBER, text: strconv::itoa(hex_b(hex_1)) }, comma_token_1, css_ast::Token { kind: css_lexer::T_NUMBER, text: float_to_string_for_color((hex_a(hex_1) as float) / 255) } }; return &v })()
                            }
                        }
                    }
                }
            }
        }
        css_lexer::T_IDENT => {
            if (text == "rebeccapurple") and p.options.unsupported_css_features.has(compat::REBECCA_PURPLE) {
                token.kind = css_lexer::T_HASH
                token.text = "663399"
            }
        }
        css_lexer::T_FUNCTION => {
            when text is {
                "rgb" | "rgba" | "hsl" | "hsla" => {
                    if p.options.unsupported_css_features.has(compat::MODERN_RGB_HSL) {
                        let mutable args = *token.children
                        let mutable remove_alpha = false
                        let mutable add_alpha = false
                        if ((text == "hsl") or (text == "hsla")) and (args.length() > 0) {
                            {
                                let (degrees, ok_2) = degrees_for_angle(args[0])
                                if ok_2 {
                                    args[0].kind = css_lexer::T_NUMBER
                                    args[0].text = float_to_string_for_color(degrees)
                                }
                            }
                        }
                        when args.length() is {
                            3 => {
                                if args[0].kind.is_numeric() and args[1].kind.is_numeric() and args[2].kind.is_numeric() {
                                    remove_alpha = true
                                    args[0].whitespace = 0
                                    args[1].whitespace = 0
                                    let comma_token_2 = p.comma_token()
                                    token.children = (function() -> &[css_ast::Token] { let mutable v = ([css_ast::Token]) { args[0], comma_token_2, args[1], comma_token_2, args[2] }; return &v })()
                                }
                            }
                            5 => {
                                if args[0].kind.is_numeric() and (args[1].kind == css_lexer::T_COMMA) and args[2].kind.is_numeric() and (args[3].kind == css_lexer::T_COMMA) and args[4].kind.is_numeric() {
                                    remove_alpha = true
                                    break
                                }
                                if args[0].kind.is_numeric() and args[1].kind.is_numeric() and args[2].kind.is_numeric() and (args[3].kind == css_lexer::T_DELIM_SLASH) and args[4].kind.is_numeric() {
                                    add_alpha = true
                                    args[0].whitespace = 0
                                    args[1].whitespace = 0
                                    args[2].whitespace = 0
                                    let comma_token_3 = p.comma_token()
                                    token.children = (function() -> &[css_ast::Token] { let mutable v = ([css_ast::Token]) { args[0], comma_token_3, args[1], comma_token_3, args[2], comma_token_3, lower_alpha_percentage_to_number(args[4]) }; return &v })()
                                }
                            }
                            7 => {
                                if args[0].kind.is_numeric() and (args[1].kind == css_lexer::T_COMMA) and args[2].kind.is_numeric() and (args[3].kind == css_lexer::T_COMMA) and args[4].kind.is_numeric() and (args[5].kind == css_lexer::T_COMMA) and args[6].kind.is_numeric() {
                                    add_alpha = true
                                    args[6] = lower_alpha_percentage_to_number(args[6])
                                }
                            }
                        }
                        if remove_alpha {
                            if text == "rgba" {
                                token.text = "rgb"
                            } else if text == "hsla" {
                                token.text = "hsl"
                            }
                        } else if add_alpha {
                            if text == "rgb" {
                                token.text = "rgba"
                            } else if text == "hsl" {
                                token.text = "hsla"
                            }
                        }
                    }
                }
            }
        }
    }
    return token
}

function parse_color(token: css_ast::Token) -> (uint32, boolean) {
    let text = token.text
    when token.kind is {
        css_lexer::T_IDENT => {
            {
                let (hex, ok) = color_name_to_hex[strings::to_lower(text)]
                if ok {
                    return (hex, true)
                }
            }
        }
        css_lexer::T_HASH => {
            when text.length() is {
                3 => {
                    {
                        let (hex_1, ok_1) = parse_hex(text)
                        if ok_1 {
                            return ((expand_hex(hex_1) << 8) | 0xFF, true)
                        }
                    }
                }
                4 => {
                    {
                        let (hex_2, ok_2) = parse_hex(text)
                        if ok_2 {
                            return (expand_hex(hex_2), true)
                        }
                    }
                }
                6 => {
                    {
                        let (hex_3, ok_3) = parse_hex(text)
                        if ok_3 {
                            return ((hex_3 << 8) | 0xFF, true)
                        }
                    }
                }
                8 => {
                    {
                        let (hex_4, ok_4) = parse_hex(text)
                        if ok_4 {
                            return (hex_4, true)
                        }
                    }
                }
            }
        }
        css_lexer::T_FUNCTION => {
            when text is {
                "rgb" | "rgba" => {
                    let args = *token.children
                    let mutable r: css_ast::Token = css_ast::Token {}
                    let mutable g: css_ast::Token = css_ast::Token {}
                    let mutable b: css_ast::Token = css_ast::Token {}
                    let mutable a: css_ast::Token = css_ast::Token {}
                    when args.length() is {
                        3 => {
                            (r, g, b) = (args[0], args[1], args[2])
                        }
                        5 => {
                            if (args[1].kind == css_lexer::T_COMMA) and (args[3].kind == css_lexer::T_COMMA) {
                                (r, g, b) = (args[0], args[2], args[4])
                                break
                            }
                            if args[3].kind == css_lexer::T_DELIM_SLASH {
                                (r, g, b, a) = (args[0], args[1], args[2], args[4])
                            }
                        }
                        7 => {
                            if (args[1].kind == css_lexer::T_COMMA) and (args[3].kind == css_lexer::T_COMMA) and (args[5].kind == css_lexer::T_COMMA) {
                                (r, g, b, a) = (args[0], args[2], args[4], args[6])
                            }
                        }
                    }
                    {
                        let (mutable r_1, ok_5) = parse_color_byte(r, 1)
                        if ok_5 {
                            {
                                let (mutable g_1, ok_6) = parse_color_byte(g, 1)
                                if ok_6 {
                                    {
                                        let (mutable b_1, ok_7) = parse_color_byte(b, 1)
                                        if ok_7 {
                                            {
                                                let (mutable a_1, ok_8) = parse_alpha_byte(a)
                                                if ok_8 {
                                                    return ((((r_1 << 24) | (g_1 << 16) | (b_1 << 8) | a_1) as uint32), true)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                "hsl" | "hsla" => {
                    let args_1 = *token.children
                    let mutable h: css_ast::Token = css_ast::Token {}
                    let mutable s: css_ast::Token = css_ast::Token {}
                    let mutable l: css_ast::Token = css_ast::Token {}
                    let mutable a_2: css_ast::Token = css_ast::Token {}
                    when args_1.length() is {
                        3 => {
                            (h, s, l) = (args_1[0], args_1[1], args_1[2])
                        }
                        5 => {
                            if (args_1[1].kind == css_lexer::T_COMMA) and (args_1[3].kind == css_lexer::T_COMMA) {
                                (h, s, l) = (args_1[0], args_1[2], args_1[4])
                                break
                            }
                            if args_1[3].kind == css_lexer::T_DELIM_SLASH {
                                (h, s, l, a_2) = (args_1[0], args_1[1], args_1[2], args_1[4])
                            }
                        }
                        7 => {
                            if (args_1[1].kind == css_lexer::T_COMMA) and (args_1[3].kind == css_lexer::T_COMMA) and (args_1[5].kind == css_lexer::T_COMMA) {
                                (h, s, l, a_2) = (args_1[0], args_1[2], args_1[4], args_1[6])
                            }
                        }
                    }
                    {
                        let (mutable h_1, ok_9) = degrees_for_angle(h)
                        if ok_9 {
                            {
                                let (mutable s_1, ok_10) = s.fraction_for_percentage()
                                if ok_10 {
                                    {
                                        let (mutable l_1, ok_11) = l.fraction_for_percentage()
                                        if ok_11 {
                                            {
                                                let (mutable a_3, ok_12) = parse_alpha_byte(a_2)
                                                if ok_12 {
                                                    h_1 /= 360.0
                                                    let mutable t2: float = 0.0
                                                    if l_1 <= 0.5 {
                                                        t2 = l_1 * (s_1 + 1)
                                                    } else {
                                                        t2 = (l_1 + s_1) - (l_1 * s_1)
                                                    }
                                                    let t1 = (l_1 * 2) - t2
                                                    let mutable r_2 = hue_to_rgb(t1, t2, h_1 + (1.0 / 3.0))
                                                    let mutable g_2 = hue_to_rgb(t1, t2, h_1)
                                                    let mutable b_2 = hue_to_rgb(t1, t2, h_1 - (1.0 / 3.0))
                                                    return ((((r_2 << 24) | (g_2 << 16) | (b_2 << 8) | a_3) as uint32), true)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return (0, false)
}

function hue_to_rgb(t1: float, t2: float, mutable hue: float) -> uint32 {
    hue -= math::floor(hue)
    hue *= 6.0
    let mutable f: float = 0.0
    if hue < 1 {
        f = ((t2 - t1) * hue) + t1
    } else if hue < 3 {
        f = t2
    } else if hue < 4 {
        f = ((t2 - t1) * (4 - hue)) + t1
    } else {
        f = t1
    }
    let mutable i = (math::round(f * 255) as integer)
    if i < 0 {
        i = 0
    } else if i > 255 {
        i = 255
    }
    return (i as uint32)
}

function parse_alpha_byte(token: css_ast::Token) -> (uint32, boolean) {
    if token.kind == (0 as css_lexer::T) {
        return (255, true)
    }
    return parse_color_byte(token, 255)
}

function parse_color_byte(token: css_ast::Token, scale: float) -> (uint32, boolean) {
    let mutable i: integer = 0
    let mutable ok: boolean = false
    when token.kind is {
        css_lexer::T_NUMBER => {
            {
                let (f, err) = strconv::parse_float(token.text, 64)
                if err == nil {
                    i = (math::round(f * scale) as integer)
                    ok = true
                }
            }
        }
        css_lexer::T_PERCENTAGE => {
            {
                let (f_1, err_1) = strconv::parse_float(token.percentage_value(), 64)
                if err_1 == nil {
                    i = (math::round(f_1 * (255.0 / 100.0)) as integer)
                    ok = true
                }
            }
        }
    }
    if i < 0 {
        i = 0
    } else if i > 255 {
        i = 255
    }
    return ((i as uint32), ok)
}

function (p: &Parser).mangle_color(mutable token: css_ast::Token, mutable hex: uint32) -> css_ast::Token {
    if hex_a(hex) == 255 {
        token.children = nil
        {
            let (name, ok) = short_color_name[hex]
            if ok {
                token.kind = css_lexer::T_IDENT
                token.text = name
            } else {
                token.kind = css_lexer::T_HASH
                hex >>= 8
                let compact = compact_hex(hex)
                if hex == expand_hex(compact) {
                    token.text = fmt::sprintf("%03x", compact)
                } else {
                    token.text = fmt::sprintf("%06x", hex)
                }
            }
        }
    } else if not p.options.unsupported_css_features.has(compat::HEX_RGBA) {
        token.children = nil
        token.kind = css_lexer::T_HASH
        let compact_1 = compact_hex(hex)
        if hex == expand_hex(compact_1) {
            token.text = fmt::sprintf("%04x", compact_1)
        } else {
            token.text = fmt::sprintf("%08x", hex)
        }
    } else {
        token.kind = css_lexer::T_FUNCTION
        token.text = "rgba"
        let comma_token = p.comma_token()
        let index = hex_a(hex) * 4
        let mutable alpha = ALPHA_FRACTION_TABLE[index..<index + 4]
        {
            let space = strings::index_byte(alpha, ' ')
            if space != -1 {
                alpha = alpha[..<space]
            }
        }
        token.children = (function() -> &[css_ast::Token] { let mutable v = ([css_ast::Token]) { css_ast::Token { kind: css_lexer::T_NUMBER, text: strconv::itoa(hex_r(hex)) }, comma_token, css_ast::Token { kind: css_lexer::T_NUMBER, text: strconv::itoa(hex_g(hex)) }, comma_token, css_ast::Token { kind: css_lexer::T_NUMBER, text: strconv::itoa(hex_b(hex)) }, comma_token, css_ast::Token { kind: css_lexer::T_NUMBER, text: alpha } }; return &v })()
    }
    return token
}

// Every four characters in this table is the fraction for that index
const ALPHA_FRACTION_TABLE: string = "" + "0   .004.008.01 .016.02 .024.027.03 .035.04 .043.047.05 .055.06 " + ".063.067.07 .075.08 .082.086.09 .094.098.1  .106.11 .114.118.12 " + ".125.13 .133.137.14 .145.15 .153.157.16 .165.17 .173.176.18 .184" + ".19 .192.196.2  .204.208.21 .216.22 .224.227.23 .235.24 .243.247" + ".25 .255.26 .263.267.27 .275.28 .282.286.29 .294.298.3  .306.31 " + ".314.318.32 .325.33 .333.337.34 .345.35 .353.357.36 .365.37 .373" + ".376.38 .384.39 .392.396.4  .404.408.41 .416.42 .424.427.43 .435" + ".44 .443.447.45 .455.46 .463.467.47 .475.48 .482.486.49 .494.498" + ".5  .506.51 .514.518.52 .525.53 .533.537.54 .545.55 .553.557.56 " + ".565.57 .573.576.58 .584.59 .592.596.6  .604.608.61 .616.62 .624" + ".627.63 .635.64 .643.647.65 .655.66 .663.667.67 .675.68 .682.686" + ".69 .694.698.7  .706.71 .714.718.72 .725.73 .733.737.74 .745.75 " + ".753.757.76 .765.77 .773.776.78 .784.79 .792.796.8  .804.808.81 " + ".816.82 .824.827.83 .835.84 .843.847.85 .855.86 .863.867.87 .875" + ".88 .882.886.89 .894.898.9  .906.91 .914.918.92 .925.93 .933.937" + ".94 .945.95 .953.957.96 .965.97 .973.976.98 .984.99 .992.9961   "
