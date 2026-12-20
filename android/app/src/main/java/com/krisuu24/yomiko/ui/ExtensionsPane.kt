@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)

package com.krisuu24.yomiko.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.krisuu24.yomiko.ApkInstaller
import com.krisuu24.yomiko.MihonIndexEntry
import com.krisuu24.yomiko.Native
import com.krisuu24.yomiko.RemoteSource
import com.krisuu24.yomiko.Repo
import com.krisuu24.yomiko.SourceType
import com.krisuu24.yomiko.Store
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

private const val LNREADER_REPO = "https://raw.githubusercontent.com/LNReader/lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json"
private const val KEIYOUSHI_REPO = "https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.pb"

@Composable
fun ExtensionsPane() {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var query by remember { mutableStateOf("") }
    var jsIndex by remember { mutableStateOf(mapOf<String, List<RemoteSource>>()) }
    var mihonIndex by remember { mutableStateOf(mapOf<String, List<MihonIndexEntry>>()) }
    val errors = remember { mutableStateMapOf<String, String>() }
    val busy = remember { mutableStateListOf<String>() }
    val open = remember { mutableStateMapOf<String, Boolean>() }
    var newJs by remember { mutableStateOf("") }
    var newMihon by remember { mutableStateOf("") }

    LaunchedEffect(Store.repos.map { it.url }) {
        for (r in Store.repos) {
            try { jsIndex = jsIndex + (r.url to Store.fetchJsIndex(r.url)); errors.remove(r.url) }
            catch (e: Exception) { errors[r.url] = e.message ?: "error" }
        }
    }
    LaunchedEffect(Store.mihonRepos.map { it.url }) {
        for (r in Store.mihonRepos) {
            try { mihonIndex = mihonIndex + (r.url to Store.fetchMihonIndex(r.url)); errors.remove(r.url) }
            catch (e: Exception) { errors[r.url] = e.message ?: "error" }
        }
    }
    LaunchedEffect(Unit) { Store.refreshMihon(ctx) }

    val q = query.trim()

    Column(Modifier.fillMaxSize()) {
        SearchField(query, { query = it }, "Search extensions")
        LazyColumn(Modifier.fillMaxSize()) {
            // ------------------------------------------------------------ JS / LNReader
            item { SectionTitle("JS & LNReader sources") }
            if (Native.js == null) item {
                Text("JS / LNReader support is not available in this build: ${Native.jsReason()}.",
                    color = Color(0xFFFF9F0A), fontSize = 12.sp, modifier = Modifier.padding(horizontal = 16.dp))
            }
            items(Store.repos, key = { "jr-" + it.url }) { r ->
                RepoRow(r, errors[r.url], onRemove = { Store.removeJsRepo(r.url) })
            }
            item {
                AddRepoRow(newJs, { newJs = it }, "https://…/index.json") {
                    scope.launch {
                        try { Store.addJsRepo(newJs); newJs = "" } catch (e: Exception) { Store.message = e.message }
                    }
                }
            }
            item {
                OutlinedButton(onClick = {
                    scope.launch { try { Store.addJsRepo(LNREADER_REPO) } catch (e: Exception) { Store.message = e.message } }
                }, modifier = Modifier.padding(horizontal = 16.dp)) { Text("Add LNReader repository (novels)") }
            }
            for (repo in Store.repos) {
                val list = jsIndex[repo.url] ?: continue
                val filtered = if (q.isEmpty()) list else list.filter { it.name.contains(q, ignoreCase = true) }
                val isOpen = open["jh-" + repo.url] ?: false
                item(key = "jh-" + repo.url) {
                    HeaderRow("${repo.name} (${list.size})", isOpen || q.isNotEmpty()) { open["jh-" + repo.url] = !isOpen }
                }
                if (isOpen || q.isNotEmpty()) {
                    if (q.isNotEmpty()) {
                        items(filtered, key = { "j-" + repo.url + it.id }) { s -> JsRow(s, repo, busy, scope) }
                    } else {
                        for (b in langBuckets(filtered, Store.pinnedLangs, { it.lang }, { it.name })) {
                            val k = "jl-" + repo.url + b.key
                            val exp = open[k] ?: Store.pinnedLangs.contains(b.key)
                            item(key = k) { LangHeader(b, Store.pinnedLangs.contains(b.key), exp, { open[k] = !exp }, { Store.togglePinned(b.key) }) }
                            if (exp) items(b.items, key = { "j-" + repo.url + it.id }) { s -> JsRow(s, repo, busy, scope) }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Mihon extensions
            item { SectionTitle("Mihon extensions (native)") }
            if (Native.mihon == null) item {
                Text("Mihon extension support is not available in this build: ${Native.mihonReason()}.",
                    color = Color(0xFFFF9F0A), fontSize = 12.sp, modifier = Modifier.padding(horizontal = 16.dp))
            }
            item {
                Text("Mihon extensions are made by third parties; they run inside Yomiko with its permissions. Install only from repositories you trust.",
                    fontSize = 12.sp, color = Color.Gray, modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
            }
            item {
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Install without the Android installer")
                        Text(if (Store.mihonPrivateInstall) "Extensions are kept inside Yomiko and load instantly – no popup per extension."
                             else "Each extension is installed with the normal Android installer (one popup each).",
                            fontSize = 12.sp, color = Color.Gray)
                    }
                    Switch(checked = Store.mihonPrivateInstall, onCheckedChange = { Store.updateMihonPrivateInstall(it) })
                }
            }
            if ((Native.mihon?.maxLib ?: 1.5) < 1.6) item {
                Text("This build loads extensions built for API 1.4–1.5. Extensions marked “API 1.6” (KeiSource, the newest Keiyoushi format) are listed but can't be installed from here.",
                    fontSize = 12.sp, color = Color(0xFFFF9F0A), modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
            }
            item { Text("Installed (${Store.mihonExtensions.size})", modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) }
            items(Store.mihonExtensions, key = { "mi-" + it.pkg }) { e ->
                Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(e.name.removePrefix("Tachiyomi: "))
                            Text("v${e.versionName} · ${e.sources.size} source${if (e.sources.size == 1) "" else "s"}", fontSize = 12.sp, color = Color.Gray)
                        }
                        TextButton(onClick = { Store.uninstallMihonExtension(ctx, e) }) { Text("Remove", color = MaterialTheme.colorScheme.error) }
                    }
                    e.error?.let { Text(it, color = MaterialTheme.colorScheme.error, fontSize = 12.sp) }
                }
            }
            items(Store.mihonRepos, key = { "mr-" + it.url }) { r ->
                RepoRow(r, errors[r.url], onRemove = { Store.removeMihonRepo(r.url) })
            }
            item {
                AddRepoRow(newMihon, { newMihon = it }, "https://…/index.min.json") {
                    scope.launch {
                        try { Store.addMihonRepo(newMihon); newMihon = "" } catch (e: Exception) { Store.message = e.message }
                    }
                }
            }
            item {
                OutlinedButton(onClick = {
                    scope.launch { try { Store.addMihonRepo(KEIYOUSHI_REPO) } catch (e: Exception) { Store.message = e.message } }
                }, modifier = Modifier.padding(horizontal = 16.dp)) { Text("Add Keiyoushi repository") }
            }
            for (repo in Store.mihonRepos) {
                val list = mihonIndex[repo.url] ?: continue
                val filtered = if (q.isEmpty()) list else list.filter { it.name.contains(q, ignoreCase = true) }
                val isOpen = open["mh-" + repo.url] ?: false
                item(key = "mh-" + repo.url) {
                    HeaderRow("${repo.name} (${list.size})", isOpen || q.isNotEmpty()) { open["mh-" + repo.url] = !isOpen }
                }
                if (isOpen || q.isNotEmpty()) {
                    if (q.isNotEmpty()) {
                        items(filtered.take(200), key = { "m-" + repo.url + it.pkg }) { e -> MihonRow(e, repo, busy, scope) }
                    } else {
                        for (b in langBuckets(filtered, Store.pinnedLangs, { it.lang }, { it.name })) {
                            val k = "ml-" + repo.url + b.key
                            val exp = open[k] ?: Store.pinnedLangs.contains(b.key)
                            item(key = k) { LangHeader(b, Store.pinnedLangs.contains(b.key), exp, { open[k] = !exp }, { Store.togglePinned(b.key) }) }
                            if (exp) items(b.items, key = { "m-" + repo.url + it.pkg }) { e -> MihonRow(e, repo, busy, scope) }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun RepoRow(repo: Repo, error: String?, onRemove: () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(repo.name)
                Text(repo.url, fontSize = 11.sp, color = Color.Gray, maxLines = 1)
            }
            IconButton(onClick = onRemove) { Icon(Icons.Default.Close, contentDescription = "Remove") }
        }
        error?.let { Text(it, color = MaterialTheme.colorScheme.error, fontSize = 12.sp) }
    }
}

@Composable
private fun AddRepoRow(value: String, onChange: (String) -> Unit, placeholder: String, onAdd: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        OutlinedTextField(value, onChange, singleLine = true, placeholder = { Text(placeholder) }, modifier = Modifier.weight(1f))
        TextButton(onClick = onAdd, enabled = value.trim().length > 8) { Text("Add") }
    }
}

@Composable
private fun HeaderRow(text: String, expanded: Boolean, onToggle: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onToggle).padding(horizontal = 16.dp, vertical = 12.dp)) {
        Text(text, modifier = Modifier.weight(1f), style = MaterialTheme.typography.titleSmall)
        Text(if (expanded) "▾" else "▸")
    }
}

@Composable
private fun JsRow(s: RemoteSource, repo: Repo, busy: MutableList<String>, scope: CoroutineScope) {
    val inst = Store.installed.firstOrNull { it.id == s.id }
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        RemoteImage(s.iconUrl?.let { runCatching { java.net.URI(repo.url).resolve(it).toString() }.getOrNull() }, emptyMap(),
            Modifier.size(34.dp).clip(RoundedCornerShape(8.dp)), ContentScale.Fit)
        Column(Modifier.weight(1f)) {
            Text(s.name)
            Text("${(s.type ?: SourceType.MANGA).name.lowercase()} · v${s.version}", fontSize = 12.sp, color = Color.Gray)
        }
        if (busy.contains(s.id)) CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
        else if (inst != null && inst.version == s.version) TextButton(onClick = { Store.uninstallJs(s.id) }) { Text("Remove") }
        else Button(onClick = {
            scope.launch {
                busy.add(s.id)
                try { Store.installJs(s, repo) } catch (e: Exception) { Store.message = "Install failed: ${e.message}" }
                busy.remove(s.id)
            }
        }) { Text(if (inst != null) "Update" else "Install") }
    }
}

@Composable
private fun MihonRow(e: MihonIndexEntry, repo: Repo, busy: MutableList<String>, scope: CoroutineScope) {
    val ctx = LocalContext.current
    val inst = Store.mihonExtensions.firstOrNull { it.pkg == e.pkg }
    val base = repo.url.substringBeforeLast("/")
    val lib = e.libVersion.toDoubleOrNull() ?: e.version.substringBeforeLast('.').toDoubleOrNull() ?: 0.0
    val supported = lib in 1.4..(Native.mihon?.maxLib ?: 1.5)
    val upToDate = inst != null && (inst.versionName == e.version || inst.versionCode >= e.code)
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        RemoteImage(e.iconUrl ?: "$base/icon/${e.pkg}.png", emptyMap(), Modifier.size(34.dp).clip(RoundedCornerShape(8.dp)), ContentScale.Fit)
        Column(Modifier.weight(1f)) {
            Text(e.name.removePrefix("Tachiyomi: "))
            Text("v${e.version}" + (if (lib > 0) " · API $lib" else "") + (if (e.nsfw == 1) " · 18+" else "") +
                " · ${e.sources.size} source${if (e.sources.size == 1) "" else "s"}",
                fontSize = 12.sp, color = if (supported || lib == 0.0) Color.Gray else Color(0xFFFF9F0A))
        }
        if (busy.contains(e.pkg)) CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
        else if (upToDate) Text("Installed", fontSize = 12.sp, color = Color(0xFF34C759))
        else if (!supported && lib > 0) Text("API $lib", fontSize = 12.sp, color = Color(0xFFFF9F0A))
        else Button(onClick = {
            scope.launch {
                busy.add(e.pkg)
                try { Store.installMihonExtension(ctx, repo.url, e) } catch (ex: Exception) { Store.message = ex.message }
                busy.remove(e.pkg)
            }
        }) { Text(if (inst != null) "Update" else "Install") }
    }
}
