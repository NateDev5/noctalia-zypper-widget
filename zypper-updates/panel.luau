--!nonstrict

local state = noctalia.state.get("zypper")
local query = ""

local function render()
  local packages = (state and state.packages) or {}
  local checking = state and state.status == "checking"
  local updating = state and state.status == "updating"

  local title = #packages == 1 and "1 update" or `{#packages} updates`
  local subtitle = "Not checked yet"
  if updating then
    subtitle = "Installing updates…"
  elseif checking then
    subtitle = "Checking…"
  elseif state and state.status == "busy" then
    subtitle = "zypper is busy, retrying in a minute"
  elseif state and state.status == "error" then
    subtitle = "Check failed: " .. (state.error or "?")
  elseif state and state.checked_at then
    subtitle = "Last checked " .. os.date("%H:%M", state.checked_at)
  end
  if state and state.refreshed == false and not checking then
    subtitle ..= " · repos not refreshed"
  end

  local headerItems = {
    ui.glyph({ name = "package", size = 20, color = "primary" }),
    ui.column({ flexGrow = 1, gap = 2 }, {
      ui.label({ text = title, fontSize = 15, fontWeight = "bold", color = "on_surface" }),
      ui.label({ text = subtitle, fontSize = 11, color = "on_surface_variant" }),
    }),
  }
  if #packages > 0 then
    table.insert(headerItems, ui.button({
      key = "btn-update",
      glyph = "download",
      variant = "ghost",
      tooltip = "Install all updates",
      enabled = not updating and not checking,
      onClick = function()
        noctalia.state.set("zypper_update_request", os.time())
        panel.close()
      end,
    }))
  end
  table.insert(headerItems, ui.button({
    key = "btn-refresh",
    glyph = "refresh",
    variant = "ghost",
    tooltip = "Check now",
    enabled = not checking and not updating,
    onClick = function()
      noctalia.state.set("zypper_check_request", os.time())
    end,
  }))
  table.insert(headerItems, ui.button({
    key = "btn-close",
    glyph = "close",
    variant = "ghost",
    tooltip = "Close",
    onClick = function()
      panel.close()
    end,
  }))
  local header = ui.row({ key = "header", align = "center", gap = 8 }, headerItems)

  local q = query:lower()
  local rows = {}
  for i, pkg in ipairs(packages) do
    if q == "" or pkg.name:lower():find(q, 1, true) then
      table.insert(rows, ui.row({ key = "pkg-" .. i, align = "center", gap = 8, paddingV = 3, paddingH = 6 }, {
        ui.label({ text = pkg.name, fontSize = 12, fontWeight = "semibold", color = "on_surface", flexGrow = 1 }),
        ui.label({ text = `{pkg.old}  →  {pkg.new}`, fontSize = 11, color = "on_surface_variant" }),
      }))
    end
  end

  local body
  if #packages == 0 then
    body = ui.column({ key = "empty", flexGrow = 1, align = "center", gap = 8, padding = 24 }, {
      ui.glyph({ name = checking and "refresh" or "circle-check", size = 28, color = "primary" }),
      ui.label({ text = checking and "Checking for updates…" or "Everything is up to date", fontSize = 13, color = "on_surface" }),
    })
  else
    body = ui.scroll({ key = "list", flexGrow = 1, gap = 2 }, rows)
  end

  local children = { header, ui.separator({ orientation = "horizontal" }) }
  if #packages > 0 then
    table.insert(children, ui.input({
      key = "search",
      value = query,
      placeholder = "Filter packages…",
      controlSize = "sm",
      onChange = function(text)
        query = text or ""
        render()
      end,
    }))
  end
  table.insert(children, body)

  panel.render(ui.column({ flexGrow = 1, gap = 8, align = "stretch" }, children))
end

noctalia.state.watch("zypper", function(v)
  state = v
  render()
end)

function onOpen(_context)
  state = noctalia.state.get("zypper")
  query = ""
  render()
end
