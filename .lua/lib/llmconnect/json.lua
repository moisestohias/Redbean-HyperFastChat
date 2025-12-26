-- Redbean native JSON wrapper
local M = {}

function M.encode(v, opt)
    return EncodeJson(v, opt)
end

function M.decode(s)
    return DecodeJson(s)
end

return M
