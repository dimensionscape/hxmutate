package;

#if !flash
class Wrap {
	public static function plain(a:Int):Bool {
		return a == 1;
	}

	#if !js
	public static function gated(a:Int):Bool {
		return a == 2;
	}
	#end

	public static function inner(a:Int):Bool {
		#if neko
		return a == 3;
		#else
		return a == 4;
		#end
	}
}
#end
