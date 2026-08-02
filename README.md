# snag.nvim

[![ci](https://github.com/throskam/snag.nvim/actions/workflows/ci.yml/badge.svg)](https://github.com/throskam/snag.nvim/actions/workflows/ci.yml)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Review your own branch inside Neovim: pick a comparison base, walk the changed files as real buffers, leave range comments, and export them as Markdown.

**There is no diff viewer here, on purpose.** gitsigns.nvim already renders the diff against any base, so this plugin sets that base and gets out of the way. You review in the real buffers, with your own maps, your own LSP, and your own picker. Comments aren't confined to the diff either — annotate any line in the repo, changed or not, and the export is your feedback list.

## Requirements

- Neovim >= 0.12
- [gitsigns.nvim](https://github.com/lewis6991/gitsigns.nvim) — diff signs, hunk preview, `]c` / `[c`
- `git`

## Install

<details open>
<summary><b>lazy.nvim</b></summary>

```lua
{
  "throskam/snag.nvim",
  dependencies = { "lewis6991/gitsigns.nvim" },
  cmd = {
    "SnagBase",
    "SnagOpen",
    "SnagComment",
    "SnagToggleText",
    "SnagList",
    "SnagReset",
    "SnagExport",
  },
  keys = {
    { "<leader>sb", "<Plug>(snag-base)", desc = "Set review base" },
    { "<leader>so", "<Plug>(snag-open)", desc = "Open changed files" },
    { "<leader>sc", "<Plug>(snag-comment)", mode = { "n", "x" }, desc = "Add/edit comment" },
    { "<leader>st", "<Plug>(snag-toggle-text)", desc = "Toggle comment text" },
    { "<leader>sl", "<Plug>(snag-list)", desc = "Browse comments" },
    { "<leader>sR", "<Plug>(snag-reset)", desc = "Reset comments" },
    { "<leader>sx", "<Plug>(snag-export)", desc = "Export comments" },
  },
}
```

</details>

<details>
<summary><b>vim.pack</b></summary>

```lua
vim.pack.add({
  "https://github.com/lewis6991/gitsigns.nvim",
  "https://github.com/throskam/snag.nvim",
})

vim.keymap.set("n", "<leader>sb", "<Plug>(snag-base)", { desc = "Set review base" })
vim.keymap.set("n", "<leader>so", "<Plug>(snag-open)", { desc = "Open changed files" })
vim.keymap.set({ "n", "x" }, "<leader>sc", "<Plug>(snag-comment)", { desc = "Add/edit comment" })
vim.keymap.set("n", "<leader>st", "<Plug>(snag-toggle-text)", { desc = "Toggle comment text" })
vim.keymap.set("n", "<leader>sl", "<Plug>(snag-list)", { desc = "Browse comments" })
vim.keymap.set("n", "<leader>sR", "<Plug>(snag-reset)", { desc = "Reset comments" })
vim.keymap.set("n", "<leader>sx", "<Plug>(snag-export)", { desc = "Export comments" })
```

</details>

No `setup()` call is required — there is nothing to configure.

## Quickstart

1. `:SnagBase` — pick what to compare against.
2. `:SnagOpen` — every changed file, opened as a real buffer.
3. Read the diff with your usual gitsigns maps; comment with `:SnagComment`.
4. Close a buffer (`:bd`) when you are done with that file.
5. `:SnagExport` — every comment as Markdown, in a scratch buffer you can edit.

Comments live in memory for the session. **Export is the save.**

## Commands

| Command           | What it does                                                                           |
| ----------------- | -------------------------------------------------------------------------------------- |
| `:SnagBase`       | Pick the comparison base, or reset to normal gitsigns                                  |
| `:SnagOpen`       | Close all buffers and open every changed file                                          |
| `:SnagComment`    | Comment on the current line or visual selection; run again on a commented line to edit |
| `:SnagToggleText` | Hide or show all comment text                                                          |
| `:SnagList`       | Browse every comment and jump to one                                                   |
| `:SnagExport`     | Open all comments as Markdown                                                          |
| `:SnagReset`      | Delete every comment                                                                   |

Each has a `<Plug>(snag-*)` mapping and a `require("snag")` function. Nothing is bound for you.

Run `:checkhealth snag` if something is not working.

**Full documentation: `:help snag`.**

## Alternatives

This is a crowded niche, and the others may fit you better:

- [review.nvim](https://github.com/georgeguimaraes/review.nvim) — annotations on a codediff.nvim diff, persisted per branch. Has a real UI; this plugin has none.
- [review.nvim](https://github.com/vuki656/review.nvim) — same name, different author: comments on a dedicated diff view, exported for an AI agent.
- [reviewthem.nvim](https://github.com/KEY60228/reviewthem.nvim) — its own diff view, zero dependencies.
- [hunk-review.nvim](https://github.com/shaunchander/hunk-review.nvim) — a structured review pass over code an agent wrote.
- [quickfix-review-nvim](https://github.com/MMesch/quickfix-review-nvim) — annotations in the quickfix list.
- [agent-review.nvim](https://github.com/joelazar/agent-review.nvim) — comments exported as a prompt for a coding agent.

What makes this one different: every one of those builds a diff view and confines comments to it. This one builds nothing — gitsigns marks up your real buffers, and you can annotate any line in the repo, changed or not.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
