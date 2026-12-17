package com.krisuu24.yomiko.js

import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.add
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.jsoup.Jsoup
import org.jsoup.nodes.Element
import org.jsoup.nodes.Node
import org.jsoup.nodes.TextNode
import java.util.IdentityHashMap

/** DOM operations for lnshim.js's cheerio emulation, backed by Jsoup (same operations as the iOS SwiftSoup bridge). */
class JsDom {
    private val nodes = HashMap<Int, Node>()
    private val ids = IdentityHashMap<Node, Int>()
    private var next = 0

    @Synchronized
    fun clear() {
        nodes.clear()
        ids.clear()
    }

    private fun handle(n: Node): Int {
        ids[n]?.let { return it }
        next += 1
        nodes[next] = n
        ids[n] = next
        return next
    }

    private fun ints(a: List<Int>) = a.joinToString(prefix = "[", postfix = "]", separator = ",")
    private fun js(s: String) = JsonPrimitive(s).toString()

    @Synchronized
    fun selectAll(html: String, sel: String): String {
        val els = try { Jsoup.parse(html).select(sel) } catch (e: Exception) { return "[]" }
        val arr = buildJsonArray {
            for (el in els) {
                add(buildJsonObject {
                    put("text", el.text())
                    put("html", el.outerHtml())
                    put("inner", el.html())
                    put("attrs", buildJsonObject { el.attributes().forEach { put(it.key, it.value) } })
                })
            }
        }
        return arr.toString()
    }

    @Synchronized
    fun op(op: String, h: Int, a: String, b: String): String {
        when (op) {
            "parse" -> return handle(Jsoup.parse(a)).toString()
            "fragment" -> return handle(Jsoup.parseBodyFragment(a).body()).toString()
        }
        val node = nodes[h] ?: return "null"
        when (op) {
            "ntype" -> return if (node is TextNode) "\"text\"" else if (node is Element) "\"tag\"" else "\"comment\""
            "contents" -> return ints(node.childNodes().map { handle(it) })
        }
        if (node is TextNode) {
            return when (op) {
                "text", "html" -> js(node.wholeText)
                "outer" -> js(node.outerHtml())
                "tag" -> js("#text")
                "parent" -> node.parent()?.let { ints(listOf(handle(it))) } ?: "[]"
                "children", "select", "next", "prev" -> "[]"
                "attrs" -> "{}"
                "is", "hasclass" -> "false"
                "remove" -> { node.remove(); "null" }
                else -> "null"
            }
        }
        val el = node as? Element ?: return "null"
        return when (op) {
            "select" -> try { ints(el.select(a).map { handle(it) }) } catch (e: Exception) { "[]" }
            "text" -> js(el.text())
            "html" -> js(el.html())
            "outer" -> js(el.outerHtml())
            "tag" -> js(el.tagName())
            "attr" -> if (el.hasAttr(a)) js(el.attr(a)) else "null"
            "attrs" -> buildJsonObject { el.attributes().forEach { put(it.key, it.value) } }.toString()
            "children" -> ints(el.children().map { handle(it) })
            "parent" -> el.parent()?.let { ints(listOf(handle(it))) } ?: "[]"
            "next" -> el.nextElementSibling()?.let { ints(listOf(handle(it))) } ?: "[]"
            "prev" -> el.previousElementSibling()?.let { ints(listOf(handle(it))) } ?: "[]"
            "is" -> try { if (el.`is`(a)) "true" else "false" } catch (e: Exception) { "false" }
            "hasclass" -> if (el.hasClass(a)) "true" else "false"
            "settext" -> { el.text(a); "null" }
            "sethtml" -> { el.html(a); "null" }
            "setattr" -> { el.attr(a, b); "null" }
            "rmattr" -> { el.removeAttr(a); "null" }
            "addclass" -> { el.addClass(a); "null" }
            "rmclass" -> { el.removeClass(a); "null" }
            "append" -> { el.append(a); "null" }
            "prepend" -> { el.prepend(a); "null" }
            "before" -> { el.before(a); "null" }
            "after" -> { el.after(a); "null" }
            "replace" -> { el.before(a); el.remove(); "null" }
            "remove" -> { el.remove(); "null" }
            else -> "null"
        }
    }
}
