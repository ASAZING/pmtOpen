package com.openpsg.openpsg

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "com.openpsg/teleport"
    private val keepAliveChannelName = "com.openpsg/keepalive"
    private val secureStorageChannelName = "com.openpsg/secure_storage"
    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var bridgeInitialized = false
    private val secureStore by lazy { SecureCredentialStore(applicationContext) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                executor.execute {
                    handleMethodCall(call, result)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, keepAliveChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startKeepAlive" -> {
                        val title = call.argument<String>("title") ?: "PMTOpen"
                        val subtitle = call.argument<String>("subtitle") ?: "Active tunnel"
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
                        }
                        TunnelForegroundService.start(this, title, subtitle)
                        result.success(null)
                    }
                    "stopKeepAlive" -> {
                        TunnelForegroundService.stop(this)
                        result.success(null)
                    }
                    "shareFile" -> {
                        val content = call.argument<String>("content") ?: ""
                        val rawFileName = call.argument<String>("fileName") ?: "export.txt"
                        val mimeType = call.argument<String>("mimeType") ?: "text/plain"
                        val safeFileName = sanitizeExportFileName(rawFileName)
                        executor.execute {
                            try {
                                val exportsDir = File(cacheDir, "exports").apply { mkdirs() }
                                val exportsCanonical = exportsDir.canonicalPath
                                val outFile = File(exportsDir, safeFileName)
                                val outCanonical = outFile.canonicalPath
                                if (!outCanonical.startsWith(exportsCanonical + File.separator)) {
                                    mainHandler.post {
                                        result.error("INVALID_FILENAME", "Invalid export filename", null)
                                    }
                                    return@execute
                                }
                                outFile.writeText(content, Charsets.UTF_8)
                                val uri = FileProvider.getUriForFile(
                                    this,
                                    "$packageName.fileprovider",
                                    outFile
                                )
                                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                    type = mimeType
                                    putExtra(Intent.EXTRA_STREAM, uri)
                                    putExtra(Intent.EXTRA_SUBJECT, safeFileName)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                mainHandler.post {
                                    startActivity(Intent.createChooser(sendIntent, safeFileName))
                                    result.success(null)
                                }
                            } catch (t: Throwable) {
                                mainHandler.post {
                                    result.error("SHARE_ERROR", t.message ?: t.toString(), null)
                                }
                            }
                        }
                    }
                    "shareText" -> {
                        val text = call.argument<String>("text") ?: ""
                        val subject = call.argument<String>("subject") ?: "PMTOpen Export"
                        val sendIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_SUBJECT, subject)
                            putExtra(Intent.EXTRA_TEXT, text)
                        }
                        startActivity(Intent.createChooser(sendIntent, subject))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, secureStorageChannelName)
            .setMethodCallHandler { call, result ->
                executor.execute {
                    try {
                        when (call.method) {
                            "write" -> {
                                val key = call.argument<String>("key") ?: ""
                                val value = call.argument<String>("value") ?: ""
                                if (key.isNotEmpty()) {
                                    secureStore.write(key, value)
                                }
                                mainHandler.post { result.success(null) }
                            }
                            "read" -> {
                                val key = call.argument<String>("key") ?: ""
                                val value = if (key.isNotEmpty()) secureStore.read(key) else null
                                mainHandler.post { result.success(value) }
                            }
                            "delete" -> {
                                val key = call.argument<String>("key") ?: ""
                                if (key.isNotEmpty()) {
                                    secureStore.delete(key)
                                }
                                mainHandler.post { result.success(null) }
                            }
                            else -> mainHandler.post { result.notImplemented() }
                        }
                    } catch (t: Throwable) {
                        mainHandler.post {
                            result.error("SECURE_STORAGE_ERROR", t.message ?: t.toString(), null)
                        }
                    }
                }
            }
    }

    private fun sanitizeExportFileName(raw: String): String {
        val base = File(raw).name
        val cleaned = base.replace(Regex("[^A-Za-z0-9._-]"), "_")
            .trimStart('.')
        return if (cleaned.isEmpty()) "export.txt" else cleaned.take(120)
    }

    override fun onDestroy() {
        if (isFinishing) {
            TunnelForegroundService.stop(this)
        }
        super.onDestroy()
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
