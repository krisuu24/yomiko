@file:OptIn(ExperimentalMaterial3Api::class)

package com.krisuu24.yomiko.ui

import android.graphics.Bitmap
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import kotlinx.coroutines.flow.collectLatest
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.krisuu24.yomiko.AppError
import com.krisuu24.yomiko.CHECK_LOGS
import com.krisuu24.yomiko.Chapter
import com.krisuu24.yomiko.Entry
import com.krisuu24.yomiko.LocalNav
import com.krisuu24.yomiko.PageLoader
import com.krisuu24.yomiko.SourceType
import com.krisuu24.yomiko.Store
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlin.math.pow

@Composable
fun ReaderScreen(entry: Entry, type: SourceType, chapters: List<Chapter>, startIndex: Int) {
    val nav = LocalNav.current
    var index by remember { mutableIntStateOf(startIndex) }
    val chapter = chapters[index]
    var pages by remember(index) { mutableStateOf<List<String>?>(null) }
    var error by remember(index) { mutableStateOf<String?>(null) }
    var paragraphs by remember(index) { mutableStateOf<List<String>?>(null) }
    var novelStartIndex by remember(index) { mutableStateOf(0) }
    var novelStartOffset by remember(index) { mutableStateOf(0) }
    var retryTick by remember { mutableIntStateOf(0) }
    var startPage by remember(index) { mutableIntStateOf(0) }
    var startFrac by remember(index) { mutableDoubleStateOf(0.0) }
    var curPage by remember(index) { mutableIntStateOf(0) }
    var bars by remember(index) { mutableStateOf(true) }
    var readMarked by remember(index) { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    val headers = remember(entry.sourceId) { Store.headersFor(entry.sourceId) }
    val mode = Store.readerModeFor(entry)
    val titleMode = Store.readerOverrides["t:" + entry.id] ?: ""

    LaunchedEffect(index, retryTick) {
        pages = null
        paragraphs = null
        error = null
        try {
            if (type == SourceType.NOVEL) {
                val html = Store.localContent(entry, chapter)
                    ?: (Store.engine(entry.sourceId) ?: throw AppError("Source is not available. $CHECK_LOGS")).content(chapter.url)
                val paras = com.krisuu24.yomiko.htmlToParagraphs(html)
                // start where the reader actually stopped (unless the chapter was already finished)
                val isRead = Store.item(entry.id)?.read?.contains(chapter.url) == true
                val saved = if (isRead) null else Store.progressFor(entry.id, chapter.url)
                novelStartIndex = saved?.page?.takeIf { it in paras.indices } ?: 0
                novelStartOffset = if (saved != null) saved.frac.toInt() else 0
                paragraphs = paras
                Store.touchHistory(entry, type, chapter, novelStartIndex + 1, paras.size)
                return@LaunchedEffect
            }
            val local = if (Store.isDownloaded(entry, chapter)) Store.localPages(entry, chapter) else emptyList()
            val urls = if (local.isNotEmpty()) local
            else (Store.engine(entry.sourceId) ?: throw AppError("Source is not available. $CHECK_LOGS")).pages(chapter.url)
            if (urls.isEmpty()) throw AppError("This chapter has no pages. $CHECK_LOGS")
            val isRead = Store.item(entry.id)?.read?.contains(chapter.url) == true
            val pr = if (!isRead) Store.progressFor(entry.id, chapter.url) else null
            if (pr != null && pr.page < urls.size) { startPage = pr.page; startFrac = pr.frac } else { startPage = 0; startFrac = 0.0 }
            curPage = startPage
            Store.touchHistory(entry, type, chapter, startPage + 1, urls.size)
            pages = urls
        } catch (e: Exception) {
            error = e.message ?: "Could not load the chapter. $CHECK_LOGS"
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            Store.flushProgress()
            Store.flushHistory()
        }
    }

    val onPage: (Int, Double) -> Unit = { p, f ->
        curPage = p
        val total = pages?.size ?: 0
        if (total > 0) {
            Store.setProgress(entry.id, chapter.url, p, f, total)
            Store.touchHistory(entry, type, chapter, p + 1, total)
            if (p >= total - 1 && !readMarked) {
                readMarked = true
                Store.setRead(entry.id, listOf(chapter.url), true)
            }
        }
    }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        val pg = pages
        when {
            error != null -> Column(Modifier.align(Alignment.Center).padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(error ?: "", color = Color.White)
                Button(onClick = { retryTick++ }, modifier = Modifier.padding(top = 12.dp)) { Text("Retry") }
            }
            type == SourceType.NOVEL -> {
                val ps = paragraphs
                if (ps == null) CircularProgressIndicator(Modifier.align(Alignment.Center))
                else key(index, ps) {
                    NovelReader(
                        ps, index + 1 < chapters.size, novelStartIndex, novelStartOffset,
                        onNext = { index += 1 },
                        onProgress = { i, off ->
                            Store.setProgress(entry.id, chapter.url, i, off.toDouble(), ps.size)   // frac = pixel offset for novels
                            Store.touchHistory(entry, type, chapter, i + 1, ps.size)
                        },
                        onFinished = { Store.setRead(entry.id, listOf(chapter.url), true) },
                        onToggleBars = { bars = !bars }, onHideBars = { if (bars) bars = false }
                    )
                }
            }
            pg == null -> CircularProgressIndicator(Modifier.align(Alignment.Center))
            else -> key(index, pg) {
                MangaReader(pg, headers, mode, Store.readerRtl, startPage, startFrac, onPage,
                    onToggleBars = { bars = !bars }, onHideBars = { if (bars) bars = false })
            }
        }

        AnimatedVisibility(visible = bars, modifier = Modifier.align(Alignment.TopStart)) {
            TopAppBar(
                title = {
                    Column {
                        Text(chapter.name, maxLines = 1, fontSize = 15.sp)
                        pages?.let { Text("${minOf(curPage + 1, it.size)} / ${it.size}", fontSize = 11.sp, color = Color.Gray) }
                    }
                },
                navigationIcon = { IconButton(onClick = nav.pop) { Icon(Icons.Default.ArrowBack, contentDescription = "Back") } },
                actions = {
                    IconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreVert, contentDescription = "Menu") }
                    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        if (type == SourceType.NOVEL) {
                            DropdownMenuItem(text = { Text("Text size +") }, onClick = { Store.updateNovelFontSize(Store.novelFontSize + 2) })
                            DropdownMenuItem(text = { Text("Text size −") }, onClick = { Store.updateNovelFontSize(Store.novelFontSize - 2) })
                        } else listOf("" to "Mode: default", "scroll" to "Mode: scroll", "tap" to "Mode: tap left / right", "paged" to "Mode: one page at a time")
                            .forEach { (k, label) ->
                                DropdownMenuItem(text = { Text(if (k == titleMode) "✓ $label" else label) },
                                    onClick = { menu = false; Store.setReaderOverride("t:" + entry.id, k.ifEmpty { null }) })
                            }
                        if (type != SourceType.NOVEL) DropdownMenuItem(text = { Text(if (Store.readerRtl) "✓ Right-to-left" else "Right-to-left") },
                            onClick = { menu = false; Store.updateReaderRtl(!Store.readerRtl) })
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color(0xCC111317))
            )
        }

        pages?.let { pg ->
            Column(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 12.dp),
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (curPage >= pg.size - 1 && index + 1 < chapters.size) {
                    Button(onClick = { index += 1 }) { Text("Next chapter ›") }
                }
                Text("${minOf(curPage + 1, pg.size)} / ${pg.size}", fontSize = 12.sp, color = Color.White,
                    modifier = Modifier.clip(RoundedCornerShape(50)).background(Color(0x99000000)).padding(horizontal = 10.dp, vertical = 4.dp))
            }
        }
    }
}

