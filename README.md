# Redbean-HyperFastChat - Redbean/Lua Chat Application

## Overview

HyperFastChat is a lightweight, high-performance chat application built using Redbean (a single-file web framework for Lua). The application provides a web interface for interacting with various Large Language Model (LLM) providers including Groq, Cerebras, and OpenRouter. The project is designed to be fast, portable, and efficient, leveraging Redbean's unique architecture that bundles the entire application into a single executable.

## Architecture

The application follows a client-server architecture with the following components:

### Frontend
- **HTML Templates**: Using Lupa templating engine (Lua equivalent to Jinja2)
- **CSS**: Tailwind CSS via CDN with custom styling in `style.css`
- **JavaScript**: Client-side rendering for markdown, LaTeX, and code syntax highlighting
- **HTMX**: Provides AJAX-driven interactions without needing traditional JavaScript frameworks
- **Hyperscript**: Used for client-side scripting and UI behavior
- **Static Assets**: Stored in `/static/` directory

### Backend
- **Language**: Lua (5.4 or compatible)
- **Framework**: Redbean web framework
- **Database**: SQLite3 for conversation storage
- **Templating**: Lupa (Lua port of Jinja2)
- **LLM Integration**: Custom API client library for connecting to LLM providers - a port of [LLMConnect](https://github.com/moisestohias/LLMConnect) into lua

## File Structure

```
redbean_project/
├── .init.lua           # Main application entry point and request router
├── build.sh            # Build script to package application into executable
├── providers_config.json  # Configuration for LLM providers and models
├── .lua/lib/           # Lua libraries and modules
│   ├── llmconnect/     # LLM API client library
│   ├── lupa.lua        # Lupa templating engine
│   ├── lpeg.lua        # LPeg pattern matching library
│   └── utils.lua       # Utility functions (database, UUID, etc.)
├── static/             # Static assets (CSS, JS)
│   ├── style.css       # Custom styling
│   └── render.js       # Client-side rendering functions
├── templates/          # HTML templates
│   ├── base.html       # Base layout template
│   ├── chat.html       # Chat interface template
│   ├── index.html      # Main page template
│   ├── chat_*.html     # Partial templates for chat components
│   └── sidebar_*.html  # Sidebar templates
└── artfx/              # Documentation and logs
    └── Lessons.md      # Porting guide from Python/FastAPI to Redbean/Lua
```

## Key Features

1. **Multi-Provider Support**: Connects to various LLM providers through a unified interface
2. **Real-time Streaming**: Implements Server-Sent Events (SSE) for streaming chat responses
3. **Markdown Support**: Full markdown rendering with syntax highlighting
4. **LaTeX Rendering**: Mathematical expression rendering via KaTeX
5. **Conversation History**: Persistent storage of chat conversations in SQLite
6. **Responsive Design**: Mobile-friendly interface using Tailwind CSS
7. **Code Copy Functionality**: One-click copying of code blocks
8. **Model Switching**: Ability to switch between different models and providers

## Core Components

### .init.lua
The main application file containing:
- Request routing logic
- HTTP handlers for different endpoints
- Template rendering functions
- Database interaction setup
- LLM API client initialization

### providers_config.json
Configuration file that defines:
- Available LLM providers (Groq, Cerebras, OpenRouter)
- API endpoints and authentication methods
- Available models for each provider
- Default settings (temperature, max tokens, timeout)

### llmconnect Module
A comprehensive LLM API client library that:
- Abstracts API calls to different providers
- Handles authentication and request formatting
- Manages streaming responses
- Provides a unified interface across providers

### utils.lua
Utility functions including:
- SQLite database operations
- UUID generation
- Conversation persistence
- Database schema management

## API Endpoints

### GET Endpoints
- `/` - Main chat interface
- `/chat/{id}` - Specific conversation view
- `/chat/{id}/history` - Chat history partial
- `/chat/{id}/bot-stream` - SSE endpoint for streaming responses
- `/sidebar` - Sidebar content with conversation list
- `/partials/model-options` - Dynamic model options

### POST Endpoints
- `/chat/{id}/send-message` - Send a new message to a conversation

### PATCH Endpoints
- `/chat/{id}/model` - Update conversation model
- `/chat/{id}/provider` - Update conversation provider
- `/chat/{id}/rename` - Rename conversation

### DELETE Endpoints
- `/chat/{id}` - Delete a conversation

### Asset Serving
- `/static/*` - Static files (CSS, JS, images)

## Building and Running

### Prerequisites
- Linux environment
- `wget` for downloading Redbean
- `zip` for packaging the application

### Build Process
1. Run `./build.sh` to download Redbean and package the application
2. The script creates a single executable named `app`
3. Run `./app 8080` to start the server on port 8080

### Configuration
- Set environment variables for API keys (e.g., `GROQ_API_KEY`, `CEREBRAS_API_KEY`)
- Or use `.env` file in the project root

## Technologies Used

- **Redbean**: Single-file web framework for Lua (https://redbean.dev/)
- **Lupa**: Lua templating engine (Jinja2 equivalent for Lua)
- **SQLite3**: Embedded database for conversation storage
- **HTMX**: HTML over the wire framework for dynamic interactions
- **Hyperscript**: Client-side scripting language
- **Tailwind CSS**: Utility-first CSS framework
- **Marked.js**: Markdown parsing
- **Highlight.js**: Syntax highlighting
- **KaTeX**: Mathematical expression rendering

## Unique Characteristics

This project demonstrates several unique aspects of the Redbean/Lua development approach:

1. **Single Executable**: The entire application with all assets gets packed into one executable file
2. **Lua Ecosystem**: Uses Lua libraries and syntax instead of traditional web frameworks
3. **Template Differences**: Lupa uses Lua expression syntax instead of Python (no `!=`, use `~=`; no `and/or`, use Lua logic)
4. **No True Streaming**: Redbean doesn't support `Flush()`, so SSE events are accumulated and sent at once
5. **Bundled Assets**: Files must be accessed using `LoadAsset()` instead of file system calls after packaging

## Development Considerations

Based on the `Lessons.md` documentation, developers should be aware of:
- Lua vs Python syntax differences in templates
- SQLite3 API differences (use `nrows()` for iteration)
- Redbean's synchronous nature for SSE streaming
- Asset loading must use `LoadAsset()` for bundled files
- Parameter handling differences
- Template filter registration requirements

## Performance Characteristics

- Lightweight and fast due to single-file architecture
- Efficient memory usage through Lua's lightweight nature
- Persistent SQLite storage for conversation history
- Optimized client-side rendering for markdown and code blocks
- Efficient SSE implementation (though not truly streaming)

## Security Features

- Parameterized queries to prevent SQL injection
- Input sanitization for XSS prevention
- Environment variable handling for API keys
- Client-side escaping for dynamic content

## Related libraries
- [HyperFastChat](https://github.com/moisestohias/HyperFastChat) - Oringal library
  - [LLMConnect](https://github.com/moisestohias/LLMConnect) the core Python API SDK library (powering HyperFastChat)