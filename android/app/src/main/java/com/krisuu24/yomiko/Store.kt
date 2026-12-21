package com.krisuu24.yomiko

import android.content.Context
import android.net.Uri
import android.util.Base64
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.Job
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Request
import java.io.IOException
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

/** App-wide state (Compose-observable) and persistence. Mirrors the iOS Store. */
object Store {
    /** Share page used until the user types another address (an empty field = direct yomiko:// links). */
    const val DEFAULT_SHARE_BASE = "https://terazbedzie.zapto.org/yomiko/share/"

    private lateinit var ctx: Context
    val json = Json { ignoreUnknownKeys = true; explicitNulls = false; encodeDefaults = true }
    private val ioScope = CoroutineScope(SupervisorJob() + Executors.newSingleThreadExecutor().asCoroutineDispatcher())

    // ---- observable state ----
    var library by mutableStateOf(listOf<LibraryItem>()); private set
    var installed by mutableStateOf(listOf<InstalledSource>()); private set
    var repos by mutableStateOf(listOf<Repo>()); private set
    var collections by mutableStateOf(listOf<LibraryCollection>()); private set
    var readerOverrides by mutableStateOf(mapOf<String, String>()); private set
    var favoriteSources by mutableStateOf(setOf<String>()); private set
    var pinnedLangs by mutableStateOf(listOf("English")); private set
    var suwayomi by mutableStateOf<SuwayomiConfig?>(null); private set
    var message by mutableStateOf<String?>(null)
    var pendingOpen by mutableStateOf<PendingOpen?>(null)
    var updating by mutableStateOf(false); private set
    var readerMode by mutableStateOf("scroll"); private set
    var readerRtl by mutableStateOf(false); private set
    var shareBase by mutableStateOf(DEFAULT_SHARE_BASE); private set
    var historyTick by mutableIntStateOf(0); private set
    var mihonExtensions by mutableStateOf(listOf<MihonExtension>()); private set
    var mihonRepos by mutableStateOf(listOf<Repo>()); private set
    var novelFontSize by mutableIntStateOf(18); private set
    var update by mutableStateOf<UpdateInfo?>(null); private set
    var autoUpdateCheck by mutableStateOf(true); private set
    var mihonPrivateInstall by mutableStateOf(true); private set
    private val mainScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    // ---- non-observable (read on demand) ----
    private val progress = HashMap<String, ReadProgress>()
    private var history = mutableListOf<HistoryItem>()
    private val chapterInfo = HashMap<String, ChapterInfo>()
    private val engines = ConcurrentHashMap<String, SourceEngine>()

    // ------------------------------------------------------------------ persistence

    private fun file(name: String) = File(ctx.filesDir, name)
    private fun prefs() = ctx.getSharedPreferences("yomiko", Context.MODE_PRIVATE)

    private inline fun <reified T> load(name: String): T? = try {
        val f = file(name)
        if (f.exists()) json.decodeFromString<T>(f.readText()) else null
    } catch (e: Exception) { null }

    private inline fun <reified T> saveAsync(name: String, value: T) {
        ioScope.launch {
            try {
                val f = file(name)
                val tmp = File(f.path + ".tmp")
                tmp.writeText(json.encodeToString(value))
                tmp.renameTo(f)
            } catch (e: Exception) { /* best effort */ }
        }
    }

    fun init(context: Context) {
        ctx = context.applicationContext
        library = load<List<LibraryItem>>("library.json") ?: emptyList()
        installed = load<List<InstalledSource>>("installed.json") ?: emptyList()
        repos = load<List<Repo>>("repos.json") ?: emptyList()
        mihonRepos = load<List<Repo>>("mihon_repos.json") ?: emptyList()
        load<Map<String, WebSession>>("web_sessions.json")?.let { webSessions.putAll(it) }
        collections = load<List<LibraryCollection>>("collections.json") ?: emptyList()
        readerOverrides = load<Map<String, String>>("reader_overrides.json") ?: emptyMap()
        favoriteSources = (load<List<String>>("favorites.json") ?: emptyList()).toSet()
        pinnedLangs = load<List<String>>("pinned_langs.json") ?: listOf("English")
        progress.putAll(load<Map<String, ReadProgress>>("progress.json") ?: emptyMap())
        history = (load<List<HistoryItem>>("history.json") ?: emptyList()).toMutableList()
        chapterInfo.putAll(load<Map<String, ChapterInfo>>("chapter_info.json") ?: emptyMap())
        AppLog.load(load<List<LogEntry>>("logs.json") ?: emptyList())
        val p = prefs()
        readerMode = p.getString("readerMode", "scroll") ?: "scroll"
        readerRtl = p.getBoolean("readerRtl", false)
        shareBase = p.getString("shareBase", DEFAULT_SHARE_BASE) ?: DEFAULT_SHARE_BASE
        novelFontSize = p.getInt("novelFontSize", 18)
        autoUpdateCheck = p.getBoolean("autoUpdateCheck", true)
        mihonPrivateInstall = p.getBoolean("mihonPrivateInstall", true)
        val url = p.getString("sw_url", null)
        if (url != null) suwayomi = SuwayomiConfig(url, p.getString("sw_user", "") ?: "")
    }

