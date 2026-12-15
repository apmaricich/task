# task ui — Full-Screen TUI Design

**Status: shipped (all 6 slices).** This note is the design record; see git history for the shipped
implementation. For usage, see the README's "Full-screen TUI" section.

Brainstorm artifact for #112 ("brainstorm task-ui", #discussion #pin). This note is the design
output of that brainstorm; implementation tasks follow design approval.

## 1. Purpose and non-goals

**Purpose.** Give the `task` CLI a full-screen terminal UI so tasks can be viewed and worked
from inside herdr (an agent-focused, mouse-first terminal multiplexer — panes in herdr windows),
viewed alongside other windows in the same pane layout. Herdr is NOT a GUI app; a full-screen TUI
inside a herdr pane is the right shape. The CLI remains the single source of truth.

**Non-goals — do not do these in v1.**

- **Not a GUI or AppKit app.** Herdr panes are terminals; the TUI is drawn with the terminal's
  ANSI escapes, not with drawables. Do not touch AppKit, SwiftUI, or node GUI toolkits.
- **Not replacing the CLI.** `task` stays the authoritative store owner and the scripting surface.
  `dashboard.yaml`, `tasks-plugin/`, and `task-stats/` all shell out to the CLI and keep working
  unchanged. The TUI augments the CLI; it does not fork its logic.
- **Not in-place vim-like editing.** That is #102 ("Full TUI for title + description editing",
  #backlog). v1 reuses the existing temp-file + `$VISUAL`/`$EDITOR` flow.
- **Not a full-screen replacement of the CLI's inline output.** The TUI is an additional
  subcommand; `task`, `task list`, `task done`, etc. behave exactly as they do today.
- **Not mouse-first.** Herdr is mouse-first, but the TUI itself is keyboard-driven (arrows, `j/k`).
  Mouse hit-testing of panes is deferred; raw-mode mouse modes (SGR) are possible later but not v1.
- **Not a file-watcher.** No real-time cross-window sync in v1; see §6.

## 2. Approach: hand-rolled stdlib-only TUI (Approach A)

`task ui` is a new subcommand in the existing binary, sharing the executable target. It reuses the
repo's existing patterns rather than introducing a UI stack:

- **Raw-mode input** following `InteractiveSelect.swift`: `cfmakeraw` + `TCSANOW`, hide the
  cursor, inline redraw with `\r` + `\u{1b}[2K`, ESC-sequence parsing with a poll timeout,
  restore termios on every exit path (`defer`).
- **Full-screen alternate-screen layout** (`\u{1b}[?1049h` / `\u{1b}[?1049l`) — a new but
  trivially standard addition. The inline-redraw picker draws in place; the TUI owns the screen,
  so it needs the alternate screen to look like a pane, and full redraw is the simplest correct
  refresh model.
- **Editor integration** per `Editor.swift`: `posix_spawn` of `$VISUAL` (argv built manually,
  `envp = nil`, no Foundation `Process` — Foundation `Process` puts the child in its own process
  group and hangs the editor; this is why `runEditor` exists). The TUI suspends itself (restore
  termios + leave raw/alternate-screen mode), spawns, then re-enters and redraws.
- **Zero new dependencies.** Only Foundation + Darwin/Glibc. No Console, no NIO, no SwiftTerm.

### Alternatives considered and rejected

| Approach | Why rejected |
|---|---|
| **Noora** (Swift UI component library) | It is a component library for view hierarchies, not a full-screen interactive terminal engine. It would not solve the hard part (raw-mode input loop, full-screen redraw, alt-screen discipline, editor hand-off); we would still hand-roll the event loop and the render target, on top of a dependency we don't need. Honest cost: adds a dependency and a second way to draw. |
| **SwiftTerm** (terminal emulator) | Wrong tool entirely: SwiftTerm renders *into* a terminal inside a GUI app. We are writing a terminal app that targets a terminal — we need the escape sequences, not an emulator. |
| **Node/Bun + OpenTUI** | Splits the store logic across a second language and a second dependency tree; the CLI must remain the source of truth and the store is Swift (`TaskStore`, JSON via `JSONSerialization`). Every mutation would need a shell-out to the CLI (latency, process spawn per keystroke) or a duplicated store implementation (drift). Defeats the zero-dependency convention. |

