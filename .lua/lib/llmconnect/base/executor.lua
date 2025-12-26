local models = require("llmconnect.models")
local exceptions = require("llmconnect.exceptions")

local M = {}

---@class RequestExecutor
local RequestExecutor = {}
RequestExecutor.__index = RequestExecutor

function RequestExecutor.new(connection_pool, retry_config, middleware)
    local self = setmetatable({}, RequestExecutor)
    self.connection_pool = connection_pool -- Now holds the keepalive table
    self.retry_config = retry_config
    self.middleware = middleware or {}
    return self
end

function RequestExecutor:execute_request(request)
    local attempt = 0
    local last_err = nil

    while true do
        local start_time = GetTime()
        local ok, result = pcall(function()
            -- Middleware process request
            for _, mw in ipairs(self.middleware) do
                request = mw:process_request(request)
            end

            local status, headers, body = self:_sync_request(request)
            local elapsed = GetTime() - start_time
            local response = models.HTTPResponse.new(status, headers, body, request, elapsed)

            -- Middleware process response
            for _, mw in ipairs(self.middleware) do
                response = mw:process_response(response)
            end

            if status >= 400 then
                local err_name = "APIError"
                if status == 401 then err_name = "AuthenticationError"
                elseif status == 429 then err_name = "RateLimitError" end
                error(exceptions[err_name].new("HTTP " .. status, status, headers, body))
            end

            return response
        end)

        if ok then
            return result
        else
            last_err = result
            -- Middleware process error
            for _, mw in ipairs(self.middleware) do
                last_err = mw:process_error(last_err, request)
            end

            if not self.retry_config or not self.retry_config:should_retry(attempt, last_err) then
                error(last_err)
            end

            local delay = self.retry_config:get_delay(attempt)
            local seconds = math.floor(delay)
            local nanos = math.floor((delay - seconds) * 1e9)
            if unix and unix.nanosleep then
                unix.nanosleep(seconds, nanos)
            else
                -- Fallback if not in a full redbean environment (unlikely given the request)
                local t = GetTime()
                while GetTime() - t < delay do end
            end
            attempt = attempt + 1
        end
    end
end

function RequestExecutor:_sync_request(request)
    local fetch_opts = {
        method = request.method,
        headers = request.headers,
        body = request.body,
        followredirect = true
    }
    
    -- Connection pooling via keepalive table if provided
    if self.connection_pool and self.connection_pool.keepalive then
        fetch_opts.keepalive = self.connection_pool.keepalive
    end

    local status, headers, body = Fetch(request.url, fetch_opts)
    
    if status == nil then
        -- status is nil on error, headers contains the error message
        error("Fetch failed: " .. tostring(headers))
    end

    return status, headers, body
end

function RequestExecutor:execute_streaming_request(request, chunk_size)
    -- Redbean's Fetch is synchronous. We simulate streaming by returning an iterator
    -- that returns the full body in one or more chunks if possible, 
    -- but usually LLM APIs return SSE which we handle in chat_executor.lua
    
    local response = self:execute_request(request)
    local body = response.body
    local yielded = false

    return function()
        if yielded then return nil end
        yielded = true
        return body
    end
end

M.RequestExecutor = RequestExecutor

return M