    fun saveLogs(list: List<LogEntry>) = saveAsync("logs.json", list)
    fun versionName(): String = try { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName ?: "?" } catch (e: Exception) { "?" }
    fun filesDir(): File = ctx.filesDir
    fun appContext(): Context = ctx

    // ------------------------------------------------------------------ settings

    fun updateReaderMode(m: String) { readerMode = m; prefs().edit().putString("readerMode", m).apply() }
    fun updateReaderRtl(b: Boolean) { readerRtl = b; prefs().edit().putBoolean("readerRtl", b).apply() }
    fun updateMihonPrivateInstall(on: Boolean) { mihonPrivateInstall = on; prefs().edit().putBoolean("mihonPrivateInstall", on).apply() }

    private fun privateExtFile(pkg: String) = File(File(ctx.filesDir, PRIVATE_EXT_DIR).apply { mkdirs() }, safeId(pkg) + ".apk")

    /**
     * Installs a Mihon extension. Default: the APK is kept in Yomiko's private storage and loaded from there - no Android installer,
     * no confirmation popup, nothing to approve per extension. With the switch off the system installer is used (one popup each).
     */
    suspend fun installMihonExtension(context: Context, repoUrl: String, e: MihonIndexEntry) {
        val downloaded = downloadApk(repoUrl, e)
        if (!mihonPrivateInstall) {
            ApkInstaller.install(context, downloaded)
            return
        }
        withContext(Dispatchers.IO) {
            val dest = privateExtFile(e.pkg)
            dest.delete()
            downloaded.copyTo(dest, overwrite = true)
            dest.setReadOnly()                 // Android 14+ refuses to load writable dex files
            downloaded.delete()
        }
        refreshMihon(context)
        val ext = mihonExtensions.firstOrNull { it.pkg == e.pkg }
        message = when {
            ext == null -> "Downloaded, but Yomiko could not read the extension. $CHECK_LOGS"
            ext.error != null -> "Installed, but it can't be loaded: ${ext.error}"
            else -> "${ext.name.removePrefix("Tachiyomi: ")} installed (${ext.sources.size} source${if (ext.sources.size == 1) "" else "s"})."
        }
    }

    fun uninstallMihonExtension(context: Context, ext: MihonExtension) {
        if (ext.isPrivate) {
            privateExtFile(ext.pkg).apply { setWritable(true); delete() }
            refreshMihon(context)
            message = "${ext.name.removePrefix("Tachiyomi: ")} removed."
        } else ApkInstaller.uninstall(context, ext.pkg)
    }

    // ------------------------------------------------------------------ web sessions (Cloudflare etc.)

    private val webSessions = java.util.concurrent.ConcurrentHashMap<String, WebSession>()

    val webSessionCount: Int get() = webSessions.size

    fun webSessionFor(host: String): WebSession? {
        webSessions[host]?.let { return it }
        return webSessions.entries.firstOrNull { (k, _) -> host.endsWith(".$k") || k.endsWith(".$host") }?.value
    }

    fun saveWebSession(host: String, cookie: String, ua: String) {
        webSessions[host] = WebSession(cookie, ua, System.currentTimeMillis())
        saveAsync("web_sessions.json", webSessions.toMap())
    }

    fun clearWebSessions() {
        webSessions.clear()
        saveAsync("web_sessions.json", emptyMap<String, WebSession>())
    }

    /** The cookies of the saved session for this URL, as OkHttp cookies (they win over cookies the app got itself). */
    fun webCookiesFor(url: okhttp3.HttpUrl): List<okhttp3.Cookie> {
        val s = webSessionFor(url.host) ?: return emptyList()
        return s.cookie.split(";").mapNotNull { p ->
            val t = p.trim()
            if (!t.contains("=")) null else okhttp3.Cookie.parse(url, t)
        }
    }

