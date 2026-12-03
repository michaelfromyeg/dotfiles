return {
  -- Side-by-side review of uncommitted work (e.g. what an agent just changed)
  -- and per-file history.
  {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewFileHistory" },
    keys = {
      { "<leader>gv", "<cmd>DiffviewOpen<cr>", desc = "Diff View (working tree)" },
      { "<leader>gV", "<cmd>DiffviewFileHistory %<cr>", desc = "Diff View (file history)" },
    },
  },
}
