package app.ujing.lite

import android.os.Handler
import android.os.Looper
import com.alipay.sdk.app.PayTask
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Hosts the Flutter UI and exposes the `ujing/pay` channel that launches the
 * official Alipay SDK (PayTask) checkout flow.
 *
 * FlutterFragmentActivity is required by the mobile_scanner plugin (CameraX lifecycle).
 */
class MainActivity : FlutterFragmentActivity() {
  private val mainHandler = Handler(Looper.getMainLooper())
  private val executor = Executors.newSingleThreadExecutor()

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ujing/pay").setMethodCallHandler { call, result ->
      if (call.method != "pay") {
        result.notImplemented()
        return@setMethodCallHandler
      }
      val channel = call.argument<String>("channel").orEmpty()
      if (channel.contains("alipay", ignoreCase = true)) {
        payWithAlipay(call.argument<String>("orderInfo").orEmpty(), result)
      } else {
        result.success(mapOf("status" to "unsupported", "message" to "当前版本仅支持支付宝支付"))
      }
    }
  }

  override fun onDestroy() {
    executor.shutdownNow()
    super.onDestroy()
  }

  private fun payWithAlipay(orderInfo: String, result: MethodChannel.Result) {
    if (orderInfo.isBlank()) {
      result.success(mapOf("status" to "failed", "message" to "服务端未返回支付宝订单参数"))
      return
    }
    executor.execute {
      val reply: Map<String, Any?> = try {
        val task = PayTask(this@MainActivity)
        val raw = task.payV2(orderInfo, true)
        val status = raw["resultStatus"].orEmpty()
        val memo = raw["memo"].orEmpty()
        when (status) {
          "9000" -> mapOf("status" to "success", "message" to "支付成功")
          "6001" -> mapOf("status" to "cancel", "message" to "已取消支付")
          "8000", "6004" -> mapOf("status" to "failed", "message" to "支付结果确认中，请稍后在订单中查看")
          "" -> mapOf("status" to "failed", "message" to "未获取到支付宝支付结果")
          else -> mapOf("status" to "failed", "message" to memo.ifBlank { "支付宝支付失败（$status）" })
        }
      } catch (t: Throwable) {
        mapOf("status" to "failed", "message" to (t.message?.takeIf { it.isNotBlank() } ?: "支付宝支付失败"))
      }
      mainHandler.post { result.success(reply) }
    }
  }
}
