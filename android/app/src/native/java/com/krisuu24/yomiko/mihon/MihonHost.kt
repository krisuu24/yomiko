package com.krisuu24.yomiko.mihon

import android.app.Application
import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.pm.PackageInfoCompat
import com.krisuu24.yomiko.AppLog
import com.krisuu24.yomiko.GuardedEngine
import com.krisuu24.yomiko.guardNative
import com.krisuu24.yomiko.InstalledSource
import com.krisuu24.yomiko.MihonExtension
import com.krisuu24.yomiko.MihonHostApi
import com.krisuu24.yomiko.SourceEngine
import com.krisuu24.yomiko.SourceType
import eu.kanade.tachiyomi.AppInfo
import eu.kanade.tachiyomi.network.NetworkHelper
import eu.kanade.tachiyomi.source.CatalogueSource
import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.SourceFactory
import kotlinx.serialization.json.Json
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.addSingleton
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import com.krisuu24.yomiko.PRIVATE_EXT_DIR

/** Finds Mihon / Tachiyomi extension APKs installed on the phone and loads their sources. Found by reflection. */
class MihonHost : MihonHostApi {

    override val maxLib: Double = MihonConfig.LIB_MAX

    private val engines = ConcurrentHashMap<String, MihonEngine>()
    private var initialized = false

    private fun initInjekt(ctx: Context) {
        if (initialized) return
        initialized = true
        val app = ctx.applicationContext as Application
        val network = NetworkHelper(app)
        val json = Json {
            ignoreUnknownKeys = true
            explicitNulls = false
        }
        Injekt.addSingleton(app)
        Injekt.addSingleton(network)
        Injekt.addSingleton(json)
        try {
            val info = ctx.packageManager.getPackageInfo(ctx.packageName, 0)
            AppInfo.init(PackageInfoCompat.getLongVersionCode(info).toInt(), info.versionName ?: "1.0.0")
        } catch (e: Exception) { /* keep defaults */ }
    }

    @Suppress("DEPRECATION")
    private fun installedPackages(pm: PackageManager, flags: Int): List<PackageInfo> =
        if (Build.VERSION.SDK_INT >= 33) pm.getInstalledPackages(PackageManager.PackageInfoFlags.of(flags.toLong()))
        else pm.getInstalledPackages(flags)

    @Suppress("DEPRECATION")
    private fun archiveInfo(pm: PackageManager, path: String, flags: Int): PackageInfo? =
        if (Build.VERSION.SDK_INT >= 33) pm.getPackageArchiveInfo(path, PackageManager.PackageInfoFlags.of(flags.toLong()))
        else pm.getPackageArchiveInfo(path, flags)

    private fun isExtension(p: PackageInfo) = p.reqFeatures?.any { it.name == FEATURE } == true

    override fun refresh(ctx: Context): List<MihonExtension> {
        initInjekt(ctx)
        val pm = ctx.packageManager
        val flags = PackageManager.GET_CONFIGURATIONS or PackageManager.GET_META_DATA

        // extensions installed in Android + extensions kept in Yomiko's private folder (no system install needed)
        val candidates = ArrayList<Pair<PackageInfo, Boolean>>()
        for (p in installedPackages(pm, flags)) if (isExtension(p)) candidates.add(p to false)
        File(ctx.filesDir, PRIVATE_EXT_DIR).listFiles { f -> f.name.endsWith(".apk") }?.forEach { f ->
            f.setReadOnly()                                   // Android 14+: dex files must not be writable
            val p = archiveInfo(pm, f.absolutePath, flags)
            if (p == null) {
                AppLog.add("warning", "mihon", "Can't read the extension file ${f.name}", operation = "load")
                return@forEach
            }
            p.applicationInfo?.let { it.sourceDir = f.absolutePath; it.publicSourceDir = f.absolutePath }
            if (isExtension(p)) candidates.add(p to true)
        }
        // the same package twice: keep the newer version (private wins a tie)
        val best = candidates.groupBy { it.first.packageName }.values.map { g ->
            g.maxWithOrNull(compareBy<Pair<PackageInfo, Boolean>>({ PackageInfoCompat.getLongVersionCode(it.first) }, { it.second }))!!
        }

        val result = ArrayList<MihonExtension>()
        val found = HashMap<String, MihonEngine>()
        for ((p, isPrivate) in best) result.add(load(ctx, p, found, isPrivate))
        engines.clear()
        engines.putAll(found)
        return result
    }

