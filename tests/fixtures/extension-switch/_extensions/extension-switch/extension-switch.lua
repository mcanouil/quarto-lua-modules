--- @module extension-switch
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
---
--- Test fixture for `guard`: a filter that stops when `enabled` is `false`.

local schema = require(quarto.utils.resolve_path("_vendor/quarto-wizard/schema.lua"):gsub("%.lua$", ""))
local check = require(quarto.utils.resolve_path("_vendor/quarto-lua-modules/schema-check.lua"):gsub("%.lua$", ""))

local checker = check.new(schema, "extension-switch")

local function str(el)
  if el.text == "x" then
    return pandoc.Str("SWITCH-ON")
  end
end

return check.guard(checker, { { Str = str } })
