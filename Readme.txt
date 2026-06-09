Here's a comprehensive `README.md` for your Godot Assistant plugin:

```markdown
# 🎮 Godot Assistant Pro

An AI-powered assistant for Godot 4 that generates GDScript code and TSCN scene files using state-of-the-art LLMs.

## ✨ Features

- **GDScript Generator** – Generate or modify GDScript code with proper Godot 4 syntax
- **Scene Generator** – Create complete `.tscn` scene files from natural language descriptions
- **Chat Assistant** – Ask Godot 4 development questions and get instant answers
- **Multi-Backend Support**:
  - 🚀 **Groq API** – Fast inference with multiple LLM models
  - 🔗 **Relay Mode** – Connect via Chrome extension (separate purchase required)
  - 🤖 **BotForge** – Headless browser automation (separate purchase required)

## 📋 Requirements

- **Godot 4.2 or higher** (4.3+ recommended)
- **Internet connection** for AI features

### API Keys (Choose One):
- **Groq API key** – Free tier available at [console.groq.com](https://console.groq.com)
- **Relay Chrome Extension** – Paid add-on (contact below)
- **BotForge Headless Browser** – Paid add-on (contact below)

## 🚀 Installation

1. Download the `godotassistantpro.zip` from the release
2. Extract into your Godot project's `res://addons/` folder
3. In Godot Editor, go to **Project → Project Settings → Plugins**
4. Enable **GodotAssistantPro**

## ⚙️ Configuration

### Groq (Free/API Key Mode)

1. Get your API key from [Groq Console](https://console.groq.com)
2. Open the **Godot Assistant** window: **Tools → Godot Assistant**
3. In the bottom **AI Assistant** panel:
   - Select **Groq (Direct API)** mode
   - Paste your Groq API key
   - Click **Save Key**

### Relay Mode (Chrome Extension) – 🛑 PAID

> ⚠️ **This feature requires a separate paid Chrome Extension.**  
> The extension acts as a bridge between Godot and premium AI providers.

1. Contact the developer to purchase the Relay extension
2. Install the Chrome extension
3. In Godot Assistant bottom panel:
   - Select **Relay (Browser Extension)** mode
   - Choose your provider (Claude, DeepSeek, ChatGPT, Gemini, etc.)
   - Click **Start Server**
   - Connect the Chrome extension to `ws://localhost:9999`

### BotForge Mode (Headless Browser) – 🛑 PAID

> ⚠️ **This feature requires a separate paid BotForge license.**  
> Enables AI access without browser extensions, using headless automation.

1. Contact the developer to purchase BotForge access
2. You'll receive a unique API key
3. In Godot Assistant bottom panel:
   - Select **BotForge (HTTP)** mode
   - Enter your BotForge API key
   - Click **Save Key**
   - Select your preferred provider

## 🎯 How to Use

### GDScript Tab
1. **Input:** Describe the script you want or paste existing code
2. **Run:** Generate complete GDScript with proper Godot 4 syntax
3. **Output:** Copy, save, or directly use the generated script

### Scene Generator Tab
1. **Input:** Describe the UI layout (e.g., "A main menu with Start, Options, Quit buttons")
2. **Run:** Generate a complete `.tscn` file
3. **Output:** Save as a scene file and open in Godot

### Chat Tab
1. **Input:** Ask Godot 4 development questions
2. **Run:** Get conversational answers with code examples
3. **File Button:** Load scripts/scenes into the context

## 🔧 System Prompts

The plugin uses strict Godot 4 prompts to ensure:

- ✅ No `var velocity` redeclaration in CharacterBody nodes
- ✅ Correct `move_and_slide()` with no arguments
- ✅ Proper `@export` and `@onready` syntax
- ✅ Signal emission with `.emit()` and connection with `.connect()`
- ✅ Valid `.tscn` format without script references

## 📁 File Structure

```
addons/godotassistantpro/
├── config.cfg              # API keys and settings
├── godotassistant.gd       # Editor plugin entry point
├── plugin.cfg             # Plugin manifest
├── plugin.gd              # Main tool window logic
├── plugin_m.gd            # Tool window UI logic
├── plugin_m.tscn          # Tool window scene
└── relay_panel.gd         # Bottom panel with connection UI
```

## ❓ Troubleshooting

### "Groq API key missing"
- Open the bottom **AI Assistant** panel
- Paste your key in the Groq section and click **Save Key**

### "Extension not connected" (Relay mode)
1. Ensure the Chrome extension is installed
2. Click **Start Server** in the bottom panel
3. Connect the extension to `ws://localhost:9999`

### "BotForge API key not set"
- You need to purchase a BotForge license first
- Enter the provided key in the BotForge section

### Generated code has syntax errors
- Try rephrasing your request more clearly
- For scripts, provide more context about the node type

## 📞 Contact & Support

For:
- 🔗 Relay Chrome Extension purchase
- 🤖 BotForge Headless Browser license
- 🐛 Bug reports
- 💡 Feature requests

**Contact the developer:**

| Platform | Handle |
|----------|--------|
| 🎥 YouTube | @Champ_gaming |
| 📸 Instagram | @freelance.sanjay |
| 💬 WhatsApp | +91 75047 04502 |

## 📄 License

This plugin is provided as-is. Paid features (Relay extension, BotForge) are sold separately and subject to their own terms.

## 🙏 Acknowledgments

- Built with Godot 4's powerful editor plugin system
- AI powered by Groq, Claude, DeepSeek, ChatGPT, Gemini, Qwen, Kimi, and Llama models
- WebSocket server for extension communication

---

**Made with ❤️ for the Godot community**