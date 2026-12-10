package jsnode;

/**
	A Node program that never ends, for the tests to stop: it starts two programs that wait too (one
	in a group of its own), and writes the three pids, one to a line, to the file `process.argv[2]`.
**/
class Hang {
	static function main() {
		js.Syntax.code("
			var cp = require('child_process');
			var lines = ['parent ' + process.pid];
			var wait = ['-e', 'setInterval(function () {}, 1000)'];
			lines.push('child ' + cp.spawn(process.execPath, wait, {stdio: 'ignore'}).pid);
			lines.push('apart ' + cp.spawn(process.execPath, wait, {stdio: 'ignore', detached: true}).pid);
			require('fs').writeFileSync(process.argv[2], lines.join(String.fromCharCode(10)) + String.fromCharCode(10));
		");
		while (true) {}
	}
}
