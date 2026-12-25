-- Activating a source install puts its bin directory on PATH and reports
-- include and lib when those files exist.
local test = require("vfox.test")

local plugin = test.load({ os = "linux", arch = "amd64", env = {} })

local function slash(path)
    return string.gsub(path, "\\", "/")
end

local source = slash(RUNTIME.pluginDirPath .. "/tests/fixtures/layouts/source")
local missing_headers = slash(RUNTIME.pluginDirPath .. "/tests/fixtures/layouts/windows-root")

local function activate(path)
    return plugin:EnvKeys({
        path = path,
        sdkInfo = { lua = { version = "5.4.7", name = "lua", path = path } },
    })
end

local envs = activate(source)
assert(envs[1].key == "PATH" and envs[1].value == source .. "/bin",
    "activating a source Lua puts " .. source .. "/bin on PATH, got " .. tostring(envs[1].value))
assert(#envs == 1, "activating a source Lua without LuaRocks adds only PATH")

envs = activate("/no/such/lua-install")
assert(envs[1].value == "/no/such/lua-install/bin",
    "activating an install whose lua binary is not on disk yet still uses its bin directory, got " .. tostring(envs[1].value))

local paths = plugin:Paths({ path = source, version = "5.4.7" })
assert(paths.paths.include == source .. "/include",
    "vfox include-path for a source install is include/, got " .. tostring(paths and paths.paths and paths.paths.include))
assert(paths.paths.lib == source .. "/lib",
    "vfox lib-path for a source install is lib/, got " .. tostring(paths and paths.paths and paths.paths.lib))

paths = plugin:Paths({ path = missing_headers, version = "5.4.7" })
assert(paths == nil, "vfox include-path and lib-path return nothing when lua.h and the library are absent")
