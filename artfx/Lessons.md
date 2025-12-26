# Lessons Learned: Porting Python/FastAPI to Redbean/Lua

This document captures key mistakes and issues encountered during the port of HyperFastChat from Python/FastAPI to Redbean's Lua environment. These rules serve as explicit context to prevent recurrence in future projects.

---

## 1. Lupa Template Engine: Use Lua Syntax, Not Python/Jinja2

### Problem
Lupa templates look like Jinja2 but evaluate expressions using **Lua semantics**. Python syntax causes runtime errors.

### How To

| Python/Jinja2 Syntax | Lua/Lupa Equivalent |
|----------------------|---------------------|
| `{{ x if cond else y }}` | `{{ cond and x or y }}` |
| `{% if a != b %}` | `{% if a ~= b %}` |
| `{% for k, v in dict.items() %}` | `{% for k, v in pairs(dict) %}` |
| `{% with var=value %}...{% endwith %}` | `{% set var = value %}...` (no endwith) |
| `{{ obj.get('key', default) }}` | `{{ obj.key or default }}` |
| `{{ obj.method() }}` | `{{ func(obj) }}` or use global functions |

### Example Fix
```html
<!-- WRONG: Python ternary -->
<div class="{{ 'active' if selected else 'inactive' }}">

<!-- CORRECT: Lua and/or idiom -->
<div class="{{ selected and 'active' or 'inactive' }}">
```

---

## 2. lsqlite3 API: Use `db:nrows()` for Iteration

### Problem
In Redbean's `lsqlite3`, `stmt:step()` returns a **status code** (e.g., `sqlite3.ROW`), not the row itself. Attempting to index the return value causes "attempt to index a number value" errors.

### How To
Use `db:nrows(sql)` for SELECT queries that return rows. It provides an iterator yielding tables with column names as keys.

```lua
-- WRONG: step() returns status code, not row
local stmt = db:prepare("SELECT * FROM chats WHERE id = ?")
stmt:bind(1, id)
local row = stmt:step()  -- row is a NUMBER, not a table!
local title = row.title  -- ERROR: attempt to index number

-- CORRECT: Use nrows() for proper iteration
for row in db:nrows("SELECT * FROM chats WHERE id = '" .. id:gsub("'", "''") .. "'") do
    local title = row.title  -- Works! row is a table
end
```

For INSERT/UPDATE, use `stmt:bind_values(...)` and `stmt:step()`:
```lua
local stmt = db:prepare("INSERT INTO chats (id, title) VALUES (?, ?)")
stmt:bind_values(chat.id, chat.title)
stmt:step()
stmt:finalize()
```

---

## 3. Redbean Has No `Flush()` for SSE Streaming

### Problem
Redbean's `Fetch()` is **synchronous** and returns the complete response body. There is no `Flush()` function to push partial data to clients in real-time. Attempting to call `Flush()` causes "attempt to call a nil value" errors.

### How To
Accept that true real-time streaming is not possible in Redbean. Accumulate all SSE events and write them at once:

```lua
-- WRONG: Flush doesn't exist
for chunk in iter do
    Write("event: token\ndata: " .. chunk .. "\n\n")
    Flush()  -- ERROR: Flush is nil
end

-- CORRECT: Accumulate and write once
local sse_output = ""
for chunk in iter do
    sse_output = sse_output .. "event: token\ndata: " .. EncodeJson(chunk) .. "\n\n"
end
sse_output = sse_output .. "event: done\ndata: {\"status\":\"done\"}\n\n"
Write(sse_output)  -- All events sent at once when handler returns
```

---

## 4. Getting Request Parameters: Avoid Multipart Encoding for Simple Forms

### Problem
`GetParam("name")` works reliably with `application/x-www-form-urlencoded` but may return `nil` or behave unexpectedly with `multipart/form-data` encoding if not handled explicitly.

### How To
Remove `hx-encoding="multipart/form-data"` from forms that don't need file uploads. Use standard form encoding for text-only submissions.

```html
<!-- WRONG: May cause GetParam to return nil for text fields -->
<form hx-encoding="multipart/form-data" hx-post="/send-message">

<!-- CORRECT: Standard encoding works reliably with GetParam -->
<form hx-post="/send-message">
```

Always add nil checks and defaults:
```lua
local message = GetParam("message") or ""
if message == "" then
    Write("<!-- Empty message -->")
    return
end
```

---

## 5. LLM API Models Get Decommissioned

### Problem
Hardcoded model names (e.g., `llama3-8b-8192`) become invalid when providers deprecate them, causing empty responses or API errors.

