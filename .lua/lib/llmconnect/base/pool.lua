local M = {}

---@class ConnectionPool
---Simplified for Redbean. Fetch() handles the actual pooling logic
---when passed a ‘keepalive’ table.
local ConnectionPool = {}
ConnectionPool.__index = ConnectionPool

function ConnectionPool.new()
    local self = setmetatable({}, ConnectionPool)
    self.keepalive = {} -- Persistent table for Redbean Fetch
    return self
end

function ConnectionPool:close_all()
    -- Signal Redbean to close these connections on the next Fetch call
    -- if the API supports it, otherwise we just reset the table.
    self.keepalive = { close = true }
    -- After a call with close=true, we should probably reset it
end

M.ConnectionPool = ConnectionPool

return M
