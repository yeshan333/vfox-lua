-- LuaRocks downloads follow the vfox GitHub mirror, and keep the public
-- GitHub URLs when that mirror is not configured.
package.path = "./lib/?.lua;" .. package.path
local test = require("vfox.test")
test.load({ os = "linux", arch = "amd64", env = {} })
local luarocks = require("luarocks")

local function assert_urls(api, web, scenario)
    assert(luarocks.release_url() == api .. "/repos/luarocks/luarocks/releases/latest",
        scenario .. " uses the releases URL " .. luarocks.release_url())
    assert(luarocks.archive_url("3.13.0") == web .. "/luarocks/luarocks/archive/refs/tags/v3.13.0.tar.gz",
        scenario .. " uses the archive URL " .. luarocks.archive_url("3.13.0"))
end

assert_urls("https://api.github.com", "https://github.com", "LuaRocks without a configured GitHub mirror")

RUNTIME.githubApiBaseUrl = "https://gh.example.test/api/"
RUNTIME.githubBaseUrl = "https://gh.example.test/"
assert_urls("https://gh.example.test/api", "https://gh.example.test", "LuaRocks with a GitHub mirror")

RUNTIME.githubApiBaseUrl = ""
RUNTIME.githubBaseUrl = ""
assert_urls("https://api.github.com", "https://github.com", "LuaRocks with a blank GitHub mirror")
