local Version = require("version_select")

--- Select an installed Lua when the requested name is a prefix or an exact link.
--- `latest`, an unknown name, and a copy made with `vfox install --as` return
--- nothing so vfox keeps its own exact-then-prefix lookup. Raising here would
--- skip that lookup.
--- vfox 1.0.12 calls this hook `preUse`; current vfox calls it `PreUse`.
--- @param ctx table
--- @field ctx.version string
--- @field ctx.installedSdks table|nil
function PLUGIN:PreUse(ctx)
    local installed = {}
    if type(ctx.installedSdks) == "table" then
        for name in pairs(ctx.installedSdks) do
            if type(name) == "string" then
                table.insert(installed, name)
            end
        end
    end
    local best = Version.best(installed, ctx.version)
    if best == nil then
        return nil
    end
    return { version = best }
end

PLUGIN.preUse = PLUGIN.PreUse
