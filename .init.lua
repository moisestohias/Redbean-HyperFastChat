-- Add library paths
package.path = package.path .. ";/zip/.lua/lib/?.lua;/zip/.lua/lib/?/init.lua"

local lupa = require "lupa"
local utils = require "utils"
-- JSON is available globally as EncodeJson/DecodeJson in Redbean

-- Load environment variables from .env if present
local function load_env()
    local f = io.open(".env", "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^([%w_]+)=([^\r\n]+)")
        if k and v then
             -- Redbean unix.setenv? or just helper.
             -- Factory uses os.getenv. Lua's os.getenv reads process env.
             -- We can't easily write to process env in standard Lua without C modules.
             -- But Redbean has unix module?
             if unix and unix.setenv then
                 unix.setenv(k, v)
             end
        end
    end
    f:close()
end
pcall(load_env)

-- Initialize DB
utils.init_db()

-- Load Lupa
lupa.configure{
    loader = lupa.loaders.filesystem('/zip/templates')
}
lupa.filters.tojson = EncodeJson

-- Load Config
local function load_providers_config()
    local content = LoadAsset("/providers_config.json")
    if not content then
        local f = io.open("providers_config.json", "r")
        if f then
            content = f:read("*a")
            f:close()
        end
    end
    if not content then return {} end
    return DecodeJson(content)
end
local PROVIDERS_CONFIG = load_providers_config()

local provider_keys = {}
for k,v in pairs(PROVIDERS_CONFIG) do table.insert(provider_keys, k) end
local default_provider = "groq"
if not PROVIDERS_CONFIG[default_provider] then
  default_provider = provider_keys[1]
end
local default_model = (PROVIDERS_CONFIG[default_provider] or {}).default_model or "llama-3.3-70b-versatile"

-- Helper: Render Template
local function render(template_name, context)
    context = context or {}
    context.request = { url = GetPath() }
    context.ConversationId = "new"
    context.string = string 
    
    local t = lupa.expand_file(template_name, context)
    return t
end

-- Handlers

local function HandleIndex()
    local context = {
        conversation_id = "new",
        history = {},
        stream_id = utils.generate_uuid():sub(1,8),
        providers_config = PROVIDERS_CONFIG,
        current_provider = default_provider,
        current_model = default_model
    }
    Write(render("index.html", context))
end

local function HandleChat(id)
    local chat = utils.get_chat(id)
    if not chat then
        -- Return 404 or redirect new? Python creates temp.
        chat = {
            id = id,
            title = "Untitled",
            provider = default_provider,
            model = default_model,
            messages = {{role="system", content="You are a helpful assistant."}}
        }
    end
    
    local ui_messages = {}
    for _, msg in ipairs(chat.messages) do
        if msg.role ~= "system" then table.insert(ui_messages, msg) end
    end
    
    local context = {
        conversation_id = id,
        history = ui_messages,
        stream_id = utils.generate_uuid():sub(1,8),
        providers_config = PROVIDERS_CONFIG,
        current_provider = chat.provider,
        current_model = chat.model
    }
    Write(render("index.html", context))
end

