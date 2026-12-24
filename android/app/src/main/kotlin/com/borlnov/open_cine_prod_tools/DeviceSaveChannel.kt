// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

package com.borlnov.open_cine_prod_tools

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

/**
 * Save staged files where the person chooses, through the system's file and folder pickers.
 *
 * One request runs at a time: from the moment its picker opens until its files are copied, a new
 * call is refused. Every result is answered once, on the main thread.
 */
class DeviceSaveChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {
    private class Request(
        val result: MethodChannel.Result,
        val sources: List<File>,
        val mimeTypes: List<String>,
        val isSingleFile: Boolean,
    )

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val resolver = activity.applicationContext.contentResolver
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pending: Request? = null

    init {
        channel.setMethodCallHandler(this)
    }

    /** Stop answering the channel; a copy which is running still ends. */
    fun dispose() {
        channel.setMethodCallHandler(null)
        executor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "saveFile" -> saveFile(call, result)
            "saveFiles" -> saveFiles(call, result)
            else -> result.notImplemented()
        }
    }

    private fun saveFile(call: MethodCall, result: MethodChannel.Result) {
        val sourcePath = call.argument<String>("sourcePath")
        val suggestedName = call.argument<String>("suggestedName")
        val mimeType = call.argument<String>("mimeType")
        if (sourcePath == null || suggestedName == null || mimeType == null) {
            result.error("arguments", "Missing argument", null)
            return
        }

        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            putExtra(Intent.EXTRA_TITLE, suggestedName)
        }
        open(intent, CREATE_REQUEST, Request(result, listOf(File(sourcePath)), listOf(mimeType), true))
    }

    private fun saveFiles(call: MethodCall, result: MethodChannel.Result) {
        val sourcePaths = call.argument<List<String>>("sourcePaths")
        val mimeTypes = call.argument<List<String>>("mimeTypes")
        if (sourcePaths == null || mimeTypes == null || sourcePaths.size != mimeTypes.size) {
            result.error("arguments", "Missing argument", null)
            return
        }

        val request = Request(result, sourcePaths.map { File(it) }, mimeTypes, false)
        open(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), TREE_REQUEST, request)
    }

    private fun open(intent: Intent, requestCode: Int, request: Request) {
        if (pending != null) {
            request.result.error("busy", "A save is already running", null)
            return
        }

        pending = request
        try {
            activity.startActivityForResult(intent, requestCode)
        } catch (error: ActivityNotFoundException) {
            pending = null
            request.result.error("unavailable", "No application can choose a location", null)
        }
    }

    /** Handle the answer of a picker, telling whether the request code was one of this channel. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != CREATE_REQUEST && requestCode != TREE_REQUEST) {
            return false
        }

        // Nothing is pending when the activity was recreated: the caller is gone with it.
        val request = pending ?: return true
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            pending = null
            request.result.success(if (request.isSingleFile) false else null)
            return true
        }

        executor.execute {
            try {
                val answer: Any = if (request.isSingleFile) {
                    writeDocument(request.sources.first(), uri)
                    true
                } else {
                    writeIntoTree(request, uri)
                }
                mainHandler.post {
                    pending = null
                    request.result.success(answer)
                }
            } catch (error: Exception) {
                Log.w(TAG, "A save failed: ${error.javaClass.simpleName}")
                mainHandler.post {
                    pending = null
                    request.result.error("io", "The file could not be written", null)
                }
            }
        }
        return true
    }

    /** Copy [source] into the document at [target], deleting the document if that fails. */
    private fun writeDocument(source: File, target: Uri) {
        try {
            source.inputStream().use { input ->
                val output = resolver.openOutputStream(target, "wt")
                    ?: throw IOException("No output stream")
                output.use { input.copyTo(it) }
            }
        } catch (error: Exception) {
            delete(target)
            throw error
        }
    }

    /** Create each file in the folder at [tree], returning the names of the ones written. */
    private fun writeIntoTree(request: Request, tree: Uri): List<String> {
        val folder = DocumentsContract.buildDocumentUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree),
        )
        val written = mutableListOf<String>()
        request.sources.forEachIndexed { index, source ->
            try {
                val document = DocumentsContract.createDocument(
                    resolver,
                    folder,
                    request.mimeTypes[index],
                    source.name,
                ) ?: throw IOException("No document")
                writeDocument(source, document)
                written.add(source.name)
            } catch (error: Exception) {
                Log.w(TAG, "A file could not be saved: ${error.javaClass.simpleName}")
            }
        }
        return written
    }

    private fun delete(document: Uri) {
        try {
            DocumentsContract.deleteDocument(resolver, document)
        } catch (error: Exception) {
            Log.w(TAG, "A half-written file remains: ${error.javaClass.simpleName}")
        }
    }

    private companion object {
        const val CHANNEL_NAME = "com.borlnov.open_cine_prod_tools/device_save"
        const val TAG = "DeviceSave"
        const val CREATE_REQUEST = 0x5A01
        const val TREE_REQUEST = 0x5A02
    }
}
