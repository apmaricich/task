# Task Manager - Agent Guide

## Build

```bash
swift build -c release
```

`build.sh` runs `swift build -c release` and copies `./.build/release/task` to `~/Code/bin`.

## Test

Run the full test suite:
```bash
swift test
```

Run specific test files:
```bash
swift test --filter Tests/taskTests
```

### Test Coverage

Ensure tests are added for all new features and modifications. The project should maintain comprehensive test coverage for:
- Core task CRUD operations
- Sorting and filtering behavior
- Configuration options
- Edge cases and error conditions

## Linting

Run SwiftLint:
```bash
swiftlint
```

### Linter Best Practices

- Fix linter warnings and errors rather than suppressing them
- Avoid adding `// swiftlint:disable` comments unless absolutely necessary
- Ensure code follows Swift conventions for naming, formatting, and style

## Development Workflow

1. Write code
2. Run `swift build` to verify compilation
3. Run `swift test` to ensure all tests pass
4. Run `swiftlint` to check code quality
5. Commit changes with clear, descriptive messages

## Output Width

For plugin/CI environments where terminal width may not be detected, override with `--width`:

```bash
task list --width 80
# Or short form:
task list -W 80
```

## Agent Tags

Use `#working` to mark tasks you are currently working on. This will highlight them in orange in the task list.

```bash
task tag <id> "#working"  # Mark as working
task untag <id> "#working"  # Clear when done
```

## Testing tasks.json Changes

When testing tasks.json changes (adding/removing items, modifying config), create a temporary test directory and work with a copy of the config there. Never modify the root tasks.json during testing.

```bash
# Create a test directory
mkdir -p /tmp/task-test

# Copy the config
cp tasks.json /tmp/task-test/

# Run the test command with the temp config
cd /tmp/task-test && .build/debug/task <command>

# Clean up when done
rm -rf /tmp/task-test
```

<!-- cockpit-conventions: start · written by /cockpit-setup, which updates it in place -->
## Cockpit conventions

**Trail**
- Branches are always named `task/<id>` (e.g. `task/4`): the task CLI's `task work <id>` command always creates/checks out a branch named `task/<id>`, regardless of the task's tags.
- Pull requests go to github.com/apmaricich/task.
<!-- cockpit-conventions: end -->
