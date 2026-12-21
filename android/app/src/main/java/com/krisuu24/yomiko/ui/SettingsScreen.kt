@file:OptIn(ExperimentalMaterial3Api::class)

package com.krisuu24.yomiko.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.ScrollableTabRow
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.krisuu24.yomiko.AppError
import com.krisuu24.yomiko.Native
import com.krisuu24.yomiko.Store
import com.krisuu24.yomiko.langCanon
import kotlinx.coroutines.launch

@Composable
fun SettingsScreen() {
    var tab by rememberSaveable { mutableStateOf(0) }
    val tabs = listOf("Extensions", "Suwayomi", "Library", "History", "Reader", "Backup", "Logs", "About")
    Column(Modifier.fillMaxSize()) {
        TopAppBar(title = { Text("Settings") })
        ScrollableTabRow(selectedTabIndex = tab, edgePadding = 8.dp) {
            tabs.forEachIndexed { i, t -> Tab(selected = tab == i, onClick = { tab = i }, text = { Text(t) }) }
        }
        Box(Modifier.fillMaxSize()) {
            when (tab) {
                0 -> ExtensionsPane()
                1 -> SuwayomiPane()
                2 -> LibraryPane()
                3 -> HistoryPane()
                4 -> ReaderPane()
                5 -> BackupPane()
                6 -> LogsPane()
                else -> AboutPane()
            }
        }
    }
}

@Composable
fun PaneColumn(content: @Composable () -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        content()
    }
}

@Composable
fun Hint(text: String) = Text(text, fontSize = 12.sp, color = Color.Gray)

@Composable
private fun SuwayomiPane() {
    val scope = rememberCoroutineScope()
    val cfg = Store.suwayomi
    var url by remember { mutableStateOf(cfg?.url ?: "http://") }
    var user by remember { mutableStateOf(cfg?.username ?: "") }
    var pass by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var err by remember { mutableStateOf<String?>(null) }
    var test by remember { mutableStateOf<String?>(null) }

    PaneColumn {
        Text("Server", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        if (cfg != null) Text("Connected to ${cfg.url} · ${Store.installed.count { it.id.startsWith("suwayomi:") }} sources")
        OutlinedTextField(url, { url = it }, label = { Text("Server URL") }, singleLine = true, modifier = Modifier.fillMaxWidth(),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri))
        OutlinedTextField(user, { user = it }, label = { Text("Username (optional)") }, singleLine = true, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(pass, { pass = it }, label = { Text("Password") }, singleLine = true, modifier = Modifier.fillMaxWidth(),
            visualTransformation = PasswordVisualTransformation())
        Hint("e.g. http://192.168.1.10:4567 or https://example.com/suwayomi. Leave login empty if the server has no authentication. Only basic auth is supported.")
        err?.let { Text(it, color = MaterialTheme.colorScheme.error) }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Button(enabled = !busy && url.length > 9, onClick = {
                scope.launch {
                    busy = true; err = null
                    try { Store.connectSuwayomi(url, user, pass); Store.message = "Connected." }
                    catch (e: Exception) { err = e.message }
                    busy = false
                }
            }) { Text(if (cfg == null) "Connect" else "Save & reconnect") }
            if (busy) CircularProgressIndicator(Modifier.padding(4.dp))
        }
        if (cfg != null) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = {
                    scope.launch {
                        test = try {
                            val eng = Store.suwayomiEngineForTests()
                            val n = eng?.sources()?.size ?: 0
                            "OK – $n sources" + (eng?.about()?.let { " · $it" } ?: "")
                        } catch (e: Exception) { "Failed: ${e.message}" }
                    }
                }) { Text("Test connection") }
                OutlinedButton(onClick = {
                    scope.launch { try { Store.refreshSuwayomi(); Store.message = "Sources refreshed." } catch (e: Exception) { Store.message = e.message } }
                }) { Text("Refresh sources") }
            }
            test?.let { Hint(it) }
            TextButton(onClick = { Store.disconnectSuwayomi() }) { Text("Disconnect", color = MaterialTheme.colorScheme.error) }
        }
        Text("Quick setup", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        Hint("1. Install Suwayomi-Server on a PC / NAS / VPS (needs Java).\n2. In its web UI (default http://HOST:4567) add an extension repository, e.g. Keiyoushi, and install the extensions you want.\n3. Enter the address above and tap Connect. The server's sources appear in Browse.\nAway from home use a VPN (e.g. Tailscale) or expose the server over HTTPS with a password.")
    }
}

