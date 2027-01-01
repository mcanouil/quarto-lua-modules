--- MC Alt Text - Warnings for figures and images that have no alt text
--- @module "alt-text"
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil

local M = {}

-- ============================================================================
-- CHECKS
-- ============================================================================

--- Check if an image sets `fig-alt` or `alt`.
--- @param image pandoc.Image
--- @return boolean
local function has_alt_attribute(image)
  for _, key in ipairs({ 'fig-alt', 'alt' }) do
    local value = image.attributes[key]
    if value ~= nil and value ~= '' then
      return true
    end
  end
  return false
end

--- Check if an image has alt text.
--- An image has alt text when it sets `fig-alt` or `alt`, or when its
--- description (the caption of a Pandoc image) is not empty.
--- @param image pandoc.Image The image to check
--- @return boolean True when the image has alt text
--- @usage local ok = M.has_alt(pandoc.Image('A cat', 'cat.png')) -- returns true
function M.has_alt(image)
  return has_alt_attribute(image) or #image.caption > 0
end

--- Build the warning for a figure or an image that has no alt text.
--- @param name string Identifier of the figure, or source of the image
--- @param prefix string Name of the extension, shown in brackets before the message
--- @return string The warning text
--- @usage local text = M.message('fig-plot', 'my-ext') -- '[my-ext] Figure "fig-plot" has no alt text. Add fig-alt.'
function M.message(name, prefix)
  return string.format('[%s] Figure "%s" has no alt text. Add fig-alt.', prefix, name)
end

-- ============================================================================
-- FILTER
-- ============================================================================

