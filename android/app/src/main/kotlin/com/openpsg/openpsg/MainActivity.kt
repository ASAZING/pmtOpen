package com.openpsg.openpsg

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "com.openpsg/teleport"
    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var bridgeInitialized = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                executor.execute {
                    handleMethodCall(call, result)
                }
            }
    }

    private fun ensureBridgeClass(): Class<*> {
        val clazz = try {
            Class.forName("teleport_bridge.Teleport_bridge")
        } catch (_: ClassNotFoundException) {
            throw IllegalStateException(
                "No se encontró teleport_bridge.aar. Ejecuta go_bridge/build_android.sh para compilar el puente Go de Teleport."
            )
        }
        if (!bridgeInitialized) {
            val initMethod = clazz.getMethod("init", String::class.java)
            initMethod.invoke(null, applicationContext.filesDir.absolutePath)
            bridgeInitialized = true
        }
        return clazz
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            val bridge = ensureBridgeClass()
            val response: Any? = when (call.method) {
                "status" -> {
                    bridge.getMethod("status").invoke(null) as? String
                }
                "login" -> {
                    val proxy = call.argument<String>("proxy") ?: ""
                    val username = call.argument<String>("username") ?: ""
                    val password = call.argument<String>("password") ?: ""
                    val otpCode = call.argument<String>("otpCode") ?: ""
                    bridge.getMethod(
                        "login",
                        String::class.java,
                        String::class.java,
                        String::class.java,
                        String::class.java
                    ).invoke(null, proxy, username, password, otpCode) as? String
                }
                "listDatabases" -> {
                    bridge.getMethod("listDatabases").invoke(null) as? String
                }
                "startTunnel" -> {
                    val dbName = call.argument<String>("dbName") ?: ""
                    val dbUser = call.argument<String>("dbUser") ?: ""
                    val dbSchemaName = call.argument<String>("dbSchemaName") ?: ""
                    val protocol = call.argument<String>("protocol") ?: "postgres"
                    val portLong = bridge.getMethod(
                        "startTunnel",
                        String::class.java,
                        String::class.java,
                        String::class.java,
                        String::class.java
                    ).invoke(null, dbName, dbUser, dbSchemaName, protocol) as Long
                    portLong.toInt()
                }
                "startSshTunnel" -> {
                    val sshUser = call.argument<String>("sshUser") ?: ""
                    val sshNode = call.argument<String>("sshNode") ?: ""
                    val remoteHost = call.argument<String>("remoteHost") ?: ""
                    val remotePort = (call.argument<Int>("remotePort") ?: 5432).toLong()
                    val portLong = bridge.getMethod(
                        "startSSHTunnel",
                        String::class.java,
                        String::class.java,
                        String::class.java,
                        Long::class.javaPrimitiveType
                    ).invoke(null, sshUser, sshNode, remoteHost, remotePort) as Long
                    portLong.toInt()
                }
                "stopTunnel" -> {
                    val localPort = (call.argument<Int>("localPort") ?: 0).toLong()
                    bridge.getMethod("stopTunnel", Long::class.javaPrimitiveType)
                        .invoke(null, localPort)
                    null
                }
                "stopAllTunnels" -> {
                    bridge.getMethod("stopAllTunnels").invoke(null)
                    null
                }
                "logout" -> {
                    bridge.getMethod("logout").invoke(null)
                    null
                }
                else -> {
                    mainHandler.post { result.notImplemented() }
                    return
                }
            }
            mainHandler.post { result.success(response) }
        } catch (t: Throwable) {
            val root = t.cause ?: t
            android.util.Log.e("OpenPSG", "Method ${call.method} failed: ${root.message}", root)
            mainHandler.post {
                result.error("TELEPORT_ERROR", root.message ?: root.toString(), null)
            }
        }
    }
}
