package macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

using haxe.macro.Tools;

class BoxMacro {
	public static function build():Type {
		var param = switch Context.getLocalType() {
			case TInst(_, [p]): p;
			default: Context.fatalError("Box takes one type", Context.currentPos());
		}
		var name = "_Box_" + param.toString().split(".").join("_");
		try {
			Context.getType(name);
		} catch (e:Dynamic) {
			var pos = Context.currentPos();
			var fields = Context.getBuildFields();
			fields.push({
				name: "describe",
				access: [APublic],
				kind: FFun({
					args: [],
					ret: macro :String,
					expr: macro {
						return value == null ? "none" : "some";
					}
				}),
				pos: pos
			});
			Context.defineType({
				pos: pos,
				pack: [],
				name: name,
				kind: TDClass(),
				fields: fields,
				params: [{name: "T"}]
			});
		}
		return TPath({pack: [], name: name, params: [TPType(param.toComplexType())]}).toType();
	}
}
#end
