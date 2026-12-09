@file:OptIn(ExperimentalMaterial3Api::class)

package com.krisuu24.yomiko.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.krisuu24.yomiko.AppLog
import com.krisuu24.yomiko.LocalNav
import com.krisuu24.yomiko.MihonImport
import com.krisuu24.yomiko.Screen
import com.krisuu24.yomiko.Store
import kotlinx.coroutines.launch
import java.time.LocalDate

@Composable
fun HistoryPane() {
    val nav = LocalNav.current
    @Suppress("UNUSED_VARIABLE") val tick = Store.historyTick
    val items = Store.historySnapshot()
    var confirm by remember { mutableStateOf(false) }
    val groups = items.groupBy { it.date.take(10) }.toSortedMap(compareByDescending { it })
    val today = LocalDate.now().toString()
    val yesterday = LocalDate.now().minusDays(1).toString()

    LazyColumn(Modifier.fillMaxSize()) {
        if (items.isEmpty()) item { Text("Nothing read yet. Chapters you open appear here.", modifier = Modifier.padding(24.dp), color = Color.Gray) }
        else item { TextButton(onClick = { confirm = true }, modifier = Modifier.padding(horizontal = 8.dp)) { Text("Clear history", color = MaterialTheme.colorScheme.error) } }
        groups.forEach { (day, list) ->
            item(key = "d-$day") { SectionTitle(when (day) { today -> "Today"; yesterday -> "Yesterday"; else -> day }) }
            items(list, key = { it.id }) { h ->
                Row(Modifier.fillMaxWidth().clickable { nav.push(Screen.Detail(h.entry, h.type)) }.padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Column(Modifier.weight(1f)) {
                        Text(h.entry.title, maxLines = 2)
                        Text(h.chapterName + (if (h.page != null && h.total != null) " · page ${h.page}/${h.total}" else ""),
                            fontSize = 12.sp, color = Color.Gray, maxLines = 1)
                    }
                    IconButton(onClick = { Store.removeHistory(h.id) }) { Icon(Icons.Default.Close, contentDescription = "Remove") }
                }
            }
        }
    }
    if (confirm) androidx.compose.material3.AlertDialog(
        onDismissRequest = { confirm = false },
        title = { Text("Clear the whole reading history?") },
        confirmButton = { TextButton(onClick = { Store.clearHistory(); confirm = false }) { Text("Clear") } },
        dismissButton = { TextButton(onClick = { confirm = false }) { Text("Cancel") } }
    )
}