The hand-rolled approach is also the cheapest path to correct in practice: the repo already has
the raw-mode + poll + restore discipline solved twice (InteractiveSelect, Editor), so the TUI is
mostly a larger instance of the same pattern.

## 3. Architecture

Single subcommand, new files under `Sources/task/UI/`, all in the existing executable target:

```
Sources/task/UI/
  UIHost.swift    — raw-mode + alt-screen lifecycle, event loop, dispatch, render coordinator,
                    suspend/resume around the editor, quit/restore discipline
  UIModel.swift   — pure state: visible-row computation (filter → sort → pin/section split),
                    selection index, scroll window, search text, mode (normal/input/confirm/help)
  UIRender.swift  — pure string builders: list rows, detail pane, status bar, help overlay
  UIKeys.swift    — key parsing (pure, mirrors parsePickerKey) + key dispatch (pure reducer,
                    mirrors reducePickerKey)
  UIInput.swift   — pure single-line input logic (title/search/tag/confirm line editing)
  UIEdit.swift    — edit-flow integration: temp file + posix_spawn $VISUAL + read-back,
                    built on Editor.swift (see §7)
```

**Reuse map.**

- **TaskStore** — every read and every mutation. `list()`, `getTask(id:)`, `add`, `update`,
  `done`, `delete`, `pinTask`, `readyTask`, `addTag`/`removeTag`, `reminders()`, plus config
  helpers (`getShowBacklog`, `getShowCompleted`, `getBacklogTags`, `getPinTags`,
  `getAgentTags`, `getDisplayLimit`, `getTagDisplayLimit`, `getSortField`). The TUI must never
  write `tasks.json` directly.
- **`filterListTasks` / `computeListHeader`** (`main.swift`) — the canonical backlog/completed
  visibility rules; the TUI uses the same filters so the TUI and CLI list what the CLI lists.
- **`Display.swift`** — `visibleWidth` (ANSI-aware) and `splitVisible` for wrapping; `formatDate`
  for the detail pane. Note that `getTerminalWidth()` caps its result at 80 columns for the CLI
  table — the TUI must not use that cap (see §11). It should query `TIOCGWINSZ` directly for the
  real pane width.
- **`Editor.swift`** — `resolveEditorCommand()`, `resolveEditorPath()`, `tempFilePath()`,
  `trimAndNormalizeFieldValue()`, `isEmptyTitle()`, `runEditor()` (posix_spawn), `EditField`,
  `EditorRunOutcome`.
- **`InteractiveSelect.swift`** — the pattern to copy: `PickerKey`-style enum, `parsePickerKey`-
  style byte parser, `reducePickerKey`-style pure reducer, inline-redraw + cursor-up restore.
- **`ProgressMonitor.swift`** — precedent for live in-place rendering via `write(1)` + `fflush`.
- **`editTaskField`** (`Editor.swift`) — today its CLI path includes the inline field picker.
  The TUI drives the field choice itself (from the detail pane), so the edit-flow logic should be
  split out: keep the editor/spawn/read-back/normalize/save path available without the inline
  picker. See §7.

**Load-bearing convention:** the pure helpers are the testable core. The raw-mode loop and the
alternate-screen lifecycle are untested by convention (same as the pickers and ProgressMonitor).

## 4. Layout

Full-screen, split pane. Full-screen is the right shape for a herdr pane: the multiplexer already
does tiling; the TUI owns its pane.

**Wide (≥ 100 cols, default)** — list left, detail right:

```
task ui                                                Tasks: (3, 1)  *1  b2
+------------------------------+--------------------------------------------------+
| > [ ] 1  Add TUI scaffold     |  #1  Add TUI scaffold                  [ ]      |
|   [ ] 2  Sync refresh loop    |                                                  |
|   [ ] 3  Detail pane          |  Description:                                    |
|   [x] 4  Ship CLI flag        |  Build the skeleton: raw-mode loop + list view   |
|   [ ] 5  Tag editing          |  with navigation, reusing TaskStore.             |
|                              |                                                  |
|                              |  Tags: #working #ui   C: 12/10   U: 12/10        |
+------------------------------+--------------------------------------------------+
j/k move  Enter edit  Space done  p pin  a add  d delete  / filter  ? help  q quit
```

**Narrow (< 100 cols)** — single column: list, then the selected task's detail inline below it:

```
task ui                                            Tasks: (3, 1)  b2
+-----------------------------------------------------------+
| > [ ] 1  Add TUI scaffold                                 |
|   [ ] 2  Sync refresh loop                                |
|   [ ] 3  Detail pane                                      |
|   [x] 4  Ship CLI flag                                    |
+-----------------------------------------------------------+
#1  Add TUI scaffold                                        [ ]
    Build the skeleton: raw-mode loop + list view...
    Tags: #working #ui   C: 12/10   U: 12/10
+-----------------------------------------------------------+
j/k  Enter  Space  p  a  d  /  ?  q
```

**Full-screen framing.** The alternate screen holds exactly one pane; the status bar (last line)
carries the key hints. Backlog and completed visibility follow the CLI rules: backlog tasks hidden
unless `showBacklog` is on, completed hidden unless `showCompleted`; both are toggleable from the
TUI via keys (`B` toggles backlog visibility, `C` toggles completed visibility — in-memory
overrides, see §5). The 80-col CLI cap must not apply; the TUI queries the pane's real width.

## 5. Keybindings (v1)

| Key | Action | Mode |
|---|---|---|
| `j` / `k`, `↓` / `↑` | Move selection | normal |
| `g` / `G` | Jump to first / last row | normal |
| `Enter` | Edit the selected task (same as `e`: field picker (`h` / `l` or ←/→ to cycle) → temp file + `$VISUAL`, see §7) | normal |
| `Space` | Toggle done (reuses `TaskStore.done`) — instant, no confirm | normal |
| `p` | Pin / unpin (reuses `TaskStore.pinTask`, toggles the first pin tag) | normal |
| `a` | Add: open inline title prompt → `TaskStore.add` | input |
| `e` | Edit: field picker (title / description; cycle with `h` / `l` or ←/→, `Enter` confirms, `Esc` cancels) → temp file + `$VISUAL` → `store.update` | input/editor |
| `d` | Delete: inline confirm (`y`) → `TaskStore.delete` | confirm |
| `t` | Tag: open tag picker (tags present in the store) → `addTag`/`removeTag` | input |
| `b` | Ready / unbacklog (reuses `TaskStore.readyTask`) | normal |
| `/` | Search: single-line filter over visible tasks (title/description/tags match) | input |
| `r` | Toggle reminders panel (bottom strip listing `store.reminders()`) | normal |
| `B` | Toggle backlog visibility (in-memory) | normal |
| `C` | Toggle completed visibility (in-memory) | normal |
| `?` | Help overlay (full key table; `Esc` / `?` closes) | overlay |
| `q` | Quit (restore terminal) | normal |
| `Esc` | Cancel current input/confirm/overlay | input/confirm/overlay |
| `Tab` | Switch list ↔ detail focus (wide layout) | normal |

**Honest scope notes.**

- `r` (reminders) is **viewing only** — add/delete reminders is deferred (the CLI has the flow;
  the TUI does not grow a second reminder editor in v1).
- `e` in this screen is **edit via `$VISUAL`**, not in-place editing. In-place editing is #102.
- `t` (tag cycle) is a **picker over tags already present in the store** to add/remove a tag — not
  free-form tag typing. Free-form tag input is deferred (see §11).
- `Enter` and `e` are aliases: both open the same edit session. Keeping both is discoverable; if it proves confusing, drop `Enter` and keep only `e`.