    private fun load(ctx: Context, p: PackageInfo, out: MutableMap<String, MihonEngine>, isPrivate: Boolean): MihonExtension {
        val pm = ctx.packageManager
        val app = p.applicationInfo
        val versionName = p.versionName ?: ""
        val versionCode = PackageInfoCompat.getLongVersionCode(p)
        val lib = versionName.substringBeforeLast('.').toDoubleOrNull() ?: 0.0
        val label = if (app != null) (try { if (isPrivate) app.loadLabel(pm).toString() else pm.getApplicationLabel(app).toString() } catch (e: Exception) { p.packageName }) else p.packageName
        val nsfw = app?.metaData?.getInt("tachiyomi.extension.nsfw", 0) == 1
        fun fail(msg: String): MihonExtension {
            AppLog.add("warning", "mihon", msg, source = p.packageName, operation = "load")
            return MihonExtension(p.packageName, label, versionName, versionCode, lib, nsfw, emptyList(), msg, isPrivate)
        }
        if (app == null) return fail("Extension has no application info")
        if (lib < MihonConfig.LIB_MIN || lib > MihonConfig.LIB_MAX) return fail("Unsupported extension API version $versionName (this build supports ${MihonConfig.API_NAME})")
        return try {
            val loader = ChildFirstPathClassLoader(app.sourceDir, app.nativeLibraryDir, ctx.classLoader)
            val classNames = (app.metaData?.getString("tachiyomi.extension.class") ?: "")
                .split(";").map { it.trim() }.filter { it.isNotEmpty() }
                .map { if (it.startsWith(".")) p.packageName + it else it }
            val sources = ArrayList<Source>()
            for (n in classNames) {
                when (val obj = Class.forName(n, false, loader).getDeclaredConstructor().newInstance()) {
                    is Source -> sources.add(obj)
                    is SourceFactory -> sources.addAll(obj.createSources())
                }
            }
            val installed = ArrayList<InstalledSource>()
            for (s in sources) {
                if (s !is CatalogueSource) continue
                val id = "mihon:${s.id}"
                out[id] = MihonEngine(s)
                val site = try { s.javaClass.methods.firstOrNull { it.name == "getBaseUrl" && it.parameterTypes.isEmpty() }?.invoke(s) as? String } catch (e: Exception) { null }
                installed.add(InstalledSource(id, s.name, s.lang, versionName, SourceType.MANGA, null, site, "Mihon extensions"))
            }
            MihonExtension(p.packageName, label, versionName, versionCode, lib, nsfw, installed, null, isPrivate)
        } catch (e: Throwable) {
            AppLog.add("error", "mihon", "Could not load ${p.packageName}: ${e.message}", source = p.packageName, operation = "load",
                details = e.stackTraceToString().take(1500))
            MihonExtension(p.packageName, label, versionName, versionCode, lib, nsfw, emptyList(), e.message ?: e.toString(), isPrivate)
        }
    }

    override fun engine(sourceId: String): SourceEngine? = engines[sourceId]?.let { GuardedEngine(sourceId, it) }

    override suspend fun fetchImage(url: String): ByteArray? {
        val sid = url.removePrefix("mihon://").substringBefore('/')
        val id = "mihon:$sid"
        return guardNative(id, "image") { engines[id]?.fetchImage(url) }
    }

    companion object {
        private const val FEATURE = "tachiyomi.extension"
    }
}
