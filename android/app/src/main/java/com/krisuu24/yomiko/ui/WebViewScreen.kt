@file:OptIn(ExperimentalMaterial3Api::class)

package com.krisuu24.yomiko.ui

import android.net.Uri
import android.webkit.CookieManager
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.krisuu24.yomiko.LocalNav
import com.krisuu24.yomiko.Store

/**
 * In-app browser for sites that show a check (Cloudflare "Just a moment…", captcha). When the real site is visible, tap Done:
 * Yomiko keeps the cookies and the browser's User-Agent for that site and uses them for LNReader / JS sources and Mihon extensions.
 */
@Composable
fun WebViewScreen(url: String, title: String) {
    val nav = LocalNav.current
    var web by remember { mutableStateOf<WebView?>(null) }

    BackHandler {
        val w = web
        if (w != null && w.canGoBack()) w.goBack() else nav.pop()
    }

    Column(Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text(title, maxLines = 1) },
            navigationIcon = { IconButton(onClick = nav.pop) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back") } },
            actions = {
                TextButton(onClick = {
                    val w = web
                    val host = Uri.parse(url).host
                    if (w != null && host != null) {
                        val cookie = CookieManager.getInstance().getCookie(w.url ?: url).orEmpty()
                        Store.saveWebSession(host, cookie, w.settings.userAgentString)
                        Store.message = "Saved the check for $host. Go back and try the source again."
                    }
                    nav.pop()
                }) { Text("Done") }
            }
        )
        Text("Pass the check on this page. When the real site shows, tap Done.", fontSize = 12.sp, color = Color.Gray,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
        AndroidView(
            modifier = Modifier.fillMaxWidth().weight(1f),
            factory = { ctx ->
                WebView(ctx).apply {
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    CookieManager.getInstance().setAcceptCookie(true)
                    CookieManager.getInstance().setAcceptThirdPartyCookies(this, true)
                    webViewClient = WebViewClient()
                    loadUrl(url)
                    web = this
                }
            },
            onRelease = { it.destroy() }
        )
    }
}

/** Button under an error that looks like a site check (Cloudflare / 403 / 503): opens the site in the in-app browser. */
@Composable
fun WebHint(sourceId: String, message: String) {
    val nav = LocalNav.current
    val src = Store.installed.firstOrNull { it.id == sourceId }
    val site = src?.site
    val blocked = Regex("cloudflare|403|503|challenge|just a moment|webview|captcha", RegexOption.IGNORE_CASE).containsMatchIn(message)
    if (src != null && site != null && blocked) {
        androidx.compose.material3.OutlinedButton(
            onClick = { nav.push(com.krisuu24.yomiko.Screen.Web(site, src.name)) },
            modifier = Modifier.padding(horizontal = 16.dp)
        ) { Text("Open the site to pass the check") }
    }
}