    fun updateAutoCheck(on: Boolean) { autoUpdateCheck = on; prefs().edit().putBoolean("autoUpdateCheck", on).apply() }

    fun dismissUpdate(skip: Boolean) {
        val u = update
        if (skip && u != null) prefs().edit().putString("skippedUpdate", u.version).apply()
        update = null
    }

    /** Asks GitHub for a newer release. Automatic checks run at most every 6 hours and respect "skip this version". */
    suspend fun checkForUpdate(manual: Boolean) {
        if (!manual) {
            if (!autoUpdateCheck) return
            if (System.currentTimeMillis() - prefs().getLong("lastUpdateCheck", 0L) < 6 * 3600 * 1000L) return
        }
        try {
            val info = Updater.latest()
            prefs().edit().putLong("lastUpdateCheck", System.currentTimeMillis()).apply()
            if (info != null && Updater.isNewer(info.version, versionName())) {
                if (manual || prefs().getString("skippedUpdate", "") != info.version) update = info
            } else if (manual) {
                message = "You're on the latest version (${versionName()})."
            }
        } catch (e: Exception) {
            AppLog.add("warning", "update", e.message ?: "update check failed", operation = "checkForUpdate")
            if (manual) message = e.message
        }
    }

    fun updateNovelFontSize(n: Int) { novelFontSize = n.coerceIn(12, 36); prefs().edit().putInt("novelFontSize", novelFontSize).apply() }
    fun updateShareBase(s: String) { shareBase = s.trim(); prefs().edit().putString("shareBase", shareBase).apply() }

    fun isFavorite(id: String) = favoriteSources.contains(id)
    fun toggleFavorite(id: String) {
        favoriteSources = if (favoriteSources.contains(id)) favoriteSources - id else favoriteSources + id
        saveAsync("favorites.json", favoriteSources.toList().sorted())
    }
    fun clearFavorites() { favoriteSources = emptySet(); saveAsync("favorites.json", emptyList<String>()) }
    fun resetTitleOverrides() {
        readerOverrides = readerOverrides.filterKeys { !it.startsWith("t:") }
        saveAsync("reader_overrides.json", readerOverrides)
    }
    fun togglePinned(key: String) {
        pinnedLangs = if (pinnedLangs.contains(key)) pinnedLangs - key else pinnedLangs + key
        saveAsync("pinned_langs.json", pinnedLangs)
    }

    // ------------------------------------------------------------------ Suwayomi

    private fun authHeader(user: String, pass: String): String? =
        if (user.isEmpty()) null else "Basic " + Base64.encodeToString("$user:$pass".toByteArray(), Base64.NO_WRAP)

    fun engine(sourceId: String): SourceEngine? {
        engines[sourceId]?.let { return it }
        if (sourceId.startsWith("suwayomi:")) {
            val cfg = suwayomi ?: return null
            val e = SuwayomiEngine(cfg.url, authHeader(cfg.username, prefs().getString("sw_pass", "") ?: ""),
                sourceId.removePrefix("suwayomi:"))
            engines[sourceId] = e
            return e
        }
        if (sourceId.startsWith("mihon:")) {
            val e = Native.mihon?.engine(sourceId) ?: return null
            engines[sourceId] = e
            return e
        }
        val js = File(File(ctx.filesDir, "sources"), safeId(sourceId) + ".js")
        if (js.exists()) {
            val e = LazyJsEngine(sourceId, js.readText())
            engines[sourceId] = e
            return e
        }
        return null
    }

    private fun safeId(id: String) = id.map { if (it.isLetterOrDigit() || it == '-' || it == '_') it else '_' }.joinToString("")

    // ------------------------------------------------------------------ JS / LNReader repositories

    private suspend fun httpGet(url: String): String = withContext(Dispatchers.IO) {
        try {
            val req = Request.Builder().url(url).header("User-Agent", "Yomiko").build()
            SuwayomiEngine.http.newCall(req).execute().use { r ->
                val text = r.body.string()
                if (r.code >= 400) throw AppError("HTTP ${r.code} for $url. $CHECK_LOGS", text.take(300))
                text
            }
        } catch (e: IOException) {
            throw AppError("Can't reach $url. $CHECK_LOGS", e.message)
        } catch (e: IllegalArgumentException) {
            throw AppError("Invalid address: $url")
        }
    }

