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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.StarBorder
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.krisuu24.yomiko.Entry
import com.krisuu24.yomiko.InstalledSource
import com.krisuu24.yomiko.LocalNav
import com.krisuu24.yomiko.Screen
import com.krisuu24.yomiko.Store
import com.krisuu24.yomiko.langName
import kotlinx.coroutines.launch

@Composable
fun SourceRow(src: InstalledSource, onClick: () -> Unit) {
    val fav = Store.isFavorite(src.id)
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        RemoteImage(src.iconUrl, Store.headersFor(src.id), Modifier.size(36.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(8.dp)), ContentScale.Fit)
        Column(Modifier.weight(1f)) {
            Text(src.name)
            Text(langName(src.lang) + (src.origin?.let { " · $it" } ?: ""), fontSize = 12.sp, color = androidx.compose.ui.graphics.Color.Gray)
        }
        IconButton(onClick = { Store.toggleFavorite(src.id) }) {
            Icon(if (fav) Icons.Default.Star else Icons.Default.StarBorder, contentDescription = "Favourite",
                tint = if (fav) androidx.compose.ui.graphics.Color(0xFFFFD60A) else androidx.compose.ui.graphics.Color.Gray)
        }
    }
}

@Composable
fun BrowseScreen() {
    val nav = LocalNav.current
    var query by rememberSaveable { mutableStateOf("") }
    val overrides = remember { mutableStateMapOf<String, Boolean>() }
    val q = query.trim()
    val sources = Store.installed.filter { q.isEmpty() || it.name.contains(q, ignoreCase = true) }
    val favs = Store.installed.filter { Store.isFavorite(it.id) }.sortedBy { it.name.lowercase() }
    val buckets = langBuckets(sources, Store.pinnedLangs, { it.lang }, { it.name })

    Column(Modifier.fillMaxSize()) {
        TopAppBar(title = { Text("Browse") })
        SearchField(query, { query = it }, "Filter sources")
        LazyColumn(Modifier.fillMaxSize()) {
            if (Store.installed.isEmpty()) item {
                Text("No sources yet. Connect your Suwayomi server in Settings → Suwayomi.", modifier = Modifier.padding(24.dp))
            }
            if (q.isEmpty() && favs.isNotEmpty()) {
                item { SectionTitle("★ Favourites") }
                items(favs, key = { "fav-" + it.id }) { s -> SourceRow(s) { nav.push(Screen.Source(s)) } }
            }
            if (q.isNotEmpty()) {
                items(sources, key = { it.id }) { s -> SourceRow(s) { nav.push(Screen.Source(s)) } }
            } else {
                buckets.forEach { b ->
                    val pinned = Store.pinnedLangs.contains(b.key)
                    val expanded = overrides[b.key] ?: pinned
                    item(key = "h-" + b.key) {
                        LangHeader(b, pinned, expanded, { overrides[b.key] = !expanded }, { Store.togglePinned(b.key) })
                    }
                    if (expanded) items(b.items, key = { it.id }) { s -> SourceRow(s) { nav.push(Screen.Source(s)) } }
                }
            }
        }
    }
}

@Composable
fun SourceScreen(src: InstalledSource) {
    val nav = LocalNav.current
    val scope = rememberCoroutineScope()
    var query by rememberSaveable { mutableStateOf("") }
    var submitted by rememberSaveable { mutableStateOf("") }
    var entries by remember { mutableStateOf(listOf<Entry>()) }
    var page by remember { mutableIntStateOf(1) }
    var hasNext by remember { mutableStateOf(true) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var gen by remember { mutableIntStateOf(0) }
    val headers = remember { Store.headersFor(src.id) }
    val gridState = rememberLazyGridState()

    suspend fun loadMore() {
        if (loading || !hasNext) return
        val eng = Store.engine(src.id)
        if (eng == null) { error = "Source is not available. Check Settings → Logs."; hasNext = false; return }
        loading = true
        val g = gen
        val p = page
        try {
            val res = if (submitted.isEmpty()) eng.popular(p) else eng.search(submitted, p)
            if (g != gen) return
            val known = entries.map { it.id }.toSet()
            val fresh = res.entries.map { Entry(src.id, it.url, it.title, it.cover, it.author, it.summary) }.filter { it.id !in known }
            entries = entries + fresh
            hasNext = res.hasNext && fresh.isNotEmpty()
            page = p + 1
        } catch (e: Exception) {
            if (g != gen) return
            error = e.message
            hasNext = false
        } finally {
            if (g == gen) loading = false
        }
    }

    LaunchedEffect(submitted) {
        gen++
        entries = emptyList(); page = 1; hasNext = true; loading = false; error = null
        loadMore()
    }
    LaunchedEffect(gridState) {
        snapshotFlow { gridState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0 }.collect { last ->
            if (entries.isNotEmpty() && last >= entries.size - 6) loadMore()
        }
    }

    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text(src.name, maxLines = 1) },
            navigationIcon = { IconButton(onClick = nav.pop) { Icon(Icons.Default.ArrowBack, contentDescription = "Back") } }
        )
        SearchField(query, { query = it }, "Search ${src.name}", onSearch = { submitted = query.trim() })
        error?.let {
            Text(it, color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(16.dp))
            WebHint(src.id, it)
        }
        LazyVerticalGrid(
            columns = GridCells.Adaptive(110.dp), state = gridState, modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(12.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            itemsIndexed(entries, key = { _, e -> e.id }) { _, e ->
                val b = Store.badge(e)
                CoverCell(e.title, e.cover, headers, chapters = b?.first, locked = b?.second ?: false,
                    onClick = { nav.push(Screen.Detail(e, src.type)) })
            }
        }
        if (loading) CircularProgressIndicator(Modifier.padding(16.dp).align(Alignment.CenterHorizontally))
    }
}
