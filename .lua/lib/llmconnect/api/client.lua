local base_client = require("llmconnect.base.client")
local chat_executor = require("llmconnect.api.chat_executor")
local middlewares = require("llmconnect.middlewares")

local M = {}

---@class SyncAPIClient
local SyncAPIClient = {}
SyncAPIClient.__index = SyncAPIClient

function SyncAPIClient.new(params)
    local self = setmetatable({}, SyncAPIClient)
    
    local api_key = params.api_key
    local middleware = params.middleware
    if not middleware then
        middleware = {
            middlewares.AuthenticationMiddleware.new(api_key),
            middlewares.UserAgentMiddleware.new("APIClient/1.0.0 (Lua)"),
            middlewares.LoggingMiddleware.new()
        }
    end

    self._http_client = base_client.SyncHTTPClient.new(
        params.connection_pool,
        params.retry_config,
        middleware
    )
    
    self._executor = chat_executor.ChatExecutor.new(
        api_key,
        params.base_url,
        params.model,
        params.endpoint,
        params.temperature,
        params.max_completion_tokens,
        params.timeout
    )
    
    return self
end

-- Properties
function SyncAPIClient:model() return self._executor.model end
function SyncAPIClient:messages() return self._executor.messages end

function SyncAPIClient:set_parameters(model, temperature, max_completion_tokens)
    self._executor:set_parameters(model, temperature, max_completion_tokens)
end

function SyncAPIClient:clear_messages()
    self._executor:clear_messages()
end

function SyncAPIClient:add_message(role, content)
    self._executor:add_message(role, content)
end

function SyncAPIClient:post(url, headers, body, timeout)
    return self._http_client:request("POST", url, headers, body, timeout)
end

function SyncAPIClient:stream_post(url, headers, body, timeout)
    return self._http_client:stream_request("POST", url, headers, body, timeout)
end

function SyncAPIClient:send(messages_for_request)
    local data = self._executor:prepare_request_data(messages_for_request, false)
    local url, headers, body = self._executor:get_request_config(data)
    local response = self:post(url, headers, body, self._executor.timeout)
    return self._executor:process_non_streaming_response(response)
end

function SyncAPIClient:chat(prompt, stream)
    self:add_message("user", prompt)
    local messages = self._executor.messages
    local data = self._executor:prepare_request_data(messages, stream)
    
    if stream then
        return self:_stream_chat(data)
    else
        local url, headers, body = self._executor:get_request_config(data)
        local response = self:post(url, headers, body, self._executor.timeout)
        local assistant_message = self._executor:process_non_streaming_response(response)
        self:add_message("assistant", assistant_message)
        return assistant_message
    end
end

function SyncAPIClient:_stream_chat(data)
    local url, headers, body = self._executor:get_request_config(data)
    headers = headers or {}
    headers["Accept"] = "text/event-stream"
    
    -- Redbean's Fetch returns the entire body at once
    local response = self:post(url, headers, body, self._executor.timeout)
    local full_body = response.body or ""
    local full_response = {}
    
    -- Parse all SSE events from the response body
    local tokens = {}
    for line in full_body:gmatch("[^\r\n]+") do
        line = line:gsub("^%s+", ""):gsub("%s+$", "")
        if line:sub(1, 6) == "data: " then
            local chunk_data = line:sub(7):gsub("^%s+", ""):gsub("%s+$", "")
            
            if chunk_data == "[DONE]" then
                -- End of stream
            elseif #chunk_data > 0 then
                local json = require("llmconnect.json")
                local ok, parsed = pcall(json.decode, chunk_data)
                if ok and parsed.choices and #parsed.choices > 0 then
                    local delta = parsed.choices[1].delta or {}
                    if delta.content then
                        table.insert(tokens, delta.content)
                        table.insert(full_response, delta.content)
                    end
                end
            end
        end
    end
    
    -- Add the complete message to history
    if #full_response > 0 then
        self:add_message("assistant", table.concat(full_response))
    end
    
    -- Return an iterator that yields tokens one at a time
    local i = 0
    return function()
        i = i + 1
        return tokens[i]
    end
end

function SyncAPIClient:close()
    self._http_client:close()
end

M.SyncAPIClient = SyncAPIClient

return M
