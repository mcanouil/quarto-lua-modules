--- @module warn-or-fail
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
---
--- Test fixture for `logging.fail` and for the findings of `schema-check`: a filter.

local schema = require(quarto.utils.resolve_path('_vendor/quarto-wizard/schema.lua'):gsub('%.lua$', ''))
local check = require(quarto.utils.resolve_path('_vendor/quarto-lua-modules/schema-check.lua'):gsub('%.lua$', ''))
local log = require(quarto.utils.resolve_path('_vendor/quarto-lua-modules/logging.lua'):gsub('%.lua$', ''))

local checker = check.new(schema, 'warn-or-fail')

local function meta(document)
  checker:options(document)
end

local function str(el)
  if el.text == 'FILTER-FAIL' then
    log.fail('warn-or-fail', 'The filter cannot go on.')
  end
  if el.text == 'FILTER' then
    return pandoc.Str('FILTER-RAN')
  end
end

return { { Meta = meta }, { Str = str } }
