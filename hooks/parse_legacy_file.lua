local Utils = require("utils")
local Version = require("version_select")

local function read_file(path)
    local file = io.open(path, "rb")
    if file == nil then
        return nil
    end
    local content = file:read("*a")
    file:close()
    return content
end

local function written_version(content)
    if type(content) ~= "string" then
        return nil
    end
    content = string.gsub(content, "\r\n", "\n")
    content = string.gsub(content, "\r", "\n")
    for line in string.gmatch(content .. "\n", "(.-)\n") do
        local comment = string.find(line, "#", 1, true)
        if comment then
            line = string.sub(line, 1, comment - 1)
        end
        line = string.gsub(line, "^%s+", "")
        line = string.gsub(line, "%s+$", "")
        if line ~= "" then
            line = string.gsub(line, "^lua%-", "", 1)
            line = string.gsub(line, "^v", "", 1)
            if string.match(line, "^%d+$")
                or string.match(line, "^%d+%.%d+$")
                or string.match(line, "^%d+%.%d+%.%d+$") then
                return line
            end
            return nil
        end
    end
    return nil
end

local function installed_versions(ctx)
    if type(ctx.getInstalledVersions) ~= "function" then
        return {}
    end
    local listed = ctx.getInstalledVersions()
    if type(listed) ~= "table" then
        return {}
    end
    return listed
end

function PLUGIN:ParseLegacyFile(ctx)
    local written = written_version(read_file(ctx.filepath))
    if written == nil then
        return nil
    end
    local strategy = ctx.strategy
    if strategy == nil or strategy == "" then
        strategy = "specified"
    end
    if strategy == "latest_installed" then
        local best = Version.best(installed_versions(ctx), written)
        if best == nil then
            return { version = written }
        end
        return { version = best }
    end
    if strategy == "latest_available" then
        local ok, releases = pcall(Utils.get_lua_release_versions)
        if ok and type(releases) == "table" then
            local versions = {}
            for _, release in ipairs(releases) do
                if type(release) == "table" and type(release.version) == "string" then
                    table.insert(versions, release.version)
                end
            end
            local best = Version.best(versions, written)
            if best ~= nil then
                return { version = best }
            end
        end
        return { version = written }
    end
    return { version = written }
end