local function HandleSendMessage(id)
    local message = GetParam("message") or ""
    if message == "" then
        -- Optionally return error or just no-op
        Write("<!-- Empty message -->")
        return
    end
    local provider = GetParam("provider") or default_provider
    local model = GetParam("model") or default_model
    local files_json = {} 
    
    local actual_id = id
    local is_new = false
    if id == "new" then
        is_new = true
        actual_id = utils.generate_uuid()
        local title = message:sub(1, 25)
        if #message > 25 then title = title .. "..." end
        
        utils.save_chat({
            id = actual_id,
            title = title,
            provider = provider,
            model = model,
            messages = {{role="system", content="You are a helpful assistant."}}
        })
    end
    
    local chat = utils.get_chat(actual_id)
    if not chat then return ServeError(404) end
    
    table.insert(chat.messages, {role="user", content=message, files=files_json})
    table.insert(chat.messages, {role="assistant", content="", status="streaming"})
    
    utils.save_chat(chat)
    
    local user_msg_index = #chat.messages - 2 
    
    local user_html = render("chat_response.html", {
        sender = "user",
        message = message,
        files = files_json,
        msg_index = user_msg_index,
        conversation_id = actual_id
    })
    
    local stream_id = utils.generate_uuid():sub(1,8)
    local bot_trigger_html = render("chat_stream.html", {
        conversation_id = actual_id,
        stream_id = stream_id,
        msg_index = #chat.messages - 1 
    })
    
    local content = user_html .. bot_trigger_html
    
    if is_new then
        SetHeader("HX-Push-Url", "/chat/" .. actual_id)
        local sidebar = render("sidebar_item.html", {
             conv_id = actual_id, title = chat.title, active = true
        })
        content = content .. '<div id="sidebar-list" hx-swap-oob="afterbegin">'..sidebar..'</div>'
        
        -- Update input field state using OOB
        local input_html = render("chat_input_field.html", {
             conversation_id = actual_id, current_provider = provider, current_model = model
        })
        content = content .. '<div id="chat-form-container" hx-swap-oob="innerHTML">'..input_html..'</div>'
    end
    
    Write(content)
end

