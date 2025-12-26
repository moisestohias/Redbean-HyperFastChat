local M = {}

---@class RetryConfig
local RetryConfig = {}
RetryConfig.__index = RetryConfig

function RetryConfig.new(max_retries, base_delay, backoff_factor, jitter)
    local self = setmetatable({}, RetryConfig)
    self.max_retries = max_retries or 3
    self.base_delay = base_delay or 1.0
    self.backoff_factor = backoff_factor or 2.0
    self.jitter = (jitter == nil) and true or jitter
    return self
end

function RetryConfig:should_retry(attempt, err)
    if attempt >= self.max_retries then
        return false
    end
    
    -- In Lua, we check the type of error or its name
    -- For simplicity, let's assume we retry on certain status codes or connection errors
    if type(err) == "table" and err.status_code then
        return err.status_code == 429 or (err.status_code >= 500 and err.status_code <= 599)
    end
    
    -- Default to retrying on generic errors (timeouts, connection reset)
    return true
end

function RetryConfig:get_delay(attempt)
    local delay = self.base_delay * (self.backoff_factor ^ attempt)
    if self.jitter then
        delay = delay * math.random()
    end
    return delay
end

M.RetryConfig = RetryConfig

return M
