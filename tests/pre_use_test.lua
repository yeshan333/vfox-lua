-- vfox use lua@<request> selects the newest installed match. A release name
-- wins over a linked copy of the same numbers. latest and a missing version
-- return nothing, so vfox continues with its own lookup.
local test = require("vfox.test")

local plugin = test.load({ os = "linux", arch = "amd64", env = {} })

local installed = { "5.4.6", "5.4.7", "5.3.6", "5.4.7-brew" }

local function use(version, names)
    local sdks = {}
    for _, name in ipairs(names) do
        sdks[name] = { version = name, name = "lua", path = "/sdks/" .. name }
    end
    return plugin:PreUse({ version = version, installedSdks = sdks })
end

local function chosen(result)
    if result == nil then
        return nil
    end
    return result.version
end

local result = use("5.4", installed)
assert(chosen(result) == "5.4.7", "vfox use lua@5.4 with 5.4.7 and 5.4.7-brew installed selects 5.4.7, got " .. tostring(chosen(result)))

result = use("5.4", { "5.4.7", "5.40.0", "5.5.0" })
assert(chosen(result) == "5.4.7", "vfox use lua@5.4 does not select 5.40.0 or 5.5.0, got " .. tostring(chosen(result)))

result = use("5.4.7", { "5.4.7", "5.4.7-brew", "5.4.70" })
assert(chosen(result) == "5.4.7", "vfox use lua@5.4.7 keeps the release when 5.4.7-brew and 5.4.70 are also installed, got " .. tostring(chosen(result)))

result = use("5.4.7-brew", installed)
assert(chosen(result) == "5.4.7-brew", "vfox use lua@5.4.7-brew selects that linked install, got " .. tostring(chosen(result)))

result = use("5.4", { "5.4.7-brew" })
assert(chosen(result) == "5.4.7-brew", "vfox use lua@5.4 selects 5.4.7-brew when that is the only installed 5.4, got " .. tostring(chosen(result)))

result = use("5.3", installed)
assert(chosen(result) == "5.3.6", "vfox use lua@5.3 selects the installed 5.3.6, got " .. tostring(chosen(result)))

result = use("9.9.9", installed)
assert(chosen(result) == nil, "vfox use lua@9.9.9 returns no version when 9.9.9 is not installed, got " .. tostring(chosen(result)))

result = use("latest", installed)
assert(chosen(result) == nil, "vfox use lua@latest returns no version and leaves latest to vfox, got " .. tostring(chosen(result)))

result = plugin:PreUse({ version = "5.4" })
assert(chosen(result) == nil, "vfox use lua@5.4 returns no version when nothing is installed, got " .. tostring(chosen(result)))
