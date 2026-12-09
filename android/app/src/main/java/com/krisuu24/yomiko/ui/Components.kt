@file:OptIn(ExperimentalFoundationApi::class, ExperimentalMaterial3Api::class)

package com.krisuu24.yomiko.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import coil.request.ImageRequest

private val YomikoDark = darkColorScheme(
    primary = Color(0xFFE60012),
    onPrimary = Color.White,
    secondary = Color(0xFFFF6B75),
    background = Color(0xFF111317),
    surface = Color(0xFF111317),
    surfaceVariant = Color(0xFF1B1E24),
    onBackground = Color(0xFFEEF0F3),
    onSurface = Color(0xFFEEF0F3)
)

@Composable
fun YomikoTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = YomikoDark, content = content)
}

@Composable
fun RemoteImage(url: String?, headers: Map<String, String>, modifier: Modifier = Modifier,
                contentScale: ContentScale = ContentScale.Crop) {
    val ctx = LocalContext.current
    val req = ImageRequest.Builder(ctx).data(url).apply { headers.forEach { (k, v) -> addHeader(k, v) } }
        .crossfade(true).build()
    AsyncImage(model = req, contentDescription = null, modifier = modifier, contentScale = contentScale)
}

@Composable
fun CoverCell(
    title: String, cover: String?, headers: Map<String, String>,
    modifier: Modifier = Modifier,
    unread: Int = 0, isNew: Boolean = false, chapters: Int? = null, locked: Boolean = false,
    onClick: () -> Unit, onLongClick: (() -> Unit)? = null
) {
    Column(modifier.combinedClickable(onClick = onClick, onLongClick = onLongClick)) {
        Box(Modifier.fillMaxWidth().aspectRatio(2f / 3f).clip(RoundedCornerShape(8.dp)).background(Color(0xFF1B1E24))) {
            RemoteImage(cover, headers, Modifier.matchParentSize())
            if (unread > 0) Badge(unread.toString(), MaterialTheme.colorScheme.primary, Color.White, Modifier.align(Alignment.TopStart))
            if (isNew) Badge("NEW", Color(0xFF34C759), Color.Black, Modifier.align(Alignment.TopEnd))
            if (chapters != null) Badge("CH $chapters", Color(0xCC000000), Color.White, Modifier.align(Alignment.BottomStart))
            if (locked) Box(Modifier.align(Alignment.BottomEnd).padding(4.dp).clip(RoundedCornerShape(4.dp))
                .background(Color(0xCC000000)).padding(3.dp)) {
                Icon(Icons.Default.Lock, contentDescription = "Locked", tint = Color(0xFFFFD60A), modifier = Modifier.padding(0.dp))
            }
        }
        Text(title, fontSize = 12.sp, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 4.dp))
    }
}

@Composable
private fun Badge(text: String, bg: Color, fg: Color, modifier: Modifier) {
    Text(text, color = fg, fontSize = 10.sp, modifier = modifier.padding(4.dp).clip(RoundedCornerShape(5.dp))
        .background(bg).padding(horizontal = 5.dp, vertical = 2.dp))
}

/** Search box that is always visible (no scrolling needed). */
@Composable
fun SearchField(value: String, onChange: (String) -> Unit, placeholder: String, modifier: Modifier = Modifier,
                onSearch: (() -> Unit)? = null) {
    OutlinedTextField(
        value = value, onValueChange = onChange, singleLine = true,
        placeholder = { Text(placeholder) },
        leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
        trailingIcon = { if (value.isNotEmpty()) IconButton(onClick = { onChange("") }) { Icon(Icons.Default.Close, contentDescription = "Clear") } },
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(onSearch = { onSearch?.invoke() }),
        modifier = modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 6.dp)
    )
}

@Composable
fun SectionTitle(text: String) {
    Text(text, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary,
        modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
}

/** A list of actions in a dialog. */
@Composable
fun ChoiceDialog(title: String, options: List<Pair<String, () -> Unit>>, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { TextButton(onClick = onDismiss) { Text("Close") } },
        title = { Text(title, maxLines = 2, overflow = TextOverflow.Ellipsis) },
        text = {
            Column {
                options.forEach { (label, action) ->
                    TextButton(onClick = { action(); onDismiss() }, modifier = Modifier.fillMaxWidth()) {
                        Text(label, modifier = Modifier.fillMaxWidth())
                    }
                }
            }
        }
    )
}

/** Groups items by language: pinned languages first, then alphabetical. */
data class LangBucket<T>(val key: String, val name: String, val items: List<T>)

fun <T> langBuckets(items: List<T>, pinned: List<String>, lang: (T) -> String?, sortKey: (T) -> String): List<LangBucket<T>> {
    val dict = LinkedHashMap<String, MutableList<T>>()
    val names = HashMap<String, String>()
    for (it in items) {
        val k = com.krisuu24.yomiko.langCanon(lang(it))
        dict.getOrPut(k) { mutableListOf() }.add(it)
        if (k !in names) names[k] = com.krisuu24.yomiko.langName(lang(it))
    }
    val keys = dict.keys.sortedWith { a, b ->
        val ia = pinned.indexOf(a)
        val ib = pinned.indexOf(b)
        when {
            ia >= 0 && ib >= 0 -> ia.compareTo(ib)
            ia >= 0 -> -1
            ib >= 0 -> 1
            else -> (names[a] ?: a).compareTo(names[b] ?: b, ignoreCase = true)
        }
    }
    return keys.map { k -> LangBucket(k, names[k] ?: k, dict[k]!!.sortedBy { sortKey(it).lowercase() }) }
}

@Composable
fun LangHeader(bucket: LangBucket<*>, pinned: Boolean, expanded: Boolean, onToggle: () -> Unit, onPin: () -> Unit,
               extra: String? = null) {
    Row(
        Modifier.fillMaxWidth().combinedClickable(onClick = onToggle, onLongClick = onPin)
            .background(Color(0xFF181B20)).padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        if (pinned) Text("📌")
        Text("${bucket.name} (${bucket.items.size})", style = MaterialTheme.typography.titleSmall)
        Spacer(Modifier.weight(1f))
        if (extra != null) Text(extra, fontSize = 12.sp, color = Color.Gray)
        Text(if (expanded) "▾" else "▸")
    }
}

