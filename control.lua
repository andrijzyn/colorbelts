-- Colorful Belts 2: automatic mode.
-- Scans belts cell by cell and swaps each belt to the colored variant that matches
-- the item it carries (setting "cb2-item-colors"). The swap is an engine fast-replace,
-- so items on the belt, wires and circuit settings stay.
--
-- Belt memory: every belt remembers the color it settled on and how sure it is
-- (one point per scan that confirmed it, capped by the setting "cb2-auto-memory").
-- A scan that sees something else takes a point away; the color changes only when the
-- points run out. Sparse or mixed belts (space platforms, sushi lines) therefore keep
-- their color instead of flickering. Memory is kept per cell in storage.mem[cell]
-- as unit_number -> color_index * 256 + strength (index 0 = plain belt).
--
-- Cost: a fixed budget of belts per tick (setting "cb2-auto-belts-per-tick") and at most
-- budget/12 color swaps per tick (a swap with raise_built costs as much as 10-40 scans).
-- Cells of 8x8 tiles (at most 64 belts) wait in a timer wheel: a cell where nothing
-- changed comes back later and later, so a settled factory costs almost nothing and no
-- tick ever does a big chunk of work.

if not settings.startup["cb2-auto"].value then return end

local ROUND = 60              -- ticks; a busy cell is scanned once per round
local CELL = 8                -- belts are scanned in cells of CELL x CELL tiles (at most 64 belts)
-- A cell where every belt agreed with its memory comes back after 2, 4, 8, ... 64 rounds;
-- a belt that changed color or saw other items, or a belt built there, makes it come
-- back every round again.
local WAITS = {[0] = 1, 2, 4, 8, 16, 32, 64}
local MAX_IDLE = #WAITS
local SWAP_COST = 12          -- belts of budget per allowed swap

-- Caches derived only from prototypes and settings (identical on every peer).
local base_of      -- belt entity name -> plain belt name (plain tiers and their variants)
local color_of     -- colored entity name -> color key
local name_of      -- plain belt name -> color key -> colored entity name
local item_color   -- item name -> color key
local color_list   -- sorted color keys; position = color index used in the memory
local color_idx    -- color key -> color index (plain belt = 0)
local item_idx     -- item name -> color index

