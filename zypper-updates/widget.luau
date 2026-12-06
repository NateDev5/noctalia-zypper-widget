--!nonstrict
-- Bar widget: package glyph + number of pending zypper updates.
-- Left click: open the package list. Right click: re-check now.

local state = noctalia.state.get("zypper")

local function render()
  barWidget.setGlyph("package")
  if not state or (state.status == "checking" and not state.checked_at) then
    barWidget.setText("…")
    barWidget.setTooltip("Checking for updates…")
  elseif state.status == "error" and not state.checked_at then
    barWidget.setGlyph("alert-circle")
    barWidget.setText("!")
    barWidget.setTooltip(state.error or "zypper check failed")
  else
    local n = #(state.packages or {})
    barWidget.setText(tostring(n))
    local tip = n == 0 and "System is up to date" or (n == 1 and "1 update available" or `{n} updates available`)
    if state.checked_at then
      tip ..= "\nLast checked " .. os.date("%H:%M", state.checked_at)
    end
    if state.status == "checking" then
      tip ..= " (checking…)"
    elseif state.status == "error" then
      tip ..= "\nLast check failed: " .. (state.error or "?")
    end
    barWidget.setTooltip(tip)
  end
end

noctalia.state.watch("zypper", function(v)
  state = v
  render()
end)

function update()
  noctalia.setUpdateInterval(60000)
  render()
end

function onClick()
  noctalia.togglePanel("nate/zypper-updates:panel")
end

function onRightClick()
  noctalia.state.set("zypper_check_request", os.time())
end

render()
