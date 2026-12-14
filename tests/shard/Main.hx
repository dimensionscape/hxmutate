package shard;

/** Runs this area's tests alone: `haxe tests/shard.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
