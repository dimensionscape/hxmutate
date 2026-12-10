import lime.app.Application;
import utest.Runner;
import utest.ui.Report;

class TestMain extends Application {
	public function new() {
		super();
		var runner = new Runner();
		runner.addCase(new BufferTest());
		runner.addCase(new CalcTest());
		Report.create(runner);
		runner.run();
	}
}
