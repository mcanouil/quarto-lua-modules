--- @module warn-or-fail-shortcode
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
---
--- Test fixture for `logging.fail` and for the findings of `schema-check`: two shortcodes.

local schema = require(quarto.utils.resolve_path('_vendor/quarto-wizard/schema.lua'):gsub('%.lua$', ''))
local check = require(quarto.utils.resolve_path('_vendor/quarto-lua-modules/schema-check.lua'):gsub('%.lua$', ''))
local log = require(quarto.utils.resolve_path('_vendor/quarto-lua-modules/logging.lua'):gsub('%.lua$', ''))

local checker = check.new(schema, 'warn-or-fail')

local function options(_, _, meta)
  checker:options(meta)
  return pandoc.Str('SHORTCODE-RAN')
end

local function fail()
  log.fail('warn-or-fail', 'The shortcode cannot go on.')
end

return {
  ['wf-options'] = options,
  ['wf-fail'] = fail,
}
