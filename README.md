# Notion To-Do Widget

A macOS app that syncs your Notion to-do database into Notification Center widgets.

## Requirements

- macOS 14.0+
- Xcode 15+
- Apple Developer account (free tier works)

## Setup

### 1. Notion integration

1. Go to [notion.so/my-integrations](https://www.notion.so/my-integrations) → **New integration** → copy the **Secret**
2. Open your Notion database → **⋯** menu → **Connect to** → select your integration
3. Copy the database ID from the URL: `notion.so/username/`**`[32-char-hex]`**`?v=...`

### 2. Build & run

```bash
open NotionTodo.xcodeproj
```

In Xcode, for both the `NotionTodo` and `NotionTodoWidget` targets:
- Go to **Signing & Capabilities**
- Check **Automatically manage signing**
- Select your Apple ID team

Then build and run (`⌘R`).

### 3. Configure the app

Enter your Notion API key and database ID in the settings window. The default property names are:

| Field | Default |
|---|---|
| Title | `Name` |
| Checkbox | `Done` |
| Due date | *(optional)* |
| Priority | *(optional)* |

Change these to match your database's column names (case-sensitive).

Hit **Sync Now** to fetch your tasks and confirm everything is connected.

### 4. Add the widget

Open Notification Center → **Edit Widgets** → search **Notion** → add in small, medium, or large size.

The widget refreshes automatically every 15 minutes.

## Project structure

```
NotionTodo/         Main app (settings UI)
NotionTodoWidget/   WidgetKit extension
Shared/             TodoItem model + Notion API client
project.yml         xcodegen spec
```

To regenerate the Xcode project after editing `project.yml`:

```bash
xcodegen generate
```
