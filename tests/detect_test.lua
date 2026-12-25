-- vfox link --detect names each PUC-Rio Lua <version>-<source>, skips Lua that
-- vfox already manages, and links a Homebrew Lua at its opt/lua keg.
package.path = "./lib/?.lua;" .. package.path
io.popen = function()
    return nil
end
local test = require("vfox.test")
local plugin = test.load({ os = "linux", arch = "amd64", env = {} })
local detect = require("detect_lua")

local function fake(binaries, versions)
    return {
        exists = function(path)
            return binaries[path] ~= nil
        end,
        probe = function(binary)
            return versions[binary]
        end,
    }
end

local function names(found)
    local result = {}
    for _, item in ipairs(found) do
        table.insert(result, item.version .. " " .. item.path)
    end
    return table.concat(result, "; ")
end

local env = {
    HOME = "/home/me",
    PATH = "/usr/local/bin:/usr/bin:/home/me/tools/bin:/home/me/.vfox/sdks/lua-tools/bin"
        .. ":/home/me/.vfox/cache/lua/v-5.4.7/lua-5.4.7/bin:/home/me/.vfox/sdks/lua/v-5.4.7/bin"
        .. ":/home/me/.local/share/mise/shims:/opt/lua/bin",
}
local options = fake({
    ["/usr/local/bin/lua"] = true,
    ["/usr/bin/lua"] = true,
    ["/home/me/tools/bin/lua"] = true,
    ["/home/me/.vfox/sdks/lua-tools/bin/lua"] = true,
    ["/home/me/.vfox/cache/lua/v-5.4.7/lua-5.4.7/bin/lua"] = true,
    ["/home/me/.vfox/sdks/lua/v-5.4.7/bin/lua"] = true,
    ["/home/me/.local/share/mise/shims/lua"] = true,
    ["/opt/lua/bin/lua"] = true,
    ["/opt/homebrew/bin/lua"] = true,
    ["/opt/homebrew/opt/lua/bin/lua"] = true,
}, {
    ["/usr/local/bin/lua"] = "5.3.6",
    ["/usr/bin/lua"] = "5.4.7",
    ["/home/me/tools/bin/lua"] = "5.4.6",
    ["/home/me/.vfox/sdks/lua-tools/bin/lua"] = "5.4.5",
    ["/opt/lua/bin/lua"] = "5.1.5",
    ["/opt/homebrew/bin/lua"] = "5.4.8",
    ["/opt/homebrew/opt/lua/bin/lua"] = "5.4.8",
})
options.os = "linux"
options.getenv = function(name)
    return env[name]
end
local probed = {}
local original_probe = options.probe
options.probe = function(binary)
    table.insert(probed, binary)
    return original_probe(binary)
end
local found = detect.find_all(options)
local listed = names(found)
assert(
    listed == "5.3.6-local /usr/local; 5.4.7-system /usr; 5.4.6-path /home/me/tools; "
        .. "5.4.5-path /home/me/.vfox/sdks/lua-tools; 5.1.5-opt /opt/lua; 5.4.8-brew /opt/homebrew/opt/lua",
    "vfox link --detect on Linux names PATH and Homebrew Lua as " .. listed
)
assert(found[2].note == "/usr/bin/lua", "the system Lua note is the binary path, got " .. tostring(found[2].note))
for _, binary in ipairs(probed) do
    assert(binary ~= "/home/me/.local/share/mise/shims/lua", "vfox link --detect does not probe version-manager shims")
    assert(binary ~= "/home/me/.vfox/sdks/lua/v-5.4.7/bin/lua", "vfox link --detect does not probe a vfox-managed Lua")
    assert(binary ~= "/home/me/.vfox/cache/lua/v-5.4.7/lua-5.4.7/bin/lua", "vfox link --detect does not probe the vfox cache")
end

assert(detect.parse_version("Lua 5.4.7  Copyright (C) 1994-2024 Lua.org, PUC-Rio") == "5.4.7",
    "lua -v from PUC-Rio 5.4.7 is read as 5.4.7")
assert(detect.parse_version("LuaJIT 2.1.0 -- Copyright (C) 2005-2023 Mike Pall.") == nil,
    "lua -v from LuaJIT is not offered as a Lua install")

options = fake({ ["/usr/bin/lua"] = true }, {})
options.os = "linux"
options.getenv = function(name)
    return name == "PATH" and "/usr/bin" or nil
