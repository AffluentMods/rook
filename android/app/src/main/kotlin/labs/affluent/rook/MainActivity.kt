package labs.affluent.rook

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var capturePlugin: CapturePlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        capturePlugin = CapturePlugin(applicationContext).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }
    }
}
