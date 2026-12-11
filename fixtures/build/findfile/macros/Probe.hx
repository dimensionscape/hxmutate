import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/** After typing, reads Config, and fails when it finds a guard in it: an error at a position of its own, with no call trace. **/
class Probe {
	public static function check():Void {
		Context.onAfterTyping(types -> {
			for (t in types)
				switch t {
					case TClassDecl(c) if (c.get().name == "Config"):
						for (f in c.get().statics.get()) {
							var guarded = false;
							function scan(e:TypedExpr):Void {
								switch e.expr {
									case TField(_, FStatic(cls, cf)) if (cls.get().name == "Active" && cf.get().name == "is"):
										guarded = true;
									default:
										TypedExprTools.iter(e, scan);
								}
							}
							if (f.expr() != null)
								scan(f.expr());
							if (guarded)
								Context.error("Config can't be read with a guard in it", Context.makePosition({file: "macros/Probe.hx", min: 0, max: 0}));
						}
					default:
				}
		});
	}
}
