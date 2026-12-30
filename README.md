# Active-Toggler for SUPER DESKTOP

An **ALL / IDLE** status toggle in the [SUPER DESKTOP](https://github.com/gladimdim/super-desktop)
top bar that always displays the **current** view mode and terminal count:

- **`ALL 5`** (filter OFF): all harnesses are shown normally, with the total count of eligible open terminal cards (`5`).
- **`IDLE 2/5`** (filter ON): active/working harnesses are minimized so only harnesses awaiting your input (`2` out of `5` total — `IDLE`, `DONE` / finished, question / `WAITING`, `ERROR`, `EXITED`) stay open on screen.

| Showing all (`ALL` + total terminals) | Showing only idle (`IDLE` + idle/total ratio) | Settings → Plugins |
| --- | --- | --- |
| ![ALL mode toggled off showing total terminal count](docs/off.png) | ![IDLE mode toggled on showing idle over total count](docs/on.png) | ![Active-Toggler options in Settings](docs/settings.png) |

## Use it

- **Left-click `ALL` to switch to `IDLE` (turn filter ON)**:
  - Records every local harness card's current open/minimized/expanded state.
  - Minimizes all harnesses in active/working/processing states (`working`,
    `active`, `process`, `processing`, `running`, `busy`, `thinking`).
  - Restores any minimized harnesses that currently await your input (`idle`,
    `finished`, `waiting`, `error`, `exited`).
  - While ON, the badge shows `<idle>/<total>` (e.g. `2/5`). As agents work in the
    background, harnesses that finish, hit a question, or fail automatically pop
    open, and harnesses where you submit a new prompt automatically tuck out of
    the way once they start working.
  - If you manually click a working card's minimized icon to peek at it, the
    timer will not slam it shut while you look. **Right-click `IDLE`**
    while ON to re-apply the filter without losing your original pre-toggle
    layout.
- **Left-click `IDLE` to switch back to `ALL` (turn filter OFF)**:
  - Restores every harness back to how it was before you toggled ON (including
    re-expanding an expanded card, and showing any new cards opened while ON).
- **Settings → Plugins → Active-Toggler**:
  - **Include plain shell terminals** (default: on): also minimize plain
    `Terminal (shell)` cards while a foreground command is running.
  - **Auto-update while toggled ON** (default: on): follow live status
    transitions automatically while the filter is active.

Colors adapt live to your Omarchy theme and preserve readable text contrast in
both dark and light themes.

## Install

Needs SUPER DESKTOP 1.6.0 or newer.

```sh
super-desktop plugin install active-toggler
super-desktop plugin approve active-toggler
```

Or install directly from GitHub:

```sh
super-desktop plugin install https://github.com/gladimdim/super-desktop-active-toggler
super-desktop plugin approve active-toggler
```

You can also install and approve it in **Settings → Plugins → Discover**.

## What it does on your PC

- Queries terminal card status and geometry through SUPER DESKTOP (`cards.list`,
  `cards.geometry`) while the overlay is visible.
- Minimizes, restores, and re-expands local terminal cards through SUPER
  DESKTOP (`cards.minimize`, `cards.restore`, `cards.expand`) when you toggle
  the filter or when card statuses transition while the filter is ON.
- Saves its toggle state (`active`), pre-toggle card states (`beforeState`),
  and the two checkboxes (`includeShells`, `liveFollow`) in SUPER DESKTOP's
  plugin values (`~/.local/state/super-desktop/plugins/active-toggler.data.json`).
- **Nothing else**: runs no external programs (`sd.run` / `sd.exec`), opens no
  pseudo-terminals, reads no terminal screen text (`cards.text`), never types
  into or closes any card (`cards.send` / `cards.close`), makes no LLM calls,
  and uses no network.

## Change it

It is plain QML and JavaScript: edit a file and SUPER DESKTOP reloads it on
screen. `AGENTS.md` describes how it works for an AI agent; `super-desktop
plugin check active-toggler` and `super-desktop plugin snapshot active-toggler
--surface toolbar` validate your edits.

## License

MIT