@Composable
fun BackupPane() {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var importKind by remember { mutableStateOf("yomiko") }
    var running by remember { mutableStateOf(false) }
    var done by remember { mutableIntStateOf(0) }
    var total by remember { mutableIntStateOf(0) }
    var summary by remember { mutableStateOf<String?>(null) }
    val problems = remember { mutableStateListOf<String>() }

    val exporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { uri ->
        if (uri != null) {
            try {
                ctx.contentResolver.openOutputStream(uri)?.use { it.write(Store.makeBackup().toByteArray()) }
                Store.message = "Backup saved."
            } catch (e: Exception) { Store.message = "Export failed: ${e.message}" }
        }
    }
    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            val bytes = try { ctx.contentResolver.openInputStream(uri)?.use { it.readBytes() } } catch (e: Exception) { null }
            if (bytes == null) Store.message = "Can't read the selected file."
            else if (importKind == "yomiko") {
                try { Store.message = Store.restoreBackup(String(bytes)) } catch (e: Exception) { Store.message = e.message }
            } else scope.launch {
                running = true; summary = null; problems.clear(); done = 0; total = 0
                try {
                    val r = MihonImport.importBackup(bytes) { d, t -> done = d; total = t }
                    summary = r.summary
                    problems.addAll(r.problems)
                } catch (e: Exception) { Store.message = "Import failed: ${e.message}" }
                running = false
            }
        }
    }

    PaneColumn {
        Text("Yomiko backup", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        OutlinedButton(onClick = { exporter.launch("Yomiko-backup-${LocalDate.now()}.yomiko") }) { Text("Export Yomiko backup") }
        OutlinedButton(onClick = { importKind = "yomiko"; importer.launch(arrayOf("*/*")) }) { Text("Import Yomiko backup") }
        Hint("Saves your library with read marks and reading positions, collections, history, favourite sources, pinned languages and reading modes into a .yomiko file. The same file works on the iOS app. Downloaded chapters and passwords are not included. Importing merges with what you already have.")

        Text("Import from Mihon", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        OutlinedButton(enabled = !running, onClick = { importKind = "mihon"; importer.launch(arrayOf("*/*")) }) { Text("Import Mihon backup (.tachibk)") }
        if (running) {
            LinearProgressIndicator(progress = { if (total > 0) done.toFloat() / total else 0f }, modifier = Modifier.fillMaxWidth())
            Hint("$done / $total titles")
        }
        summary?.let { Text(it, fontSize = 13.sp) }
        if (problems.isNotEmpty()) {
            Text("${problems.size} problem${if (problems.size == 1) "" else "s"}", color = Color(0xFFFF9F0A))
            problems.take(100).forEach { Hint(it) }
        }
        Hint("In Mihon: More → Settings → Data and storage → Create backup. Yomiko reads the library and read chapters, finds each title on your Suwayomi server (same source, exact title match) and adds it to your library. Needs a connected Suwayomi server with the same extensions installed.")
    }
}

@Composable
fun LogsPane() {
    val ctx = LocalContext.current
    var onlyErrors by remember { mutableStateOf(false) }
    val open = remember { mutableStateMapOf<String, Boolean>() }
    val entries = AppLog.entries.filter { !onlyErrors || it.level == "error" }

    LazyColumn(Modifier.fillMaxSize()) {
        item {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Switch(checked = onlyErrors, onCheckedChange = { onlyErrors = it })
                    Text("  Errors only")
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = {
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, AppLog.report(entries))
                        }
                        ctx.startActivity(Intent.createChooser(send, "Share report"))
                    }) { Text("Share report") }
                    OutlinedButton(onClick = {
                        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                        cm.setPrimaryClip(ClipData.newPlainText("Yomiko report", AppLog.report(entries)))
                        Store.message = "Report copied."
                    }) { Text("Copy") }
                    TextButton(onClick = { AppLog.clear() }) { Text("Clear", color = MaterialTheme.colorScheme.error) }
                }
                Hint("The report contains app and Android versions, your sources and each logged error with the server's response. It never contains passwords.")
            }
        }
        if (entries.isEmpty()) item { Text("No errors logged.", modifier = Modifier.padding(16.dp), color = Color.Gray) }
        items(entries, key = { it.id }) { e ->
            val isOpen = open[e.id] == true
            Column(Modifier.fillMaxWidth().clickable { open[e.id] = !isOpen }.padding(horizontal = 16.dp, vertical = 8.dp)) {
                Row {
                    Text(when (e.level) { "error" -> "⛔ "; "warning" -> "⚠️ "; else -> "ℹ️ " } + e.category + (e.operation?.let { " · $it" } ?: ""),
                        fontSize = 12.sp, modifier = Modifier.weight(1f))
                    Text(e.date.takeLast(9).take(8), fontSize = 11.sp, color = Color.Gray)
                }
                e.source?.let { Text(it, fontSize = 11.sp, color = Color.Gray, maxLines = 1) }
                if (!isOpen) Text(e.message, fontSize = 13.sp, maxLines = 2)
                else SelectionContainer {
                    Column {
                        Text(e.message, fontSize = 13.sp)
                        e.details?.let { Text(it, fontSize = 11.sp, fontFamily = FontFamily.Monospace, color = Color.Gray) }
                    }
                }
            }
        }
    }
}
