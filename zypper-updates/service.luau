--!nonstrict

local REFRESH_UNIT = "zypper-updates-refresh.service"
local UPGRADE_UNIT = "zypper-updates-upgrade.service"
local ZYPPER_EXIT_REBOOT_NEEDED = 102
local ZYPPER_EXIT_LOCKED = 7
local BUSY_RETRY_SECONDS = 60

local state = { status = "checking", packages = {} }
local checking = false
local upgrading = false
local waitingForUpgrade = false
local nextCheck = 0

local function publish()
  noctalia.state.set("zypper", state)
end

local function intervalSeconds()
  return (noctalia.getConfig("check_interval") or 30) * 60
end

local function xmlUnescape(s)
  return (s:gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&apos;", "'"):gsub("&amp;", "&"))
end

local function attr(tag, name)
  local v = tag:match("%s" .. name .. "=\"([^\"]*)\"")
  return v and xmlUnescape(v) or ""
end

local function parse(xml)
  local packages = {}
  for tag in xml:gmatch("<update%s[^>]*>") do
    if attr(tag, "kind") == "package" then
      table.insert(packages, {
        name = attr(tag, "name"),
        new = attr(tag, "edition"),
        old = attr(tag, "edition-old"),
        arch = attr(tag, "arch"),
      })
    end
  end
  table.sort(packages, function(a, b)
    return a.name:lower() < b.name:lower()
  end)
  return packages
end

local function listUpdates()
  noctalia.runAsync({ "zypper", "--non-interactive", "--xmlout", "list-updates" }, function(res)
    checking = false
    local out = res.stdout or ""
    if res.exitCode == ZYPPER_EXIT_LOCKED then
      state.status = "busy"
      nextCheck = os.time() + BUSY_RETRY_SECONDS
    elseif res.timedOut then
      state.status = "error"
      state.error = "zypper timed out"
    elseif res.exitCode ~= 0 or not out:find("<update%-status") then
      state.status = "error"
      local msg = out:match('<message type="error">(.-)</message>')
      state.error = msg and xmlUnescape(msg) or ("zypper exited with code " .. tostring(res.exitCode))
    else
      state.status = "ok"
      state.error = nil
      state.packages = parse(out)
      state.checked_at = os.time()
    end
    publish()
  end)
end

local function check()
  if checking or upgrading then
    return
  end
  checking = true
  nextCheck = os.time() + intervalSeconds()
  state.status = "checking"
  publish()

  -- Starting the unit without a password relies on the polkit rule install.sh adds.
  noctalia.runAsync({ "systemctl", "--no-ask-password", "start", REFRESH_UNIT }, function(res)
    state.refreshed = res.exitCode == 0
    listUpdates()
  end)
end

local function finishUpgrade(result, status)
  upgrading = false
  waitingForUpgrade = false
  if result == "success" then
    noctalia.notify("System updated", status == ZYPPER_EXIT_REBOOT_NEEDED and "Reboot to finish the update" or nil)
  else
    noctalia.notifyError(
      "Update failed",
      "See journalctl -u " .. UPGRADE_UNIT .. ", or run the update in a terminal to resolve conflicts"
    )
  end
  check()
end

local function pollUpgrade()
  waitingForUpgrade = false
  noctalia.runAsync({ "systemctl", "show", "-p", "ActiveState", "-p", "Result", "-p", "ExecMainStatus", UPGRADE_UNIT }, function(res)
    local props = {}
    for key, value in (res.stdout or ""):gmatch("(%w+)=([^\n]*)") do
      props[key] = value
    end
    if props.ActiveState == "activating" then
      waitingForUpgrade = true
    else
      finishUpgrade(props.Result, tonumber(props.ExecMainStatus))
    end
  end)
end

local function upgrade()
  if upgrading then
    return
  end
  upgrading = true
  state.status = "updating"
  publish()

  noctalia.runAsync({ "systemctl", "start", UPGRADE_UNIT }, function(res)
    if not res.timedOut and res.exitCode ~= 0 and (res.stderr or ""):find("Access denied") then
      upgrading = false
      check()
      return
    end
    pollUpgrade()
  end)
end

noctalia.state.watch("zypper_check_request", function(_)
  check()
end)

local lastUpdateRequest = noctalia.state.get("zypper_update_request")
noctalia.state.watch("zypper_update_request", function(v)
  if v and v ~= lastUpdateRequest then
    lastUpdateRequest = v
    upgrade()
  end
end)

noctalia.setUpdateInterval(60000)

function update()
  if waitingForUpgrade then
    pollUpgrade()
  elseif os.time() >= nextCheck then
    check()
  end
end

function onIpc(event, _payload)
  if event == "check" then
    check()
  elseif event == "update" then
    upgrade()
  end
end

publish()
check()
