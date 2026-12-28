.pragma library

// Index the pages without creating controls. Some pages apply compositor
// settings or start processes on creation. Keep section context for labels
// repeated across unrelated controls, e.g. Clock / Enable and Dock / Enable.
function read(source, key, compositor = "") {
    const rows = []
    const sections = []
    let lock = false
    let current = null
    let hyprlandOnly = false
    const label = /\b(title|text|mainText|buttonText|displayName|label|sectionTitle|placeholderText|name)\s*:\s*Translation\.tr\(\s*(["'])(.*?)\2\s*\)/g
    for (const line of source.split("\n")) {
        const trimmed = line.trim()
        if (trimmed === "// @hyprland-only begin") { hyprlandOnly = true; continue }
        if (trimmed === "// @hyprland-only end") { hyprlandOnly = false; continue }
        if (hyprlandOnly && compositor === "niri") continue
        const indent = line.search(/\S/)
        if (indent < 0 || trimmed.startsWith("//")) continue
        if (key === "lock" && line.trim() === "visible: page.lockTab") {
            lock = true
            sections.length = 0
        }
        while (sections.length && indent < sections[sections.length - 1].indent)
            sections.pop()
        if (current && indent < current.indent) current = null
        let hit
        while ((hit = label.exec(line)) !== null) {
            const kind = hit[1]
            const name = hit[3]
            if (!name || name.startsWith("e.g.") || name.includes("\\n")) continue
            const heading = kind === "title"
            if (heading && sections.length && sections[sections.length - 1].indent === indent)
                sections.pop()
            const widget = key === "bar" && kind === "name"
            const group = widget ? "Bar layout" : sections.length ? sections[sections.length - 1].name : ""
            const tab = lock || (key === "lock" && name === "Lock Screen")
            current = {indent, name, group, lock: tab, target: widget ? group : name, keys: []}
            rows.push(current)
            if (heading) sections.push({indent, name})
        }
        if (!current && sections.length) {
            // Some controls (shape grids, font selectors) use only a binding.
            const binding = /(?:currentValue|value|checked|text):\s*(?:Niri)?Config\.options\.([\w.]+)/.exec(line)
            if (binding) {
                const group = sections[sections.length - 1].name
                const name = binding[1].split(".").pop().replace(/([a-z])([A-Z])/g, "$1 $2")
                current = {indent, name, group, lock, target: group, keys: []}
                rows.push(current)
            }
        }
        if (current) {
            const paths = line.match(/(?:Config|NiriConfig)\.options\.[\w.]+/g) || []
            for (const path of paths) {
                const value = path.split(".").slice(2).join(".")
                if (!current.keys.includes(value)) current.keys.push(value)
            }
        }
    }
    return rows
}

function normalize(input) {
    return input.toLowerCase().replace(/ё/g, "е").replace(/[._\-/]+/g, " ").trim()
}

function search(index, input) {
    const query = normalize(input)
    if (!query) return []
    const words = query.split(/\s+/)
    const hits = index.filter(row => words.every(word => row.search.includes(word)))
    function rank(row) {
        if (row.label === query || row.english === query) return 0
        if (row.label.startsWith(query) || row.english.startsWith(query)) return 1
        if (row.label.includes(query) || row.english.includes(query)) return 2
        if (words.every(word => row.visibleTerms.includes(word))) return 3
        return 4
    }
    return hits.sort((a, b) => rank(a) - rank(b))
}
