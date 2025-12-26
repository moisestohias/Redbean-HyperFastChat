---@class BaseMiddleware
local BaseMiddleware = {}
BaseMiddleware.__index = BaseMiddleware

function BaseMiddleware.new()
    return setmetatable({}, BaseMiddleware)
end

function BaseMiddleware:process_request(request)
    return request
end

function BaseMiddleware:process_response(response)
    return response
end

function BaseMiddleware:process_error(err, request)
    return err
end

---@class LoggingMiddleware : BaseMiddleware
local LoggingMiddleware = setmetatable({}, { __index = BaseMiddleware })
LoggingMiddleware.__index = LoggingMiddleware

function LoggingMiddleware.new(logger)
    local self = setmetatable(BaseMiddleware.new(), LoggingMiddleware)
    self.logger = logger
    return self
end

function LoggingMiddleware:process_request(request)
    local msg = string.format("Request: %s %s", request.method, request.url)
    if self.logger and self.logger.debug then
        self.logger:debug(msg)
    else
        Log(kLogDebug, msg)
    end
    return request
end

function LoggingMiddleware:process_response(response)
    local msg = string.format("Response: %s (%ss)", response.status_code, response.elapsed)
    if self.logger and self.logger.debug then
        self.logger:debug(msg)
    else
        Log(kLogDebug, msg)
    end
    return response
end

function LoggingMiddleware:process_error(err, request)
    local msg = string.format("Request failed: %s %s - %s", request.method, request.url, tostring(err))
    if self.logger and self.logger.error then
        self.logger:error(msg)
    else
        Log(kLogError, msg)
    end
    return err
end

---@class AuthenticationMiddleware : BaseMiddleware
local AuthenticationMiddleware = setmetatable({}, { __index = BaseMiddleware })
AuthenticationMiddleware.__index = AuthenticationMiddleware

function AuthenticationMiddleware.new(token, auth_type)
    local self = setmetatable(BaseMiddleware.new(), AuthenticationMiddleware)
    self.token = token
    self.auth_type = auth_type or "Bearer"
    return self
end

function AuthenticationMiddleware:process_request(request)
    if not request.headers['Authorization'] then
        request.headers['Authorization'] = string.format("%s %s", self.auth_type, self.token)
    end
    return request
end

---@class UserAgentMiddleware : BaseMiddleware
local UserAgentMiddleware = setmetatable({}, { __index = BaseMiddleware })
UserAgentMiddleware.__index = UserAgentMiddleware

function UserAgentMiddleware.new(user_agent)
    local self = setmetatable(BaseMiddleware.new(), UserAgentMiddleware)
    self.user_agent = user_agent
    return self
end

function UserAgentMiddleware:process_request(request)
    if not request.headers['User-Agent'] then
        request.headers['User-Agent'] = self.user_agent
    end
    return request
end

return {
    BaseMiddleware = BaseMiddleware,
    LoggingMiddleware = LoggingMiddleware,
    AuthenticationMiddleware = AuthenticationMiddleware,
    UserAgentMiddleware = UserAgentMiddleware
}
