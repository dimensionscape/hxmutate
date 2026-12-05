package macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

class AddToString {
	public static function build():Array<Field> {
		var fields = Context.getBuildFields();
		var suffix = Names.suffix(fields.length);
		fields.push({
			name: "toString",
			access: [APublic],
			kind: FFun({
				args: [],
				ret: macro :String,
				expr: macro {
					return (name == null ? "" : name) + $v{suffix};
				}
			}),
			pos: Context.currentPos()
		});
		return fields;
	}
}
#end
