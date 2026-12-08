-- Colorful Belts 2: colored variants of every transport belt tier.
-- Runs in data-final-fixes so belts added or changed by other mods are included.

local MOD = "__ColorfulBelts2__"
local PREFIX = "cb2-"

local COLORS = {
  grey   = {tint = {0.62, 0.62, 0.66}, map = {0.60, 0.60, 0.64}},
  red    = {tint = {0.95, 0.18, 0.15}, map = {0.95, 0.15, 0.12}},
  white  = {tint = {1.00, 1.00, 1.00}, map = {1.00, 1.00, 1.00}},
  blue   = {tint = {0.20, 0.45, 1.00}, map = {0.20, 0.45, 1.00}},
  green  = {tint = {0.20, 0.85, 0.20}, map = {0.15, 0.85, 0.15}},
  black  = {tint = {0.28, 0.28, 0.30}, map = {0.20, 0.20, 0.22}},
  purple = {tint = {0.70, 0.25, 0.95}, map = {0.70, 0.25, 0.95}},
  yellow = {tint = {1.00, 0.85, 0.10}, map = {1.00, 0.88, 0.10}},
  orange = {tint = {1.00, 0.50, 0.05}, map = {1.00, 0.50, 0.05}},
  cyan   = {tint = {0.10, 0.90, 0.90}, map = {0.10, 0.90, 0.90}},
  rust   = {tint = {0.72, 0.30, 0.12}, map = {0.75, 0.32, 0.12}},
}

-- Grayscale "surface only" masks for the vanilla sprite sheets (arrows left transparent,
-- so the tier color of the arrows stays visible). Other belts fall back to a tinted overlay.
local MASKS = {
  ["__base__/graphics/entity/transport-belt/transport-belt.png"] = MOD .. "/graphics/entity/transport-belt-mask.png",
  ["__base__/graphics/entity/fast-transport-belt/fast-transport-belt.png"] = MOD .. "/graphics/entity/fast-transport-belt-mask.png",
  ["__base__/graphics/entity/express-transport-belt/express-transport-belt.png"] = MOD .. "/graphics/entity/express-transport-belt-mask.png",
  ["__space-age__/graphics/entity/turbo-transport-belt/turbo-transport-belt.png"] = MOD .. "/graphics/entity/turbo-transport-belt-mask.png",
}

local MASK_BY_FRAMES = {
  [16] = MOD .. "/graphics/entity/transport-belt-mask.png",
  [32] = MOD .. "/graphics/entity/express-transport-belt-mask.png",
  [64] = MOD .. "/graphics/entity/turbo-transport-belt-mask.png",
}