### How To
1. Read model names from configuration files, not hardcoded strings
2. Use provider's default model from the config as fallback
3. Test API calls independently before debugging application logic

```lua
-- WRONG: Hardcoded model that may be deprecated
local model = "llama3-8b-8192"

-- CORRECT: Read from config with fallback
local model = (PROVIDERS_CONFIG[provider] or {}).default_model or "llama-3.3-70b-versatile"
```

Test API independently:
```bash
curl -X POST "https://api.groq.com/openai/v1/chat/completions" \
  -H "Authorization: Bearer $API_KEY" \
  -d '{"model":"llama-3.3-70b-versatile","messages":[{"role":"user","content":"test"}]}'
```

---

## 6. Redbean Asset Loading: Use `LoadAsset()` for Bundled Files

### Problem
`io.open()` reads from the filesystem, not from files bundled inside the Redbean executable. After building, files inside the `.com` archive are inaccessible via `io.open()`.

### How To
Use `LoadAsset("/path")` for files bundled in the executable. The path must start with `/` and refers to the zip archive root.

```lua
-- WRONG: Works during development but fails after build
local f = io.open("providers_config.json", "r")
local content = f:read("*a")

-- CORRECT: Works both during development and after build
local content = LoadAsset("/providers_config.json")
if not content then
    -- Fallback for development
    local f = io.open("providers_config.json", "r")
    if f then
        content = f:read("*a")
        f:close()
    end
end
```

---

## 7. Lupa Filters: Register Custom Filters Explicitly

### Problem
Lupa doesn't include all Jinja2 filters by default. Using `| tojson` without registering it causes errors.

### How To
Register filters on the `lupa.filters` table after calling `lupa.configure()`:

```lua
lupa.configure{
    loader = lupa.loaders.filesystem('/zip/templates')
}
lupa.filters.tojson = EncodeJson  -- Use Redbean's built-in JSON encoder
```

Then use in templates:
```html
<script>
    let data = {{ my_table | tojson }};
</script>
```

---

## 8. Parsing SSE Responses from LLM APIs

### Problem
Redbean's `Fetch()` returns the entire SSE response body as one string. The code must parse multiple `data:` lines from this single response.

### How To
Iterate over lines, extract `data:` prefixed content, parse JSON, and accumulate token content:

```lua
local tokens = {}
for line in full_body:gmatch("[^\r\n]+") do
    line = line:gsub("^%s+", ""):gsub("%s+$", "")
    if line:sub(1, 6) == "data: " then
        local chunk_data = line:sub(7)
        if chunk_data == "[DONE]" then
            break
        elseif #chunk_data > 0 then
            local ok, parsed = pcall(json.decode, chunk_data)
            if ok and parsed.choices and parsed.choices[1].delta then
                local content = parsed.choices[1].delta.content
                if content then
                    table.insert(tokens, content)
                end
            end
        end
    end
end
local full_response = table.concat(tokens)
```

---

## 9. Hyperscript: Avoid Dot Notation for Classes with Special Characters

### Problem
Hyperscript's dot notation for CSS classes (`.class-name`) fails when classes contain slashes (e.g., Tailwind's `bg-black/50`).

### How To
Use `class 'string'` syntax instead of dot notation for complex class names:

```html
<!-- WRONG: Slash causes parse error -->
<div _="on click add .bg-black/50 to me">

<!-- CORRECT: Use class string syntax -->
<div _="on click add class 'bg-black/50' to me">
```

---

## 10. Template String Methods: Use Global Functions

### Problem
Lupa templates cannot call methods on strings using colon syntax (e.g., `str:find()`). This is because Lupa doesn't expose Lua's string metatable methods in expressions.

### How To
Use global `string.find()` or pass `string` as a context variable:

```lua
-- In Lua handler
context.string = string  -- Pass string library to template
```

```html
<!-- WRONG: Method call syntax -->
{% if file.type:find('^image/') %}

<!-- CORRECT: Global function call -->
{% if string.find(file.type or '', '^image/') %}
```

---

## Quick Reference: Redbean Globals for Common Tasks

| Task | Redbean Function |
|------|------------------|
| Parse JSON | `DecodeJson(str)` |
| Encode JSON | `EncodeJson(table)` |
| Get request param | `GetParam("name")` |
| Set response header | `SetHeader("Name", "Value")` |
| Write response body | `Write(str)` |
| Get HTTP method | `GetMethod()` |
| Get request path | `GetPath()` |
| Load bundled file | `LoadAsset("/path")` |
| SQLite database | `require("lsqlite3")` → `sqlite3.open()` |
| Random bytes | `GetRandomBytes(n)` |
| Current time | `GetTime()` |

---

*Last updated: 2025-12-26*
