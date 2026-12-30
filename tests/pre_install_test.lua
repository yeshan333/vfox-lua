-- Installing a published Lua returns its archive and checksum. An unknown
-- version or a missing readline library is refused with a message and no package.
local test = require("vfox.test")

local readline_ok = true
os.execute = function()
    if readline_ok then
        return 0
    end
    return 1
end

local printed = {}
print = function(line)
    table.insert(printed, line)
end

local body = "5.4.7,9fbf5e28ef86c69858f6d3d34eccc32e911c1a28b4120ff3e84aaa70cfbf1e30\n"
local plugin = test.load({
    os = "linux",
    arch = "amd64",
    env = {},
    http = function()
        return { status_code = 200, body = body, headers = {} }
    end,
})

local info = plugin:PreInstall({ version = "5.4.7" })
assert(info.version == "5.4.7", "vfox install lua@5.4.7 returns version 5.4.7")
assert(info.url == "https://www.lua.org/ftp/lua-5.4.7.tar.gz", "vfox install lua@5.4.7 downloads that release, got " .. tostring(info.url))
assert(info.sha256 == "9fbf5e28ef86c69858f6d3d34eccc32e911c1a28b4120ff3e84aaa70cfbf1e30",
    "vfox install lua@5.4.7 returns the published checksum")

printed = {}
local refused = plugin:PreInstall({ version = "9.9.9" })
assert(refused == nil, "vfox install lua@9.9.9 returns no package")
assert(#printed == 1 and printed[1] == "Version 9.9.9 not found in https://www.lua.org/ftp/.",
    "vfox install lua@9.9.9 explains that the version is not published, got " .. table.concat(printed, "\n"))

printed = {}
readline_ok = false
refused = plugin:PreInstall({ version = "5.4.7" })
assert(refused == nil, "vfox install lua@5.4.7 returns no package when readline is missing")
assert(#printed == 1 and string.find(printed[1], "readline library not found", 1, true),
    "vfox install lua@5.4.7 explains the missing readline library, got " .. table.concat(printed, "\n"))

readline_ok = true
body = "..," .. string.rep("0", 64) .. "\n5.1," .. string.rep("AB", 32) .. "\n"
assert(plugin:PreInstall({ version = ".." }) == nil, "the index cannot introduce a path component as a release")
assert(plugin:PreInstall({ version = "5.1" }).sha256 == string.rep("ab", 32), "older two-part releases remain valid")
body = body .. "5.1," .. string.rep("c", 64) .. "\n"
local ok, err = pcall(plugin.PreInstall, plugin, { version = "5.1" })
assert(not ok and tostring(err):find("Duplicate", 1, true), "conflicting SHA-256 entries must stop the install")
