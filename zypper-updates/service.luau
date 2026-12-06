--!nonstrict
-- Headless service: periodically runs `zypper list-updates` (as the normal user,
-- reading the cached repo metadata) and publishes the result as shared state.
--
-- state "zypper" = {
--   status = "checking" | "ok" | "error",
--   packages = { { name, old, new, arch }, ... },
--   error = string?, checked_at = os.time()?
-- }

local state = { status = "checking", packages = {} }
local checking = false
local lastCheck = 0

local function publish()
  noctalia.state.set("zypper", state)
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

local function check()
  if checking then
    return
  end
  checking = true
  lastCheck = os.time()
  state.status = "checking"
  publish()

  noctalia.runAsync({ "zypper", "--non-interactive", "--xmlout", "list-updates" }, function(res)
    checking = false
    local out = res.stdout or ""
    if res.timedOut then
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

-- Widget right-click and the panel's refresh button ask for a check via state.
noctalia.state.watch("zypper_check_request", function(_)
  check()
end)

noctalia.setUpdateInterval(60000)

function update()
  local minutes = noctalia.getConfig("check_interval") or 30
  if os.time() - lastCheck >= minutes * 60 then
    check()
  end
end

function onIpc(event, _payload)
  if event == "check" then
    check()
  end
end

publish()
check()
