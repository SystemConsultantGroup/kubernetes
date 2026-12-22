# `k` command implementation

This directory implements the command tree exposed by [`../k`](../k).
The shell files are sourced by the dispatcher, not executed as standalone
scripts.
They use shared paths, state values, validation functions, and helpers
initialized by `k`.

## Layout

- Top-level scripts implement direct commands and grouped dispatch.
- `ensure/`, `forward/`, `initialize/`, `install/`, `render/`, `secrets/`,
  `upgrade/`, and `wait/` contain grouped subcommands.
- The Markdown file beside each shell script provides its user-facing help.

The dispatcher shows only the first nonempty, non-heading line in command
lists. Keep the summary on one line. Each `--help` page should stand on its
own: include usage, prerequisites, side effects, and any confirmation or
recovery steps.

## Adding a command

Add matching `.sh` and `.md` files under the appropriate path.
Reuse the existing `require_*` helpers, return usage errors for invalid
arguments, and preserve the repository-root working directory.
Add a nested directory only when a command has subcommands.

Test the command list, full help, and shell syntax from the development shell.
For example, for `wait/talos.sh`:

```bash
k --help
k wait help
k wait talos --help
bash -n scripts/k
bash -n scripts/k.commands/wait/talos.sh
```

Do not invoke mutating commands against a live cluster just to test their shell
behavior.
