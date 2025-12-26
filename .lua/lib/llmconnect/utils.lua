local M = {}

---Parses a URL using Redbean's native ParseUrl and returns a structured table.
---@param url string
---@return table|nil
function M.urlparse(url)
    local u = ParseUrl(url)
    if not u then return nil end
    
    -- Map Redbean's URL object to our expected structure
    local port = tonumber(u.port)
    if not port then
        port = (u.scheme == "https") and 443 or 80
    end

    return {
        scheme = u.scheme or "http",
        host = u.host,
        port = port,
        path = u.path or "/",
        url = url
    }
end

function M.validate_messages_format(messages)
    if type(messages) ~= "table" then return false end
    for _, msg in ipairs(messages) do
        if type(msg) ~= "table" or not msg.role or not msg.content then
            return false
        end
    end
    return true
end

return M
