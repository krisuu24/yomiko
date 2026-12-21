@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)

package com.krisuu24.yomiko.ui

import android.content.Intent
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.krisuu24.yomiko.AppError
import com.krisuu24.yomiko.CHECK_LOGS
import com.krisuu24.yomiko.Chapter
import com.krisuu24.yomiko.DownloadManager
import com.krisuu24.yomiko.Entry
import com.krisuu24.yomiko.LocalNav
import com.krisuu24.yomiko.Screen
import com.krisuu24.yomiko.SourceType
import com.krisuu24.yomiko.Store
import com.krisuu24.yomiko.chapterLocked

@Composable
fun DetailScreen(entry: Entry, type: SourceType) {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    var info by remember { mutableStateOf<Entry?>(null) }
    var chapters by remember { mutableStateOf(Store.item(entry.id)?.chapters ?: emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var menu by remember { mutableStateOf(false) }
    var picker by remember { mutableStateOf(false) }
    var chapterMenu by remember { mutableStateOf<Chapter?>(null) }
    val current = info ?: entry
    val item = Store.item(entry.id)
    val headers = remember { Store.headersFor(entry.sourceId) }
    val read = item?.read ?: emptySet()

    LaunchedEffect(entry.id) {
        loading = true
        error = null
        try {
            val eng = Store.engine(entry.sourceId) ?: throw AppError("Source is not available. $CHECK_LOGS")
            var merged = entry
            try {
                val d = eng.details(entry.url)
                merged = entry.copy(title = d.title.ifEmpty { entry.title }, cover = d.cover ?: entry.cover,
                    author = d.author ?: entry.author, summary = d.summary ?: entry.summary)
            } catch (e: Exception) { /* details are optional */ }
            info = merged
            val ch = eng.chapters(entry.url).map { Chapter(it.url, it.name, it.date, it.number, it.locked) }
            chapters = ch
            Store.applyChapters(entry.id, ch, merged)
            Store.noteChapters(entry.id, ch)
        } catch (e: Exception) {
            error = e.message
        }
        loading = false
    }

    val continueIndex: Int? = if (chapters.isEmpty()) null else {
        val inProgress = chapters.indexOfLast { it.url !in read && Store.progressFor(entry.id, it.url) != null }
        if (inProgress >= 0) inProgress else {
            val lastRead = chapters.indexOfLast { it.url in read }
            if (lastRead < 0) 0 else if (lastRead + 1 < chapters.size) lastRead + 1 else lastRead
        }
    }
    val continueLabel = run {
        val i = continueIndex
        if (i == null) "" else {
            val p = Store.progressFor(entry.id, chapters[i].url)
            when {
                chapters[i].url !in read && p != null && p.page > 0 && type == SourceType.NOVEL && p.total > 0 ->
                    "Continue reading · ${(p.page + 1) * 100 / p.total}%"
                chapters[i].url !in read && p != null && p.page > 0 -> "Continue reading · page ${p.page + 1}/${p.total}"
                chapters.none { it.url in read } -> "Start reading"
                chapters[i].url in read -> "Read again"
                else -> "Continue reading"
            }
        }
    }

    fun enqueue(ch: Chapter) = DownloadManager.enqueue(current, type, ch, chapters)

    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text(current.title, maxLines = 1) },
            navigationIcon = { IconButton(onClick = nav.pop) { Icon(Icons.Default.ArrowBack, contentDescription = "Back") } },
            actions = {
                IconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreVert, contentDescription = "Menu") }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text("Download all") }, onClick = { menu = false; chapters.filter { !chapterLocked(it) }.forEach { enqueue(it) } })
                    DropdownMenuItem(text = { Text("Download unread") }, onClick = { menu = false; chapters.filter { it.url !in read && !chapterLocked(it) }.forEach { enqueue(it) } })
                    DropdownMenuItem(text = { Text("Collections & reading mode…") }, onClick = {
                        menu = false
                        if (item == null) Store.toggleLibrary(current, type, chapters)
                        picker = true
                    })
                    DropdownMenuItem(text = { Text("Share link") }, onClick = {
                        menu = false
                        val send = Intent(Intent.ACTION_SEND).apply {
                            this.type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, Store.shareLink(current, type))
                        }
                        ctx.startActivity(Intent.createChooser(send, "Share link"))
                    })
                    DropdownMenuItem(text = { Text("Mark all as read") }, onClick = {
                        menu = false
                        if (item == null) Store.toggleLibrary(current, type, chapters)
                        Store.setRead(entry.id, chapters.map { it.url }, true)
                    })
                    DropdownMenuItem(text = { Text("Mark all as unread") }, onClick = {
                        menu = false
                        if (item == null) Store.toggleLibrary(current, type, chapters)
                        Store.setRead(entry.id, chapters.map { it.url }, false)
                    })
                }
            }
        )
        LazyColumn(Modifier.fillMaxSize()) {
            item {
                Row(Modifier.padding(16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    RemoteImage(current.cover, headers, Modifier.width(110.dp).height(165.dp).clip(RoundedCornerShape(8.dp)))
                    Column(Modifier.weight(1f)) {
                        Text(current.title, style = MaterialTheme.typography.titleMedium)
                        current.author?.takeIf { it.isNotEmpty() }?.let { Text(it, color = Color.Gray, fontSize = 13.sp) }
                    }
                }
            }
            item {
                Row(Modifier.padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (continueIndex != null) Button(onClick = { nav.push(Screen.Reader(current, type, chapters, continueIndex)) }, modifier = Modifier.weight(1f)) {
                        Text(continueLabel, maxLines = 1)
                    }
                    OutlinedButton(onClick = { Store.toggleLibrary(current, type, chapters) }) {
                        Text(if (item == null) "Add to library" else "In library ✓")
                    }
                }
            }
            current.summary?.takeIf { it.isNotEmpty() }?.let { s ->
                item { Text(s, fontSize = 13.sp, modifier = Modifier.padding(16.dp)) }
            }
            item {
                Text("Chapters (${chapters.size})" + if (loading) " · loading…" else "", style = MaterialTheme.typography.titleSmall,
                    color = MaterialTheme.colorScheme.secondary, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
            }
            error?.let { e ->
                item {
                    Column {
                        Text(e, color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(horizontal = 16.dp))
                        WebHint(entry.sourceId, e)
                    }
                }
            }
            items(chapters.indices.reversed().toList(), key = { chapters[it].url }) { i ->
                val ch = chapters[i]
                val isRead = ch.url in read
                val isNew = !isRead && item?.fresh?.contains(ch.url) == true
                val isDl = item?.downloaded?.contains(ch.url) == true
                val job = DownloadManager.job(entry.id, ch.url)
                Column(Modifier.fillMaxWidth()
                    .combinedClickable(onClick = { nav.push(Screen.Reader(current, type, chapters, i)) }, onLongClick = { chapterMenu = ch })
                    .padding(horizontal = 16.dp, vertical = 10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Column(Modifier.weight(1f)) {
                            Text(ch.name, color = if (isRead) Color.Gray else Color.Unspecified)
                            ch.date?.let { Text(it, fontSize = 11.sp, color = Color.Gray) }
                        }
                        if (isNew) Text("NEW", color = Color.Black, fontSize = 9.sp,
                            modifier = Modifier.clip(RoundedCornerShape(5.dp)).background(Color(0xFF34C759)).padding(horizontal = 5.dp, vertical = 2.dp))
                        if (chapterLocked(ch)) Icon(Icons.Default.Lock, contentDescription = "Locked", tint = Color(0xFFFFD60A))
                        if (isDl) Icon(Icons.Default.CheckCircle, contentDescription = "Downloaded", tint = Color(0xFF34C759))
                    }
                    if (job != null) {
                        if (job.state == "running" && job.total > 0) LinearProgressIndicator(progress = { job.fraction }, modifier = Modifier.fillMaxWidth().padding(top = 4.dp))
                        Text(when (job.state) {
                            "queued" -> "Queued"
                            "failed" -> "Failed: ${com.krisuu24.yomiko.shortMessage(job.error ?: "", 80)} · check logs"
                            else -> "${job.done}/${job.total} pages · ${com.krisuu24.yomiko.formatBytes(job.bytes)} · ${com.krisuu24.yomiko.formatSpeed(job.speed)}"
                        }, fontSize = 11.sp, color = Color.Gray)
                    }
                }
            }
        }
    }

    chapterMenu?.let { ch ->
        val isRead = ch.url in read
        val isDl = item?.downloaded?.contains(ch.url) == true
        val job = DownloadManager.job(entry.id, ch.url)
        ChoiceDialog(ch.name, listOfNotNull(
            (if (isRead) "Mark as unread" else "Mark as read") to {
                if (item == null) Store.toggleLibrary(current, type, chapters)
                Store.setRead(entry.id, listOf(ch.url), !isRead)
            },
            if (isDl) "Delete download" to { Store.deleteDownload(current, ch) }
            else if (job != null) "Cancel download" to { DownloadManager.cancel(job) }
            else "Download" to { enqueue(ch) }
        )) { chapterMenu = null }
    }
    if (picker) CollectionPickerDialog(current) { picker = false }
}
