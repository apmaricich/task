# Task Manager

A simple command-line task manager built with Swift and Swift Package Manager.

## Features

- Add, update, delete, and complete tasks
- Multiple sorting options (by completion status, title, description, ID)
- Display limits with pagination indicators
- Tags for organizing tasks
- Pin tasks to the top of the list
- Backlog support with configurable tags
- Persistent storage using JSON files
- Comprehensive unit test coverage

## Installation

Clone the repository and build:

```bash
git clone <repository-url>
cd task
swift build
```

## Usage

Initialize a new task store:

```bash
./task init
```

### Listing Tasks

```bash
./task list
# Or simply run with no arguments:
./task
```

With display limit:

```bash
./task config displayLimit 5
./task ls
```

### Quick Task Detail

View a specific task by providing its ID directly:

```bash
./task 8
```

### Adding Tasks

```bash
./task add "Task title"
./task add "Task title" --description "Task details"
```

Add tags to tasks:

```bash
./task add "Task title" --tag "#important"
./task add "Task title" --tag "#important" --tag "#work"
```

Tags can be prefixed with `#` (optional).

### Updating Tasks

With flags, the task is updated directly:

```bash
./task update <ID> --title "New title"
./task update <ID> --description "New description"
./task update <ID> --tag "#newtag"
```

Interactive mode — `./task update <ID>` with no flags opens an interactive edit session:

1. A picker lets you choose which field to edit (`title` or `description`).
2. The chosen field's current value is written to a temp file (NOT `tasks.json`) and
   opened in `$VISUAL` / `$EDITOR` (default: `vim`).
3. Once the editor exits, the edited value is normalized (whitespace collapsed into a
   single line for the title; internal newlines preserved for the description) and saved.

The temp file is cleaned up automatically after the session. If the editor exits with a
non-zero status, the failure is reported as an error and nothing is saved.

### Deleting and Completing Tasks

```bash
./task delete <ID>
./task done <ID>
# Or:
./task complete <ID>
```

## Common Operations

| Operation | Command |
|-----------|---------|
| List tasks | `task` or `task list` |
| Add task | `task add "title"` |
| Update task | `task update <ID> --title "new title"` |
| Delete task | `task delete <ID>` |
| Complete task | `task done <ID>` |
| Add tag | `task tag <ID> "tag"` (# optional) |
| Remove tag | `task untag <ID> "tag"` (# optional) — or all tasks: `task untag "tag"` |
| Pin task | `task pin <ID>` |
| Add reminder | `task reminder add "text"` |
| Delete reminder | `task reminder delete <id>` |
| Configure | `task config <key> <value>` |
| Help | `task --help` |

## Configuration

### Sorting

Configure how tasks are sorted when listing:

```bash
./task config sort completed  # Default
./task config sort title
./task config sort description
./task config sort id
```

When sorting by `completed`, uncompleted tasks appear first (sorted by creation date), followed by completed tasks (sorted by completion date, newest first).

### Display Limit

Limit the number of tasks shown:

```bash
./task config displayLimit 5  # Show max 5 tasks
./task config displayLimit 0  # Show all tasks (default)
```

When sorting by `completed`, the limit applies separately to completed and uncompleted tasks.

### Tag Display Limit

Limit the number of tags shown per task:

```bash
./task config tagDisplayLimit 2  # Show max 2 tags per task
./task config tagDisplayLimit 0  # Show all tags (default)
```

### Pin Tags

Pin specific tasks to the top of the list by configuring tag(s) that indicate pinned tasks:

```bash
./task config pinTags "#important"
./task config pinTags "#important,#urgent"  # Multiple tags
```

Tasks with any of the configured pin tags will appear in a separate pinned section at the top of the list, marked with a red asterisk.

### Agent Tags

Mark which tasks are being actively worked on by agents. The default agent tag is `#working`.

```bash
./task config agentTags "#working"
./task config agentTags "#working,#in-progress"  # Multiple tags
```

Tasks with any configured agent tag are highlighted with a green `>` prefix and orange task title in the list.

### Pinning Tasks

Pin or unpin a task by ID. If the task has no pin tags, the first pin tag from the configured list is applied. If it already has a pin tag, all pin tags are removed:

```bash
./task pin <ID>
```

### Output Width

Override terminal width for word wrapping. Useful for plugin/CI environments where the terminal width may not be detected:

```bash
task list --width 80
# Or short form:
task list -W 80
```

### Backlog Tags

Hide tasks in the regular list by configuring backlog tags:

```bash
./task config backlogTags "#backlog"
./task config backlogTags "#backlog,#someday"
```

Tasks with backlog tags are hidden by default. Show them in the regular list with:

```bash
./task config showBacklog true
```

View only backlog tasks:

```bash
./task view "#backlog"
```

To remove a task from the backlog, run:

```bash
./task ready <ID>
```

## Reminders

Add simple text reminders that display below your task list.

### Adding Reminders

```bash
task reminder add "Review PR #42"
task reminder add "Buy groceries"
```

### Deleting Reminders

Reminders are numbered. Delete by ID:

```bash
task reminder delete 1
```

### Viewing Reminders

Reminders appear below your task list when you run `task` or `task list`:

```
Tasks: (3, 2)
-------------
  [ ] #1 Fix bug
  ...

Reminders: (2)
--------------
  • #1 Review PR #42
  • #2 Buy groceries
```

## Help

```bash
./task --help
```

## Testing

Run the test suite:

```bash
swift test
```

## OpenCode Plugin

This project includes an OpenCode plugin that displays your task list in the sidebar. The plugin works with any directory you launch OpenCode from by walking up the filesystem to find `tasks.json`.

### Global Installation

To make the plugin available globally (not just when launching OpenCode from this directory):

```bash
# Create symlink to OpenCode's global plugins directory
ln -sf "$(pwd)/plugin" ~/.config/opencode/plugins/task-manager
```

Then add the plugin to your global OpenCode config (`~/.config/opencode/opencode.jsonc`):

```json
{
  "plugins": [
    "opencode-cockpit@0.11.0",
    "@upstash/context7-opencode",
    "./plugins/task-manager"
  ]
}
```

After this, launch OpenCode from any directory — the plugin will find and display the tasks for whichever project you're in.

> **Note:** If you previously had the plugin in your local `opencode.json`, remove it to avoid duplicate plugin loading:
> ```bash
> # Remove "plugins": ["./plugin"] from opencode.json if it exists
> ```

### Plugin Dependencies

Ensure the plugin's dependencies are installed:

```bash
cd plugin
npm install
```

### Requirements

- The `task` binary must be on your PATH
- OpenCode must be running in TUI mode

## Development

This project uses SwiftLint for code quality. Run linting with:

```bash
swiftlint
```

## License

MIT License