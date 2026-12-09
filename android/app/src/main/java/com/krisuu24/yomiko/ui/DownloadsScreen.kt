@file:OptIn(ExperimentalMaterial3Api::class)

package com.krisuu24.yomiko.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.krisuu24.yomiko.DownloadManager
import com.krisuu24.yomiko.LocalNav
import com.krisuu24.yomiko.Screen
import com.krisuu24.yomiko.Store
import com.krisuu24.yomiko.formatBytes
import com.krisuu24.yomiko.formatSpeed
import com.krisuu24.yomiko.shortMessage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

@Composable
fun DownloadsScreen() {
    val nav = LocalNav.current
    val jobs = DownloadManager.jobs
    val downloaded = Store.library.filter { it.downloaded.isNotEmpty() }.sortedBy { it.entry.title.lowercase() }
    var sizes by remember { mutableStateOf(mapOf<String, Long>()) }
    val total = Store.library.sumOf { it.downloaded.size }

    LaunchedEffect(total, jobs.size) {
        val list = downloaded
        sizes = withContext(Dispatchers.IO) { list.associate { it.id to DownloadManager.dirSize(Store.entryDir(it.entry)) } }
    }

    Column(Modifier.fillMaxSize()) {
        TopAppBar(title = { Text("Downloads") }, actions = {
            if (jobs.isNotEmpty()) TextButton(onClick = { DownloadManager.cancelAll() }) { Text("Cancel all") }
        })
        LazyColumn(Modifier.fillMaxSize()) {
            if (jobs.isEmpty() && downloaded.isEmpty()) item {
                Text("No downloads yet.\nLong-press a chapter in a title's page, or use ⋮ → Download all.", modifier = Modifier.padding(24.dp), color = Color.Gray)
            }
            if (jobs.isNotEmpty()) {
                item {
                    val speed = jobs.firstOrNull { it.state == "running" }?.speed ?: 0.0
                    SectionTitle("In progress · ${jobs.size} in queue" + if (speed > 0) " · ${formatSpeed(speed)}" else "")
                }
                items(jobs.toList(), key = { it.entry.id + it.chapter.url }) { j ->
                    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(j.entry.title, maxLines = 1, fontSize = 14.sp)
                                Text(j.chapter.name, maxLines = 1, fontSize = 12.sp, color = Color.Gray)
                            }
                            if (j.state == "failed") IconButton(onClick = { DownloadManager.retry(j) }) { Icon(Icons.Default.Refresh, contentDescription = "Retry") }
                            IconButton(onClick = { DownloadManager.cancel(j) }) { Icon(Icons.Default.Close, contentDescription = "Cancel") }
                        }
                        if (j.state == "running" && j.total > 0) LinearProgressIndicator(progress = { j.fraction }, modifier = Modifier.fillMaxWidth())
                        else if (j.state == "queued") LinearProgressIndicator(progress = { 0f }, modifier = Modifier.fillMaxWidth())
                        Text(
                            when (j.state) {
                                "queued" -> "Queued"
                                "failed" -> "Failed: ${shortMessage(j.error ?: "", 80)} · check logs"
                                else -> "${j.done}/${j.total} pages · ${formatBytes(j.bytes)} · ${formatSpeed(j.speed)}"
                            },
                            fontSize = 11.sp, color = if (j.state == "failed") MaterialTheme.colorScheme.error else Color.Gray
                        )
                    }
                }
            }
            if (downloaded.isNotEmpty()) {
                item { SectionTitle("Downloaded · ${total} chapters · ${formatBytes(sizes.values.sum())}") }
                items(downloaded, key = { "d-" + it.id }) { it0 ->
                    Row(Modifier.fillMaxWidth().clickable { nav.push(Screen.Detail(it0.entry, it0.type)) }.padding(horizontal = 16.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(it0.entry.title, maxLines = 2)
                            Text("${it0.downloaded.size} chapter${if (it0.downloaded.size == 1) "" else "s"}", fontSize = 12.sp, color = Color.Gray)
                        }
                        Text(sizes[it0.id]?.let { formatBytes(it) } ?: "…", fontSize = 12.sp, color = Color.Gray)
                        IconButton(onClick = { Store.deleteAllDownloads(it0.entry) }) { Icon(Icons.Default.Delete, contentDescription = "Delete downloads") }
                    }
                }
            }
        }
    }
}