    suspend fun fetchJsIndex(url: String): List<RemoteSource> {
        val text = httpGet(url)
        return try { json.decodeFromString<List<RemoteSource>>(text) }
        catch (e: Exception) {
            AppLog.add("error", "source", "Not a valid repository index", operation = "fetchIndex", details = "url: $url\n${e.message}\n${text.take(300)}")
            throw AppError("This is not a valid repository index (expected a JSON array of sources). $CHECK_LOGS")
        }
    }

    suspend fun addJsRepo(url: String) {
        val u = url.trim()
        if (!(u.startsWith("http://") || u.startsWith("https://"))) throw AppError("Invalid repository address.")
        if (repos.any { it.url == u }) return
        fetchJsIndex(u)
        repos = repos + Repo(u, runCatching { java.net.URI(u).host }.getOrNull() ?: u)
        saveAsync("repos.json", repos)
    }

    fun removeJsRepo(url: String) { repos = repos.filter { it.url != url }; saveAsync("repos.json", repos) }

    suspend fun installJs(r: RemoteSource, repo: Repo) {
        val code = httpGet(java.net.URI(repo.url).resolve(r.url).toString())
        val dir = File(ctx.filesDir, "sources").apply { mkdirs() }
        File(dir, safeId(r.id) + ".js").writeText(code)
        engines.remove(r.id)
        val isLN = code.contains("popularNovels")      // LNReader plugin
        val icon = r.iconUrl?.let { runCatching { java.net.URI(repo.url).resolve(it).toString() }.getOrNull() }
        val inst = InstalledSource(r.id, r.name, r.lang, r.version, if (isLN) SourceType.NOVEL else (r.type ?: SourceType.MANGA),
            icon, r.site, repo.name, repo.url)
        installed = installed.filter { it.id != r.id } + inst
        saveAsync("installed.json", installed)
    }

    fun uninstallJs(id: String) {
        installed = installed.filter { it.id != id }
        saveAsync("installed.json", installed)
        runCatching { File(File(ctx.filesDir, "sources"), safeId(id) + ".js").delete() }
        engines.remove(id)
    }

    // ------------------------------------------------------------------ Mihon extensions

    fun refreshMihon(context: Context) {
        val host = Native.mihon ?: return
        val exts = try { host.refresh(context) } catch (e: Throwable) {
            AppLog.add("error", "mihon", "Loading Mihon extensions failed: ${e.message}", operation = "refresh", details = e.stackTraceToString().take(1500))
            return
        }
        mihonExtensions = exts
        engines.keys.filter { it.startsWith("mihon:") }.forEach { engines.remove(it) }
        installed = installed.filter { !it.id.startsWith("mihon:") } + exts.flatMap { it.sources }
        saveAsync("installed.json", installed)
    }

    private suspend fun httpGetBytes(url: String): ByteArray = withContext(Dispatchers.IO) {
        try {
            val req = Request.Builder().url(url).header("User-Agent", "Yomiko").build()
            SuwayomiEngine.http.newCall(req).execute().use { r ->
                val bytes = r.body.bytes()
                if (r.code >= 400) throw AppError("HTTP ${r.code} for $url. $CHECK_LOGS", String(bytes).take(300))
                bytes
            }
        } catch (e: IOException) {
            throw AppError("Can't reach $url. $CHECK_LOGS", e.message)
        } catch (e: IllegalArgumentException) {
            throw AppError("Invalid address: $url")
        }
    }

    /**
     * Loads a Mihon extension index: `index.pb` (gzip protobuf, Keiyoushi's real catalog), the new `index.json`,
     * or the legacy `index.min.json`. If the address points to a stub (Keiyoushi's index.min.json), the neighbouring
     * index.pb / index.json is used instead.
     */
    suspend fun fetchMihonIndex(repoUrl: String): List<MihonIndexEntry> {
        var list = MihonIndex.parse(httpGetBytes(repoUrl))
        val isStub = list.size <= 1 && list.any { it.name.contains("migrate", ignoreCase = true) || it.pkg.endsWith(".keiyoushi") }
        if (list.isEmpty() || isStub) {
            val base = repoUrl.substringBeforeLast("/")
            for (alt in listOf("$base/index.pb", "$base/index.json")) {
                if (alt == repoUrl) continue
                val l = try { MihonIndex.parse(httpGetBytes(alt)) } catch (e: Exception) { emptyList() }
                if (l.size > 1) { list = l; break }
            }
        }
        if (list.isEmpty()) {
            AppLog.add("error", "mihon", "Not a valid Mihon extension index", operation = "fetchIndex", details = "url: $repoUrl")
            throw AppError("This is not a Mihon extension index (expected index.pb, index.json or index.min.json). $CHECK_LOGS")
        }
        return list
    }