--- Create a filter that warns once for each figure or image with no alt text.
--- In Quarto 1, the filter also gives the `fig-alt` of a cross-referenced
--- figure to its images, as Quarto 2 does.
--- A figure is named by its identifier, and an image outside a figure by its
--- identifier or its source. An image inside a figure is checked once, with
--- the figure. Each call returns a filter with its own state.
--- Engine status: undecided (q2).
--- Reason: q2 has no `FloatRefTarget` element, and gives the warning Q-11-7 for a handler of that name. A filter before `quarto` gets a figure div as a plain `Div`.
--- Upstream: not filed
--- Remove when: q2 gives filters a `FloatRefTarget` element.
--- @param prefix string Name of the extension, shown in each warning
--- @return table Pandoc filter with `Figure`, `Image` and `Div`, and `FloatRefTarget` in Quarto 1
--- @usage return { M.filter('my-ext') }
function M.filter(prefix)
  if type(prefix) ~= 'string' or prefix == '' then
    error('alt-text.filter: the prefix must be the name of the extension, for example "my-ext".', 2)
  end

  --- @type table<string, boolean> Names already reported.
  local reported = {}

  local function name_of(identifier, source)
    return identifier ~= '' and identifier or source
  end

  local function check(image, name)
    if M.has_alt(image) or reported[name] then
      return
    end
    reported[name] = true
    quarto.log.warning(M.message(name, prefix))
  end

  --- Images that a float checked before the main walk reaches them, by source.
  --- @type table<string, integer>
  local checked = {}

  local check_figure

  --- Check the images of a figure. A nested figure is checked under its own name.
  function check_figure(figure)
    local content = figure.content
    local float_alt = figure.attributes and figure.attributes['fig-alt']
    if content == nil or (float_alt ~= nil and float_alt ~= '') then
      return nil, false
    end
    local walkable = pandoc.utils.type(content) == 'Blocks' and pandoc.Div(content) or content
    walkable:walk({
      traverse = 'topdown',
      Figure = check_figure,
      Image = function(image)
        check(image, name_of(figure.identifier, image.src))
      end,
    })
    -- The figure checked its images, so the main walk skips them.
    return nil, false
  end
  local function check_image(image)
    local count = checked[image.src] or 0
    if count > 0 then
      checked[image.src] = count - 1
      return nil
    end
    check(image, name_of(image.identifier, image.src))
    return nil
  end

  local filter = {
    traverse = 'topdown',
    Figure = check_figure,
    Image = check_image,
  }

  --- Skip the images of a figure div that has a `fig-alt`.
  --- Quarto 2 writes that text to each image of the div, except to the images
  --- of a nested figure or table div, so a nested div is checked on its own.
  local function check_div(div)
    local alt = div.attributes['fig-alt']
    if not div.identifier:match('^fig%-') or alt == nil or alt == '' then
      return nil
    end
    pandoc.Div(div.content):walk({
      traverse = 'topdown',
      Div = function(nested)
        if nested.identifier:match('^fig%-') or nested.identifier:match('^tbl%-') then
          pandoc.Div({ nested }):walk(filter)
          return nil, false
        end
      end,
    })
    return nil, false
  end

  --- Give an image the alt text of its figure, unless it has an `alt` or a
  --- `fig-alt`. Quarto 1 drops the description of an image in a figure, so the
  --- description becomes the `alt`, except when the page shows it as a caption.
  --- @param image pandoc.Image
  --- @param text string The `fig-alt` of the figure, or '' when it has none
  --- @param has_caption boolean True when the page shows the description
  --- @return pandoc.Image
  local function complete_image(image, text, has_caption)
    if has_alt_attribute(image) then
      return image
    end
    local description = has_caption and '' or pandoc.utils.stringify(image.caption)
    local alt = description ~= '' and description or text
    if alt ~= '' then
      image.attributes.alt = alt
    end
    return image
  end

  --- Check the images of a cross-referenced figure or table in Quarto 1, or
  --- give them its `fig-alt`. In HTML, Quarto 1 writes that text only on the
  --- `<div>` around the image, where a screen reader does not read it.
  --- Engine status: workaround (Quarto 1).
  --- Reason: Quarto 1 does not write the `fig-alt` of a figure div on its images in HTML.
  --- Upstream: not filed
  --- Remove when: Quarto 1 writes the `fig-alt` of a figure div on its images in HTML.
  local function complete_float(float)
    if float.content == nil then
      return nil, false
    end
    local text = float.attributes and float.attributes['fig-alt'] or ''
    local has_nested = false
    local sources = {}
    local handlers = {
      traverse = 'topdown',
      -- Quarto 1 does not export its own walk, and a plain walk sees a nested
      -- float as a `Div` with this internal attribute.
      Div = function(div)
        if div.attributes['__quarto_custom_type'] == 'FloatRefTarget' then
          has_nested = true
          return nil, false
        end
      end,
    }
    local function visit(has_caption)
      return function(image)
        if text == '' then
          check(image, name_of(float.identifier, image.src))
          -- The main walk reads a `Figure` as a whole, and not its images.
          if not has_caption then
            sources[#sources + 1] = image.src
          end
        end
        return complete_image(image, text, has_caption)
      end
    end
    handlers.Image = visit(false)
    handlers.Figure = function(figure)
      return figure:walk({ Image = visit(true) }), false
    end

    local blocks = pandoc.Div(float.content):walk(handlers).content
    float.content = pandoc.utils.type(float.content) == 'Blocks' and blocks or blocks[1]
    -- Outside HTML, Quarto 1 gives the text of a figure to its subfigures too.
    if has_nested and (text == '' or quarto.doc.is_format('html')) then
      -- The main walk goes on into the float, to reach the nested floats.
      for _, source in ipairs(sources) do
        checked[source] = (checked[source] or 0) + 1
      end
      return float
    end
    return float, false
  end

  --- Give the images of a figure its alt text when the filter runs after
  --- `quarto` in Quarto 1, which has then replaced the float with a `Div`.
  local function complete_rendered_float(div)
    local text = div.attributes.alt or div.attributes['fig-alt'] or ''
    if not div.classes:includes('quarto-float') or text == '' then
      return nil
    end
    return div:walk({
      traverse = 'topdown',
      Div = function(nested)
        if nested.classes:includes('quarto-float') or nested.classes:includes('quarto-layout-panel') then
          return nil, false
        end
      end,
      Image = function(image)
        return complete_image(image, text, false)
      end,
    })
  end

  if quarto and quarto.FloatRefTarget then
    filter.FloatRefTarget = complete_float
    filter.Div = complete_rendered_float
  else
    filter.Div = check_div
  end
  return filter
end

-- ============================================================================
-- MODULE EXPORT
-- ============================================================================

return M
