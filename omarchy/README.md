# BeSmart for Omarchy

Run `bash omarchy/install.sh` from the BeSmart checkout with npm dependencies
installed (including dev dependencies). This requires the local
`lidaning.dashboard` plugin, Python 3 and Node.js at `/usr/bin/node`.
The installer bundles the Markdown parser and syntax highlighter into
the installed plugin. The installer patches that
dashboard's fixed tile list, placement settings and keyboard shortcuts,
then copies and enables the BeSmart service. Rerun it after restoring the
dashboard from dotfiles. A conflicting dashboard version will fail the
patch dry run. When `lidaning.spotlight` is installed, the installer
also adds the BeSmart action and copies the web app icon into Spotlight.
If Quickshell retains a cached plugin after an update, run
`omarchy restart shell` while unlocked.

Start the BeSmart Compose app on its default loopback port 5090. Sign in
from a terminal with your BeSmart email and password.

```sh
python3 ~/.config/omarchy/plugins/lidaning.besmart/stats.py --login
```

The helper saves only the seven-day bearer token in
`~/.config/besmart/dashboard-token` with mode 0600. Repeat login after
expiry. Delete that file to sign the plugin out. This session is separate
from the browser. The dashboard reads stats, garden growth, scores and
calendar occurrences from the local app on display,
once per minute while visible and when opening details.

## Dashboard and Spotlight

Search Spotlight for `checkin`, `todo`, `review` or `plan` to find the single BeSmart action.

Drag the header or resize the lower corner. The dashboard remembers the
placement and size. Four colored metrics stay together. Extra space reveals
a calendar with upcoming events, 14 daily scores, a 53-week XP heatmap and
attribute levels. Select a date in the current month to see its schedule.
Select it again to return to the next 90 days of unfinished events.

Search for **BeSmart** in Spotlight or click a colored metric to browse
Check-ins, Todos, Reviews or Plans. Each tab fetches up to 500 items
on demand. Filter titles and details locally, or use Refresh to reload.

| Keys | Action |
| --- | --- |
| `j` / `k` | Move down / up |
| `h` / `l` or `[` / `]` | Previous / next tab, wrapping at either end |
| `gg` / `G` | First / last item |
| `Ctrl+d` / `Ctrl+u` | Half a page down / up |
| `/` | Filter by title or details. Enter or Escape returns to the filtered list |
| `d` | Write today’s diary entry from Check-ins |
| `a` | Open New Todo from the Todos list |
| `Space` | Finish a check-in or todo, or open the selected review or plan |
| `r` | Refresh the list and dashboard |
| `Esc` | Clear an active filter, otherwise close |
| `q` | Close from the list |

The preview line shows the todo description or the remaining lines of a
check-in name. Single-line check-ins show the task date. Filtering includes previews.

In Check-ins, click **Diary** or press `d`. Today’s saved lines appear in the same text area, with the cursor on a new line at the end. Only new text is appended. Enter adds a line. Press
Ctrl+Enter or click **Add to diary** to append a timestamped entry
(up to 4,000 characters). Escape cancels. For photos or weekly, monthly
and yearly entries, choose **Web** and then **Diary**.

In Todos, click **+ New Todo** or press `a`. Enter a title and optionally
add a description, change the default medium priority or enter a due date
(`YYYY-MM-DD`). Press Enter in the title or date field or click **Create Todo**.
Use Tab and Shift+Tab to move between fields and buttons. `h` and `l`
change priority. Enter inserts a line in the description. Ctrl+Enter submits
from anywhere in the form. Escape cancels. Saving clears the filter and refreshes the list and dashboard.

Space saves completion immediately through BeSmart’s regular API. It
never reopens a finished task. The plugin refreshes after saving. Reload
an already open web page to see changes. Click a plan or press Space to read its description,
nested tasks, dates and completion status inside the panel. Use j/k to move, Space to finish the selected
task (groups reflect their subtasks automatically),
r to refresh and Esc, Backspace or q to return to the filtered list.
Choose Web to edit the plan in the browser.

### Review reader

Press Space or click a review to read the note inside the plugin. The
reader uses 75% of the active screen's width and height. It supports
GitHub-flavored Markdown, including tables, task lists, inline formatting,
links, quotes and syntax highlighting for common fenced code languages.
Raw HTML and LaTeX remain text. HTTP links open on click only.

Local Markdown images and Obsidian embeds resolve through BeSmart's
authenticated vault image endpoint. The reader accepts PNG, JPEG, GIF
and WebP with up to eight attempts and a 3 MiB limit per image. It shows
alternative text for unavailable and remote images. If the renderer is
unavailable the reader shows the source note.

The bottom row shows the app's predicted
interval for each rating. Click a button or use `1` Forgot, `2` Hard,
`3` Good or `4` Easy. A successful rating updates BeSmart and returns
to the filtered list. The server determines the actual next date.

Use `j` / `k` to scroll, `gg` / `G` to jump to the start or end,
`Ctrl+d` / `Ctrl+u` for half pages and Space for a full page.
Escape or `q` goes back without grading. Use `r` to reload.

### Dashboard summary

Press **B** on the focused empty dashboard workspace for the Today
summary. Escape, × or clicking outside closes the panel.

Check connectivity with `omarchy-shell dotfiles.besmart refresh` followed
by `omarchy-shell dotfiles.besmart status`. Run the isolated helper tests
with `python3 -B omarchy/test_stats.py`.

Disable with `omarchy plugin disable lidaning.besmart`. To also remove the
integrations, reverse the installed patches from the checkout. Skip the
second command if Spotlight was absent.

```sh
patch -R -d "$HOME/.config/omarchy/plugins/lidaning.dashboard" -p1 < omarchy/dashboard.patch
patch -R -d "$HOME/.config/omarchy/plugins/lidaning.spotlight" -p1 < omarchy/spotlight.patch
```