local function HandleBotStream(id)
    SetHeader("Content-Type", "text/event-stream")
    SetHeader("Cache-Control", "no-cache")
    SetHeader("Connection", "keep-alive")
    
    local chat = utils.get_chat(id)
    if not chat then
        Write("event: error\ndata: Chat not found\n\n")
        return
    end
    
    local messages = chat.messages
    local assistant_msg = messages[#messages]
    
    -- Check if we need to generate a response
    if assistant_msg.role ~= "assistant" or assistant_msg.status ~= "streaming" then
         Write("event: error\ndata: No streaming message\n\n")
         return
    end
    
    local LLMConnect = require("llmconnect")
    
    local client
    local status, err = pcall(function()
        client = LLMConnect.APIClientFactory.create_sync_client(chat.provider, chat.model)
    end)
    
    if not status or not client then
         Write("event: error\ndata: Failed init client: "..(err or "unknown").."\n\n")
         return
    end
    
    -- Reconstruct history context
    local last_user_content = ""
    for i=1, #messages do
        local m = messages[i]
        if i == #messages then
             -- internal placeholder, skip
        elseif m.role == "user" and i == (#messages - 1) then
             last_user_content = m.content
        else
             client:add_message(m.role, m.content) 
        end
    end
    
    -- Get the response (streaming mode returns tokens one by one, but we accumulate)
    local iter = client:chat(last_user_content, true)
    
    -- Accumulate all tokens and SSE events
    local accumulated = ""
    local sse_output = ""
    for chunk in iter do
        if chunk and #chunk > 0 then
            accumulated = accumulated .. chunk
            sse_output = sse_output .. "event: token\ndata: " .. EncodeJson(accumulated) .. "\n\n"
        end
    end
    
    -- Update the chat in the database
    assistant_msg.content = accumulated
    assistant_msg.status = "complete"
    utils.save_chat(chat)
    
    local bot_msg_index = #messages - 1
    
    local payload = {
        status = "done",
        conversation_id = id,
        msg_index = bot_msg_index,
        content = accumulated
    }
    sse_output = sse_output .. "event: done\ndata: " .. EncodeJson(payload) .. "\n\n"
    
    -- Write all SSE events at once (Redbean doesn't support true streaming)
    Write(sse_output)
end

local function HandleHistory(id)
    local chat = utils.get_chat(id)
    if not chat then return ServeError(404) end
    local ui_messages = {}
    for _, msg in ipairs(chat.messages) do
        if msg.role ~= "system" then table.insert(ui_messages, msg) end
    end
    
    local html = render("chat_history_list.html", {
        history = ui_messages,
        conversation_id = id
    })
    
    -- Update components like input and dropdown
    local input_html = render("chat_input_field.html", {
        conversation_id = id,
        current_provider = chat.provider,
        current_model = chat.model
    })
    
    local dropdown_html = render("model_dropdown.html", {
        conversation_id = id,
        providers_config = PROVIDERS_CONFIG,
        current_provider = chat.provider,
        current_model = chat.model
    })
    
    html = html .. '<div id="chat-form-container" hx-swap-oob="innerHTML">'..input_html..'</div>'
    html = html .. '<div id="model-dropdown-container" hx-swap-oob="innerHTML">'..dropdown_html..'</div>'
    
    Write(html)
end

local function HandleSidebar()
    local chats = utils.get_all_chats()
    local html = render("sidebar.html", {
        conversations = chats,
        current_id = GetParam("current_id")
    })
    Write(html)
end

-- Router
function OnHttpRequest()
    local method = GetMethod()
    local path = GetPath()
    
    -- Assets
    if path:find("^/static/") then
        return ServeAsset(path:sub(2))
    end
    
    -- Routes
    if method == "GET" then
        if path == "/" then
            return HandleIndex()
        elseif path:find("^/chat/([^/]+)/bot%-stream$") then
            local id = path:match("^/chat/([^/]+)/bot%-stream$")
            return HandleBotStream(id)
        elseif path:find("^/chat/([^/]+)/history$") then
            local id = path:match("^/chat/([^/]+)/history$")
            return HandleHistory(id)
        elseif path:find("^/chat/([^/]+)$") then
            local id = path:match("^/chat/([^/]+)$")
            return HandleChat(id)
        elseif path == "/sidebar" then
            return HandleSidebar()
        elseif path == "/partials/model-options" then
             local provider = GetParam("provider")
             local current_model = GetParam("current_model")
             if not provider or not PROVIDERS_CONFIG[provider] then return ServeError(400) end
             local models = PROVIDERS_CONFIG[provider].available_models
             Write(render("model_options_list.html", {
                 models = models,
                 current_model = current_model,
                 conversation_id = "new",
                 request = { url = path }
             }))
             return
        end
    elseif method == "POST" then
        if path:find("^/chat/([^/]+)/send%-message") then
            local id = path:match("^/chat/([^/]+)/send%-message")
            return HandleSendMessage(id)
        end
    elseif method == "PATCH" then
        if path:find("^/chat/([^/]+)/model$") then
             local id = path:match("^/chat/([^/]+)/model$")
             local model = GetParam("model")
             local chat = utils.get_chat(id)
             if chat then
                 chat.model = model
                 utils.save_chat(chat)
                 Write(render("model_dropdown.html", {
                     conversation_id = id,
                     providers_config = PROVIDERS_CONFIG,
                     current_provider = chat.provider,
                     current_model = chat.model
                 }))
             end
             return
        elseif path:find("^/chat/([^/]+)/provider$") then
             local id = path:match("^/chat/([^/]+)/provider$")
             local provider = GetParam("provider")
             local chat = utils.get_chat(id)
             if chat and PROVIDERS_CONFIG[provider] then
                 chat.provider = provider
                 chat.model = PROVIDERS_CONFIG[provider].default_model
                 utils.save_chat(chat)
                 Write(render("model_dropdown.html", {
                     conversation_id = id,
                     providers_config = PROVIDERS_CONFIG,
                     current_provider = chat.provider,
                     current_model = chat.model
                 }))
             end
             return
        elseif path:find("^/chat/([^/]+)/rename$") then
             local id = path:match("^/chat/([^/]+)/rename$")
             local title = GetParam("title")
             local chat = utils.get_chat(id)
             if chat then
                 chat.title = title
                 utils.save_chat(chat)
                 Write(title)
             end
             return
        end
    elseif method == "DELETE" then
         if path:find("^/chat/([^/]+)$") then
             local id = path:match("^/chat/([^/]+)$")
             utils.delete_chat(id)
             Write("")
             return
         end
    end
    
    ServeError(404)
end
