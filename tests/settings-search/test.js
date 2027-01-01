// Run with node tests/settings-search/test.js
const assert = require("node:assert/strict")
const fs = require("node:fs")
const vm = require("node:vm")
const path = require("node:path")
const root = path.resolve(__dirname, "../../modules/ii/settings")
const api = {}
vm.runInNewContext(fs.readFileSync(path.join(root, "SettingsIndex.js"), "utf8").replace(".pragma library", ""), api)
function page(name, key) {
    return api.read(fs.readFileSync(path.join(root, "pages", name + ".qml"), "utf8"), key)
}
const desktop = page("BackgroundConfig", "background")
const rows = desktop.map(row => {
    const visibleTerms = api.normalize(row.group + " " + row.name)
    return { ...row, label: api.normalize(row.name), english: api.normalize(row.name),
        visibleTerms, search: visibleTerms + " " + api.normalize(row.keys.join(" ")) }
})
assert.equal(api.search(rows, "clock enable")[0].group, "Clock")
assert.equal(api.search(rows, "centeredWallpaperShape")[0].group, "Centered wallpaper")
assert.equal(api.search(rows, "no-such-setting").length, 0)
assert(page("BarConfig", "bar").some(row => row.name === "Frame"))
assert(page("ServicesConfig", "services").some(row => row.name === "System prompt"))
const login = page("SddmConfig", "lock")
assert(login.some(row => row.name === "Avatar" && !row.lock))
assert(login.some(row => row.name === "Avatar" && row.lock))
assert(login.some(row => row.lock && row.group === "Security"))

const interfaceSource=fs.readFileSync(path.join(root,"pages","InterfaceConfig.qml"),"utf8")
const niriOverview=api.read(interfaceSource,"interface","niri")
const hyprlandOverview=api.read(interfaceSource,"interface","hyprland")
assert(niriOverview.some(row=>row.name==="Overview"))
for(const key of ["Enable","Center icons","Scale (%)"]) assert(niriOverview.some(row=>row.group==="Overview" && row.name===key))
assert(niriOverview.some(row=>row.group==="Overview" && row.name==="Style"))
assert(niriOverview.some(row=>row.group==="Overview" && row.name==="Niri Like"))
assert(!niriOverview.some(row=>row.name==="Default Settings" && row.group==="Overview"))
assert(hyprlandOverview.some(row=>row.group==="Overview" && row.name==="Style"))

assert(page("QuickConfig", "quick").some(row => row.name === "Change wallpaper" && row.group === "Wallpaper & Colors"))
assert(page("QuickConfig", "quick").some(row => row.name === "Surface style" && row.group === "Wallpaper & Colors"))
assert(page("BackgroundConfig", "background").some(row => row.name === "Change wallpaper"))
assert(page("BarConfig", "bar").some(row => row.name === "Notifications" && row.group === "Notifications"))
assert(login.some(row => row.name === "Lock provider" && row.lock))