@Composable
private fun LibraryPane() {
    var manager by remember { mutableStateOf(false) }
    var share by remember { mutableStateOf(Store.shareBase) }
    val overrides = Store.readerOverrides.keys.count { it.startsWith("t:") }
    PaneColumn {
        Text("Collections", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        Text("${Store.collections.size} collection${if (Store.collections.size == 1) "" else "s"}")
        OutlinedButton(onClick = { manager = true }) { Text("Manage collections") }
        Hint("A title can be in several collections. Each collection can have its own reading mode (title > collection > global default).")

        Text("Sharing", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        OutlinedTextField(share, { share = it; Store.updateShareBase(it) }, label = { Text("Share page address") }, singleLine = true,
            placeholder = { Text(Store.DEFAULT_SHARE_BASE) }, modifier = Modifier.fillMaxWidth(),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri))
        Hint("Address of the share page (default: https://terazbedzie.zapto.org/yomiko/share/). Share link then creates …/t?… for a title or …/r?… for a repository, which opens Yomiko on the other phone. Clear the field to share direct yomiko:// links, which only work for people who already have the app.")

        Text("Reading mode overrides", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        Text("$overrides title${if (overrides == 1) "" else "s"} with their own reading mode")
        if (overrides > 0) TextButton(onClick = { Store.resetTitleOverrides() }) { Text("Reset all per-title modes", color = MaterialTheme.colorScheme.error) }
    }
    if (manager) CollectionsManagerDialog { manager = false }
}

@Composable
private fun ReaderPane() {
    val langs = (Store.installed.map { langCanon(it.lang) } + Store.pinnedLangs + "English").toSortedSet().filter { it != "Other" }
    PaneColumn {
        Text("Default reading mode (manga / manhwa)", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        listOf("scroll" to "Scroll", "tap" to "Tap left / right", "paged" to "One page at a time").forEach { (k, v) ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                RadioButton(selected = Store.readerMode == k, onClick = { Store.updateReaderMode(k) })
                Text(v)
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Switch(checked = Store.readerRtl, onCheckedChange = { Store.updateReaderRtl(it) })
            Text("  Right-to-left (left tap / right swipe = next page)")
        }
        Hint("Scroll: swipe through the chapter. Tap: like scroll, but tapping the right side goes forward and the left side back (tall pages scroll first). One page at a time: a single image, centred and fitted to the screen – tap the sides or swipe to change it. Tap the middle to show or hide the menu. Your position is saved per chapter. A collection or a single title can override this.")

        Text("Novels", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Text size ${Store.novelFontSize}")
            Slider(value = Store.novelFontSize.toFloat(), onValueChange = { Store.updateNovelFontSize(it.toInt()) },
                valueRange = 12f..36f, modifier = Modifier.weight(1f).padding(start = 12.dp))
        }
        Text("The quick brown fox jumps over the lazy dog.", fontSize = Store.novelFontSize.sp)

        Text("Pinned languages", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        langs.forEach { l ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Switch(checked = Store.pinnedLangs.contains(l), onCheckedChange = { Store.togglePinned(l) })
                Text("  $l")
            }
        }
        Hint("Pinned languages are listed first (and expanded) in Browse and Search. Global search runs only in pinned languages right away; other languages start when you expand them.")

        Text("Favourite sources", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        Text("${Store.favoriteSources.size} favourite source${if (Store.favoriteSources.size == 1) "" else "s"} (tap ★ in Browse)")
        if (Store.favoriteSources.isNotEmpty()) TextButton(onClick = { Store.clearFavorites() }) { Text("Clear favourites", color = MaterialTheme.colorScheme.error) }
    }
}

@Composable
private fun AboutPane() {
    PaneColumn {
        Text("Yomiko", style = MaterialTheme.typography.headlineMedium)
        Text("Manga & novel reader – Android edition (early)", color = Color.Gray)
        Text("Version ${Store.versionName()}", fontSize = 12.sp, color = Color.Gray)
        val scope = rememberCoroutineScope()
        Row(verticalAlignment = Alignment.CenterVertically) {
            OutlinedButton(onClick = { scope.launch { Store.checkForUpdate(true) } }) { Text("Check for updates") }
            Switch(checked = Store.autoUpdateCheck, onCheckedChange = { Store.updateAutoCheck(it) }, modifier = Modifier.padding(start = 12.dp))
            Text("  Check automatically", fontSize = 13.sp)
        }
        Text("Created by Krisuu24", style = MaterialTheme.typography.titleMedium)
        Text("Credits", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        Text("Krisuu24 – author and maintainer of Yomiko\nSuwayomi – server that runs Mihon extensions\nMihon & Keiyoushi – extension ecosystem the Suwayomi sources come from\nLNReader – plugin format used by the iOS app\nJetpack Compose, OkHttp, Coil, kotlinx.serialization")
        Hint("Yomiko is an independent project and is not affiliated with Mihon, Suwayomi, Keiyoushi, LNReader or any content provider. You are responsible for the sources and content you use with it.")
        Hint("Problems? Open Settings → Logs, tap Share report and send it along with a short description.")
        Text("This build", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        Hint(Native.status())
        Text("Web sessions (Cloudflare / site checks)", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary)
        Hint("${Store.webSessionCount} saved. They come from the page you open with “Open the site to pass the check” under a source error.")
        OutlinedButton(onClick = { Store.clearWebSessions(); Store.message = "Web sessions cleared." }) { Text("Clear web sessions") }
        Hint("This Android edition currently supports Suwayomi sources (Mihon extensions via your server). JS / LNReader sources, novels, the translator and source filters are on the roadmap.")
    }
}
