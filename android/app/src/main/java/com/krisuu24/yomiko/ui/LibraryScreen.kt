@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)

package com.krisuu24.yomiko.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.krisuu24.yomiko.Chapter
import com.krisuu24.yomiko.Entry
import com.krisuu24.yomiko.LibraryItem
import com.krisuu24.yomiko.LocalNav
import com.krisuu24.yomiko.Screen
import com.krisuu24.yomiko.Store
import com.krisuu24.yomiko.chapterLocked
import kotlinx.coroutines.launch

@Composable
fun LibraryScreen() {
    val nav = LocalNav.current
    val scope = rememberCoroutineScope()
    var query by rememberSaveable { mutableStateOf("") }
    var selected by rememberSaveable { mutableStateOf<String?>(null) }   // null = All, "none" = no collection
    var menuOpen by remember { mutableStateOf(false) }
    var itemMenu by remember { mutableStateOf<LibraryItem?>(null) }
    var pickerFor by remember { mutableStateOf<LibraryItem?>(null) }
    var showManager by remember { mutableStateOf(false) }
    var newName by remember { mutableStateOf<String?>(null) }
    var confirmUnread by remember { mutableStateOf(false) }

    val q = query.trim()
    val items = Store.library.filter { it0 ->
        val inColl = when (selected) {
            null -> true
            "none" -> it0.collections.isNullOrEmpty()
            else -> it0.collections?.contains(selected) == true
        }
        inColl && (q.isEmpty() || it0.entry.title.contains(q, ignoreCase = true) || (it0.entry.author ?: "").contains(q, ignoreCase = true))
    }

    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text("Library") },
            actions = {
                if (Store.updating) CircularProgressIndicator(Modifier.size(24.dp).padding(end = 0.dp))
                IconButton(onClick = { menuOpen = true }) { Icon(Icons.Default.MoreVert, contentDescription = "Menu") }
                DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                    DropdownMenuItem(text = { Text("Check for updates") }, onClick = { menuOpen = false; scope.launch { Store.checkUpdates() } })
                    DropdownMenuItem(text = { Text("Manage collections") }, onClick = { menuOpen = false; showManager = true })
                    DropdownMenuItem(text = { Text("Mark everything as read") }, onClick = { menuOpen = false; Store.setAllRead(true) })
                    DropdownMenuItem(text = { Text("Mark everything as unread") }, onClick = { menuOpen = false; confirmUnread = true })
                }
            }
        )
        SearchField(query, { query = it }, "Search library")

        LazyRow(contentPadding = PaddingValues(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            item { FilterChip(selected = selected == null, onClick = { selected = null }, label = { Text("All ${Store.library.size}") }) }
            items(Store.collections, key = { it.id }) { c ->
                val n = Store.library.count { it.collections?.contains(c.id) == true }
                FilterChip(selected = selected == c.id, onClick = { selected = c.id }, label = { Text("${c.name} $n") })
            }
            if (Store.collections.isNotEmpty()) item {
                FilterChip(selected = selected == "none", onClick = { selected = "none" },
                    label = { Text("No collection ${Store.library.count { it.collections.isNullOrEmpty() }}") })
            }
            item { IconButton(onClick = { newName = "" }) { Icon(Icons.Default.Add, contentDescription = "New collection") } }
        }

        if (Store.library.isEmpty()) {
            Text("Library is empty.\nConnect Suwayomi in Settings, browse a source and add a title.",
                modifier = Modifier.padding(32.dp))
        } else if (items.isEmpty()) {
            Text("No titles match.", modifier = Modifier.padding(32.dp))
        }

        LazyVerticalGrid(
            columns = GridCells.Adaptive(110.dp), modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(12.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            items(items, key = { it.id }) { it0 ->
                CoverCell(
                    title = it0.entry.title, cover = it0.entry.cover, headers = Store.headersFor(it0.entry.sourceId),
                    unread = it0.chapters.count { c -> c.url !in it0.read },
                    isNew = !it0.fresh.isNullOrEmpty(),
                    chapters = if (it0.chapters.isEmpty()) null else it0.chapters.size,
                    locked = it0.chapters.any { c -> chapterLocked(c) },
                    onClick = { nav.push(Screen.Detail(it0.entry, it0.type)) },
                    onLongClick = { itemMenu = it0 }
                )
            }
        }
    }

    itemMenu?.let { it0 ->
        ChoiceDialog(it0.entry.title, listOf(
            "Collections & reading mode…" to { pickerFor = it0 },
            "Mark all read" to { Store.setRead(it0.id, it0.chapters.map { c -> c.url }, true) },
            "Mark all unread" to { Store.setRead(it0.id, it0.chapters.map { c -> c.url }, false) },
            "Remove from library (also deletes downloads)" to { Store.toggleLibrary(it0.entry, it0.type, it0.chapters) }
        )) { itemMenu = null }
    }
    pickerFor?.let { CollectionPickerDialog(it.entry) { pickerFor = null } }
    if (showManager) CollectionsManagerDialog { showManager = false }
    newName?.let { current ->
        AlertDialog(
            onDismissRequest = { newName = null },
            title = { Text("New collection") },
            text = { OutlinedTextField(current, { newName = it }, singleLine = true, modifier = Modifier.fillMaxWidth()) },
            confirmButton = {
                TextButton(onClick = {
                    Store.addCollection(current)?.let { selected = it.id }
                    newName = null
                }) { Text("Create") }
            },
            dismissButton = { TextButton(onClick = { newName = null }) { Text("Cancel") } }
        )
    }
    if (confirmUnread) {
        AlertDialog(
            onDismissRequest = { confirmUnread = false },
            title = { Text("Mark everything as unread?") },
            text = { Text("Every chapter of every title in your library will be marked unread.") },
            confirmButton = { TextButton(onClick = { Store.setAllRead(false); confirmUnread = false }) { Text("Mark unread") } },
            dismissButton = { TextButton(onClick = { confirmUnread = false }) { Text("Cancel") } }
        )
    }
}

