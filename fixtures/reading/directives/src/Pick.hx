class Pick {
	public static function same(x:Int):Bool {
		return
		#if neko
		x
		#else
		x + 1
		#end
		== 3;
	}
}