    suspend fun addMihonRepo(url: String) {
        val u = url.trim()
        if (!(u.startsWith("http://") || u.startsWith("https://"))) throw AppError("Invalid repository address.")
        if (mihonRepos.any { it.url == u }) return
        fetchMihonIndex(u)
        mihonRepos = mihonRepos + Repo(u, runCatching { java.net.URI(u).host }.getOrNull() ?: u)
        saveAsync("mihon_repos.json", mihonRepos)
    }

    fun removeMihonRepo(url: String) { mihonRepos = mihonRepos.filter { it.url != url }; saveAsync("mihon_repos.json", mihonRepos) }

    /** Downloads an extension APK (from index.min.json's folder) into the cache; the system installer does the rest. */
    suspend fun downloadApk(repoUrl: String, e: MihonIndexEntry): File = withContext(Dispatchers.IO) {
        val url = e.apkUrl ?: (repoUrl.substringBeforeLast("/") + "/apk/" + e.apk)
        try {
            val dir = File(ctx.cacheDir, "apk").apply { mkdirs() }
            val out = File(dir, safeId(e.pkg + "-" + e.version) + ".apk")
            val req = Request.Builder().url(url).header("User-Agent", "Yomiko").build()
            SuwayomiEngine.http.newCall(req).execute().use { r ->
                if (r.code >= 400) throw AppError("HTTP ${r.code} while downloading the extension. $CHECK_LOGS", url)
                r.body.byteStream().use { input -> out.outputStream().use { input.copyTo(it) } }
            }
            out
        } catch (ex: IOException) {
            throw AppError("Download failed. $CHECK_LOGS", "$url\n${ex.message}")
        }
    }

    fun localContent(e: Entry, c: Chapter): String? =
        File(chapterDir(e, c), "content.html").takeIf { it.exists() }?.readText()

    fun headersFor(sourceId: String): Map<String, String> = engine(sourceId)?.headers ?: emptyMap()

    suspend fun connectSuwayomi(url: String, user: String, pass: String) {
        val u = url.trim().trimEnd('/')
        if (!(u.startsWith("http://") || u.startsWith("https://")) || u.length < 10)
            throw AppError("Enter the server address, e.g. http://192.168.1.10:4567")
        val eng = SuwayomiEngine(u, authHeader(user, pass), "")
        val list = eng.sources()
        prefs().edit().putString("sw_url", u).putString("sw_user", user).putString("sw_pass", pass).apply()
        engines.keys.filter { it.startsWith("suwayomi:") }.forEach { engines.remove(it) }
        suwayomi = SuwayomiConfig(u, user)
        applySuwayomiSources(list, eng)
    }

    suspend fun refreshSuwayomi() {
        val cfg = suwayomi ?: return
        val eng = SuwayomiEngine(cfg.url, authHeader(cfg.username, prefs().getString("sw_pass", "") ?: ""), "")
        applySuwayomiSources(eng.sources(), eng)
    }

    fun suwayomiEngineForTests(): SuwayomiEngine? {
        val cfg = suwayomi ?: return null
        return SuwayomiEngine(cfg.url, authHeader(cfg.username, prefs().getString("sw_pass", "") ?: ""), "")
    }

    fun disconnectSuwayomi() {
        prefs().edit().remove("sw_url").remove("sw_user").remove("sw_pass").apply()
        suwayomi = null
        installed = installed.filter { !it.id.startsWith("suwayomi:") }
        saveAsync("installed.json", installed)
        engines.keys.filter { it.startsWith("suwayomi:") }.forEach { engines.remove(it) }
    }

    private fun applySuwayomiSources(list: List<SmSource>, eng: SuwayomiEngine) {
        val items = list.map {
            InstalledSource("suwayomi:" + it.id, it.displayName ?: it.name, it.lang, "server", SourceType.MANGA,
                eng.absolute(it.iconUrl), null, "Suwayomi")
        }
        installed = installed.filter { !it.id.startsWith("suwayomi:") } + items
        saveAsync("installed.json", installed)
    }