end
assert(#detect.find_all(options) == 0, "vfox link --detect skips a binary that does not report a PUC-Rio version")

local windows_env = {
    USERPROFILE = "C:\\Users\\me",
    ProgramFiles = "C:\\Program Files",
    ["ProgramFiles(x86)"] = "C:\\Program Files (x86)",
    VFOX_HOME = "C:\\Users\\me\\.vfox",
    PATH = '"C:\\tools\\lua\\bin";C:\\Program Files\\lua;C:\\Users\\me\\scoop\\apps\\lua\\current',
}
options = fake({
    ["C:\\tools\\lua\\bin\\lua.exe"] = true,
    ["C:\\Program Files\\lua\\lua.exe"] = true,
    ["C:\\Users\\me\\scoop\\apps\\lua\\current\\lua.exe"] = true,
}, {
    ["C:\\tools\\lua\\bin\\lua.exe"] = "5.4.7",
    ["C:\\Program Files\\lua\\lua.exe"] = "5.3.6",
    ["C:\\Users\\me\\scoop\\apps\\lua\\current\\lua.exe"] = "5.4.8",
})
options.os = "windows"
options.getenv = function(name)
    return windows_env[name]
end
found = detect.find_all(options)
listed = names(found)
assert(
    listed == "5.4.7-path C:\\tools\\lua; 5.3.6-system C:\\Program Files\\lua; "
        .. "5.4.8-scoop C:\\Users\\me\\scoop\\apps\\lua\\current",
    "vfox link --detect on Windows names PATH, Program Files and Scoop as " .. listed
)

local vfox_dir = "c:\\users\\ME\\.VFOX\\sdks\\lua\\v-5.4.7"
options = fake({ [vfox_dir .. "\\lua.exe"] = true }, { [vfox_dir .. "\\lua.exe"] = "5.4.7" })
options.os = "windows"
options.getenv = function(name)
    if name == "PATH" then
        return vfox_dir
    end
    return windows_env[name]
end
assert(#detect.find_all(options) == 0, "vfox link --detect skips a Windows install that vfox already manages")

-- `vfox use -p` puts the project's current selection on PATH. Adopting that
-- directory would keep the advertised version while the link moves.
local project_env = {
    HOME = "/home/me",
    VFOX_HOME = "/opt/vfox",
    PATH = "/work/app/.vfox/sdks/lua/bin"
        .. ":/work/legacy/.version-fox/sdks/lua/bin"
        .. ":/home/me/.vfox/tmp/20261225-7/lua/bin"
        .. ":/work/app/.vfox/sdks/lua-tools/bin"
        .. ":/opt/vfox/cache/lua/v-5.4.7/lua-5.4.7/bin"
        .. ":/usr/bin",
}
options = fake({
    ["/work/app/.vfox/sdks/lua/bin/lua"] = true,
    ["/work/legacy/.version-fox/sdks/lua/bin/lua"] = true,
    ["/home/me/.vfox/tmp/20261225-7/lua/bin/lua"] = true,
    ["/work/app/.vfox/sdks/lua-tools/bin/lua"] = true,
    ["/opt/vfox/cache/lua/v-5.4.7/lua-5.4.7/bin/lua"] = true,
    ["/usr/bin/lua"] = true,
}, {
    ["/work/app/.vfox/sdks/lua/bin/lua"] = "5.4.7",
    ["/work/legacy/.version-fox/sdks/lua/bin/lua"] = "5.4.7",
    ["/home/me/.vfox/tmp/20261225-7/lua/bin/lua"] = "5.4.7",
    ["/work/app/.vfox/sdks/lua-tools/bin/lua"] = "5.4.5",
    ["/usr/bin/lua"] = "5.4.7",
})
options.os = "linux"
options.getenv = function(name)
    return project_env[name]
end
found = detect.find_all(options)
listed = names(found)
assert(
    listed == "5.4.5-path /work/app/.vfox/sdks/lua-tools; 5.4.7-system /usr",
    "vfox link --detect skips project and session Lua links and keeps another SDK, got " .. listed
)

local project_dir = "D:\\repo\\.vfox\\sdks\\lua\\bin"
options = fake({ [project_dir .. "\\lua.exe"] = true }, { [project_dir .. "\\lua.exe"] = "5.4.7" })
options.os = "windows"
options.getenv = function(name)
    if name == "PATH" then
        return project_dir
    end
    return windows_env[name]
end
assert(#detect.find_all(options) == 0, "vfox link --detect skips a Windows project selection at " .. project_dir)

-- The prefix bin can point at lua@5.4 while opt/lua is a newer default formula.
options = fake({
    ["/opt/homebrew/bin/lua"] = true,
    ["/opt/homebrew/opt/lua/bin/lua"] = true,
    ["/opt/homebrew/opt/lua@5.4/bin/lua"] = true,
}, {
    ["/opt/homebrew/bin/lua"] = "5.4.7",
    ["/opt/homebrew/opt/lua/bin/lua"] = "5.5.0",
    ["/opt/homebrew/opt/lua@5.4/bin/lua"] = "5.4.7",
})
options.os = "linux"
options.getenv = function(name)
    return name == "PATH" and "/opt/homebrew/bin" or nil
end
found = detect.find_all(options)
listed = names(found)
assert(listed == "5.4.7-brew /opt/homebrew/opt/lua@5.4",
    "vfox link --detect links the Homebrew keg whose Lua matches the probed 5.4.7, got " .. listed)

options = fake({
    ["/opt/homebrew/bin/lua"] = true,
    ["/opt/homebrew/opt/lua/bin/lua"] = true,
}, {
    ["/opt/homebrew/bin/lua"] = "5.4.7",
    ["/opt/homebrew/opt/lua/bin/lua"] = "5.5.0",
})
options.os = "linux"
options.getenv = function(name)
    return name == "PATH" and "/opt/homebrew/bin" or nil
end
found = detect.find_all(options)
listed = names(found)
assert(listed == "5.4.7-brew /opt/homebrew",
    "vfox link --detect keeps the Homebrew prefix when opt/lua is a different version, got " .. listed)

local detected = plugin:Detect({})
assert(type(detected) == "table", "the Detect hook returns a list when the host probe is disabled")