## 6. Sync and persistence

- **Open once, reload per mutation.** The TUI holds a `TaskStore` (just a file path) and re-reads
  (`list()`, `getTask()`) after every mutation, and re-renders from the fresh read. No session-wide
  lock is held — `TaskStore` acquires and releases the sidecar `flock` for the duration of each
  load→mutate→save, automatically. Never hold the lock across the whole session (the design
  assumes a long-running TUI plus a CLI in another window; blocking the CLI would be a regression).
- **Periodic refresh: every ~5 s.** The main loop polls stdin with a short timeout (50 ms, same
  discipline as InteractiveSelect) and re-reads the store every ~5 s to pick up changes made by
  other windows/CLIs (e.g. another herdr pane running `task done 7`). `list()` is a lock-free
  read, so refresh is cheap and never contends with a `flock` writer. No file watcher in v1 —
  `kqueue`/`FSEvents`/poll loops add real complexity for a 5-second staleness window that is
  already fine; a file-watcher is a legitimate follow-up, not a v1 requirement.
- **Writes.** All writes go through `TaskStore` — `add`, `update`, `done`, `delete`, `pinTask`,
  `readyTask`, `addTag`/`removeTag`. TaskStore does JSONSerialization + atomic rename + sidecar
  locking + corrupt-store backup; the TUI inherits all of it. Do not bypass with direct JSON edits.
