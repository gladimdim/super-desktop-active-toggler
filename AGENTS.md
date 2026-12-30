# SUPER DESKTOP plugin: Active-Toggler

This folder is a SUPER DESKTOP plugin (QML). SUPER DESKTOP reloads it on
screen every time a file here is saved.

Before changing anything, read `.claude/skills/super-desktop-plugin/SKILL.md`
and follow its loop:

1. edit the QML or plugin.json;
2. `super-desktop plugin check active-toggler --json` and fix every error and warning;
3. `super-desktop plugin snapshot active-toggler --out /tmp/active-toggler.png --json` (add
   `--surface <id>` for each surface), then open the PNG and look at it;
4. click through it like a user: `snapshot ... --do 'click "ALL"; expect "IDLE"; expect "2/5"; click "IDLE"; expect "ALL"; expect "5"'`
   for every button and form;
5. `super-desktop plugin logs active-toggler` for runtime errors.

Keep the plugin id `active-toggler` (it must equal the folder name).

## What it does

Adds an **ALL / IDLE** status pill toggle in the top bar (`Toolbar.qml`, surface
`toolbar`; shows current mode and count: `ALL <total>` when showing all harnesses, `IDLE <awaiting>/<total>` when showing only idle/awaiting harnesses) and an options section in Settings → Plugins (`Settings.qml`,
surface `settings`), backed by pure filtering and WCAG theme-contrast helpers
in `filter.js`.

- **Toggled ON**: snapshots every local terminal card's current visibility and
  expanded state into `sd.values.beforeState`, minimizes active/working
  harnesses (`working`, `active`, `process`, `processing`, `running`, `busy`,
  `thinking`), and restores harnesses awaiting player input (`idle`, `finished`,
  `waiting`, `error`, `exited`). While ON, live transitions automatically hide
  newly working harnesses and restore newly finished/waiting/idle harnesses
  without fighting manual peeks. Right-click while ON re-applies the filter
  without overwriting `beforeState`.
- **Toggled OFF**: restores every harness back to its recorded `beforeState`
  (`cards.restore`, `cards.expand`, `cards.minimize`) and clears `beforeState`.

Needs SUPER DESKTOP 1.6.0 or newer (`toolbar.item` tooltip and `settings.page`).