local function split(s)
  local list, seen = {}, {}
  for w in string.gmatch(s or "", "[^,;%s]+") do
    if not seen[w] then
      seen[w] = true
      list[#list + 1] = w
    end
  end
  return list
end

local ALL_COLORS = {"grey", "red", "white", "blue", "green", "black", "purple", "yellow", "orange", "cyan", "rust"}
local colors = {}
local item_auto = {}   -- item name -> color key (automatic mode)
local ore_items = {}   -- items mined directly from a resource

local function norm_color(c)
  if type(c) ~= "table" then return nil end
  local r, g, b = c.r or c[1] or 0, c.g or c[2] or 0, c.b or c[3] or 0
  if r > 1 or g > 1 or b > 1 then r, g, b = r / 255, g / 255, b / 255 end
  return {r, g, b}
end

local function sorted_keys(t)
  local list = {}
  for k in pairs(t) do list[#list + 1] = k end
  table.sort(list)
  return list
end

local function has_category(recipe, cat)
  if recipe.category == cat then return true end
  if recipe.categories then
    for _, c in pairs(recipe.categories) do
      if c == cat then return true end
    end
  end
  return false
end

if settings.startup["cb2-auto"].value then
  -- Automatic mode: variants are display-only, so create every palette color
  -- (for manual overrides) plus one color per ore, taken from the ore's map color.
  -- Mods that recolor ores (e.g. Realistic Ores) therefore recolor the belts too.
  for _, c in ipairs(ALL_COLORS) do colors[#colors + 1] = c end
  for _, rn in ipairs(sorted_keys(data.raw.resource)) do
    local res = data.raw.resource[rn]
    local c = norm_color(res.map_color)
    local m = res.minable
    if c and m then
      local items = {}
      if m.result then items[#items + 1] = m.result end
      if m.results then
        for _, r in pairs(m.results) do
          if (r.type == nil or r.type == "item") and r.name then items[#items + 1] = r.name end
        end
      end
      for _, it in ipairs(items) do
        local item = data.raw.item[it]
        if item and not item_auto[it] then
          local key = "ore-" .. it
          if not COLORS[key] then
            COLORS[key] = {
              tint = {math.max(c[1], 0.12), math.max(c[2], 0.12), math.max(c[3], 0.12)},
              map = {c[1] * 0.85 + 0.15, c[2] * 0.85 + 0.15, c[3] * 0.85 + 0.15},
              lname = item.localised_name or {"item-name." .. it},
            }
            colors[#colors + 1] = key
          end
          item_auto[it] = key
          ore_items[it] = true
        end
      end
    end
  end
  -- Items smelted from a single ore get the ore color (iron ore -> iron plate).
  for _, rname in ipairs(sorted_keys(data.raw.recipe)) do
    local r = data.raw.recipe[rname]
    if has_category(r, "smelting") and r.ingredients and #r.ingredients == 1 and r.results then
      local ing = r.ingredients[1]
      local ing_name = ing.name or ing[1]
      local key = ing_name and ore_items[ing_name] and item_auto[ing_name]
      if key and (ing.type == nil or ing.type == "item") then
        for _, res in pairs(r.results) do
          if (res.type == nil or res.type == "item") and res.name and data.raw.item[res.name] and not item_auto[res.name] then
            item_auto[res.name] = key
          end
        end
      end
    end
  end
else
  for _, c in ipairs(split(settings.startup["cb2-color-list"].value)) do
    if COLORS[c] then colors[#colors + 1] = c end
  end
end
if #colors == 0 then return end

local wanted = nil
do
  local list = split(settings.startup["cb2-tiers"].value)
  if #list > 0 then
    wanted = {}
    for _, n in ipairs(list) do wanted[n] = true end
  end
end
local auto = settings.startup["cb2-auto"].value
local make_reverse = settings.startup["cb2-reverse-recipes"].value and not auto
-- Automatic mode can keep the world look plain and color belts only on the map.
local world_paint = settings.startup["cb2-world-paint"].value or not auto

local function is_recycling(recipe)
  if recipe.category == "recycling" then return true end
  if recipe.categories then
    for _, c in pairs(recipe.categories) do
      if c == "recycling" then return true end
    end
  end
  return false
end

local function item_for(belt)
  local m = belt.minable
  local res = m and (m.result or (m.results and m.results[1] and m.results[1].name))
  local item = res and data.raw.item[res]
  if item and item.place_result == belt.name then return item end
  for _, it in pairs(data.raw.item) do
    if it.place_result == belt.name then return it end
  end
  return nil
end

local function recipes_for(item_name)
  local list = {}
  for _, r in pairs(data.raw.recipe) do
    if r.results and not is_recycling(r) and string.sub(r.name, 1, #PREFIX) ~= PREFIX then
      for _, res in pairs(r.results) do
        if res.name == item_name and (res.type == nil or res.type == "item") then
          list[#list + 1] = r
          break
        end
      end
    end
  end
  return list
end

-- Collect belt tiers.
local tiers = {}
for name, belt in pairs(data.raw["transport-belt"]) do
  if not belt.hidden and string.sub(name, 1, #PREFIX) ~= PREFIX and (not wanted or wanted[name]) then
    local item = item_for(belt)
    if item and not item.hidden and not item.parameter then
      local recipes = recipes_for(item.name)
      if #recipes > 0 then
        tiers[#tiers + 1] = {name = name, belt = belt, item = item, recipes = recipes}
      end
    end
  end
end
if #tiers == 0 then return end
table.sort(tiers, function(a, b)
  local sa, sb = a.belt.speed or 0, b.belt.speed or 0
  if sa ~= sb then return sa < sb end
  return a.name < b.name
end)

local function cname(color, base) return PREFIX .. color .. "-" .. base end

local function base_icons(proto)
  if proto.icons then return table.deepcopy(proto.icons) end
  return {{icon = proto.icon, icon_size = proto.icon_size or 64}}
end

local function colored_icons(proto, tint)
  local icons = base_icons(proto)
  icons[#icons + 1] = {
    icon = MOD .. "/graphics/icons/dot.png",
    icon_size = 64,
    tint = {tint[1], tint[2], tint[3], 1},
    scale = 0.25,
    shift = {-8, -8},
  }
  return icons
end

local function mask_layer(anim, tint)
  local src = anim.layers and anim.layers[1] or anim
  local layer = table.deepcopy(src)
  layer.layers = nil
  layer.tint_as_overlay = nil
  layer.apply_runtime_tint = nil
  layer.draw_as_shadow = nil
  layer.draw_as_glow = nil
  layer.draw_as_light = nil
  layer.blend_mode = nil
  local mask = src.filename and MASKS[src.filename]
  if not mask and src.filename then
    -- Modded belts drawn on the vanilla layout (128 px frames, 20 directions) share the
    -- vanilla belt surface shape, so the vanilla mask with the same frame count fits them.
    local w = src.width or src.size
    local h = src.height or src.size
    if type(w) == "table" then w, h = w[1], w[2] end
    if w == 128 and h == 128 and (src.direction_count or 1) == 20 and (src.scale or 1) == 0.5 then
      mask = MASK_BY_FRAMES[src.frame_count or 1]
    end
  end
  if mask then
    layer.filename = mask
    layer.tint = {tint[1], tint[2], tint[3], 1}
  else
    local a = 0.55
    layer.tint = {tint[1] * a, tint[2] * a, tint[3] * a, a}
  end
  return layer
end

local function recolor_animation_set(set, tint)
  if not (set and set.animation_set) then return end
  local anim = set.animation_set
  local layers
  if anim.layers then
    layers = table.deepcopy(anim.layers)
  else
    layers = {table.deepcopy(anim)}
  end
  layers[#layers + 1] = mask_layer(anim, tint)
  set.animation_set = {layers = layers}
end

local function unlock_info(recipes)
  for _, r in pairs(recipes) do
    if r.enabled ~= false then return true, {} end
  end
  local names = {}
  for _, r in pairs(recipes) do names[r.name] = true end
  local techs = {}
  for _, tech in pairs(data.raw.technology) do
    if tech.effects then
      for _, eff in pairs(tech.effects) do
        if eff.type == "unlock-recipe" and names[eff.recipe] then
          techs[#techs + 1] = tech
          break
        end
      end
    end
  end
  if #techs == 0 then return true, {} end
  return false, techs
end

-- Item group and subgroups.
local group_icon_src = data.raw.item["express-transport-belt"] or tiers[#tiers].item
if not auto then data:extend({
  {
    type = "item-group",
    name = "colorful-belts",
    order = "a[logistics]-z[colorful-belts]",
    icons = colored_icons(group_icon_src, COLORS.red.tint),
  },
}) end

local new_recipes = {}
local recycling = nil
if mods["recycler"] then
  local ok, lib = pcall(require, "__recycler__.recycling")
  if ok then recycling = lib end
end

local auto_variants = {}

for ti, t in ipairs(tiers) do
  if not auto then data:extend({
    {type = "item-subgroup", name = PREFIX .. t.name, group = "colorful-belts", order = string.format("%02d-a", ti)},
  }) end
  if make_reverse then
    data:extend({
      {type = "item-subgroup", name = PREFIX .. t.name .. "-uncolor", group = "colorful-belts", order = string.format("%02d-b", ti)},
    })
  end

  local enabled, techs = unlock_info(t.recipes)
  local base_name = t.belt.localised_name or {"entity-name." .. t.name}
  local item_base_name = t.item.localised_name or base_name

  for ci, color in ipairs(colors) do
    local c = COLORS[color]
    local name = cname(color, t.name)
    local order = string.format("%02d", ci)

    -- Entity
    local e = table.deepcopy(t.belt)
    e.name = name
    e.localised_name = {"cb2.colored", base_name, c.lname or {"cb2-color." .. color}}
    e.localised_description = nil
    e.minable = table.deepcopy(t.belt.minable) or {mining_time = 0.1}
    e.minable.result = name
    e.minable.results = nil
    e.minable.count = nil
    e.icons = colored_icons(t.belt, c.tint)
    e.icon = nil
    e.icon_size = nil
    e.map_color = c.map
    e.friendly_map_color = c.map
    e.next_upgrade = nil
    e.placeable_by = nil
    e.factoriopedia_simulation = nil
    e.order = (t.belt.order or t.name) .. "-cb2-" .. order
    if world_paint then recolor_animation_set(e.belt_animation_set, c.tint) end

    if auto then
      -- Display-only variant: the script swaps belts to it by content.
      -- Mining gives the plain belt back; blueprints and pipette use the plain item.
      e.minable.result = t.item.name
      e.placeable_by = {item = t.item.name, count = 1}
      e.hidden_in_factoriopedia = true
      data:extend({e})
      auto_variants[name] = {base = t.name, color = color}
      goto continue
    end

    -- Item
    local it = table.deepcopy(t.item)
    it.name = name
    it.place_result = name
    it.localised_name = {"cb2.colored", item_base_name, {"cb2-color." .. color}}
    it.localised_description = nil
    it.icons = colored_icons(t.item, c.tint)
    it.icon = nil
    it.icon_size = nil
    it.subgroup = PREFIX .. t.name
    it.order = order
    it.factoriopedia_simulation = nil

    -- Recipes
    local r = {
      type = "recipe",
      name = name,
      enabled = enabled,
      energy_required = 0.5,
      categories = {"crafting"},
      ingredients = {{type = "item", name = t.item.name, amount = 1}},
      results = {{type = "item", name = name, amount = 1}},
      allow_decomposition = false,
      allow_as_intermediate = false,
      order = order,
    }
    data:extend({e, it, r})
    new_recipes[#new_recipes + 1] = r

    local rr = nil
    if make_reverse then
      rr = {
        type = "recipe",
        name = name .. "-uncolor",
        localised_name = {"cb2.uncolor", item_base_name, {"cb2-color." .. color}},
        enabled = enabled,
        energy_required = 0.5,
        categories = {"crafting"},
        ingredients = {{type = "item", name = name, amount = 1}},
        results = {{type = "item", name = t.item.name, amount = 1}},
        main_product = t.item.name,
        icons = colored_icons(t.item, c.tint),
        subgroup = PREFIX .. t.name .. "-uncolor",
        order = order,
        allow_decomposition = false,
        allow_as_intermediate = false,
        hide_from_signal_gui = true,
      }
      rr.icons[#rr.icons].shift = {8, 8}
      data:extend({rr})
    end

    for _, tech in pairs(techs) do
      table.insert(tech.effects, {type = "unlock-recipe", recipe = name})
      if rr then table.insert(tech.effects, {type = "unlock-recipe", recipe = rr.name}) end
    end
    ::continue::
  end
end

-- Upgrade chains: colored tier N -> same color tier N+1.
for _, t in ipairs(tiers) do
  local nxt = t.belt.next_upgrade
  if nxt then
    for _, color in ipairs(colors) do
      local target = data.raw["transport-belt"][cname(color, nxt)]
      if target then
        data.raw["transport-belt"][cname(color, t.name)].next_upgrade = target.name
      end
    end
  end
end

-- Factorissimo: it connects a belt to a factory entrance through a hidden linked belt named
-- "factory-linked-<belt>", made in data-updates for every belt that exists then. Our variants
-- come later, so give each one a copy of its plain belt's twin; without it Factorissimo
-- refuses to connect a colored belt and the entrance stays cut off.
for _, t in ipairs(tiers) do
  local link = data.raw["linked-belt"]["factory-linked-" .. t.name]
  if link then
    for _, color in ipairs(colors) do
      local name = cname(color, t.name)
      local e = data.raw["transport-belt"][name]
      if e and not data.raw["linked-belt"]["factory-linked-" .. name] then
        local twin = table.deepcopy(link)
        twin.name = "factory-linked-" .. name
        twin.localised_name = e.localised_name
        twin.belt_animation_set = table.deepcopy(e.belt_animation_set)
        data:extend({twin})
      end
    end
  end
end

-- Recycler support (Space Age): colored belt recycles back into the plain belt.
if recycling and recycling.generate_recycling_recipe then
  for _, r in ipairs(new_recipes) do
    if not data.raw.recipe[r.name .. "-recycling"] then
      pcall(recycling.generate_recycling_recipe, r)
    end
  end
end

-- Lookup tables for the automatic-mode script.
if auto then
  data:extend({
    {
      type = "mod-data",
      name = "cb2-auto",
      data = {variants = auto_variants, item_colors = item_auto},
    },
  })
end