- **Stale-store exit risk.** `storeOrExit()` prints `Error: …` and `exit(1)` on a corrupt store —
  inside the TUI this would kill the UI rather than show an error. v1 accepts this (it matches the
  CLI's error contract) and surfaces it as an honest caveat, not a hidden strength. A future
  improvement is a store-read error channel that the TUI can render.
- **ProgressMonitor-style in-place rendering** (`write(1)` + `fflush`, no Console/NIO) is the
  reference pattern; the TUI uses the same `FileHandle.standardOutput.write` for redraws.

## 7. Editing flow (temp file + `$VISUAL`)

v1 reuses the existing flow verbatim — do not design in-place editing (that is #102):

1. User selects the task and presses `e`; the TUI shows a small field picker (title /
   description) — the TUI-side equivalent of `selectFieldToEdit()`. The picker is
   horizontal (`Edit: > title   description`): cycle fields with `h` / `l` or the left/right
   arrows (`j` / `k` and up/down are ignored in the picker), `Enter` confirms and launches
   the editor, `Esc` cancels.
2. `writeEditFile` (temp file, `NSTemporaryDirectory()`) writes the current value.
3. The TUI **suspends itself**: restore the saved termios (`tcsetattr`), leave raw mode, leave
   the alternate screen, show the cursor.
4. `posix_spawn` the editor (`runEditor(editorCommand:filePath:)`). `posix_spawn` (not
   Foundation `Process`) — the child inherits the process group and owns the foreground terminal.
5. The editor exits → restore raw mode, re-enter the alternate screen, hide the cursor.
6. Read back, normalize (`trimAndNormalizeFieldValue`: single-line title, internal newlines
   preserved for description), reject an empty title (`isEmptyTitle`), and call `store.update`
   via the same `Editor.swift` normalization path.
7. Re-read the store and redraw.

**Honest risks.**

- Re-entering full-screen state after the editor exits is the single most failure-prone step:
  any crash between "leave raw mode" and "re-enter" leaves the user's terminal in the alternate
  screen or raw mode. Mitigation: the suspend/resume pair is a `defer`-protected block, and the
  editor spawn failure is a normal error path (prints `Error: …`, re-enters the TUI), never a
  bare `exit`.
- Refactor needed: today `editTaskField` mixes the inline field picker with the spawn. The TUI
  should reuse the spawn/read-back/normalize/save core without the inline picker. Suggest a
  split (e.g. `runEditSession(store:task:field:) -> EditResult`, keeping `editTaskField` as the
  CLI-side wrapper that calls it). This is a small, surgical refactor of Editor.swift, not a
  redesign.
- `$VISUAL` with embedded args (e.g. `"vim -f"`) is handled by `runEditor`'s argv splitting —
  no special-casing needed in the TUI.

## 8. Test strategy

Follow the repo's existing split — **pure helpers in isolation; raw-mode loop untested.**

- **Pure core to unit-test** (new files, e.g. `Tests/taskTests/UIModelTests.swift`,
  `UIKeysTests.swift`):
  - Visible-row computation: filter → sort → pin/section split, search filter, scroll window,
    selection clamping against an empty list, backlog/completed visibility toggles.
  - Key reducer (mirrors `reducePickerKey`/`InteractiveSelectTests.swift`): every key maps to
    the expected action; `.other`/unknown keys are ignored; `count == 0` is safe.
  - Input reducer (mirrors the `pickerRowText` style): single-line input editing (char append,
    backspace, enter, escape); title normalization reuse (`trimAndNormalizeFieldValue`) is already
    tested — re-use, don't re-test.
  - Selection/screen state transitions (mode machine): normal → input → confirm → overlay → back.
- **Editor flow**: `runEditSession`'s spawn side is untested (it shells out); the
  normalize/validate/save path is already covered by the existing Editor tests — keep that
  coverage rather than duplicating it. A new test should at least assert the field → temp-file →
  read-back round-trip with an injected `runEditor` seam, if the seam is added.
- **Not tested:** the full-screen render loop and the raw-mode loop — same convention as the
  existing pickers and ProgressMonitor. Do not promise snapshot tests of full-screen rendering;
  full-screen rendering is snapshot-hostile (alt-screen escapes, cursor addressing) and would
  spend its life pinning cosmetic escape sequences rather than behavior. Test the pure row
  builders instead (like `pickerRowText`), which is where the real logic lives.

## 9. Implementation breakdown

Each slice is independently shippable and testable; each ends with `swift build`, `swift test`,
`swiftlint`.

1. **Scaffold + list view + navigation.** New `task ui` subcommand; raw-mode/alt-screen lifecycle;
   pure UIModel (visible rows, selection, scroll window); UIKeys; full-screen render of the list
   with a status bar and key hints. No mutations yet. *Testable:* pure row/selection/reducer tests.
   **✅ Shipped** — list view + navigation (j/k, g/G) on a real TaskStore; no mutations.
2. **Detail pane + actions.** Right-pane detail render; `Space` (done), `p` (pin), `d` with
   inline confirm. Mutations go through TaskStore; store reloaded per action. *Testable:*
   row-builder and mode tests; mutation paths exercised through a real TaskStore in the
   confirmation/delete tests.
   **✅ Shipped** — detail pane (wide) + inline detail (narrow); done/pin/delete with inline confirm.
3. **Add flow.** `a` → inline title input → `store.add` → reload/redraw. Optional description
   deferred (editable afterwards via `e`). *Testable:* input-reducer tests.
   **✅ Shipped** — title-only inline prompt; description deferred (editable afterwards via `e`).
4. **Edit flow via `$VISUAL`.** `e` → field picker → suspend/spawn/resume/read-back → `store.update`.
   Reuse `Editor.swift`; add the spawn-seam split. *Testable:* as §8.
   **✅ Shipped** — field picker (title/description); `$VISUAL` hand-off with suspend/resume
   (Enter and `e` both open it).
5. **Filter/search + reminders + help overlay.** `/` search filter; `r` reminders panel; `?`
   help overlay; `B`/`C` in-memory visibility toggles. *Testable:* filter/sort/layout-window
   tests.
   **✅ Shipped** — search is live-filtered (title/description/tags); the reminders panel is
   view-only; `B`/`C` are in-memory toggles.
6. **Polish + docs.** Narrow-layout fallback polish, help-overlay final copy, README mention of
   `task ui` (CLI untouched), this note updated to reality. *Testable:* the full suite.
   **✅ Shipped** — width-aware status-bar hints (full set at ≥ 100 cols, compact below);
   help-overlay final copy (no slice stamp or footer); README "Full-screen TUI" section; this
   note updated to reality.

## 10. Relationship to #102 and #112

- **#112** ("brainstorm task-ui", #discussion #pin): the artifact of this brainstorm is this note.
  Implementation tasks follow design approval; the note does not itself create tasks.
- **#102** ("Full TUI for title + description editing", #backlog): the future in-place vim-like
  editing experience. v1 deliberately reuses the CLI's temp-file + `$VISUAL` flow. When #102
  lands, it may replace or augment the suspend/resume/`posix_spawn` hand-off in §7 — the TUI's
  layout and keybindings stay. Nothing in this note assumes the editor-spawn flow will never be
  replaced; it is explicitly v1 scope.
- **#102 vs v1 boundary.** Do not start #102 in the middle of the v1 build. v1 is the product
  shell (navigation, actions, sync, refresh); #102 is a later editing-surface upgrade.

## 11. Open questions and risks

- **Narrow panes.** Below ~60 cols the detail pane is useless; the narrow fallback is
  single-column. Whether the fallback is a distinct render mode (recommended) or a scale-down of
  the wide layout is an implementation detail — decide in slice 1.
- **Resize handling.** `TIOCGWINSZ` re-query per render is cheap and avoids SIGWINCH plumbing;
  SIGWINCH handling is the alternative if per-render queries feel laggy. Pick one; don't do both.
- **Very-long lists.** Rendering a pane-height-long window of rows is trivial; the full list is
  never drawn. This is v1-fine. If someone has 500 tasks and a 40-row pane, the window logic is
  the same; no virtualization library needed.
- **Real-time refresh flicker.** A full-screen redraw every ~5 s can flicker if content is
  unchanged. Mitigation: skip the redraw when the rendered frame is unchanged (byte-compare the
  frame). Keep the compare as a pure string-compare against the last frame — no hashing
  machinery.
- **Cursor hiding/restore discipline.** Same as the existing pickers: hide on enter, restore on
  every exit path (defer). Full-screen is the same pattern at a higher stakes — a leaked
  alternate-screen leaves the terminal in the alt screen.
- **`config.command` vs `config.commands`.** `getCommands()` reads `config["command"]` (singular)
  but `setCommands()` writes `config["commands"]` (plural). Recorded here as a caveat, not fixed
  in this note — the TUI neither reads nor writes this key; it should not "fix" it in passing.
  Flag for a separate cleanup task.
- **Agent tags and pin display reuse.** Agent tags (default `#working`) convey the orange
  highlight and `>` indicator; pins convey the `*`. The TUI reuses those semantics from Display.
  Do not invent new marker glyphs.
- **Full-screen state on crash.** If the TUI is SIGKILLed in the middle of the editor hand-off,
  the user's terminal is left in whatever state it was in. The whole lifecycle is defer-protected
  on normal exit paths; SIGKILL cannot be handled. Honest limitation, same as the existing
  pickers.
- **Mouse.** Herdr is mouse-first; the v1 TUI is keyboard-only. Mouse hit-testing of panes is a
  possible follow-up (SGR mouse mode) — deferred, not promised.

## 12. What I would do first

**Slice 1: scaffold + list view with navigation, on a real TaskStore, no mutations.**

Concretely: a `task ui` subcommand that enters raw mode + the alternate screen, renders the
filtered list with a status bar, and supports `j`/`k`/`g`/`G`, `?`, `q`. This delivers the
hardest risk (the full-screen shell, the raw-mode lifecycle, the render loop) before any
mutations are wired in, and it is testable in isolation for its pure parts. It gives the user a
visible, working TUI within one session and proves the alt-screen/raw-mode/restore discipline —
the riskiest piece — before the $VISUAL editor hand-off depends on it.

Everything else (detail pane, actions, add/edit/tag flows, search, reminders) stacks on this
shell. If slice 1 works, the rest is mostly plumbing against the same patterns.
