-- Redbean has EncodeJson/DecodeJson globally.

local sqlite3 = require "lsqlite3"
local M = {}

function M.generate_uuid()
    local bytes = GetRandomBytes(16)
    return string.format("%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
        string.byte(bytes, 1), string.byte(bytes, 2), string.byte(bytes, 3), string.byte(bytes, 4),
        string.byte(bytes, 5), string.byte(bytes, 6),
        string.byte(bytes, 7) % 0x10 + 0x40, string.byte(bytes, 8), -- version 4
        string.byte(bytes, 9) % 0x40 + 0x80, string.byte(bytes, 10), -- variant
        string.byte(bytes, 11), string.byte(bytes, 12), string.byte(bytes, 13), string.byte(bytes, 14), string.byte(bytes, 15), string.byte(bytes, 16))
end

-- Database helpers
function M.init_db()
    local db = sqlite3.open("conversations.db")
    db:exec[[
        CREATE TABLE IF NOT EXISTS chats (
            id TEXT PRIMARY KEY,
            title TEXT,
            provider TEXT,
            model TEXT,
            created_at INTEGER,
            messages JSON
        );
    ]]
    db:close()
end

function M.get_db()
    return sqlite3.open("conversations.db")
end

function M.get_chat(id)
    local db = M.get_db()
    local result = nil
    -- Use nrows() for proper iteration in lsqlite3
    for row in db:nrows("SELECT * FROM chats WHERE id = '" .. id:gsub("'", "''") .. "'") do
        result = {
            id = row.id,
            title = row.title,
            provider = row.provider,
            model = row.model,
            created_at = row.created_at,
            messages = DecodeJson(row.messages)
        }
        break  -- Only one result expected
    end
    db:close()
    return result
end

function M.save_chat(chat)
    local db = M.get_db()
    local stmt = db:prepare([[
        INSERT OR REPLACE INTO chats (id, title, provider, model, created_at, messages)
        VALUES (?, ?, ?, ?, ?, ?)
    ]])
    stmt:bind_values(chat.id, chat.title, chat.provider, chat.model, chat.created_at or os.time(), EncodeJson(chat.messages))
    stmt:step()
    stmt:finalize()
    db:close()
end

function M.get_all_chats()
    local db = M.get_db()
    local chats = {}
    -- Use nrows() for proper iteration in lsqlite3
    for row in db:nrows("SELECT id, title FROM chats ORDER BY created_at DESC") do
        table.insert(chats, {id = row.id, title = row.title})
    end
    db:close()
    return chats
end

function M.delete_chat(id)
    local db = M.get_db()
    db:exec("DELETE FROM chats WHERE id = '" .. id:gsub("'", "''") .. "'")
    db:close()
end

return M
