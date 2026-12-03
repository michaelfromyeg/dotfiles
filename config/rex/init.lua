-- Migrated from ~/.tmux.conf (prefix ctrl+a) and ~/.config/ghostty/config.

-- tmux
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })
rex.bind("ctrl+a>r", "client.config.reload")

rex.bind("ctrl+a>shift+\\", "pane.split", { direction = "right" })
rex.bind("ctrl+a>-", "pane.split", { direction = "down" })
rex.bind("ctrl+a>c", "client.tab.new")

rex.bind("ctrl+a>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+a>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+a>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+a>l", "pane.focus", { direction = "right" })

rex.bind("ctrl+a>shift+h", "pane.resize", { amount = 5, direction = "left" })
rex.bind("ctrl+a>shift+j", "pane.resize", { amount = 5, direction = "down" })
rex.bind("ctrl+a>shift+k", "pane.resize", { amount = 5, direction = "up" })
rex.bind("ctrl+a>shift+l", "pane.resize", { amount = 5, direction = "right" })

-- tmux `bind -r` repeat: ctrl+a ctrl+r enters, enter or escape leaves.
rex.mode("repeat", { exclusive = true })
rex.bind("ctrl+a>ctrl+r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")
rex.bind("repeat/shift+h", "pane.resize", { amount = 5, direction = "left" })
rex.bind("repeat/shift+j", "pane.resize", { amount = 5, direction = "down" })
rex.bind("repeat/shift+k", "pane.resize", { amount = 5, direction = "up" })
rex.bind("repeat/shift+l", "pane.resize", { amount = 5, direction = "right" })

rex.bind("shift+left", "client.tab.previous")
rex.bind("shift+right", "client.tab.next")

rex.bind("ctrl+a>x", "pane.close")
rex.bind("ctrl+a>shift+x", "client.tab.close")

-- Ghostty
rex.bind("ctrl+v", "pane.paste")
rex.bind("ctrl+shift+v", "pane.paste")
rex.bind("ctrl+shift+c", "pane.copy")
rex.bind("ctrl+d", "pane.split", { direction = "right" })
rex.bind("ctrl+shift+d", "pane.split", { direction = "down" })
-- ctrl+d splits, so alt+d sends end-of-input (Ghostty sent \x04).
rex.bind("alt+d", "pane.send_key", { key = "ctrl+d" })
rex.bind("ctrl+t", "client.tab.new")

-- ctrl+z is undo, as everywhere else on this Mac (Karabiner swaps ctrl/cmd
-- outside terminals): it sends ctrl+_ (0x1f), the undo key in zsh's line
-- editor and Claude Code's prompt. A paste is one undo step in both, so this
-- removes a whole bad paste. Suspend (^Z, 0x1a) moves to ctrl+shift+z.
--
-- pane.send_key can't produce ctrl+_ (it has no legacy encoding), and the app
-- skips bindings to init.lua actions, so bind Lua functions: the app forwards
-- those keys to the server, which writes the byte to the focused terminal.
local function write_to_terminal(data)
  return function(ctx)
    return rex.call("block.method", {
      session_id = ctx.session_id,
      block_id = ctx.block_id,
      method = "write",
      args = { data = data },
    })
  end
end
rex.bind("ctrl+z", write_to_terminal("\031"))
rex.bind("ctrl+shift+z", write_to_terminal("\026"))
