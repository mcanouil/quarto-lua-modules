--- @module element-check
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
---
--- Test fixture for `Checker:element`: writes what each Div's attributes
--- resolve to into the document.

local schema = require(quarto.utils.resolve_path('_vendor/quarto-wizard/schema.lua'):gsub('%.lua$', ''))
local check = require(quarto.utils.resolve_path('_vendor/quarto-lua-modules/schema-check.lua'):gsub('%.lua$', ''))

local checker = check.new(schema, 'element-check')

function Div(el)
  local resolved = checker:element(el) or {}
  local values = {}
  for _, key in ipairs({ 'tab-active', 'kind', 'shared' }) do
    local value = resolved[key]
    values[#values + 1] = key .. '=' .. type(value) .. ':' .. tostring(value)
  end
  el.content:insert(pandoc.Para(pandoc.Str('ELEMENT[' .. table.concat(values, '|') .. ']')))
  return el
end