// ------------------------------------------------------------------ the reader

@Composable
private fun MangaReader(
    pages: List<String>, headers: Map<String, String>, mode: String, rtl: Boolean,
    startPage: Int, startFrac: Double, onPage: (Int, Double) -> Unit,
    onToggleBars: () -> Unit, onHideBars: () -> Unit
) {
    if (mode == "paged") PagedReader(pages, headers, rtl, startPage, onPage, onToggleBars, onHideBars)
    else ScrollReader(pages, headers, mode == "tap", rtl, startPage, startFrac, onPage, onToggleBars, onHideBars)
}

@Composable
private fun ScrollReader(
    pages: List<String>, headers: Map<String, String>, tapMode: Boolean, rtl: Boolean,
    startPage: Int, startFrac: Double, onPage: (Int, Double) -> Unit,
    onToggleBars: () -> Unit, onHideBars: () -> Unit
) {
    val listState = rememberLazyListState()
    val scope = rememberCoroutineScope()
    val ratios = remember(pages) { mutableStateMapOf<Int, Float>() }       // height / width
    val known = ratios.values.sorted()
    val estimate = if (known.isEmpty()) 1.45f else known[known.size / 2]

    // learn every page's size first (first bytes only), nearest to the start page first -> layout doesn't jump
    LaunchedEffect(pages) {
        val order = ArrayList<Int>()
        var d = 0
        while (order.size < pages.size) {
            if (startPage + d < pages.size) order.add(startPage + d)
            if (d > 0 && startPage - d >= 0) order.add(startPage - d)
            d++
        }
        val sem = Semaphore(4)
        coroutineScope {
            order.forEach { i ->
                launch {
                    sem.withPermit {
                        for (attempt in 0 until 4) {
                            if (ratios[i] != null) return@launch
                            val s = PageLoader.probe(pages[i], headers)
                            if (s != null) { ratios[i] = s.second.toFloat() / s.first; return@launch }
                            delay(2000L * (attempt + 1))
                        }
                    }
                }
            }
        }
    }

    // saved position
    LaunchedEffect(pages) {
        if (startPage > 0 || startFrac > 0.0) {
            var waited = 0
            while (ratios[startPage] == null && waited < 1500) { delay(50); waited += 50 }
            val info = listState.layoutInfo
            val h = (info.viewportSize.width * (ratios[startPage] ?: estimate))
            val off = (startFrac * h - info.viewportSize.height * 0.4).toInt().coerceAtLeast(0)
            listState.scrollToItem(startPage.coerceIn(0, pages.lastIndex), off)
        }
    }

    LaunchedEffect(listState) {
        snapshotFlow { position(listState) }.distinctUntilChanged().collect { (p, f) -> onPage(p, f) }
    }
    LaunchedEffect(listState) {
        snapshotFlow { listState.isScrollInProgress }.collect { if (it) onHideBars() }
    }

    Box(
        Modifier.fillMaxSize().pointerInput(tapMode, rtl) {
            detectTapGestures(onTap = { off ->
                if (!tapMode) { onToggleBars(); return@detectTapGestures }
                val third = size.width / 3f
                when {
                    off.x < third -> if (rtl) scope.launch { stepForward(listState, pages.size) } else scope.launch { stepBackward(listState) }
                    off.x > third * 2 -> if (rtl) scope.launch { stepBackward(listState) } else scope.launch { stepForward(listState, pages.size) }
                    else -> onToggleBars()
                }
            })
        }
    ) {
        LazyColumn(state = listState, modifier = Modifier.fillMaxSize()) {
            itemsIndexed(pages, key = { i, _ -> "$i" }) { i, url ->
                val hw = ratios[i] ?: estimate
                PageImage(url, headers, Modifier.fillMaxWidth().aspectRatio(1f / hw), ContentScale.FillBounds) { bmp ->
                    val r = bmp.height.toFloat() / bmp.width
                    val old = ratios[i]
                    if (old == null || kotlin.math.abs(old - r) > 0.001f) ratios[i] = r
                }
            }
        }
    }
}

