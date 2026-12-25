local detect = require("detect_lua")

function PLUGIN:Detect()
    return detect.find_all()
end
