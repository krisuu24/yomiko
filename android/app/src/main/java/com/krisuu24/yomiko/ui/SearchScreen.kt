@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)

package com.krisuu24.yomiko.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.krisuu24.yomiko.AppError
import com.krisuu24.yomiko.CHECK_LOGS
import com.krisuu24.yomiko.Entry
import com.krisuu24.yomiko.InstalledSource
import com.krisuu24.yomiko.LocalNav
import com.krisuu24.yomiko.Screen
import com.krisuu24.yomiko.Store
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit

data class SearchResult(
    val source: InstalledSource,
    val entries: List<Entry> = emptyList(),
    val error: String? = null,
    val detail: String? = null,
    val done: Boolean = false
)

@Composable
fun SearchScreen() {
    val nav = LocalNav.current
    val scope = rememberCoroutineScope()
    var query by rememberSaveable { mutableStateOf("") }
    var submitted by rememberSaveable { mutableStateOf("") }
    val results = remember { mutableStateMapOf<String, SearchResult>() }
    val started = remember { mutableStateListOf<String>() }
    val overrides = remember { mutableStateMapOf<String, Boolean>() }
    var gen by remember { mutableIntStateOf(0) }
    var failedOpen by remember { mutableStateOf(false) }
    val openFailed = remember { mutableStateMapOf<String, Boolean>() }
    val buckets = langBuckets(Store.installed, Store.pinnedLangs, { it.lang }, { it.name })

    fun isExpanded(key: String) = overrides[key] ?: Store.pinnedLangs.contains(key)

    fun startSearch(srcs: List<InstalledSource>) {
        val todo = srcs.filter { it.id !in started }
        if (todo.isEmpty()) return
        todo.forEach { started.add(it.id); results[it.id] = SearchResult(it) }
        val q = submitted
        val g = gen
        scope.launch {
            val sem = Semaphore(5)
            coroutineScope {
                todo.map { s ->
                    async {
                        sem.withPermit {
                            val eng = Store.engine(s.id)
                            val r = if (eng == null) {
                                SearchResult(s, error = "Source is not available. $CHECK_LOGS", detail = "The source engine is missing.", done = true)
                            } else try {
                                val res = eng.search(q, 1)
                                SearchResult(s, entries = res.entries.take(15).map { Entry(s.id, it.url, it.title, it.cover, it.author, it.summary) }, done = true)
                            } catch (e: Exception) {
                                SearchResult(s, error = e.message ?: "error", detail = (e as? AppError)?.detail, done = true)
                            }
                            if (g == gen) results[s.id] = r
                        }
                    }
                }.awaitAll()
            }
        }
    }

    fun newSearch() {
        val q = query.trim()
        if (q.isEmpty()) return
        gen++
        submitted = q
        results.clear()
        started.clear()
        startSearch(buckets.filter { isExpanded(it.key) }.flatMap { it.items })
    }

    val failed = results.values.filter { it.error != null }.sortedBy { it.source.name.lowercase() }

    Column(Modifier.fillMaxSize()) {
        TopAppBar(title = { Text("Search") })
        SearchField(query, { query = it }, "Search all sources", onSearch = { newSearch() })
        LazyColumn(Modifier.fillMaxSize()) {
            if (Store.installed.isEmpty()) item { Text("No sources installed.", modifier = Modifier.padding(24.dp)) }
            else if (submitted.isEmpty()) item {
                Text("Type a title and press search. Pinned languages (English by default) are searched right away; other languages start when you expand them.",
                    modifier = Modifier.padding(16.dp), color = Color.Gray)
            } else {
                buckets.forEach { b ->
                    val pinned = Store.pinnedLangs.contains(b.key)
                    val expanded = isExpanded(b.key)
                    val hits = b.items.count { results[it.id]?.entries?.isNotEmpty() == true }
                    val running = b.items.any { it.id in started && results[it.id]?.done != true }
                    val any = b.items.any { it.id in started }
                    item(key = "h-" + b.key) {
                        LangHeader(b, pinned, expanded,
                            onToggle = {
                                val now = !expanded
                                overrides[b.key] = now
                                if (now) startSearch(b.items)
                            },
                            onPin = { Store.togglePinned(b.key) },
                            extra = if (running) "searching…" else if (any) "$hits with results" else null)
                    }
                    if (expanded) b.items.forEach { s ->
                        val r = results[s.id]
                        if (r != null && r.error == null && r.entries.isNotEmpty()) {
                            item(key = "r-" + s.id) {
                                Column(Modifier.padding(vertical = 6.dp)) {
                                    Text(s.name, fontSize = 13.sp, color = Color.Gray, modifier = Modifier.padding(horizontal = 16.dp))
                                    val headers = Store.headersFor(s.id)
                                    LazyRow(contentPadding = PaddingValues(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                        items(r.entries, key = { it.id }) { e ->
                                            val bd = Store.badge(e)
                                            CoverCell(e.title, e.cover, headers, Modifier.width(100.dp), chapters = bd?.first, locked = bd?.second ?: false,
                                                onClick = { nav.push(Screen.Detail(e, s.type)) })
                                        }
                                    }
                                }
                            }
                        } else if (s.id in started && r?.done != true) {
                            item(key = "p-" + s.id) {
                                Row(Modifier.padding(horizontal = 16.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
                                    Text(s.name, fontSize = 13.sp, color = Color.Gray)
                                }
                            }
                        }
                    }
                }
                if (failed.isNotEmpty()) {
                    item(key = "failed-h") {
                        Text("⚠ ${failed.size} source${if (failed.size == 1) "" else "s"} failed ${if (failedOpen) "▾" else "▸"}",
                            color = Color(0xFFFF9F0A),
                            modifier = Modifier.fillMaxWidth().clickable { failedOpen = !failedOpen }.padding(16.dp))
                    }
                    if (failedOpen) items(failed, key = { "f-" + it.source.id }) { f ->
                        val open = openFailed[f.source.id] == true
                        Column(Modifier.fillMaxWidth().clickable { openFailed[f.source.id] = !open }.padding(horizontal = 16.dp, vertical = 6.dp)) {
                            Text(f.source.name)
                            if (!open) Text(f.error ?: "", color = MaterialTheme.colorScheme.error, fontSize = 12.sp, maxLines = 1)
                            else SelectionContainer {
                                Text(f.detail ?: f.error ?: "", fontFamily = FontFamily.Monospace, fontSize = 12.sp)
                            }
                        }
                    }
                }
            }
        }
    }
}
