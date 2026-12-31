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

local function switch_text(args, kwargs)
  if not checker:call("switch-text", args, kwargs) then
    return pandoc.Inlines({})
  end
  return pandoc.Str("TEXT-ON")
end

local function text_only(args)
  if args[1] then
    return pandoc.Inlines({ pandoc.Str(pandoc.utils.stringify(args[1])) })
  end
end

return {
  ["switch"] = check.shortcode(checker, switch),
  ["switch-text"] = check.shortcode(checker, switch_text, text_only),
}