local function build_caches()
  base_of, color_of, name_of, item_color = {}, {}, {}, {}
  color_list, color_idx, item_idx = {}, {}, {}
  local md = prototypes.mod_data["cb2-auto"]
  if not md then return end
  local data = md.data
  local colors = {}
  for name, v in pairs(data.variants or {}) do
    if prototypes.entity[name] and prototypes.entity[v.base] then
      base_of[name] = v.base
      base_of[v.base] = v.base
      color_of[name] = v.color
      name_of[v.base] = name_of[v.base] or {}
      name_of[v.base][v.color] = name
      colors[v.color] = true
    end
  end
  -- Defaults: ore colors (ore items and what is smelted from them).
  for item, color in pairs(data.item_colors or {}) do
    if colors[color] then item_color[item] = color end
  end
  -- Overrides from the setting: item=color (palette name or an ore color "ore-<item>"), or item=none.
  for pair in string.gmatch(settings.global["cb2-item-colors"].value or "", "[^,;]+") do
    local item, color = string.match(pair, "^%s*([^=%s]+)%s*=%s*([^=%s]+)%s*$")
    if item and color then
      if color == "none" then
        item_color[item] = nil
      elseif colors[color] then
        item_color[item] = color
      end
    end
  end
  for color in pairs(colors) do color_list[#color_list + 1] = color end
  table.sort(color_list)
  for i, color in ipairs(color_list) do color_idx[color] = i end
  for item, color in pairs(item_color) do item_idx[item] = color_idx[color] end
end

local function caches()
  if not base_of then build_caches() end
end

local function cell_key(si, cx, cy) return si .. ":" .. cx .. ":" .. cy end

-- Timer wheel: storage.wheel[tick] = cells due at that tick. A cell's due tick is c.due;
-- entries whose cell was rescheduled since are skipped. Due cells go to the backlog
-- (c.due = -1) and are processed in order as the budget allows. Cells where something
-- was just built go to storage.hot (c.due = -2), which is served before the backlog.
local function schedule(c, tick)
  c.due = tick
  local w = storage.wheel
  local list = w[tick]
  if not list then list = {}; w[tick] = list end
  list[#list + 1] = c
end

-- FIFO queues with explicit head/tail indices (consumed slots are cleared, # is never
-- used, nothing is ever copied).
local function push(q, c)
  local t = q.tail + 1
  q[t] = c
  q.tail = t
end

local function enqueue(c)
  c.due = -1
  push(storage.backlog, c)
end

local function wake(c)
  c.idle = 0
  if c.due == -2 then return end
  c.due = -2
  push(storage.hot, c)
end

-- discover = true: queue in the backlog (bulk); otherwise something was just built here.
local function add_cell(si, cx, cy, bulk)
  local k = cell_key(si, cx, cy)
  local c = storage.cells[k]
  if not c then
    c = {s = si, x = cx, y = cy, k = k, idle = 0}
    storage.cells[k] = c
    if bulk then enqueue(c) return end
  end
  if not bulk then wake(c) end
end

-- Translate stored memory when the set of colors changed (mods added or removed).
local function remap_memory()
  local old = storage.mem_colors
  local list = {}
  for i, color in ipairs(color_list) do list[i] = color end
  storage.mem_colors = list
  if not (storage.mem and old) then storage.mem = {} return end
  local same = #old == #list
  if same then
    for i = 1, #list do if old[i] ~= list[i] then same = false break end end
  end
  if same then return end
  local map = {[0] = 0}
  for i, color in ipairs(old) do map[i] = color_idx[color] end
  for _, t in pairs(storage.mem) do
    for id, v in pairs(t) do
      local ni = map[math.floor(v / 256)]
      t[id] = ni and (ni * 256 + v % 256) or nil
    end
  end
end

local function discover()
  if storage.cell_size ~= CELL then storage.mem = {} end  -- memory is kept per cell
  storage.cell_size = CELL
  storage.mem = storage.mem or {}
  storage.chunks, storage.acc = nil, nil                       -- 1.0.0
  storage.queue, storage.qpos, storage.visits = nil, nil, nil  -- 1.1.0 - 1.2.0
  storage.cells = {}
  storage.wheel = {}
  storage.backlog = {head = 1, tail = 0}
  storage.hot = {head = 1, tail = 0}
  storage.bhead = nil
  storage.budget = 0
  for _, surface in pairs(game.surfaces) do
    for _, e in pairs(surface.find_entities_filtered{type = "transport-belt"}) do
      local p = e.position
      add_cell(surface.index, math.floor(p.x / CELL), math.floor(p.y / CELL), true)
    end
  end
end

local swapping = false

local function swap(e, target)
  local surface, force = e.surface, e.force
  local params = {
    name = target,
    position = e.position,
    direction = e.direction,
    force = force,
    quality = e.quality,
    fast_replace = true,
    spill = false,
    create_build_effect_smoke = false,
    raise_built = true,
  }
  local last_user = e.last_user
  swapping = true
  local new = surface.create_entity(params)
  swapping = false
  if new and new.valid then
    if last_user then new.last_user = last_user end
    return new
  end
  return nil
end

-- What the belt carries right now: nil = empty, 0 = only items without a color,
-- otherwise the color index. Colored items win over uncolored ones, and the remembered
-- color wins while any of its items is still on the belt.
local function observe(e, remembered)
  local counts, best, bc, any = nil, nil, 0, false
  for i = 1, 2 do
    for _, it in pairs(e.get_transport_line(i).get_contents()) do
      any = true
      local ci = item_idx[it.name]
      if ci then
        if ci == remembered then return ci end
        counts = counts or {}
        local n = (counts[ci] or 0) + it.count
        counts[ci] = n
        if n > bc or (n == bc and ci < best) then best, bc = ci, n end
      end
    end
  end
  if best then return best end
  if any then return 0 end
  return nil
end

local swaps_left = 0  -- per tick, set in on_tick

-- Factorissimo links a belt at a factory entrance to the belt on the other side of the wall
-- through a hidden "factory-linked-*" belt one tile away, along the belt. Swapping the belt
-- makes Factorissimo tear that link down (spilling the items in transit on the floor) and
-- build it again, so belts that are linked keep their color.
local factorissimo = script.active_mods["factorissimo-2-notnotmelon"] ~= nil
local LINK_PREFIX = "factory-linked-"

local function factory_linked(e)
  local p = e.position
  local links = e.surface.find_entities_filtered{
    area = {{p.x - 1.4, p.y - 1.4}, {p.x + 1.4, p.y + 1.4}},
    type = "linked-belt",
  }
  for i = 1, #links do
    local l = links[i]
    if l.name:sub(1, #LINK_PREFIX) == LINK_PREFIX then
      local q = l.position
      local dx, dy = math.abs(q.x - p.x), math.abs(q.y - p.y)
      if (dx < 0.1 and math.abs(dy - 1) < 0.1) or (dy < 0.1 and math.abs(dx - 1) < 0.1) then
        return true
      end
    end
  end
  return false
end

local function check_belt(e, reset, max_strength, old, new)
  local name = e.name
  local base = base_of[name]
  if not base then return nil, false end
  local id = e.unit_number
  local m = old[id]

  local shown = color_idx[color_of[name]] or 0
  local mc, ms
  if m then
    mc, ms = math.floor(m / 256), math.min(m % 256, max_strength)
  else
    mc, ms = shown, 0  -- no memory yet: the first observation decides
  end

  local obs = observe(e, mc)
  if obs == 0 and not reset then obs = nil end
  if obs == nil then
    -- empty belt (or plain-only items with reset off): nothing to learn
    if m then new[id] = m end
    return nil, false
  end

  -- A belt that saw something other than its color keeps its area awake (see WAITS).
  local contrary = obs ~= mc
  if obs == mc then
    if ms < max_strength then ms = ms + 1 end
  elseif ms > 0 then
    ms = ms - 1
  else
    mc, ms = obs, 1
  end
  m = mc * 256 + ms
  new[id] = m

  if mc == shown then return nil, contrary end
  local target
  if mc == 0 then
    target = base
  else
    target = name_of[base] and name_of[base][color_list[mc]]
  end
  if not target or target == name then return nil, contrary end
  if e.to_be_deconstructed() or e.to_be_upgraded() then return nil, contrary end
  if factorissimo and factory_linked(e) then return nil, false end
  if swaps_left <= 0 then return nil, true, true end  -- swap later
  swaps_left = swaps_left - 1
  local replaced = swap(e, target)
  if not replaced then return nil, contrary end
  new[id] = nil
  new[replaced.unit_number] = m
  return replaced, true
end

-- Returns the number of belts scanned (0 = the cell has no belts left) and whether any
-- belt changed color or saw something other than its color.
local function process_cell(c, reset, max_strength)
  local surface = game.get_surface(c.s)
  if not (surface and surface.valid) then return 0, false end
  local x0, y0 = c.x * CELL, c.y * CELL
  -- Shrunk by a hair so belts of the neighbouring cells don't touch the area.
  local belts = surface.find_entities_filtered{
    area = {{x0 + 0.01, y0 + 0.01}, {x0 + CELL - 0.01, y0 + CELL - 0.01}},
    type = "transport-belt",
  }
  local count = #belts
  if count == 0 then return 0, false end
  local old, new = storage.mem[c.k] or {}, {}
  local forces, busy, deferred = nil, false, false
  for i = 1, count do
    local e = belts[i]
    if e.valid then
      local replaced, contrary, later = check_belt(e, reset, max_strength, old, new)
      if contrary then busy = true end
      if later then deferred = true end
      if replaced then
        local force = replaced.force
        forces = forces or {}
        forces[force.index] = force
      end
    end
  end
  -- Belts that are gone drop out of the memory here.
  storage.mem[c.k] = next(new) and new or nil
  if forces then
    -- Refresh the map here so the new colors show without radar coverage.
    for _, force in pairs(forces) do
      if force.valid then force.chart(surface, {{x0, y0}, {x0 + CELL - 1, y0 + CELL - 1}}) end
    end
  end
  return count, busy, deferred
end

local function on_tick(event)
  local tick = event.tick
  local wheel = storage.wheel
  local due = wheel[tick]
  local backlog, hot = storage.backlog, storage.hot
  if due then
    wheel[tick] = nil
    for i = 1, #due do
      local c = due[i]
      if c.due == tick then
        -- Busy cells (something changed last time) go first; settled ones queue up.
        if c.idle == 0 then
          c.due = -2
          push(hot, c)
        else
          c.due = -1
          push(backlog, c)
        end
      end
    end
  end
  if backlog.head > backlog.tail and hot.head > hot.tail then return end

  caches()
  local cells, mem = storage.cells, storage.mem
  local g = settings.global
  local reset = g["cb2-auto-reset"].value
  local max_strength = g["cb2-auto-memory"].value
  local per_tick = g["cb2-auto-belts-per-tick"].value
  swaps_left = math.ceil(per_tick / SWAP_COST)
  -- Belt budget: refilled every tick; one cell may overdraw it, later ticks pay back.
  local budget = math.min(storage.budget + per_tick, per_tick)
  local reserve = per_tick / 4  -- the backlog always gets at least this share
  -- Cells woken during this tick (deferred swaps) wait for the next tick.
  local hot_end = hot.tail
  while budget > 0 do
    local q, want
    if hot.head <= hot_end and (budget > reserve or backlog.head > backlog.tail) then
      q, want = hot, -2
    elseif backlog.head <= backlog.tail then
      q, want = backlog, -1
    else
      break
    end
    local h = q.head
    local c = q[h]
    q[h] = nil
    q.head = h + 1
    if cells[c.k] == c and c.due == want then
      c.due = 0  -- being processed: not in any queue
      local swaps_before = swaps_left
      local scanned, changed, deferred = process_cell(c, reset, max_strength)
      if scanned == 0 then
        cells[c.k] = nil
        mem[c.k] = nil
      else
        budget = budget - scanned - (swaps_before - swaps_left) * SWAP_COST
        if deferred then
          wake(c)  -- out of swaps this tick: come back next tick
        else
          if changed then
            c.idle = 0
          elseif c.idle < MAX_IDLE then
            c.idle = c.idle + 1
          end
          local wait = WAITS[c.idle] * ROUND
          if c.idle == MAX_IDLE then
            -- Different periods per cell keep settled cells from waking up together.
            wait = wait - ((c.x * 7 + c.y * 13) % 32) * ROUND
          end
          schedule(c, tick + wait)
        end
      end
    end
  end
  storage.budget = math.min(budget, 0)
end

local function on_built(event)
  if swapping then return end
  local e = event.entity or event.destination
  if not (e and e.valid) then return end
  local p = e.position
  add_cell(e.surface.index, math.floor(p.x / CELL), math.floor(p.y / CELL))
end

local belt_filter = {{filter = "type", type = "transport-belt"}}

script.on_init(function()
  build_caches()
  storage.mem = {}
  remap_memory()
  discover()
end)

script.on_configuration_changed(function()
  build_caches()
  remap_memory()
  discover()
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  local name = event.setting or ""
  if string.sub(name, 1, 4) ~= "cb2-" then return end
  base_of = nil
  -- New item colors should show right away, not after the memory wears off.
  if name == "cb2-item-colors" then storage.mem = {} end
end)

script.on_event(defines.events.on_tick, on_tick)
script.on_event(defines.events.on_built_entity, on_built, belt_filter)
script.on_event(defines.events.on_robot_built_entity, on_built, belt_filter)
script.on_event(defines.events.on_space_platform_built_entity, on_built, belt_filter)
script.on_event(defines.events.script_raised_built, on_built, belt_filter)
script.on_event(defines.events.script_raised_revive, on_built, belt_filter)
script.on_event(defines.events.on_entity_cloned, on_built, belt_filter)

commands.add_command("cb2-rescan", "Colorful Belts 2: rescan all belts. \"/cb2-rescan forget\" also clears the belt memory.", function(cmd)
  base_of = nil
  if cmd.parameter == "forget" then storage.mem = {} end
  discover()
  local n = 0
  for _ in pairs(storage.cells) do n = n + 1 end
  game.print("Colorful Belts 2: " .. n .. " areas with belts queued.")
end)