/** Page under 40% of the viewport height + the position inside it (0..1); the last page when at the end. */
private fun position(state: LazyListState): Pair<Int, Double> {
    val info = state.layoutInfo
    val vh = info.viewportEndOffset - info.viewportStartOffset
    val items = info.visibleItemsInfo
    if (items.isEmpty()) return 0 to 0.0
    val last = info.totalItemsCount - 1
    val lastItem = items.last()
    if (lastItem.index == last && lastItem.offset + lastItem.size <= vh + 2) return last to 1.0
    val probe = vh * 0.4f
    val it = items.firstOrNull { it.offset <= probe && probe < it.offset + it.size } ?: items.first()
    val frac = ((probe - it.offset) / it.size).toDouble().coerceIn(0.0, 1.0)
    return it.index to (frac * 50).toInt() / 50.0
}

private suspend fun stepForward(state: LazyListState, count: Int) {
    val info = state.layoutInfo
    val vh = (info.viewportEndOffset - info.viewportStartOffset).toFloat()
    val first = info.visibleItemsInfo.firstOrNull() ?: return
    val bottom = (first.offset + first.size).toFloat()
    if (bottom - vh > 8f) state.animateScrollBy(minOf(vh * 0.9f, bottom - vh))
    else if (first.index + 1 < count) state.animateScrollToItem(first.index + 1)
}

private suspend fun stepBackward(state: LazyListState) {
    val info = state.layoutInfo
    val vh = (info.viewportEndOffset - info.viewportStartOffset).toFloat()
    if (state.firstVisibleItemScrollOffset > 8) state.animateScrollBy(-minOf(vh * 0.9f, state.firstVisibleItemScrollOffset.toFloat()))
    else if (state.firstVisibleItemIndex > 0) state.animateScrollToItem(state.firstVisibleItemIndex - 1)
}

