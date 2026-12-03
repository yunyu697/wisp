package app.wisp.wisp

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import android.util.Log

/**
 * [PackageInstaller] 会话的结果回调。
 *
 * 关键分支是 [PackageInstaller.STATUS_PENDING_USER_ACTION]：系统不会替应用
 * 拉起安装页，而是把安装页的 Intent 放进 [Intent.EXTRA_INTENT]，等应用自己
 * startActivity。过去这里只打日志，于是 session.commit() 返回成功、界面却
 * 永远不弹——用户看到的就是「点安装没反应」。
 *
 * 其余状态只打日志：安装成功/失败由系统安装页直接反馈给用户，这里保留
 * [PackageInstaller.EXTRA_STATUS_MESSAGE] 便于排查签名冲突、降级被拒等。
 *
 * `exported=false`：只有我们自己发起、由系统代投的 PendingIntent 能触达。
 */
class InstallResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val status = intent.getIntExtra(
            PackageInstaller.EXTRA_STATUS,
            PackageInstaller.STATUS_FAILURE
        )
        val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
        Log.i(TAG, "install session status=$status message=$message")

        if (status != PackageInstaller.STATUS_PENDING_USER_ACTION) return

        val confirm: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_INTENT)
        }
        if (confirm == null) {
            Log.w(TAG, "pending user action without EXTRA_INTENT")
            return
        }
        confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(confirm)
        } catch (e: Exception) {
            Log.w(TAG, "cannot launch installer UI", e)
        }
    }

    companion object {
        private const val TAG = "WispInstall"

        /** 会话 id，仅用于日志里把结果和某次安装对上。 */
        const val EXTRA_SESSION_ID = "wisp.install.sessionId"
    }
}
