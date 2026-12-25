local Files = require("files")

local LIB_FILES = {
    "liblua.a",
    "liblua.so",
    "liblua.dylib",
    "lua55.dll",
    "lua54.dll",
    "lua53.dll",
    "lua52.dll",
    "lua51.dll",
}

function PLUGIN:Paths(ctx)
    local root = string.gsub(ctx.path or "", "\\", "/")
    if root == "" then
        return nil
    end
    local paths = {}
    -- A shared prefix can have development headers for several Lua versions.
    local series = string.match(ctx.version or "", "^(%d+%.%d+)")
    if series and Files.exists(root .. "/include/lua" .. series .. "/lua.h") then
        paths.include = root .. "/include/lua" .. series
    elseif Files.exists(root .. "/include/lua.h") then
        paths.include = root .. "/include"
    elseif Files.exists(root .. "/include/lua/lua.h") then
        paths.include = root .. "/include/lua"
    end
    local lib = root .. "/lib"
    for _, name in ipairs(LIB_FILES) do
        if Files.exists(lib .. "/" .. name) then
            paths.lib = lib
            break
        end
    end
    if paths.include == nil and paths.lib == nil then
        return nil
    end
    return { paths = paths }
end
