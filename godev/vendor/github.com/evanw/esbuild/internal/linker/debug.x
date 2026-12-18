module linker

import fmt
import strings
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/graph"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"

// Set this to true and then load the resulting metafile in "graph-debugger.html"
// to debug graph information.
//
// This is deliberately not exposed in the final binary. It is *very* internal
// and only exists to help debug esbuild itself. Make sure this is always set
// back to false before committing.
const DEBUG_VERBOSE_METAFILE = false

function (c: &LinkerContext).generate_extra_data_for_file_js(source_index: uint32) -> string {
    if not DEBUG_VERBOSE_METAFILE {
        return ""
    }
    let file = &c.graph.files[source_index]
    let repr = assert_as<&graph::JSRepr>(file.input_file.repr)
    let sb = strings::Builder {}
    let quote_sym = function(ref: js_ast::Ref) -> string {
        let name = fmt::sprintf("%d:%d [%s]", ref.source_index, ref.inner_index, c.graph.symbols.get(ref).original_name)
        return (helpers::quote_for_json(name, c.options.ascii_only) as string)
    }
    sb.write_string(",\"parts\":[")
    for (part_index, part) in repr.ast.parts {
        if part_index > 0 {
            sb.write_byte(',')
        }
        let mutable is_first: boolean = false
        let mutable code = ""
        sb.write_string(fmt::sprintf("{\"isLive\":%v", part.is_live))
        sb.write_string(fmt::sprintf(",\"canBeRemovedIfUnused\":%v", part.can_be_removed_if_unused))
        if part_index == (js_ast::NS_EXPORT_PART_INDEX as integer) {
            sb.write_string(",\"nsExportPartIndex\":true")
        } else if ast::make_index32((part_index as uint32)) == repr.meta.wrapper_part_index {
            sb.write_string(",\"wrapperPartIndex\":true")
        } else if part.stmts.length() > 0 {
            let start = part.stmts[0].loc.start
            let mutable end = file.input_file.source.contents.length()
            if (part_index + 1) < repr.ast.parts.length() {
                {
                    let next_stmts = repr.ast.parts[part_index + 1].stmts
                    if next_stmts.length() > 0 {
                        {
                            let next_start = next_stmts[0].loc.start
                            if next_start >= start {
                                end = (next_start as integer)
                            }
                        }
                    }
                }
            }
            code = file.input_file.source.contents[start..<end]
        }
        sb.write_string(",\"importRecords\":[")
        is_first = true
        for import_record_index in part.import_record_indices {
            let record = repr.ast.import_records[import_record_index]
            if not record.source_index.is_valid() {
                continue
            }
            if is_first {
                is_first = false
            } else {
                sb.write_byte(',')
            }
            let path = c.graph.files[record.source_index.get_index()].input_file.source.pretty_path
            sb.write_string(fmt::sprintf("{\"source\":%s}", helpers::quote_for_json(path, c.options.ascii_only)))
        }
        sb.write_byte(']')
        sb.write_string(",\"declaredSymbols\":[")
        is_first = true
        for decl_sym in part.declared_symbols {
            if not decl_sym.is_top_level {
                continue
            }
            if is_first {
                is_first = false
            } else {
                sb.write_byte(',')
            }
            sb.write_string(fmt::sprintf("{\"name\":%s}", quote_sym(decl_sym.ref)))
        }
        sb.write_byte(']')
        sb.write_string(",\"symbolUses\":[")
        is_first = true
        for (ref_1, uses) in part.symbol_uses {
            if is_first {
                is_first = false
            } else {
                sb.write_byte(',')
            }
            sb.write_string(fmt::sprintf("{\"name\":%s,\"countEstimate\":%d}", quote_sym(ref_1), uses.count_estimate))
        }
        sb.write_byte(']')
        sb.write_string(",\"dependencies\":[")
        for (i, dep) in part.dependencies {
            if i > 0 {
                sb.write_byte(',')
            }
            sb.write_string(fmt::sprintf("{\"source\":%s,\"partIndex\":%d}", helpers::quote_for_json(c.graph.files[dep.source_index].input_file.source.pretty_path, c.options.ascii_only), dep.part_index))
        }
        sb.write_byte(']')
        sb.write_string(",\"code\":")
        sb.write(helpers::quote_for_json(strings::trim_right(code, "\n"), c.options.ascii_only))
        sb.write_byte('}')
    }
    sb.write_string("]")
    return sb.string()
}