    // ------------------------------------------------------------------ library

    fun item(id: String): LibraryItem? = library.firstOrNull { it.id == id }

    private fun saveLibrary() = saveAsync("library.json", library)

    fun updateItem(id: String, f: (LibraryItem) -> LibraryItem) {
        library = library.map { if (it.id == id) f(it) else it }
        saveLibrary()
    }

    fun toggleLibrary(e: Entry, type: SourceType, chapters: List<Chapter>) {
        if (item(e.id) != null) {
            library = library.filter { it.id != e.id }
            runCatching { entryDir(e).deleteRecursively() }
        } else {
            library = library + LibraryItem(e, type, chapters)
        }
        saveLibrary()
    }

    fun setRead(id: String, urls: Collection<String>, read: Boolean) = updateItem(id) {
        if (read) it.copy(read = it.read + urls, fresh = it.fresh?.minus(urls.toSet()))
        else it.copy(read = it.read - urls.toSet())
    }

    fun setAllRead(read: Boolean) {
        library = library.map { if (read) it.copy(read = it.chapters.map { c -> c.url }.toSet(), fresh = null) else it.copy(read = emptySet()) }
        saveLibrary()
    }

    fun applyChapters(id: String, ch: List<Chapter>, entry: Entry?): Int {
        var added = 0
        updateItem(id) { it0 ->
            val old = it0.chapters.map { c -> c.url }.toSet()
            var fresh = it0.fresh
            if (old.isNotEmpty()) {
                val newOnes = ch.map { c -> c.url }.filter { u -> u !in old }
                added = newOnes.size
                fresh = ((fresh ?: emptySet()) + newOnes) - it0.read
            }
            it0.copy(entry = entry ?: it0.entry, chapters = ch, fresh = fresh)
        }
        return added
    }

    suspend fun checkUpdates() {
        if (updating) return
        val items = library
        if (items.isEmpty()) return
        updating = true
        var found = 0
        try {
            val sem = Semaphore(3)
            val results = coroutineScope {
                items.map { item ->
                    async(Dispatchers.IO) {
                        sem.withPermit {
                            val eng = engine(item.entry.sourceId)
                            if (eng == null) null else try {
                                item.id to eng.chapters(item.entry.url).map { c -> Chapter(c.url, c.name, c.date, c.number, c.locked) }
                            } catch (e: Exception) { null }
                        }
                    }
                }.awaitAll()
            }
            for (r in results) if (r != null && r.second.isNotEmpty()) found += applyChapters(r.first, r.second, null)
        } finally {
            updating = false
        }
        message = if (found > 0) "Found $found new chapter${if (found == 1) "" else "s"}." else "No new chapters."
    }

    fun noteChapters(entryId: String, ch: List<Chapter>) {
        chapterInfo[entryId] = ChapterInfo(ch.size, ch.any { chapterLocked(it) })
        saveAsync("chapter_info.json", HashMap(chapterInfo))
    }

    /** (chapter count, has locked chapters) from the library or from titles opened before. */
    fun badge(entry: Entry): Pair<Int, Boolean>? {
        val it = item(entry.id)
        if (it != null && it.chapters.isNotEmpty()) return it.chapters.size to it.chapters.any { c -> chapterLocked(c) }
        return chapterInfo[entry.id]?.let { it.count to it.locked }
    }

    fun mergeImported(items: List<LibraryItem>): Pair<Int, Int> {
        var added = 0
        var merged = 0
        val lib = library.toMutableList()
        for (n in items) {
            val i = lib.indexOfFirst { it.id == n.id }
            if (i >= 0) { lib[i] = lib[i].copy(read = lib[i].read + n.read); merged++ } else { lib.add(n); added++ }
        }
        library = lib
        saveLibrary()
        return added to merged
    }

    // ------------------------------------------------------------------ collections & reading modes

    fun addCollection(name: String): LibraryCollection? {
        val n = name.trim()
        if (n.isEmpty()) return null
        collections.firstOrNull { it.name.equals(n, ignoreCase = true) }?.let { return it }
        val c = LibraryCollection(name = n)
        collections = collections + c
        saveAsync("collections.json", collections)
        return c
    }

    fun renameCollection(id: String, name: String) {
        val n = name.trim()
        if (n.isEmpty()) return
        collections = collections.map { if (it.id == id) it.copy(name = n) else it }
        saveAsync("collections.json", collections)
    }

