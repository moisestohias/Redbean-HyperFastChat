local utils = require("llmconnect.utils")

local M = {}

---@class HTTPRequest
local HTTPRequest = {}
HTTPRequest.__index = HTTPRequest

function HTTPRequest.new(method, url, headers, body, timeout)
    local self = setmetatable({}, HTTPRequest)
    self.method = method or "GET"
    self.url = url
    self.headers = headers or {}
    self.body = body
    self.timeout = timeout or 30.0
    self.parsed_url = utils.urlparse(url)
    return self
end

M.HTTPRequest = HTTPRequest

---@class HTTPResponse
local HTTPResponse = {}
HTTPResponse.__index = HTTPResponse

function HTTPResponse.new(status_code, headers, body, request, elapsed)
    local self = setmetatable({}, HTTPResponse)
    self.status_code = status_code
    self.headers = headers or {}
    self.body = body
    self.request = request
    self.elapsed = elapsed or 0.0
    return self
end

M.HTTPResponse = HTTPResponse

return M
