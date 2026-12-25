-- On Windows, a LuaBinaries layout puts the directory of lua.exe on PATH.
-- A version LuaBinaries does not publish is refused before any download.
local test = require("vfox.test")

local requests = {}
local printed = {}
print = function(line)
    table.insert(printed, line)
end

local plugin = test.load({
    os = "windows",
    arch = "amd64",
    env = { VFOX_LUA_WINDOWS_LUABINARIES = "1" },
    http = function(request)
        table.insert(requests, request.url)
        return { status_code = 500, body = "", headers = {} }
    end,
})

local function slash(path)
    return string.gsub(path, "\\", "/")
end

local root = slash(RUNTIME.pluginDirPath .. "/tests/fixtures/layouts/windows-root")
local envs = plugin:EnvKeys({
    path = root,
    sdkInfo = { lua = { version = "5.4.7", name = "lua", path = root } },
})
assert(envs[1].key == "PATH" and envs[1].value == root,
    "activating a LuaBinaries install puts the lua.exe directory on PATH, got " .. tostring(envs[1].value))
assert(#envs == 1, "activating a LuaBinaries install without LuaRocks adds only that directory")

printed = {}
local refused = plugin:PreInstall({ version = "9.9.9" })
assert(refused == nil, "vfox install lua@9.9.9 with LuaBinaries returns no package")
assert(#requests == 0, "an unsupported LuaBinaries version does not download anything")
assert(#printed == 1 and string.find(printed[1], "LuaBinaries does not provide a Windows binary for version 9.9.9", 1, true),
    "vfox install explains which LuaBinaries versions exist, got " .. table.concat(printed, "\n"))
assert(string.find(printed[1], "5.5.0, 5.4.8, 5.3.6, 5.2.4", 1, true),
    "the LuaBinaries refusal lists the published versions, got " .. printed[1])
