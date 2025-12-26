local M = {}

local function create_exception(name, base)
    local Exc = {}
    Exc.__index = Exc
    if base then
        setmetatable(Exc, { __index = base })
    end

    function Exc.new(message, status_code, headers, body, request_id)
        local self = setmetatable({}, Exc)
        self.message = message
        self.status_code = status_code
        self.headers = headers or {}
        self.body = body
        self.request_id = request_id
        self.name = name
        self.retry_after = self:_parse_retry_after()
        return self
    end

    function Exc:_parse_retry_after()
        local retry_after = self.headers['retry-after'] or self.headers['Retry-After']
        if retry_after then
            return tonumber(retry_after)
        end
        return nil
    end

    function Exc:__tostring()
        return string.format("[%s] %s (Status: %s)", self.name, self.message, tostring(self.status_code or "N/A"))
    end

    return Exc
end

M.APIError = create_exception("APIError")
M.RateLimitError = create_exception("RateLimitError", M.APIError)
M.TimeoutError = create_exception("TimeoutError", M.APIError)
M.AuthenticationError = create_exception("AuthenticationError", M.APIError)
M.ConnectionError = create_exception("ConnectionError", M.APIError)
M.RetryableError = create_exception("RetryableError", M.APIError)

return M
