--- @module extension-switch-shortcode
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
---
--- Test fixture for `shortcode`: a shortcode that stops when `enabled` is `false`.

local schema = require(quarto.utils.resolve_path("_vendor/quarto-wizard/schema.lua"):gsub("%.lua$", ""))
local check = require(quarto.utils.resolve_path("_vendor/quarto-lua-modules/schema-check.lua"):gsub("%.lua$", ""))

local checker = check.new(schema, "extension-switch")

local function switch()
  return pandoc.Str("SC-ON")
end

return { ["switch"] = check.shortcode(checker, switch) }