@Composable
private fun PagedReader(
    pages: List<String>, headers: Map<String, String>, rtl: Boolean, startPage: Int,
    onPage: (Int, Double) -> Unit, onToggleBars: () -> Unit, onHideBars: () -> Unit
) {
    var page by remember { mutableIntStateOf(startPage.coerceIn(0, pages.lastIndex)) }
    fun go(i: Int) { if (i in pages.indices) { page = i; onHideBars() } }
    fun next() = go(page + 1)
    fun prev() = go(page - 1)

    LaunchedEffect(page) {
        onPage(page, 0.0)
        // warm the cache for the neighbours
        if (page + 1 < pages.size) PageLoader.load(pages[page + 1], headers)
        if (page - 1 >= 0) PageLoader.load(pages[page - 1], headers)
    }

    Box(
        Modifier.fillMaxSize()
            .pointerInput(rtl) {
                detectTapGestures(onTap = { off ->
                    val third = size.width / 3f
                    when {
                        off.x < third -> if (rtl) next() else prev()
                        off.x > third * 2 -> if (rtl) prev() else next()
                        else -> onToggleBars()
                    }
                })
            }
            .pointerInput(rtl) {
                var dx = 0f
                detectHorizontalDragGestures(
                    onDragStart = { dx = 0f },
                    onDragEnd = {
                        val forward = if (rtl) dx > 120f else dx < -120f
                        val back = if (rtl) dx < -120f else dx > 120f
                        if (forward) next() else if (back) prev()
                    },
                    onHorizontalDrag = { _, d -> dx += d }
                )
            }
    ) {
        key(page) { PageImage(pages[page], headers, Modifier.fillMaxSize(), ContentScale.Fit) }
    }
}

/** A page that keeps retrying until it loads (the effect is cancelled when the page leaves the screen). */
@Composable
fun PageImage(url: String, headers: Map<String, String>, modifier: Modifier, contentScale: ContentScale,
              onLoaded: (Bitmap) -> Unit = {}) {
    var bmp by remember(url) { mutableStateOf(PageLoader.cached(url)) }
    var attempt by remember(url) { mutableIntStateOf(0) }
    LaunchedEffect(url) {
        var n = 0
        while (bmp == null) {
            val b = PageLoader.load(url, headers)
            if (b != null) { bmp = b; break }
            n++
            attempt = n
            delay(minOf(15_000L, (1000 * 1.7.pow(n)).toLong()))
        }
        bmp?.let(onLoaded)
    }
    val b = bmp
    Box(modifier.background(Color(0xFF17191E)), contentAlignment = Alignment.Center) {
        if (b != null) {
            Image(bitmap = b.asImageBitmap(), contentDescription = null, contentScale = contentScale, modifier = Modifier.fillMaxSize())
        } else {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                CircularProgressIndicator(Modifier.size(28.dp), strokeWidth = 2.dp)
                if (attempt > 0) Text("Couldn’t load this page – retrying… ($attempt)", fontSize = 12.sp, color = Color.Gray,
                    modifier = Modifier.padding(top = 8.dp))
            }
        }
    }
}

@Composable
private fun NovelReader(
    paragraphs: List<String>, hasNext: Boolean, startIndex: Int, startOffset: Int,
    onNext: () -> Unit, onProgress: (Int, Int) -> Unit, onFinished: () -> Unit,
    onToggleBars: () -> Unit, onHideBars: () -> Unit
) {
    val state = rememberLazyListState(initialFirstVisibleItemIndex = startIndex, initialFirstVisibleItemScrollOffset = startOffset)
    LaunchedEffect(state) { snapshotFlow { state.isScrollInProgress }.collect { if (it) onHideBars() } }
    // remember where the reader is (top visible paragraph + pixel offset)
    LaunchedEffect(state) {
        snapshotFlow { state.firstVisibleItemIndex to state.firstVisibleItemScrollOffset }
            .distinctUntilChanged()
            .collect { (i, off) -> onProgress(i, off) }
    }
    // the end of the text stayed in view for a moment -> chapter finished
    LaunchedEffect(state) {
        snapshotFlow { state.canScrollForward }.collectLatest { can ->
            if (!can) {
                delay(1500)
                onFinished()
            }
        }
    }
    LazyColumn(
        state = state,
        modifier = Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures(onTap = { onToggleBars() }) },
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 80.dp, bottom = 96.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        items(paragraphs.size) { i ->
            Text(paragraphs[i], fontSize = Store.novelFontSize.sp, lineHeight = (Store.novelFontSize * 1.5f).sp, color = Color(0xFFEEF0F3))
        }
        if (hasNext) item { Button(onClick = onNext) { Text("Next chapter ›") } }
    }
}
