package com.krisuu24.yomiko

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Public
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import com.krisuu24.yomiko.ui.BrowseScreen
import com.krisuu24.yomiko.ui.DetailScreen
import com.krisuu24.yomiko.ui.DownloadsScreen
import com.krisuu24.yomiko.ui.LibraryScreen
import com.krisuu24.yomiko.ui.ReaderScreen
import com.krisuu24.yomiko.ui.SearchScreen
import com.krisuu24.yomiko.ui.SettingsScreen
import com.krisuu24.yomiko.ui.SourceScreen
import com.krisuu24.yomiko.ui.UpdateDialog
import com.krisuu24.yomiko.ui.WebViewScreen
import com.krisuu24.yomiko.ui.YomikoTheme

sealed class Screen {
    data class Detail(val entry: Entry, val type: SourceType) : Screen()
    data class Source(val src: InstalledSource) : Screen()
    data class Reader(val entry: Entry, val type: SourceType, val chapters: List<Chapter>, val index: Int) : Screen()
    data class Web(val url: String, val title: String) : Screen()
}

class Nav(val push: (Screen) -> Unit, val pop: () -> Unit)

val LocalNav = staticCompositionLocalOf<Nav> { error("Nav not provided") }

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        Store.handleUri(intent?.data)
        setContent {
            YomikoTheme { Root() }
        }
    }

    override fun onResume() {
        super.onResume()
        Store.refreshMihon(this)          // picks up extensions installed / removed while the app was in the background
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        Store.handleUri(intent.data)
    }
}

@Composable
fun Root() {
    var tab by rememberSaveable { mutableStateOf(0) }
    val stack = remember { mutableStateListOf<Screen>() }
    val nav = remember { Nav(push = { stack.add(it) }, pop = { if (stack.isNotEmpty()) stack.removeAt(stack.lastIndex) }) }

    BackHandler(enabled = stack.isNotEmpty()) { nav.pop() }

    // new version on GitHub -> popup
    LaunchedEffect(Unit) { Store.checkForUpdate(false) }
    Store.update?.let { UpdateDialog(it) }

    // a title opened from a shared link
    LaunchedEffect(Store.pendingOpen) {
        Store.pendingOpen?.let {
            stack.add(Screen.Detail(it.entry, it.type))
            Store.pendingOpen = null
        }
    }

    CompositionLocalProvider(LocalNav provides nav) {
        Box(Modifier.fillMaxSize()) {
            Scaffold(
                bottomBar = {
                    NavigationBar {
                        val tabs = listOf("Library" to Icons.Default.Home, "Browse" to Icons.Default.Public,
                            "Search" to Icons.Default.Search, "Downloads" to Icons.Default.Download,
                            "Settings" to Icons.Default.Settings)
                        tabs.forEachIndexed { i, (label, icon) ->
                            NavigationBarItem(selected = tab == i, onClick = { tab = i },
                                icon = { Icon(icon, contentDescription = label) }, label = { Text(label) })
                        }
                    }
                }
            ) { pad ->
                Box(Modifier.padding(pad).fillMaxSize()) {
                    when (tab) {
                        0 -> LibraryScreen()
                        1 -> BrowseScreen()
                        2 -> SearchScreen()
                        3 -> DownloadsScreen()
                        else -> SettingsScreen()
                    }
                }
            }
            stack.lastOrNull()?.let { top ->
                Surface(Modifier.fillMaxSize()) {
                    when (top) {
                        is Screen.Detail -> DetailScreen(top.entry, top.type)
                        is Screen.Source -> SourceScreen(top.src)
                        is Screen.Reader -> ReaderScreen(top.entry, top.type, top.chapters, top.index)
                        is Screen.Web -> WebViewScreen(top.url, top.title)
                    }
                }
            }
        }
        Store.message?.let { m ->
            AlertDialog(
                onDismissRequest = { Store.message = null },
                confirmButton = { TextButton(onClick = { Store.message = null }) { Text("OK") } },
                title = { Text("Yomiko") },
                text = { Text(m) }
            )
        }
    }
}
