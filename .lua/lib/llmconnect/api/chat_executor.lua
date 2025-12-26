local json = require("llmconnect.json")

local M = {}

---@class ChatExecutor
local ChatExecutor = {}
ChatExecutor.__index = ChatExecutor

function ChatExecutor.new(api_key, base_url, model, endpoint, temperature, max_completion_tokens, timeout)
    local self = setmetatable({}, ChatExecutor)
    self.api_key = api_key
    self.base_url = (base_url or ""):gsub("/+$", "")
    self.model = model
    self.endpoint = (endpoint or "chat/completions"):gsub("^/+", ""):gsub("/+$", "")
    self.timeout = timeout or 30.0
    self.temperature = temperature or 0.7
    self.max_completion_tokens = max_completion_tokens or 100
    self.messages = {}
    return self
end

function ChatExecutor:set_parameters(model, temperature, max_completion_tokens)
    if model then self.model = model end
    if temperature then self.temperature = temperature end
    if max_completion_tokens then self.max_completion_tokens = max_completion_tokens end
end

function ChatExecutor:clear_messages()
    self.messages = {}
end

function ChatExecutor:add_message(role, content)
    table.insert(self.messages, { role = role, content = content })
end

function ChatExecutor:prepare_request_data(messages, stream)
    local data = {
        model = self.model,
        messages = messages,
        temperature = self.temperature,
        max_completion_tokens = self.max_completion_tokens
    }
    if stream then data.stream = true end
    return data
end

function ChatExecutor:get_request_config(data, headers)
    local url = string.format("%s/%s", self.base_url, self.endpoint)
    local body = json.encode(data)
    
    local request_headers = {
        ["Content-Type"] = "application/json",
        ["Authorization"] = "Bearer " .. self.api_key
    }
    
    if headers then
        for k, v in pairs(headers) do request_headers[k] = v end
    end
    
    return url, request_headers, body
end

function ChatExecutor:process_non_streaming_response(response)
    local result = json.decode(response.body)
    local assistant_message = result.choices[1].message.content
    return assistant_message
end

function ChatExecutor:parse_streaming_chunk(chunk)
    if not chunk then return nil end
    local content_parts = {}
    
    for line in chunk:gmatch("[^\r\n]+") do
        line = line:gsub("^%s+", ""):gsub("%s+$", "")
        if line:sub(1, 6) == "data: " then
            local chunk_data = line:sub(7):gsub("^%s+", ""):gsub("%s+$", "")
            
            if chunk_data == "[DONE]" then
                return nil
            end
            
            if #chunk_data > 0 then
                local ok, parsed = pcall(json.decode, chunk_data)
                if ok and parsed.choices and #parsed.choices > 0 then
                    local delta = parsed.choices[1].delta or {}
                    if delta.content then
                        table.insert(content_parts, delta.content)
                    end
                end
            end
        end
    end
    
    return table.concat(content_parts)
end

M.ChatExecutor = ChatExecutor

return M
