-- Exercise the optional install without downloading or executing LuaRocks.
package.path = "./lib/?.lua;" .. package.path
local test = require("vfox.test")
test.load({ os = "linux", arch = "amd64", env = {} })
RUNTIME.githubApiBaseUrl = "https://mirror.test/api"
RUNTIME.githubBaseUrl = "https://mirror.test"

local luarocks = require("luarocks")
local files = require("files")
local http = require("http")
local archiver = require("vfox.archiver")
local path = "/opt/Lua SDK"
local archive = path .. "/luarocks.tar.gz"
local source = path .. "/luarocks-source"
local pinned = "71adfead6966e2912034b8fb8103dd343c3adc6c91a276f1d209eebbaefe3a15"

local function install(latest, tool, downloaded_sha256)
    local events, warnings = {}, {}
    print = function(line)
        table.insert(warnings, line)
    end
    http.get = function(request)
        assert(request.url == "https://mirror.test/api/repos/luarocks/luarocks/releases/latest")
        return { status_code = 200, body = '{"tag_name":"v' .. latest .. '"}', headers = {} }
    end
    http.download_file = function(request, target)
        assert(request.url == "https://mirror.test/luarocks/luarocks/archive/refs/tags/v3.13.0.tar.gz")
        assert(target == archive)
        table.insert(events, "download")
    end
    files.exists = function(file)
        return file == archive or file == source .. "/configure"
    end
    files.remove = function(file)
        table.insert(events, "remove " .. file)
    end
    archiver.decompress = function(input, output)
        table.insert(events, "extract")
        assert(input == archive and output == source)
    end
    os.execute = function(command)
        local probe = command:match("^command %-v (%w+)")
        if probe then
            return probe == tool and 0 or 1
        elseif command:find(" -c -", 1, true) then
            table.insert(events, "verify")
            local check = tool == "sha256sum" and "sha256sum -c -" or "shasum -a 256 -c -"
            assert(command:find(check, 1, true) and command:find("cd '/opt/Lua SDK'", 1, true))
            return command:find(downloaded_sha256 .. "  luarocks.tar.gz", 1, true) and 0 or 1
        elseif command:find("./configure", 1, true) then
            table.insert(events, "configure")
        elseif command:find("make bootstrap", 1, true) then
            table.insert(events, "bootstrap")
        else
            table.insert(events, command)
        end
        return 0
    end
    luarocks.install(path)
    return table.concat(events, ", "), table.concat(warnings, "\n")
end

local success = "download, verify, extract, configure, bootstrap, remove " .. archive .. ", remove " .. source
local events, warning = install("3.13.0", "sha256sum", pinned)
assert(events == success and warning == "", "a verified archive builds after verification: " .. events .. warning)

events, warning = install("3.13.0", "sha256sum", string.rep("0", 64))
assert(events == "download, verify, remove " .. archive, "a mismatch must stop before extraction: " .. events)
assert(warning:find("SHA-256 verification failed", 1, true), warning)

events, warning = install("3.13.0", nil, pinned)
assert(events == "download, remove " .. archive, "a missing verifier must stop before extraction: " .. events)
assert(warning:find("sha256sum or shasum", 1, true), warning)

events, warning = install("9.9.9", "shasum", pinned)
assert(events == success, "an unpinned latest must use the verified fallback: " .. events .. warning)
assert(warning:find("9.9.9", 1, true) and warning:find("SHA-256", 1, true) and warning:find("3.13.0", 1, true), warning)
