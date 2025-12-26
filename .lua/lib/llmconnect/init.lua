local factory = require("llmconnect.factory")
local exceptions = require("llmconnect.exceptions")
local middlewares = require("llmconnect.middlewares")

local M = {}

M.APIClientFactory = factory.APIClientFactory
M.Provider = factory.Provider

-- Re-export exceptions
for k, v in pairs(exceptions) do
    M[k] = v
end

-- Re-export middlewares
for k, v in pairs(middlewares) do
    M[k] = v
end

return M