    fun deleteCollection(id: String) {
        collections = collections.filter { it.id != id }
        library = library.map { it0 ->
            val s = it0.collections
            if (s != null && id in s) it0.copy(collections = (s - id).ifEmpty { null }) else it0
        }
        saveLibrary()
        setReaderOverride("c:$id", null)
        saveAsync("collections.json", collections)
    }

    fun moveCollection(from: Int, to: Int) {
        if (from !in collections.indices || to !in collections.indices) return
        val l = collections.toMutableList()
        l.add(to, l.removeAt(from))
        collections = l
        saveAsync("collections.json", collections)
    }

    fun toggleCollection(itemId: String, cid: String) = updateItem(itemId) {
        val s = it.collections ?: emptySet()
        val n = if (cid in s) s - cid else s + cid
        it.copy(collections = n.ifEmpty { null })
    }

    /** scroll | tap | paged – title > collection > global default */
    fun readerModeFor(entry: Entry): String {
        readerOverrides["t:" + entry.id]?.let { return it }
        val ids = item(entry.id)?.collections
        if (ids != null) for (c in collections) if (c.id in ids) readerOverrides["c:" + c.id]?.let { return it }
        return readerMode
    }

    fun setReaderOverride(key: String, value: String?) {
        readerOverrides = if (value.isNullOrEmpty()) readerOverrides - key else readerOverrides + (key to value)
        saveAsync("reader_overrides.json", readerOverrides)
    }

    // ------------------------------------------------------------------ progress & history

    private fun pkey(entryId: String, chapterUrl: String) = "$entryId||$chapterUrl"
    private var progressJob: Job? = null
    private var historyJob: Job? = null

    fun progressFor(entryId: String, chapterUrl: String): ReadProgress? = progress[pkey(entryId, chapterUrl)]

    fun setProgress(entryId: String, chapterUrl: String, page: Int, frac: Double, total: Int) {
        progress[pkey(entryId, chapterUrl)] = ReadProgress(page, frac, total, nowIso())
        progressJob?.cancel()
        progressJob = ioScope.launch { delay(1500); flushProgress() }
    }

    fun flushProgress() = saveAsync("progress.json", HashMap(progress))

    fun touchHistory(entry: Entry, type: SourceType, chapter: Chapter, page: Int?, total: Int?) {
        val h = HistoryItem(entry, type, chapter.url, chapter.name, nowIso(), page, total)
        history.removeAll { it.id == h.id }
        history.add(0, h)
        while (history.size > 400) history.removeAt(history.size - 1)
        historyJob?.cancel()
        historyJob = ioScope.launch { delay(1500); flushHistory() }
    }

    fun historySnapshot(): List<HistoryItem> = history.toList()
    fun removeHistory(id: String) { history.removeAll { it.id == id }; historyTick++; flushHistory() }
    fun clearHistory() { history.clear(); historyTick++; flushHistory() }
    fun flushHistory() = saveAsync("history.json", history.toList())

    // ------------------------------------------------------------------ downloads (paths)

    fun entryDir(e: Entry) = File(ctx.filesDir, "downloads/${stableHash(e.id)}")
    fun chapterDir(e: Entry, c: Chapter) = File(entryDir(e), stableHash(c.url))
    fun isDownloaded(e: Entry, c: Chapter) = item(e.id)?.downloaded?.contains(c.url) == true

    fun localPages(e: Entry, c: Chapter): List<String> =
        chapterDir(e, c).listFiles { f -> f.extension == "img" }?.sortedBy { it.name }?.map { "file://" + it.absolutePath } ?: emptyList()

    fun markDownloaded(entryId: String, chapterUrl: String) = updateItem(entryId) { it.copy(downloaded = it.downloaded + chapterUrl) }

    fun deleteDownload(e: Entry, c: Chapter) {
        runCatching { chapterDir(e, c).deleteRecursively() }
        updateItem(e.id) { it.copy(downloaded = it.downloaded - c.url) }
    }

    fun deleteAllDownloads(e: Entry) {
        runCatching { entryDir(e).deleteRecursively() }
        updateItem(e.id) { it.copy(downloaded = emptySet()) }
    }

    // ------------------------------------------------------------------ share links & deep links

