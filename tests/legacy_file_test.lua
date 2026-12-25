-- A .lua-version file selects the version it writes. latest_installed and
-- latest_available narrow that request to a concrete release.
local test = require("vfox.test")

local requests = {}
local fail_fetch = false
local versions = table.concat({
    "5.4.6,7d5ea1b9cb6aa0b59ca3dde1c6adcb57ef83a1ba8e5432c0ecd06bf439b3ad88",
    "5.4.8,4f18ddae154e793e46eeab727c59ef1c0c0c2b744e7b94219710d76f530629ae",
    "5.5.0,57ccc32bbbd005cab75bcc52444052535af691789dba2b9016d5c50640d68b3d",
}, "\n")

local plugin = test.load({
    os = "linux",
    arch = "amd64",
    env = {},
    http = function(request)
        table.insert(requests, request.url)
        if fail_fetch then
            return nil, "offline"
        end
        return { status_code = 200, body = versions, headers = {} }
    end,
})

local function slash(path)
    return string.gsub(path, "\\", "/")
end

local function parse(name, strategy, installed)
    return plugin:ParseLegacyFile({
        filename = ".lua-version",
        filepath = slash(RUNTIME.pluginDirPath .. "/tests/fixtures/legacy/" .. name),
        strategy = strategy,
        installedVersions = installed,
    })
end

local function chosen(result)
    if result == nil then
        return nil
    end
    return result.version
end

requests = {}
local result = parse("exact", "specified", {})
assert(chosen(result) == "5.4.7", "a .lua-version of 5.4.7 selects 5.4.7, got " .. tostring(chosen(result)))
assert(#requests == 0, "reading a specified .lua-version does not fetch the release list")

result = parse("prefix", "specified", {})
assert(chosen(result) == "5.4", "a .lua-version of 5.4 selects 5.4, got " .. tostring(chosen(result)))

result = parse("commented", "specified", {})
assert(chosen(result) == "5.3.6", "a .lua-version whose first line is a comment selects lua-5.3.6, got " .. tostring(chosen(result)))

result = parse("inline", "specified", {})
assert(chosen(result) == "5.4.7", "a .lua-version with an inline comment selects 5.4.7, got " .. tostring(chosen(result)))

result = parse("vprefix", "specified", {})
assert(chosen(result) == "5.4.7", "a .lua-version of v5.4.7 with CRLF selects 5.4.7, got " .. tostring(chosen(result)))

result = parse("blank", "specified", {})
assert(chosen(result) == nil, "a .lua-version that only contains comments selects nothing")

result = parse("luajit", "specified", {})
assert(chosen(result) == nil, "a .lua-version that names LuaJIT selects nothing")

result = parse("missing", "specified", {})
assert(chosen(result) == nil, "a missing .lua-version selects nothing")

result = parse("prefix", "latest_installed", { "5.4.6", "5.4.7", "5.4.7-brew", "5.3.6" })
assert(chosen(result) == "5.4.7",
    "a .lua-version of 5.4 with latest_installed selects the installed release 5.4.7, got " .. tostring(chosen(result)))

requests = {}
result = parse("prefix", "latest_available", {})
assert(chosen(result) == "5.4.8",
    "a .lua-version of 5.4 with latest_available selects release 5.4.8, got " .. tostring(chosen(result)))
assert(#requests == 1, "latest_available reads the Lua release list once")

requests = {}
fail_fetch = true
result = parse("prefix", "latest_available", {})
assert(chosen(result) == "5.4",
    "a .lua-version of 5.4 keeps 5.4 when the release list cannot be fetched, got " .. tostring(chosen(result)))
fail_fetch = false
