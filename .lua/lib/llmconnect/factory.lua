local json = require("llmconnect.json")
local client = require("llmconnect.api.client")
local pool = require("llmconnect.base.pool")
local retry = require("llmconnect.base.retry")

local M = {}

local function load_config()
    -- Redbean native asset loading
    local content = LoadAsset("/.lua/lib/llmconnect/config/providers.json")
    if not content then 
        -- Fallback for local development if not yet zipped
        local f = io.open("lib/llmconnect/config/providers.json", "r")
        if f then
            content = f:read("*a")
            f:close()
        end
    end
    
    if not content then return {} end
    return json.decode(content)
end

local configs = load_config()

local APIClientFactory = {}
APIClientFactory.__index = APIClientFactory

function APIClientFactory.create_sync_client(provider_name, model, api_key, temperature, max_tokens, timeout)
    local config = configs[provider_name:lower()]
    if not config then
        error("Unknown provider: " .. provider_name)
    end
    
    -- In redbean, os.getenv is available via unix.environ or just os.getenv
    api_key = api_key or os.getenv(config.api_key_env_var)
    if not api_key then
        error("API key not found for provider " .. provider_name)
    end
    
    local params = {
        api_key = api_key,
        base_url = config.base_url,
        model = model or config.default_model,
        endpoint = config.endpoint,
        temperature = temperature or config.default_temperature,
        max_completion_tokens = max_tokens or config.default_max_tokens,
        timeout = timeout or config.default_timeout,
        connection_pool = pool.ConnectionPool.new(),
        retry_config = retry.RetryConfig.new()
    }
    
    return client.SyncAPIClient.new(params)
end

-- Export provider names as friendly constants
M.Provider = {
    CEREBRAS = "cerebras",
    GROQ = "groq",
    OPENROUTER = "openrouter"
}

M.APIClientFactory = APIClientFactory

return M
