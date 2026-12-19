package com.krisuu24.yomiko.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.krisuu24.yomiko.ApkInstaller
import com.krisuu24.yomiko.Store
import com.krisuu24.yomiko.UpdateInfo
import com.krisuu24.yomiko.Updater
import kotlinx.coroutines.launch

/** "Update available" popup: download + install straight from the GitHub release, open the release page, or skip this version. */
@Composable
fun UpdateDialog(u: UpdateInfo) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = { if (!busy) Store.dismissUpdate(skip = false) },
        title = { Text("Update available") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                Text("Yomiko ${u.version} is available on GitHub (you have ${Store.versionName()}).")
                if (u.notes.isNotBlank()) Text(u.notes, fontSize = 12.sp, color = Color.Gray, modifier = Modifier.padding(top = 10.dp))
                if (u.apkUrl == null) Text("This release has no APK attached – open the release page.", fontSize = 12.sp, color = Color(0xFFFF9F0A),
                    modifier = Modifier.padding(top = 10.dp))
                Row(Modifier.padding(top = 8.dp)) {
                    TextButton(enabled = !busy, onClick = {
                        ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u.pageUrl)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    }) { Text("Release page") }
                    TextButton(enabled = !busy, onClick = { Store.dismissUpdate(skip = true) }) { Text("Skip this version") }
                }
            }
        },
        confirmButton = {
            if (u.apkUrl != null) Button(enabled = !busy, onClick = {
                scope.launch {
                    busy = true
                    try {
                        ApkInstaller.install(ctx, Updater.download(u))
                        Store.dismissUpdate(skip = false)
                    } catch (e: Exception) {
                        Store.message = e.message
                    }
                    busy = false
                }
            }) { Text(if (busy) "Downloading…" else "Download & install") }
        },
        dismissButton = { TextButton(enabled = !busy, onClick = { Store.dismissUpdate(skip = false) }) { Text("Later") } }
    )
}
