local executor = require("llmconnect.base.executor")
local models = require("llmconnect.models")

local M = {}

---@class SyncHTTPClient
local SyncHTTPClient = {}
SyncHTTPClient.__index = SyncHTTPClient

function SyncHTTPClient.new(connection_pool, retry_config, middleware)
    local self = setmetatable({}, SyncHTTPClient)
    self._executor = executor.RequestExecutor.new(connection_pool, retry_config, middleware)
    return self
end

function SyncHTTPClient:request(method, url, headers, body, timeout)
    local req = models.HTTPRequest.new(method, url, headers, body, timeout)
    return self._executor:execute_request(req)
end

function SyncHTTPClient:stream_request(method, url, headers, body, timeout)
    local req = models.HTTPRequest.new(method, url, headers, body, timeout)
    return self._executor:execute_streaming_request(req)
end

function SyncHTTPClient:close()
    if self._executor.connection_pool then
        self._executor.connection_pool:close_all()
    end
end

M.SyncHTTPClient = SyncHTTPClient

return M