    fun shareLink(entry: Entry, type: SourceType): String {
        val items = mutableListOf("s" to entry.sourceId, "u" to entry.url, "n" to entry.title, "k" to type.name.lowercase())
        installed.firstOrNull { it.id == entry.sourceId }?.repoURL?.let { items.add("r" to it) }
        val q = items.joinToString("&") { "${it.first}=${Uri.encode(it.second)}" }
        val base = shareBase.trim().trimEnd('/')
        return if (base.isEmpty()) "yomiko://open?$q" else "$base/t?$q"
    }

    fun shareLinkForRepo(url: String): String {
        val base = shareBase.trim().trimEnd('/')
        return if (base.isEmpty()) "yomiko://add-repo?url=${Uri.encode(url)}" else "$base/r?u=${Uri.encode(url)}"
    }

    fun handleUri(uri: Uri?) {
        if (uri == null || uri.scheme != "yomiko") return
        when (uri.host) {
            "open" -> openShared(uri.getQueryParameter("s"), uri.getQueryParameter("u"), uri.getQueryParameter("n"))
            "add-repo" -> uri.getQueryParameter("url")?.let { u ->
                mainScope.launch {
                    try { addJsRepo(u); message = "Repository added." }
                    catch (e: Exception) { message = e.message }
                }
            }
        }
    }

    private fun openShared(source: String?, entryUrl: String?, title: String?) {
        if (source.isNullOrEmpty() || entryUrl.isNullOrEmpty()) { message = "This link is incomplete."; return }
        val name = if (title.isNullOrEmpty()) "this title" else title
        val src = installed.firstOrNull { it.id == source }
        if (src != null) {
            pendingOpen = PendingOpen(Entry(source, entryUrl, name), src.type)
        } else if (source.startsWith("suwayomi:")) {
            message = "“$name” comes from a Suwayomi source ($source). Connect to the same Suwayomi server (Settings → Suwayomi) and open the link again."
        } else {
            message = "“$name” comes from the source “$source”, which Yomiko for Android doesn't support yet (only Suwayomi sources work for now)."
        }
    }

    // ------------------------------------------------------------------ backup (.yomiko, same format as iOS)

    fun makeBackup(): String {
        val b = YomikoBackup(
            exportedAt = nowIso(), app = "Yomiko ${versionName()} (Android)",
            library = library.map { it.copy(downloaded = emptySet()) },
            progress = HashMap(progress), repos = repos, sources = installed,
            favoriteSources = favoriteSources.toList().sorted(), pinnedLangs = pinnedLangs,
            collections = collections, readerOverrides = readerOverrides, history = history.toList()
        )
        return json.encodeToString(b)
    }

    fun restoreBackup(text: String): String {
        val b = try { json.decodeFromString<YomikoBackup>(text) } catch (e: Exception) { throw AppError("This file is not a valid Yomiko backup.") }
        if (b.format != "yomiko-backup") throw AppError("This file is not a Yomiko backup.")
        val (added, merged) = mergeImported(b.library.map { it.copy(downloaded = emptySet()) })
        for ((k, v) in b.progress) { val cur = progress[k]; if (cur == null || cur.updated < v.updated) progress[k] = v }
        flushProgress()
        repos = repos + b.repos.filter { r -> repos.none { it.url == r.url } }
        saveAsync("repos.json", repos)
        favoriteSources = favoriteSources + b.favoriteSources
        saveAsync("favorites.json", favoriteSources.toList().sorted())
        pinnedLangs = pinnedLangs + b.pinnedLangs.filter { it !in pinnedLangs }
        saveAsync("pinned_langs.json", pinnedLangs)
        b.collections?.let { cs -> collections = collections + cs.filter { c -> collections.none { it.id == c.id } }; saveAsync("collections.json", collections) }
        b.readerOverrides?.let { o -> readerOverrides = o + readerOverrides; saveAsync("reader_overrides.json", readerOverrides) }
        b.history?.let { h ->
            val have = history.map { it.id }.toSet()
            history = (history + h.filter { it.id !in have }).sortedByDescending { it.date }.take(400).toMutableList()
            historyTick++
            flushHistory()
        }
        var msg = "Restored $added new title${if (added == 1) "" else "s"}, merged $merged."
        val missing = b.sources.filter { s -> (s.origin ?: "") != "Suwayomi" && installed.none { it.id == s.id } }
        if (missing.isNotEmpty()) msg += "\n${missing.size} JS source(s) from the backup are not available on Android yet."
        if (b.sources.any { it.origin == "Suwayomi" } && suwayomi == null) msg += "\nConnect to your Suwayomi server again (Settings → Suwayomi)."
        return msg
    }
}