// ---------------------------------------------------------------- collections dialogs

private val modeOptions = listOf("" to "Default", "scroll" to "Scroll", "tap" to "Tap left / right", "paged" to "One page at a time")

@Composable
fun ModeSelector(label: String, current: String, onSelect: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, modifier = Modifier.weight(1f))
        TextButton(onClick = { open = true }) { Text(modeOptions.firstOrNull { it.first == current }?.second ?: "Default") }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            modeOptions.forEach { (k, v) -> DropdownMenuItem(text = { Text(v) }, onClick = { open = false; onSelect(k) }) }
        }
    }
}

@Composable
fun CollectionPickerDialog(entry: Entry, onDismiss: () -> Unit) {
    var newName by remember { mutableStateOf("") }
    val item = Store.item(entry.id)
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(entry.title, maxLines = 2) },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Done") } },
        text = {
            Column {
                Text("Collections")
                if (Store.collections.isEmpty()) Text("No collections yet – create one below.")
                Store.collections.forEach { c ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = item?.collections?.contains(c.id) == true, onCheckedChange = { Store.toggleCollection(entry.id, c.id) })
                        Text(c.name)
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(newName, { newName = it }, singleLine = true, placeholder = { Text("New collection") }, modifier = Modifier.weight(1f))
                    TextButton(onClick = {
                        Store.addCollection(newName)?.let { c ->
                            if (Store.item(entry.id)?.collections?.contains(c.id) != true) Store.toggleCollection(entry.id, c.id)
                            newName = ""
                        }
                    }) { Text("Add") }
                }
                ModeSelector("Reading mode for this title", Store.readerOverrides["t:" + entry.id] ?: "") {
                    Store.setReaderOverride("t:" + entry.id, it.ifEmpty { null })
                }
            }
        }
    )
}

@Composable
fun CollectionsManagerDialog(onDismiss: () -> Unit) {
    var newName by remember { mutableStateOf("") }
    var renaming by remember { mutableStateOf<String?>(null) }
    var renameText by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Collections") },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Done") } },
        text = {
            Column {
                Store.collections.forEachIndexed { i, c ->
                    Column(Modifier.padding(vertical = 4.dp)) {
                        if (renaming == c.id) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                OutlinedTextField(renameText, { renameText = it }, singleLine = true, modifier = Modifier.weight(1f))
                                TextButton(onClick = { Store.renameCollection(c.id, renameText); renaming = null }) { Text("Save") }
                            }
                        } else {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(c.name, modifier = Modifier.weight(1f))
                                TextButton(onClick = { Store.moveCollection(i, i - 1) }, enabled = i > 0) { Text("↑") }
                                TextButton(onClick = { Store.moveCollection(i, i + 1) }, enabled = i < Store.collections.size - 1) { Text("↓") }
                                TextButton(onClick = { renaming = c.id; renameText = c.name }) { Text("Rename") }
                                TextButton(onClick = { Store.deleteCollection(c.id) }) { Text("Delete") }
                            }
                        }
                        ModeSelector("Reading mode", Store.readerOverrides["c:" + c.id] ?: "") { Store.setReaderOverride("c:" + c.id, it.ifEmpty { null }) }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(newName, { newName = it }, singleLine = true, placeholder = { Text("New collection") }, modifier = Modifier.weight(1f))
                    TextButton(onClick = { if (Store.addCollection(newName) != null) newName = "" }) { Text("Add") }
                }
            }
        }
    )
}
