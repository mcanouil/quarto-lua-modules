--- Tests for the shared Quarto Lua modules.
---
--- Run with the Pandoc that Quarto ships, from the repository root:
---
---     quarto pandoc lua tests/run.lua
---
--- The modules run inside Quarto's Lua, so they are tested there rather than
--- in a standalone interpreter. Several of them call `pandoc.*`, which only
--- exists in that environment.
---
--- Every module is loaded, and every public function is called at least once
--- with a known input. These are the checks that were missing while the
--- modules lived beside the extensions that copy them.

local here = assert(arg[0]:match('(.*)tests/run%.lua$'),
  'run from the repository root: quarto pandoc lua tests/run.lua')

--- The modules keep each sibling under the key that `require` uses for its
--- path without `.lua` (see `load_sibling` in `pandoc-helpers.lua`). A bare
--- `?.lua` lets the tests `require` that same key, as a consumer does, so the
--- tests and the siblings hold the same instances.
package.path = table.concat({ '?.lua', package.path }, ';')

--- Loaded the way a consumer loads it. The path is what `load_sibling` builds,
--- so a module and the siblings that depend on it share one instance, and the
--- assertions run against the table those siblings actually hold.
local function load_module(name)
  return require(here .. 'modules/' .. name)
end

local passed, failed = 0, 0

local function check(ok, description, detail)
  if ok then
    passed = passed + 1
    io.stdout:write('ok   ', description, '\n')
  else
    failed = failed + 1
    io.stdout:write('FAIL ', description, '\n')
    if detail then
      io.stdout:write('     ', tostring(detail), '\n')
    end
  end
end

--- Print the summary line and end the run. A reader, and an agent, tells a
--- load failure from a broad assertion failure by how far the run got, so
--- every planned way out of the suite goes through here.
local exit = os.exit

local function finish()
  io.stdout:write(string.format('\n%d checks, %d failed\n', passed + failed, failed))
  io.stdout:flush()
  exit(failed == 0 and 0 or 1, true)
end

local function equal(actual, expected, description)
  check(actual == expected, description,
    string.format('expected %s, got %s', tostring(expected), tostring(actual)))
end

--- Call a function and compare its result, reporting a raised error as a
--- failed check rather than letting it end the run.
local function returns(description, expected, fn, ...)
  local ok, actual = pcall(fn, ...)
  if not ok then
    check(false, description, 'raised: ' .. tostring(actual))
    return
  end
  check(actual == expected, description,
    string.format('expected %s, got %s', tostring(expected), tostring(actual)))
end

local function write(path, text)
  local handle = assert(io.open(path, 'w'))
  handle:write(text)
  handle:close()
end

--- Read a file, or an empty string when it cannot be opened.
local function read(path)
  local handle = io.open(path, 'r')
  if not handle then
    return ''
  end
  local text = handle:read('a')
  handle:close()
  return text
end

--- Quote a path for the shell.
local function quote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

--- Copy the modules into the `_vendor` folder of an extension.
local function vendor_modules(extension)
  local vendor = extension .. '/_vendor/quarto-lua-modules'
  pandoc.system.make_directory(vendor, true)
  assert(os.execute('cp ' .. quote(here .. 'modules') .. '/*.lua ' .. quote(vendor)),
    'cannot copy the modules into ' .. vendor)
end

--- Run `fn`, and return the status of every `os.exit` call it makes.
local function exit_codes(fn)
  local codes = {}
  local counting_exit = os.exit
  os.exit = function(code) codes[#codes + 1] = code end
  local ok, err = pcall(fn)
  os.exit = counting_exit
  assert(ok, err)
  return codes
end

--- Tell whether the q2 on the PATH is a release or later, from `q2 --version`.
--- A nightly comes before the release that it names: `2.0.56-nightly.20261229`
--- comes before `2.0.56`, and not before `2.0.56-nightly`.
local function q2_since(release)
  local function sortable(text)
    local number, suffix = text:match('(%d+%.%d+%.%d+)(%S*)')
    return pandoc.types.Version(number .. (suffix == '' and '.1' or '.0'))
  end
  local handle = assert(io.popen('q2 --version'))
  local version = handle:read('a')
  handle:close()
  return sortable(version) >= sortable(release)
end

--- Every function a module exports, so a new one cannot be added untested
--- without this list disagreeing with the module.
local EXPECTED = {
  ['alt-text'] = { 'has_alt', 'message', 'filter' },
  colour = { 'is_named_colour', 'expand_hex_colour', 'RGB_to_HTML', 'RGBPercent_to_HTML',
    'hue_to_rgb', 'HSL_to_HTML', 'HWB_to_HTML', 'named_to_HTML', 'to_html', 'get_colour',
    'is_custom_colour', 'luminance', 'contrast_ratio' },
  ['content-extraction'] = { 'extract_section', 'remove_sections', 'extract_div', 'find_block', 'protect_headers',
    'parse_sections', 'extract_code_metadata' },
  git = { 'parse_remote_url', 'get_repository' },
  embedded = { 'load' },
  engine = { 'project_repo_url', 'project_site_url', 'project_kind', 'project_metadata', 'document_dir',
    'slide_level', 'is_output', 'string_to_blocks', 'decorated_code_block', 'bundle_resources',
    'add_format_resource', 'add_html_dependency', 'brand', 'document_has_brand', 'pdf_engine',
    'use_latex_package', 'version_list', 'writes_source_code_classes', 'is_quarto_1', 'is_quarto_2' },
  html = { 'raw_header', 'get_extension_version', 'ensure_html_dependency', 'reset_dependencies' },
  logging = { 'fail', 'log_warning', 'log_output', 'log_debug' },
  lookup = { 'is_valid_value', 'in_array', 'keyword_to_value', 'size_to_css' },
  metadata = { 'get_extension_config', 'get_metadata_value', 'check_deprecated_config',
    'get_option_with_fallbacks', 'get_options', 'get_project_metadata', 'get_project_repo_url' },
  ['pandoc-helpers'] = { 'create_link', 'attr', 'has_class', 'add_class', 'get_quarto_format',
    'is_object_empty', 'is_type_simple', 'is_function_userdata', 'get_value',
    'attributes_to_table' },
  paths = { 'resolve_project_path', 'has_extension', 'is_markdown' },
  ['schema-check'] = { 'new', 'guard', 'shortcode' },
  string = { 'stringify', 'is_empty', 'escape_pattern', 'split', 'trim', 'to_string', 'strip_surrounding',
    'strip_edges', 'find_bracketed_content', 'escape_latex', 'escape_typst',
    'escape_typst_string', 'escape_js_string', 'json_for_script', 'escape_lua_pattern', 'escape_html',
    'escape_attribute', 'escape_text', 'ascii_id' },
}

io.stdout:write('# loading\n')

--- Read from disk rather than from `EXPECTED`, so a module added without an
--- entry is a failure here rather than something nothing ever loads.
local names = {}
for _, entry in ipairs(pandoc.system.list_directory(here .. 'modules')) do
  local name = entry:match('^(.+)%.lua$')
  if name then
    names[#names + 1] = name
  end
end
table.sort(names)

local modules = {}

for _, name in ipairs(names) do
  local ok, loaded = pcall(load_module, name)
  check(ok and type(loaded) == 'table', string.format('`%s` loads and returns a table', name),
    not ok and tostring(loaded) or ('it returned a ' .. type(loaded)))
  if ok then
    modules[name] = loaded
  end
end

-- Stop here, on purpose. The sections that follow index the modules that
-- loaded, so one that failed its load check would end the run mid-section
-- with no summary, and the renders after it would only add noise.
if failed > 0 then
  io.stdout:write('\n# stopped: a module failed its load check, so the sections that use it cannot run\n')
  finish()
end

io.stdout:write('# loading from a path with a dot\n')

--- Outside a Quarto filter, `require` reads every dot of a module name as a
--- directory separator, so a module loaded from a path such as
--- `.worktrees/...` cannot reach its siblings through `require`. This runner
--- has no Quarto searcher for absolute paths, so it shows the case. Each module that loads a sibling is loaded with
--- `dofile` from such a path, as an extension that cannot `require` it does.
do
  pandoc.system.with_temporary_directory('lua-modules', function(tmp)
    local vendor = tmp .. '/.hidden/v1.2/_vendor/quarto-lua-modules'
    pandoc.system.make_directory(vendor, true)
    assert(os.execute('cp ' .. quote(here .. 'modules') .. '/*.lua ' .. quote(vendor)),
      'cannot copy the modules into ' .. vendor)
    for _, name in ipairs(names) do
      local ok, loaded = pcall(dofile, vendor .. '/' .. name .. '.lua')
      check(ok and type(loaded) == 'table', name .. ' loads its siblings from a path with a dot', loaded)
    end
    local str = package.loaded[vendor .. '/string']
    local html = dofile(vendor .. '/html.lua')
    -- No searcher of this runner resolves the dotted path, so `require` only
    -- answers through the key that `load_sibling` keeps.
    local ok_require, required = pcall(require, vendor .. '/string')
    check(type(str) == 'table' and ok_require and required == str,
      'a consumer that requires a sibling from a path with a dot gets the same instance', tostring(required))
    local ok, header = pcall(html.raw_header, 2, 'T', 'a&b')
    check(ok and header:find('a&amp;b', 1, true) ~= nil, 'a sibling loaded from a path with a dot is the module, not the standard library', header)
  end)
end

io.stdout:write('# loading from an extension\n')

--- The modules as an extension vendors them, in a directory whose path has a
--- space. A shortcode loads every module that has siblings and prints what
--- each one returned. Each engine on the PATH renders the project.
do
  -- Read from disk, so a module that starts to load a sibling is probed too.
  local with_siblings = {}
  for _, name in ipairs(names) do
    local handle = assert(io.open(here .. 'modules/' .. name .. '.lua', 'r'))
    if handle:read('a'):find('load_sibling(', 1, true) then
      with_siblings[#with_siblings + 1] = name
    end
    handle:close()
  end
  check(#with_siblings == 8, 'eight modules load a sibling', table.concat(with_siblings, ', '))
  pandoc.system.with_temporary_directory('lua-modules', function(tmp)
    local project = tmp .. '/with space'
    local vendor = project .. '/_extensions/probe/_vendor/quarto-lua-modules'
    pandoc.system.make_directory(vendor, true)
    assert(os.execute('cp ' .. quote(here .. 'modules') .. '/*.lua ' .. quote(vendor)),
      'cannot copy the modules into ' .. vendor)
    local lines, expected = { 'local loaded = {}' }, {}
    for _, name in ipairs(with_siblings) do
      lines[#lines + 1] = string.format(
        "loaded[#loaded + 1] = '%s=' .. type(require(quarto.utils.resolve_path('_vendor/quarto-lua-modules/%s.lua'):gsub('%%.lua$', '')))",
        name, name)
      expected[#expected + 1] = name .. '=table'
    end
    -- A sibling bound to the wrong table still loads, so one call goes through
    -- `string.lua`, which the standard library of the same name cannot answer.
    lines[#lines + 1] = "local html = require(quarto.utils.resolve_path('_vendor/quarto-lua-modules/html.lua'):gsub('%.lua$', ''))"
    lines[#lines + 1] = "local ok, header = pcall(html.raw_header, 2, 'T', 'a&b')"
    lines[#lines + 1] = "loaded[#loaded + 1] = 'escaped=' .. tostring(ok and header:find('a&amp;b', 1, true) ~= nil)"
    expected[#expected + 1] = 'escaped=true'
    -- The JSON encoder differs between the engines, and only a render has it.
    lines[#lines + 1] = "local str = require(quarto.utils.resolve_path('_vendor/quarto-lua-modules/string.lua'):gsub('%.lua$', ''))"
    lines[#lines + 1] = "local ok_json, json = pcall(str.json_for_script, { b = '</script><!--&\\u{2028}', a = { 1, 2.5 }, c = 'x\\\\<' })"
    lines[#lines + 1] = "loaded[#loaded + 1] = 'json=' .. tostring(ok_json and json == '{\"a\":[1,2.5],\"b\":\"\\\\u003c/script\\\\u003e\\\\u003c!--\\\\u0026\\\\u2028\",\"c\":\"x\\\\\\\\\\\\u003c\"}')"
    expected[#expected + 1] = 'json=true'
    expected = table.concat(expected, ',')
    lines[#lines + 1] = "return { probe = function()"
    lines[#lines + 1] = "  html.ensure_html_dependency({ name = 'probe', scripts = { 'probe.js' } })"
    lines[#lines + 1] = "  return pandoc.Str(table.concat(loaded, ','))"
    lines[#lines + 1] = "end }"
    write(project .. '/_extensions/probe/probe.lua', table.concat(lines, '\n') .. '\n')
    write(project .. '/_extensions/probe/_extension.yml',
      'title: Probe\nversion: 3.2.1\ncontributes:\n  shortcodes:\n    - probe.lua\n')
    write(project .. '/_extensions/probe/probe.js', '')
    write(project .. '/_quarto.yml', 'project:\n  type: default\n')
    write(project .. '/doc.qmd', '---\ntitle: Probe\nformat: html\n---\n\n{{< probe >}}\n')

    --- The rendered page, and the engine's output for the failure detail.
    local function render(command)
      os.remove(project .. '/doc.html')
      os.execute('cd ' .. quote(project) .. ' && ' .. command .. ' render doc.qmd > render.log 2>&1')
      return read(project .. '/doc.html'), read(project .. '/render.log')
    end

    for _, engine in ipairs({ 'quarto', 'q2' }) do
      local description = engine .. ' loads every module and its siblings from a vendored path with a space'
      if os.execute(engine .. ' --version > /dev/null 2>&1') then
        local page, output = render(engine)
        check(page:find(expected, 1, true) ~= nil, description, output:sub(-600))
        -- quarto-cli names the folder `probe-3.2.1/`, and q2 nests the
        -- version as `probe/3.2.1/`.
        local dependency = engine == 'q2' and 'probe/3.2.1/probe.js' or 'probe-3.2.1/probe.js'
        check(page:find(dependency, 1, true) ~= nil,
          engine .. ' names the dependency folder with the manifest version', output:sub(-600))
      else
        io.stdout:write('skip ', description, ': ', engine, ' is not on the PATH\n')
      end
    end
  end)
end

io.stdout:write('# exports\n')

--- Checked both ways. `EXPECTED` is hand-maintained on purpose, because these
--- modules are vendored and their public surface is a contract: a rename is a
--- downstream break and has to be a deliberate edit here. Deriving the list
--- from the module would compare it to itself and assert nothing.
for _, name in ipairs(names) do
  local loaded = modules[name]
  local expected = EXPECTED[name]
  if not expected then
    check(false, string.format('`%s` is listed in EXPECTED', name),
      'the module is on disk but its exports are not declared')
  elseif loaded then
    local missing, undeclared = {}, {}
    for _, fn in ipairs(expected) do
      if type(loaded[fn]) ~= 'function' then
        missing[#missing + 1] = fn
      end
    end
    local declared = {}
    for _, fn in ipairs(expected) do
      declared[fn] = true
    end
    for key, value in pairs(loaded) do
      if type(value) == 'function' and not declared[key] then
        undeclared[#undeclared + 1] = key
      end
    end
    table.sort(undeclared)
    local detail = {}
    if #missing > 0 then
      detail[#detail + 1] = 'missing: ' .. table.concat(missing, ', ')
    end
    if #undeclared > 0 then
      detail[#detail + 1] = 'undeclared: ' .. table.concat(undeclared, ', ')
    end
    check(#detail == 0, string.format('`%s` exports exactly what it declares', name),
      #detail > 0 and table.concat(detail, '; ') or nil)
  end
end

io.stdout:write('# string\n')

do
  local str = modules['string']
  equal(str.is_empty(''), true, 'an empty string is empty')
  equal(str.is_empty(nil), true, 'nil is empty')
  equal(str.is_empty('x'), false, 'a non-empty string is not empty')
  equal(str.trim('  padded  '), 'padded', 'trim removes surrounding whitespace')
  -- Returns three values: the prefix stripped, the inner text, and the suffix.
  local prefix, inner, suffix = str.strip_surrounding('"quoted"')
  equal(inner, 'quoted', 'a surrounding quote pair is stripped')
  equal(prefix, '"', 'the stripped prefix is returned')
  equal(suffix, '"', 'the stripped suffix is returned')
  equal(table.concat(str.split('a,b,c', ','), '|'), 'a|b|c', 'split divides on a separator')
  equal(str.escape_html('<a href="x">'), '&lt;a href=&quot;x&quot;&gt;',
    'escape_html escapes angle brackets and quotes')
  equal(str.escape_lua_pattern('a.b'), 'a%.b', 'escape_lua_pattern escapes a magic character')
  check(str.ascii_id('Héllo World'):match('^[%w%-_]+$') ~= nil,
    'ascii_id yields an identifier with no accents or spaces')
end

io.stdout:write('# string: text escapers\n')

--- Each row of a table is an input and the expected result.
do
  local str = modules['string']

  local typst = {
    { 'plain text, 3 é', 'plain text, 3 é' },
    { '#set', '\\#set' },
    -- A backslash before a `#` must not cancel its escape.
    { '\\#set', '\\\\\\#set' },
    { '\\', '\\\\' },
    { '\\u{41}', '\\\\u{41}' },
    { '*a* _b_', '\\*a\\* \\_b\\_' },
    { '`a`', '\\`a\\`' },
    { '$x$', '\\$x\\$' },
    { '[a]', '\\[a\\]' },
    { '<label> @ref', '\\<label> \\@ref' },
    { 'a~b', 'a\\~b' },
    { '"a" \'b\'', '\\"a\\" \\\'b\\\'' },
    { '--flag -5', '\\-\\-flag \\-5' },
    { '...', '\\.\\.\\.' },
    { '= a', '\\= a' },
    { '+ a', '\\+ a' },
    { '1. a', '1\\. a' },
    { '/ a: b', '\\/ a\\: b' },
    { '// a', '\\/\\/ a' },
    { '/* a */', '\\/\\* a \\*\\/' },
    { 'https://a.b', 'https\\:\\/\\/a\\.b' },
    -- After `#text(...)[...]`, Typst reads these as part of the code.
    { '(a);', '\\(a)\\;' },
    { 'a  b\nc', 'a  b\nc' },
  }
  for _, row in ipairs(typst) do
    returns('escape_typst: ' .. row[1]:gsub('\n', '\\n'), row[2], str.escape_typst, row[1])
  end

  local latex = {
    { 'plain text, 3 é', 'plain text, 3 é' },
    -- The braces of a replacement must not be escaped again.
    { 'C:\\tmp', 'C:\\textbackslash{}tmp' },
    { '\\{a}', '\\textbackslash{}\\{a\\}' },
    { '~^', '\\textasciitilde{}\\textasciicircum{}' },
    { '50% & #1 $x_y', '50\\% \\& \\#1 \\$x\\_y' },
    { '<a|b>', '\\textless{}a\\textbar{}b\\textgreater{}' },
    { '`a\'', '\\textasciigrave{}a\\textquotesingle{}' },
    { '"a"', '"a"' },
    { '[a]', '{[}a{]}' },
    { 'well-known, a', 'well-known, a' },
    { '--a ---b', '-\\/-a -\\/-\\/-b' },
    { 'x,,1', 'x,\\/,1' },
    { '<<a>>', '\\textless{}\\/\\textless{}a\\textgreater{}\\/\\textgreater{}' },
    { '<>', '\\textless{}\\textgreater{}' },
  }
  for _, row in ipairs(latex) do
    returns('escape_latex: ' .. row[1], row[2], str.escape_latex, row[1])
  end

  local js = {
    { 'a "b" \'c\'', 'a \\"b\\" \\\'c\\\'' },
    { 'a\\b\n\r\t\f', 'a\\\\b\\n\\r\\t\\f' },
    { '</script>', '\\u003c/script\\u003e' },
    { '<!--<script>', '\\u003c!--\\u003cscript\\u003e' },
    { 'a?b=1&c=2', 'a?b=1\\u0026c=2' },
    { '\u{2028}\u{2029}\u{2026}', '\\u2028\\u2029\u{2026}' },
    { '\\<', '\\\\\\u003c' },
    { 5, '5' },
    { nil, '' },
  }
  for index, row in ipairs(js) do
    returns('escape_js_string: row ' .. index, row[2], str.escape_js_string, row[1])
  end

  returns('escape_text escapes for typst', '\\#a', str.escape_text, '#a', 'typst')
  returns('escape_text escapes for latex', '\\#a', str.escape_text, '#a', 'latex')
  returns('escape_text escapes for lua', 'a%.b', str.escape_text, 'a.b', 'lua')

  -- This runner has no `quarto`, so the function takes `pandoc.json` here. The
  -- renders above call it with the encoder of each engine.
  local json = {
    { 'plain', '"plain"' },
    { { b = 1, a = 'x', c = true }, '{"a":"x","b":1,"c":true}' },
    { { 1, 2.5, false }, '[1,2.5,false]' },
    { { ['<k>'] = '</script><!--' }, '{"\\u003ck\\u003e":"\\u003c/script\\u003e\\u003c!--"}' },
    { 'a & b', '"a \\u0026 b"' },
    { '\u{2028}\u{2029}\u{2026}', '"\\u2028\\u2029\u{2026}"' },
    -- A backslash before a replaced character stays a backslash.
    { 'a\\<b', '"a\\\\\\u003cb"' },
    { 'a\\u003cb', '"a\\\\u003cb"' },
    { 'a"b', '"a\\"b"' },
    { nil, 'null' },
  }
  for index, row in ipairs(json) do
    returns('json_for_script: row ' .. index, row[2], str.json_for_script, row[1])
    local ok, encoded = pcall(str.json_for_script, row[1])
    check(ok and not encoded:find('[<>&]') and not encoded:find('\u{2028}', 1, true),
      'json_for_script: row ' .. index .. ' holds no character that HTML reads', encoded)
    if type(row[1]) == 'string' then
      equal(ok and pandoc.json.decode(encoded, false), row[1],
        'json_for_script: row ' .. index .. ' decodes to the same text')
    end
  end

  -- In a filter, the encoder of Quarto decides, so the data of an extension
  -- stays the same when it takes the function.
  local previous = _G.quarto
  _G.quarto = { json = { encode = function() return '["<"]' end } }
  returns('json_for_script takes the encoder of Quarto in a filter', '["\\u003c"]', str.json_for_script, {})
  _G.quarto = { json = { encode = function() return nil end } }
  local ok, err = pcall(str.json_for_script, print)
  check(not ok and tostring(err):find('json_for_script', 1, true) ~= nil and tostring(err):find('function', 1, true) ~= nil,
    'json_for_script names the type that the encoder refuses', err)
  _G.quarto = previous
end

--- Typst itself reads the escaped text, at the start of a line and after a
--- code expression, and must give the input back.
do
  local str = modules['string']
  local lines = {
    '#let plain(it) = {',
    '  if it.has("text") { it.text }',
    '  else if it.has("children") { it.children.map(plain).join() }',
    '  else if it == [ ] { " " }',
    '  else { repr(it.func()) }',
    '}',
  }
  for _, text in ipairs({
    '\\#set', '\\u{41}', '*a* _b_ `c` $d$', '[a] <b> @c', 'a~b "c" \'d\'', '--a ---b -5 a-?b ...',
    '= a', '- a', '+ a', '1. a', '/ a: b', '// a', '/* a */', 'https://a.b/c', '(a)', '[a]', '.a', ';a',
  }) do
    for before, shown in pairs({ [''] = '', ['#"x"'] = 'x' }) do
      lines[#lines + 1] = string.format('#assert.eq(plain(eval("%s", mode: "markup")), "%s")',
        str.escape_typst_string(before .. str.escape_typst(text)),
        str.escape_typst_string(shown .. text))
    end
  end
  pandoc.system.with_temporary_directory('typst', function(tmp)
    write(tmp .. '/text.typ', table.concat(lines, '\n') .. '\n')
    local ok = os.execute('cd ' .. quote(tmp) .. ' && quarto typst compile text.typ > typst.log 2>&1')
    check(ok, 'Typst gives the text of escape_typst back as it was', read(tmp .. '/typst.log'))
  end)
end

io.stdout:write('# lookup\n')

do
  local lookup = modules['lookup']
  equal(lookup.in_array('b', { 'a', 'b' }), true, 'in_array finds a present value')
  equal(lookup.in_array('z', { 'a', 'b' }), false, 'in_array rejects an absent value')
  equal(lookup.keyword_to_value('small', { small = '1rem' }, '2rem'), '1rem',
    'keyword_to_value maps a known keyword')
  equal(lookup.keyword_to_value('other', { small = '1rem' }, '2rem'), '2rem',
    'keyword_to_value falls back to the default')
end

io.stdout:write('# paths\n')

do
  local paths = modules['paths']
  equal(paths.is_markdown('notes.qmd'), true, 'a .qmd path is markdown')
  equal(paths.is_markdown('image.png'), false, 'a .png path is not markdown')
  equal(paths.has_extension('a/b/c.PNG', { '.png' }, false), true,
    'has_extension ignores case when asked to')
  equal(paths.has_extension('a/b/c.PNG', { '.png' }, true), false,
    'has_extension respects case when asked to')
  equal(paths.has_extension('notes.md', { 'md' }), true,
    'an extension given without its dot still matches')
  equal(paths.has_extension(nil, { '.md' }), false, 'a nil path has no extension')
end

io.stdout:write('# colour\n')

do
  local colour = modules['colour']
  returns('a three digit hex colour expands to six', '#aabbcc', colour.expand_hex_colour, '#abc')
  returns('an rgb() string converts to hex', '#336699', colour.RGB_to_HTML, 'rgb(51, 102, 153)')
  returns('a CSS colour name is recognised', true, colour.is_named_colour, 'red')
  returns('an invented name is not a colour', false, colour.is_named_colour, 'notacolour')
  returns('to_html passes a hex colour through', '#336699', colour.to_html, '#336699', 'hex')
  returns('white has luminance 1', 1, colour.luminance, '#ffffff')
  returns('black has luminance 0', 0, colour.luminance, '#000')
  returns('black on white has ratio 21', 21, colour.contrast_ratio, '#000000', '#ffffff')
  returns('the ratio is the same in either order', 21, colour.contrast_ratio, '#ffffff', '#000000')
  equal(string.format('%.2f', colour.contrast_ratio('#767676', '#ffffff')), '4.54',
    'grey 767676 on white is 4.54, just over AA')
  equal(string.format('%.6f', colour.luminance('#0a0a0a')), string.format('%.6f', 10 / 255 / 12.92),
    'channel 10 sits under the 0.04045 threshold')
  local ok, err = pcall(colour.luminance, 'red')
  equal(ok, false, 'luminance raises on a colour name')
  equal(tostring(err):find('not a hex colour', 1, true) ~= nil, true, 'the error says the colour is not hex')
end

io.stdout:write('# alt-text\n')

do
  local alt = modules['alt-text']
  returns('an image with fig-alt has alt text', true, alt.has_alt,
    pandoc.Image({}, 'a.png', '', pandoc.Attr('', {}, { ['fig-alt'] = 'A plot' })))
  returns('an image with a description has alt text', true, alt.has_alt, pandoc.Image('A cat', 'cat.png'))
  returns('an image with an empty alt has no alt text', false, alt.has_alt,
    pandoc.Image({}, 'a.png', '', pandoc.Attr('', {}, { alt = '' })))
  returns('the message names the extension and the figure',
    '[my-ext] Figure "fig-plot" has no alt text. Add fig-alt.', alt.message, 'fig-plot', 'my-ext')
  local filter = alt.filter('my-ext')
  equal(type(filter.Figure) == 'function' and type(filter.Image) == 'function', true,
    'filter returns Figure and Image handlers')
  equal(filter.traverse, 'topdown', 'the filter walks top down, so a figure is seen before its image')
  local ok = pcall(alt.filter, '')
  equal(ok, false, 'filter raises without a prefix')

  local recorded = {}
  local previous = _G.quarto
  _G.quarto = { log = { warning = function(m) recorded[#recorded + 1] = m end } }
  local function figure(id, attrs, ...)
    return pandoc.Figure(pandoc.Plain({ ... }), { pandoc.Str('cap') }, pandoc.Attr(id, {}, attrs or {}))
  end
  local function run(...)
    recorded = {}
    pandoc.Pandoc({ ... }):walk(alt.filter('my-ext'))
    return recorded
  end

  local result = run(figure('fig-a', nil, pandoc.Image({}, 'a.png')))
  equal(#result, 1, 'a figure with no alt text warns once')
  equal(result[1], '[my-ext] Figure "fig-a" has no alt text. Add fig-alt.', 'the warning names the figure')
  equal(#run(figure('fig-a', { ['fig-alt'] = 'A plot' }, pandoc.Image({}, 'a.png'))), 0,
    'a figure with fig-alt does not warn')
  result = run(pandoc.Para({ pandoc.Image({}, 'b.png') }))
  equal(#result, 1, 'a bare image with no alt text warns once')
  equal(result[1]:find('"b.png"', 1, true) ~= nil, true, 'the warning names the image source')
  equal(#run(pandoc.Para({ pandoc.Image({}, 'b.png'), pandoc.Image({}, 'b.png') })), 1,
    'the same image name is reported once')
  result = run(
    figure('fig-parent', nil, pandoc.Image({}, 'c.png')),
    pandoc.Para({ pandoc.Image({}, 'c.png') }))
  equal(#result, 2, 'an image after a figure with the same source is still checked')
  local parent = pandoc.Figure(
    pandoc.Blocks({ figure('fig-a', nil, pandoc.Image({}, 'd.png')), figure('fig-b', nil, pandoc.Image({}, 'e.png')) }),
    { pandoc.Str('cap') }, pandoc.Attr('fig-parent'))
  result = run(parent, pandoc.Para({ pandoc.Image({}, 'd.png') }))
  local names = table.concat(result, '\n')
  equal(#result, 3, 'each nested figure and the later image are reported')
  equal(names:find('"fig-a"', 1, true) ~= nil and names:find('"fig-b"', 1, true) ~= nil
    and names:find('"d.png"', 1, true) ~= nil, true, 'the warnings name each subfigure and the later image')
  local nameless = { src = 'f.png', attributes = {}, caption = {} }
  equal(pcall(alt.filter('my-ext').Image, nameless), true, 'an image with no identifier is named by its source')
  _G.quarto.FloatRefTarget = function() end
  recorded = {}
  local captioned = pandoc.Blocks({ figure('', nil, pandoc.Image({}, 'g.png')) })
  alt.filter('my-ext').FloatRefTarget({ identifier = 'fig-float', attributes = {}, content = captioned })
  equal(table.concat(recorded, '\n'), '[my-ext] Figure "fig-float" has no alt text. Add fig-alt.',
    'an image with no description in a captioned figure of a float is reported')
  recorded = {}
  local nested = pandoc.Div({}, pandoc.Attr('', {}, { ['__quarto_custom_type'] = 'FloatRefTarget' }))
  local shared = alt.filter('my-ext')
  shared.FloatRefTarget({ identifier = 'fig-float', attributes = {},
    content = pandoc.Blocks({ figure('', nil, pandoc.Image('Shown', 'h.png')), nested }) })
  shared.Image(pandoc.Image({}, 'h.png'))
  equal(table.concat(recorded, '\n'), '[my-ext] Figure "h.png" has no alt text. Add fig-alt.',
    'a bare image with the source of a captioned image in a float is reported')
  _G.quarto = previous
end

io.stdout:write('# alt-text on both engines\n')

do
  local function div(attributes, ...)
    return '::: {' .. attributes .. '}\n\n' .. table.concat({ ... }, '\n\n') .. '\n\n:::\n'
  end
  local function page(filters)
    return table.concat({
      '---', 'title: Alt', 'format: html', 'filters: [' .. filters .. ']', '---', '',
      '![](bare.png)', '',
      '![](image.png){#fig-image}', '',
      '![](alt.png){#fig-alt fig-alt="Text"}', '',
      div('#fig-div', '![](div.png)', 'Caption.'),
      div('#fig-div-alt fig-alt="Text"', '![](div-alt.png)', 'Caption.'),
      div('#fig-div-empty fig-alt=""', '![](div-empty.png)', 'Caption.'),
      div('#fig-many', '![](many-1.png)', '![](many-2.png)', 'Caption.'),
      div('#fig-many-alt fig-alt="Text"', '![](many-alt-1.png)', '![](many-alt-2.png)', 'Caption.'),
      div('#fig-parent fig-alt="Text"', div('.box', '![](parent.png)'),
        div('#fig-sub', '![](sub.png)', 'Caption.'), 'Caption.'),
      div('#fig-kids', div('#fig-kid-alt fig-alt="Kid"', '![](kid-alt.png)', 'Caption.'),
        div('#fig-kid', '![](kid.png)', 'Caption.'), 'Caption.'),
      div('#fig-own fig-alt="Text"', 'See ![Mine](own.png) ![](own-attribute.png){fig-alt="Own"}', '![Solo](solo.png)', 'Caption.'),
      div('#fig-described', 'See ![Inline](described.png)', '![Shown](shown.png)', 'Caption.'),
      div('#tbl-alt fig-alt="Text"', '![](table.png)', 'Caption.'),
      div('fig-alt="Text"', '![](plain.png)'),
      'See @fig-image and @fig-div.',
    }, '\n') .. '\n'
  end

  -- Quarto 2 keeps the div of a cross-referenced figure, so the image in it gives its source.
  -- It writes the `fig-alt` of that div to its images, but not to those of a subfigure.
  local q2_names = { 'bare.png', 'fig-image', 'div.png', 'div-empty.png', 'many-1.png', 'many-2.png', 'sub.png', 'kid.png', 'table.png', 'plain.png' }
  -- Before `quarto`, Quarto 1 gives the figure. After it, each image gives its source.
  local positions = {
    ['alt.lua, quarto'] = {
      quarto = { 'bare.png', 'fig-image', 'fig-div', 'fig-div-empty', 'fig-many', 'fig-sub', 'fig-kid', 'plain.png' },
      q2 = q2_names,
    },
    ['quarto, alt.lua'] = {
      quarto = {
        'bare.png', 'fig-image', 'div.png', 'div-empty.png', 'many-1.png', 'many-2.png', 'sub.png', 'kid.png',
        'described.png', 'shown.png', 'plain.png',
      },
      q2 = q2_names,
    },
  }

  --- The alt text that the page must give to each image.
  local function alts(engine_name, filters)
    local quarto_1 = engine_name == 'quarto'
    return {
      ['alt.png'] = 'Text',
      ['div.png'] = '',
      ['div-alt.png'] = 'Text',
      ['div-empty.png'] = '',
      ['many-1.png'] = '',
      ['many-alt-1.png'] = 'Text',
      ['many-alt-2.png'] = 'Text',
      ['parent.png'] = 'Text',
      ['sub.png'] = '',
      ['kid-alt.png'] = 'Kid',
      ['kid.png'] = '',
      -- Only a filter before `quarto` on Quarto 1 still sees the description.
      ['own.png'] = quarto_1 and filters == 'alt.lua, quarto' and 'Mine' or 'Text',
      ['own-attribute.png'] = 'Own',
      ['solo.png'] = 'Text',
      ['described.png'] = quarto_1 and filters == 'quarto, alt.lua' and '' or 'Inline',
      -- Quarto 1 writes no `alt` that repeats the caption.
      ['shown.png'] = quarto_1 and '' or 'Shown',
      ['table.png'] = quarto_1 and 'Text' or '',
      ['plain.png'] = '',
    }
  end

  pandoc.system.with_temporary_directory('alt-text-both', function(tmp)
    assert(os.execute('cp ' .. quote(here .. 'modules/alt-text.lua') .. ' ' .. quote(tmp)),
      'cannot copy alt-text.lua into ' .. tmp)
    write(tmp .. '/alt.lua', "return { dofile('alt-text.lua').filter('my-ext') }\n")
    for _, engine_name in ipairs({ 'quarto', 'q2' }) do
      if os.execute(engine_name .. ' --version > /dev/null 2>&1') then
        for filters, expected in pairs(positions) do
          local label = engine_name .. ' with filters [' .. filters .. ']'
          write(tmp .. '/page.qmd', page(filters))
          local path = tmp .. '/' .. engine_name .. '.log'
          local ok = os.execute('cd ' .. quote(tmp) .. ' && ' .. engine_name .. ' render page.qmd > ' .. quote(path) .. ' 2>&1')
          local log = read(path)
          check(ok, label .. ' renders a page with the alt-text filter', log:sub(-400))
          check(log:find('FloatRefTarget', 1, true) == nil,
            label .. ' gives no warning about the FloatRefTarget handler', log:sub(-400))
          local names = {}
          for name in log:gmatch('Figure "([^"]*)" has no alt text') do
            names[#names + 1] = name
          end
          table.sort(names)
          table.sort(expected[engine_name])
          equal(table.concat(names, ' '), table.concat(expected[engine_name], ' '),
            label .. ' reports only the figures with no alt text, once each')
          local images = {}
          for image in read(tmp .. '/page.html'):gmatch('<img[^>]*>') do
            images[image:match('src="([^"]*)"') or ''] = image
          end
          for source, alt in pairs(alts(engine_name, filters)) do
            local image = images[source] or ''
            local _, count = image:gsub(' alt="', '')
            equal(image:match(' alt="([^"]*)"') or '', alt, label .. ' gives ' .. source .. ' its alt text')
            check(image ~= '' and count <= 1, label .. ' writes the alt text of ' .. source .. ' once', image)
          end
        end
      else
        io.stdout:write('skip ', engine_name, ' alt-text checks: ', engine_name, ' is not on the PATH\n')
      end
    end
  end)
end

io.stdout:write('# pandoc-helpers\n')

do
  local helpers = modules['pandoc-helpers']
  returns('an empty table is empty', true, helpers.is_object_empty, {})
  returns('a populated table is not empty', false, helpers.is_object_empty, { 1 })
  -- `has_class` takes the class list, not the element that carries it.
  local div = pandoc.Div({}, pandoc.Attr('', { 'note' }, {}))
  returns('has_class finds a class that is present', true, helpers.has_class, div.attr.classes, 'note')
  returns('has_class rejects a class that is not', false, helpers.has_class, div.attr.classes, 'absent')
  returns('has_class tolerates a nil class list', false, helpers.has_class, nil, 'note')
end

io.stdout:write('# content-extraction\n')

do
  local extraction = modules['content-extraction']

  local function header(level, id)
    return pandoc.Header(level, id, pandoc.Attr(id))
  end
  local function para(text)
    return pandoc.Para({ pandoc.Str(text) })
  end
  local function matches(id)
    return function(h) return h.identifier == id end
  end
  local function describe(blocks)
    local parts = {}
    for _, block in ipairs(blocks) do
      parts[#parts + 1] = block.t == 'Header' and ('H' .. block.level .. ':' .. block.identifier) or block.t
    end
    return table.concat(parts, ',')
  end
  local function document()
    return { header(2, 'a'), para('1'), header(3, 'b'), para('2'), header(2, 'c'), para('3') }
  end

  local empty_kept, empty_removed = extraction.remove_sections(nil, matches('a'))
  equal(#empty_kept + #empty_removed, 0, 'remove_sections gives two empty lists for a nil input')

  local ok, message = pcall(extraction.remove_sections, document(), nil)
  check(not ok and tostring(message):find('remove_sections: predicate must be a function', 1, true) ~= nil,
    'remove_sections rejects a predicate that is not a function', tostring(message))

  local ok_blocks, blocks_message = pcall(extraction.remove_sections, 'not blocks', matches('a'))
  check(not ok_blocks and tostring(blocks_message):find('remove_sections: blocks must be a list of Pandoc blocks', 1, true) ~= nil,
    'remove_sections rejects blocks that are not a list', tostring(blocks_message))

  local kept, removed = extraction.remove_sections(document(), matches('a'))
  equal(describe(kept), 'H2:c,Para', 'a matching h2 removes its section and its h3')
  equal(#removed, 4, 'a matching h2 removes four blocks')
  equal(describe(removed), 'H2:a,Para,H3:b,Para', 'removed blocks keep the document order')
  equal(pandoc.utils.type(kept), 'Blocks', 'remove_sections returns the kept blocks as pandoc.Blocks')
  equal(pandoc.utils.type(removed), 'Blocks', 'remove_sections returns the removed blocks as pandoc.Blocks')

  kept = extraction.remove_sections(document(), matches('b'))
  equal(describe(kept), 'H2:a,Para,H2:c,Para', 'a matching h3 keeps its h2')

  local last
  kept, last = extraction.remove_sections({ header(2, 'a'), para('1'), header(2, 'c') }, matches('c'))
  equal(describe(kept), 'H2:a,Para', 'a match on the last block keeps the blocks before it')
  equal(#last, 1, 'a match on the last block removes only that block')

  kept, removed = extraction.remove_sections(document(), function(h)
    return h.identifier == 'a' or h.identifier == 'c'
  end)
  equal(#kept, 0, 'two adjacent matches leave nothing')
  equal(#removed, 6, 'two adjacent matches remove every block')

  local seen = {}
  extraction.remove_sections(document(), function(h)
    seen[#seen + 1] = h.identifier
    return h.identifier == 'a'
  end)
  equal(table.concat(seen, ','), 'a,c', 'the predicate is not called inside a removed section')

  kept, removed = extraction.remove_sections(
    { header(2, 'a'), para('1'), pandoc.HorizontalRule(), para('2'), header(2, 'c') }, matches('a'))
  equal(describe(removed), 'H2:a,Para,HorizontalRule,Para', 'a horizontal rule does not end a section')
  equal(describe(kept), 'H2:c', 'the section after a horizontal rule is kept')

  local from_table = describe((extraction.remove_sections(document(), matches('a'))))
  local from_blocks = describe((extraction.remove_sections(pandoc.Blocks(document()), matches('a'))))
  equal(from_table, from_blocks, 'a plain table and pandoc.Blocks give the same result')

  local input = document()
  extraction.remove_sections(input, matches('a'))
  equal(#input, 6, 'the input list does not change')

  local section = extraction.extract_section(document(), 'a', true)
  equal(section and describe(section), 'H2:a,Para,H3:b,Para', 'extract_section returns the section with its header')
  section = extraction.extract_section(document(), 'a', false)
  equal(section and describe(section), 'Para,H3:b,Para', 'extract_section drops the header on request')
  equal(extraction.extract_section(document(), 'missing'), nil, 'extract_section gives nil for a missing id')
end

io.stdout:write('# logging\n')

do
  -- The module calls `quarto.log` directly and has no fallback, so it cannot
  -- run outside a filter. Standing in a recorder for `quarto.log` tests what
  -- the module is actually for: prefixing the message with the extension name.
  local logging = modules['logging']
  local recorded = {}
  local previous = _G.quarto
  _G.quarto = {
    log = {
      error = function(m) recorded[#recorded + 1] = m end,
      warning = function(m) recorded[#recorded + 1] = m end,
      output = function(m) recorded[#recorded + 1] = m end,
      debug = function(m) recorded[#recorded + 1] = m end,
    },
  }

  for _, fn in ipairs({ 'log_warning', 'log_output', 'log_debug' }) do
    recorded = {}
    local ok, err = pcall(logging[fn], 'demo', 'a message')
    check(ok and recorded[1] == '[demo] a message',
      string.format('`logging.%s` prefixes the extension name', fn),
      ok and tostring(recorded[1]) or ('raised: ' .. tostring(err)))
  end

  -- `os.exit` ends the process in Quarto 1 and raises an error in Quarto 2.
  do
    recorded = {}
    local codes = exit_codes(function() logging.fail('demo', 'a message') end)
    equal(codes[1], 1, '`logging.fail` ends the render with exit status 1')
    equal(recorded[1], '[demo] a message', '`logging.fail` logs the message with the extension name')

    recorded = {}
    local previous_exit = os.exit
    os.exit = function() error('os.exit(1)') end
    local ok, err = pcall(logging.fail, 'demo', 'a message')
    os.exit = previous_exit
    check(not ok and err == '[demo] a message',
      '`logging.fail` raises the message when `os.exit` raises an error', tostring(err))
    equal(recorded[1], '[demo] a message', '`logging.fail` logs the message before it raises it')
  end

  _G.quarto = previous
end

io.stdout:write('# metadata\n')

do
  -- Lua cannot set an environment variable, and `quarto pandoc lua` has no
  -- `quarto` global, so `os.getenv` and `quarto.json` are stood in for while
  -- the project metadata reader runs against fixture files. The decoder is
  -- `pandoc.json`, which is what q2 provides as `quarto.json`: it returns nil
  -- on bad JSON where quarto-cli's decoder raises, and both must be covered.
  local metadata = modules['metadata']
  local previous_getenv = os.getenv
  local previous_quarto = _G.quarto
  local function decode(text)
    return pandoc.json.decode(text, false)
  end
  _G.quarto = { json = { decode = decode } }

  local WEBSITE = '{"format":{"metadata":{"website":{"title":"W"}}}}'
  local BOOK = '{"format":{"metadata":{"book":{"title":"B"}}}}'
  local BOTH = '{"format":{"metadata":{"website":{"title":"W"},"book":{"title":"B"}}}}'

  local function with_env(value, fn)
    os.getenv = function(name)
      if name == 'QUARTO_EXECUTE_INFO' then
        return value
      end
      return previous_getenv(name)
    end
    fn(value)
  end

  --- Point QUARTO_EXECUTE_INFO at a file holding `content`, or at a path that
  --- does not exist when `content` is nil.
  local function with_execute_info(content, fn)
    pandoc.system.with_temporary_directory('metadata', function(tmp)
      local path = tmp .. '/info.json'
      if content ~= nil then
        write(path, content)
      end
      with_env(path, fn)
    end)
  end

  local function reports(description, expected_reason, expected_path)
    local ok, format_meta, reason, path = pcall(metadata.get_project_metadata)
    check(ok and format_meta == nil and reason == expected_reason and path == expected_path,
      description,
      ok and string.format('expected nil, %s, %s; got %s, %s, %s',
        tostring(expected_reason), tostring(expected_path),
        tostring(format_meta), tostring(reason), tostring(path))
      or ('raised: ' .. tostring(format_meta)))
  end

  local function reports_for(content, description, expected_reason)
    with_execute_info(content, function(path) reports(description, expected_reason, path) end)
  end

  local function returns_blocks(content, description, predicate)
    with_execute_info(content, function()
      local ok, format_meta, reason = pcall(metadata.get_project_metadata)
      check(ok and reason == nil and type(format_meta) == 'table' and predicate(format_meta),
        description,
        ok and string.format('got %s, %s', tostring(format_meta), tostring(reason))
        or ('raised: ' .. tostring(format_meta)))
    end)
  end

  local ok, err = pcall(function()
    with_env(nil, function()
      reports('get_project_metadata is silent when QUARTO_EXECUTE_INFO is unset', nil)
    end)
    with_env('', function()
      reports('get_project_metadata is silent when QUARTO_EXECUTE_INFO is empty', nil)
    end)
    reports_for(nil, 'get_project_metadata reports a file that cannot be opened', 'file is unreadable')
    reports_for('', 'get_project_metadata reports an empty file', 'file is empty')
    reports_for('{bad', 'get_project_metadata reports invalid JSON', 'invalid JSON')
    reports_for('  \n', 'get_project_metadata reports whitespace-only content as invalid JSON',
      'invalid JSON')
    _G.quarto.json.decode = function() error('boom') end
    reports_for('{}', 'get_project_metadata reports a decoder that raises as invalid JSON',
      'invalid JSON')
    _G.quarto.json.decode = decode
    reports_for('"x"', 'get_project_metadata rejects a JSON string', 'no format.metadata table')
    reports_for('42', 'get_project_metadata rejects a JSON number', 'no format.metadata table')
    reports_for('{}', 'get_project_metadata rejects JSON with no format', 'no format.metadata table')
    reports_for('{"format":{"metadata":"x"}}', 'get_project_metadata rejects a non-table format.metadata',
      'no format.metadata table')

    returns_blocks(WEBSITE, 'get_project_metadata returns a website-only block', function(m)
      return m.website.title == 'W' and m.book == nil
    end)
    returns_blocks(BOOK, 'get_project_metadata returns a book-only block', function(m)
      return m.book.title == 'B' and m.website == nil
    end)
    returns_blocks(BOTH, 'get_project_metadata returns both blocks', function(m)
      return m.website.title == 'W' and m.book.title == 'B'
    end)
    with_execute_info(WEBSITE, function()
      local first_ok, first = pcall(metadata.get_project_metadata)
      local second_ok, second = pcall(metadata.get_project_metadata)
      check(first_ok and second_ok and type(first) == 'table' and type(second) == 'table'
        and first.website.title == 'W' and second.website.title == 'W',
        'get_project_metadata gives the same result on a second call',
        string.format('got %s, %s', tostring(first), tostring(second)))
    end)

    -- Quarto 1 leaves the file of the page rendered before in place for a page
    -- from the freeze cache. The file names its page in `document-path`.
    local function with_document(document_path, input_file, fn)
      local info = '{"document-path":' .. pandoc.json.encode(document_path)
        .. ',"format":{"metadata":{"website":{"title":"W"}}}}'
      _G.quarto.doc = { input_file = input_file }
      with_execute_info(info, fn)
      _G.quarto.doc = nil
    end
    with_document('/p/other.qmd', '/p/page.qmd', function()
      reports('get_project_metadata is silent when the file belongs to another document', nil)
    end)
    with_document('/p/page.qmd', '/p/page.qmd', function()
      local _, format_meta = pcall(metadata.get_project_metadata)
      check(type(format_meta) == 'table' and format_meta.website.title == 'W',
        'get_project_metadata reads the file of the current document', tostring(format_meta))
    end)
    with_document('/p/./page.qmd', '/p//page.qmd', function()
      local _, format_meta = pcall(metadata.get_project_metadata)
      check(type(format_meta) == 'table',
        'get_project_metadata compares the document paths after normalising them', tostring(format_meta))
    end)
    with_document('/p/other.qmd', nil, function()
      local _, format_meta = pcall(metadata.get_project_metadata)
      check(type(format_meta) == 'table',
        'get_project_metadata reads the file when quarto.doc.input_file is unknown', tostring(format_meta))
    end)
    returns_blocks(WEBSITE, 'get_project_metadata reads a file without document-path', function(m)
      return m.website.title == 'W'
    end)

    local function repo_url_for(content, description, expected)
      with_execute_info(content, function()
        returns(description, expected, metadata.get_project_repo_url)
      end)
    end

    repo_url_for('{"format":{"metadata":{"website":{"repo-url":"https://w"}}}}',
      'get_project_repo_url reads website.repo-url', 'https://w')
    repo_url_for('{"format":{"metadata":{"book":{"repo-url":"https://b"}}}}',
      'get_project_repo_url falls back to book.repo-url', 'https://b')
    repo_url_for('{"format":{"metadata":{"website":{"repo-url":"https://w"},"book":{"repo-url":"https://b"}}}}',
      'get_project_repo_url prefers website over book', 'https://w')
    repo_url_for('{"format":{"metadata":{}}}', 'get_project_repo_url returns nil with neither', nil)
    repo_url_for('{"format":{"metadata":{"website":{"repo-url":""},"book":{"repo-url":"https://b"}}}}',
      'get_project_repo_url returns nil for an empty repo-url', nil)
    repo_url_for('"x"', 'get_project_repo_url tolerates a JSON string', nil)
    repo_url_for('{"format":{"metadata":{"website":"x","book":{"repo-url":"https://b"}}}}',
      'get_project_repo_url tolerates a non-table website', 'https://b')
    repo_url_for('{"format":{"metadata":{"book":42}}}', 'get_project_repo_url tolerates a numeric book', nil)

    --- Count the reads of QUARTO_EXECUTE_INFO, which points at a file whose
    --- repo-url differs from the one passed in.
    local function counts_reads(format_meta, description, expected)
      with_execute_info('{"format":{"metadata":{"website":{"repo-url":"https://file"}}}}', function()
        local reads = 0
        local stubbed = os.getenv
        os.getenv = function(name)
          if name == 'QUARTO_EXECUTE_INFO' then
            reads = reads + 1
          end
          return stubbed(name)
        end
        returns(description, expected, metadata.get_project_repo_url, format_meta)
        equal(reads, 0, description .. ' without reading QUARTO_EXECUTE_INFO')
      end)
    end

    counts_reads({ website = { ['repo-url'] = 'https://arg' } },
      'get_project_repo_url uses a given table', 'https://arg')
    counts_reads({}, 'get_project_repo_url reads nothing for an empty table', nil)

    local rejected = pcall(metadata.get_project_repo_url, 'x')
    check(not rejected, 'get_project_repo_url rejects a non-table argument')
  end)

  os.getenv = previous_getenv
  _G.quarto = previous_quarto
  check(ok, 'the metadata checks ran without raising', err)
end

io.stdout:write('# engine\n')

do
  -- The same stand-ins as the metadata section: Lua cannot set an environment
  -- variable, and `quarto pandoc lua` has no `quarto` global.
  local engine = modules['engine']
  local previous_getenv = os.getenv
  local previous_quarto = _G.quarto
  _G.quarto = { json = { decode = function(text) return pandoc.json.decode(text, false) end } }

  local function with_env(value, fn)
    os.getenv = function(name)
      if name == 'QUARTO_EXECUTE_INFO' then
        return value
      end
      return previous_getenv(name)
    end
    fn()
  end

  local function with_execute_info(content, fn)
    pandoc.system.with_temporary_directory('engine', function(tmp)
      local path = tmp .. '/info.json'
      if content ~= nil then
        write(path, content)
      end
      with_env(path, fn)
    end)
  end

  --- Run `fn` with `quarto.version` set to `version`, then restore the earlier value.
  local function with_version(version, fn)
    local previous = _G.quarto.version
    _G.quarto.version = pandoc.types.Version(version)
    local ok, err = pcall(fn)
    _G.quarto.version = previous
    if not ok then
      error(err, 0)
    end
  end

  --- Check the three project values for one setup, called with `meta`.
  local function project_values(meta, description, repo, site, kind, reason)
    local fns = {
      { 'project_repo_url', repo },
      { 'project_site_url', site },
      { 'project_kind', kind },
    }
    for _, pair in ipairs(fns) do
      local ok, value, got_reason = pcall(engine[pair[1]], meta)
      check(ok and value == pair[2] and got_reason == reason,
        string.format('`engine.%s` %s', pair[1], description),
        ok and string.format('expected %s, %s; got %s, %s',
          tostring(pair[2]), tostring(reason), tostring(value), tostring(got_reason))
        or ('raised: ' .. tostring(value)))
    end
  end

  local site_meta = pandoc.Meta({
    website = { ['repo-url'] = 'https://r', ['site-url'] = 'https://s' },
  })

  local ok, err = pcall(function()
    with_execute_info('{"format":{"metadata":{"website":{"repo-url":"https://r","site-url":"https://s"}}}}',
      function()
        project_values(nil, 'reads a website from QUARTO_EXECUTE_INFO', 'https://r', 'https://s', 'website')
        project_values(pandoc.Meta({ book = { ['repo-url'] = 'https://m' } }),
          'prefers QUARTO_EXECUTE_INFO to the document metadata', 'https://r', 'https://s', 'website')
        with_version('2.0.50', function()
          project_values(pandoc.Meta({ book = { ['repo-url'] = 'https://m' } }),
            'prefers QUARTO_EXECUTE_INFO to the document metadata on Quarto 2', 'https://r', 'https://s', 'website')
        end)
      end)
    with_execute_info('{"format":{"metadata":{"book":{"repo-url":"https://b","site-url":"https://bs"}}}}',
      function()
        project_values(nil, 'reads a book from QUARTO_EXECUTE_INFO', 'https://b', 'https://bs', 'book')
      end)
    with_execute_info('{"format":{"metadata":{"website":{"repo-url":"https://w"},"book":{"repo-url":"https://b"}}}}',
      function()
        project_values(nil, 'gives the website value and the book kind when both exist', 'https://w', nil, 'book')
      end)
    with_execute_info('{"format":{"metadata":{"book":{"title":"B","chapters":["a.qmd"]}}}}', function()
      local got = engine.project_metadata(nil)
      equal(got.book.title, 'B', '`engine.project_metadata` returns JSON strings as they are')
      equal(got.book.chapters[1], 'a.qmd', '`engine.project_metadata` returns JSON lists as they are')
    end)
    with_execute_info('{"format":{"metadata":{"website":{"search":{"limit":20}}}}}', function()
      equal(engine.project_metadata(nil).website.search.limit, '20',
        '`engine.project_metadata` gives a JSON number as a string, as Quarto 2 does')
    end)
    with_execute_info('{"format":{"metadata":{"website":{"search":{"limit":1e30}}}}}', function()
      local ok, got = pcall(engine.project_metadata, nil)
      check(ok and type(got.website.search.limit) == 'string',
        '`engine.project_metadata` gives a number beyond the integer range as a string', tostring(got))
    end)
    with_execute_info('{"format":{"metadata":{"website":"x","book":{"title":"B"}}}}', function()
      local got = engine.project_metadata(nil)
      equal(got.website, nil, '`engine.project_metadata` drops a website that is not a map')
      equal(got.book.title, 'B', '`engine.project_metadata` keeps the book next to a website that is not a map')
    end)
    with_execute_info('{"format":{"metadata":{"website":{"repo-url":""}}}}', function()
      project_values(nil, 'gives nil for an empty repo-url', nil, nil, 'website')
    end)

    with_env(nil, function()
      project_values(site_meta, 'reads the document metadata when QUARTO_EXECUTE_INFO is unset',
        'https://r', 'https://s', 'website')
      project_values(pandoc.Meta({ book = { ['repo-url'] = 'https://b' } }),
        'reads a book from the document metadata', 'https://b', nil, 'book')
      project_values(pandoc.Meta({ title = 'x' }), 'gives nil outside a project', nil, nil, nil)
      project_values(nil, 'gives nil without QUARTO_EXECUTE_INFO or metadata', nil, nil, nil)
      with_version('1.8.25', function()
        project_values(site_meta, 'reports the unset variable on Quarto 1', nil, nil, nil,
          'QUARTO_EXECUTE_INFO is unset')
      end)
      with_version('99.9.9', function()
        project_values(site_meta, 'treats a 99.9.9 development build as Quarto 1', nil, nil, nil,
          'QUARTO_EXECUTE_INFO is unset')
      end)
      with_version('2.0.50', function()
        project_values(site_meta, 'reads the document metadata on Quarto 2', 'https://r', 'https://s', 'website')
      end)
      with_version('0.47.0', function()
        project_values(site_meta, 'reads the document metadata for an unknown version',
          'https://r', 'https://s', 'website')
      end)

      with_version('2.0.50', function()
        local got, got_reason = engine.project_metadata(pandoc.Meta({ website = {
          title = pandoc.Inlines('Site'), search = false,
          navbar = { right = { { href = pandoc.Inlines('#gitlink-widget') } } },
        } }))
        equal(got_reason, nil, '`engine.project_metadata` gives no reason on Quarto 2')
        equal(got.website.title, 'Site', '`engine.project_metadata` stringifies inlines')
        equal(got.website.search, false, '`engine.project_metadata` keeps a boolean')
        equal(got.website.navbar.right[1].href, '#gitlink-widget',
          '`engine.project_metadata` keeps nested lists and maps')
        equal(got.book, nil, '`engine.project_metadata` gives nil for a missing book')
        equal(getmetatable(got.website), nil, '`engine.project_metadata` returns plain tables')
        equal(getmetatable(got.website.navbar.right), nil, '`engine.project_metadata` returns plain lists')
        local single, single_reason = engine.project_metadata(pandoc.Meta({ title = 'x' }))
        check(type(single) == 'table' and single.website == nil and single.book == nil and single_reason == nil,
          '`engine.project_metadata` gives a table with no maps outside a project',
          string.format('got %s, %s', tostring(single), tostring(single_reason)))
      end)
      with_version('1.8.25', function()
        local got, got_reason = engine.project_metadata(site_meta)
        equal(got, nil, '`engine.project_metadata` gives nil in Quarto 1 without the variable')
        equal(got_reason, 'QUARTO_EXECUTE_INFO is unset', '`engine.project_metadata` gives the unset reason')
      end)
    end)
    with_env('', function()
      project_values(site_meta, 'reads the document metadata when QUARTO_EXECUTE_INFO is empty',
        'https://r', 'https://s', 'website')
      with_version('1.8.25', function()
        project_values(site_meta, 'reports an empty variable as unset on Quarto 1', nil, nil, nil,
          'QUARTO_EXECUTE_INFO is unset')
      end)
    end)

    for _, case in ipairs({
      { nil, 'file is unreadable' },
      { '', 'file is empty' },
      { '{bad', 'invalid JSON' },
      { '{}', 'no format.metadata table' },
    }) do
      with_execute_info(case[1], function()
        project_values(site_meta, 'reports "' .. case[2] .. '" without reading the document metadata',
          nil, nil, nil, case[2])
      end)
    end

    -- A page from the freeze cache in Quarto 1: the project configuration
    -- under quarto.project.directory gives the project maps.
    --- Run `fn` in a project directory that holds `files`, with `profile` as
    --- QUARTO_PROFILE and `quarto.doc.input_file` set to a page of the project.
    local function with_project(files, profile, fn)
      pandoc.system.with_temporary_directory('project', function(dir)
        for name, text in pairs(files) do
          write(dir .. '/' .. name, text)
        end
        local stubbed = os.getenv
        os.getenv = function(name)
          if name == 'QUARTO_PROFILE' then
            return profile
          end
          return stubbed(name)
        end
        _G.quarto.project = { directory = dir }
        _G.quarto.doc = { input_file = dir .. '/page.qmd' }
        local ok_fn, err_fn = pcall(fn, dir)
        _G.quarto.project = nil
        _G.quarto.doc = nil
        os.getenv = stubbed
        if not ok_fn then
          error(err_fn, 0)
        end
      end)
    end

    local SITE_CONFIG = 'project:\n  type: website\nwebsite:\n  repo-url: https://r\n  site-url: https://s\n'
    local BOOK_CONFIG = 'project:\n  type: book\nbook:\n  title: B\n  repo-url: https://b\n'

    with_version('1.8.25', function()
      with_env(nil, function()
        with_project({ ['_quarto.yml'] = SITE_CONFIG }, nil, function()
          project_values(nil, 'reads _quarto.yml on Quarto 1 when QUARTO_EXECUTE_INFO is unset',
            'https://r', 'https://s', 'website')
        end)
        with_project({ ['_quarto.yaml'] = BOOK_CONFIG }, '', function()
          project_values(nil, 'reads a book from _quarto.yaml on Quarto 1', 'https://b', nil, 'book')
          local got = engine.project_metadata(nil)
          equal(got and got.book and got.book.title, 'B',
            '`engine.project_metadata` gives the book of _quarto.yaml as plain strings')
        end)
        with_project({ ['_quarto.yml'] = 'project:\n  type: website\n' }, nil, function()
          project_values(nil, 'gives the website kind for a website project with no website map',
            nil, nil, 'website')
          local got = engine.project_metadata(nil)
          check(got ~= nil and type(got.website) == 'table' and next(got.website) == nil,
            '`engine.project_metadata` gives an empty website map, as QUARTO_EXECUTE_INFO does',
            tostring(got and got.website))
        end)
        with_project({ ['_quarto.yml'] = 'project:\n  type: default\n' }, nil, function()
          project_values(nil, 'gives nil for a project that is neither a website nor a book', nil, nil, nil)
        end)
        with_project({
          ['_quarto.yml'] = 'project:\n  type: default\nwebsite:\n  repo-url: https://r\n'
            .. '  navbar:\n    left:\n      - a.qmd\n',
          ['_quarto-prod.yml'] = 'website:\n  site-url: https://prod\n  navbar:\n    left:\n      - b.qmd\n',
          ['_quarto-extra.yml'] = 'book:\n  repo-url: https://b\n',
        }, 'prod, extra', function()
          project_values(nil, 'merges the profiles that QUARTO_PROFILE names', 'https://r', 'https://prod', 'book')
          local got = engine.project_metadata(nil)
          local left = got and got.website.navbar.left or {}
          equal(table.concat(left, ','), 'a.qmd,b.qmd', 'a profile appends to a list, as Quarto does')
        end)
        with_project({}, nil, function()
          project_values(site_meta, 'reports the unset variable without a _quarto.yml', nil, nil, nil,
            'QUARTO_EXECUTE_INFO is unset')
        end)
      end)
      with_execute_info('{"document-path":"/elsewhere/other.qmd",'
        .. '"format":{"metadata":{"book":{"repo-url":"https://stale"}}}}', function()
        with_project({ ['_quarto.yml'] = SITE_CONFIG }, nil, function()
          project_values(nil, 'ignores the QUARTO_EXECUTE_INFO of another document',
            'https://r', 'https://s', 'website')
        end)
      end)
    end)
    with_version('2.0.50', function()
      with_env(nil, function()
        with_project({ ['_quarto.yml'] = BOOK_CONFIG }, nil, function()
          project_values(site_meta, 'reads the document metadata, not _quarto.yml, on Quarto 2',
            'https://r', 'https://s', 'website')
        end)
      end)
    end)

    -- document_dir
    local function with_document_path(value, fn)
      local stubbed = os.getenv
      os.getenv = function(name)
        if name == 'QUARTO_DOCUMENT_PATH' then
          return value
        end
        return stubbed(name)
      end
      fn()
      os.getenv = stubbed
    end
    with_document_path('/stale', function()
      _G.quarto.doc = { input_file = '/a/b/c.qmd' }
      returns('`engine.document_dir` prefers the directory of quarto.doc.input_file to a stale QUARTO_DOCUMENT_PATH',
        '/a/b', engine.document_dir)
      _G.quarto.doc = nil
      returns('`engine.document_dir` falls back to QUARTO_DOCUMENT_PATH without quarto.doc.input_file',
        '/stale', engine.document_dir)
    end)
    with_document_path(nil, function()
      _G.quarto.doc = { input_file = '/a/b/c.qmd' }
      returns('`engine.document_dir` falls back to the directory of quarto.doc.input_file',
        '/a/b', engine.document_dir)
      _G.quarto.doc = nil
      returns('`engine.document_dir` gives nil without either', nil, engine.document_dir)
    end)

    -- Quarto 2 gives the project directory as the input file after `quarto`.
    pandoc.system.with_temporary_directory('document-dir', function(tmp)
      local previous_state = PANDOC_STATE
      local plain, colon, other = tmp .. '/sub', tmp .. '/a:b', tmp .. '/preview'
      for _, dir in ipairs({ plain, colon, other }) do
        pandoc.system.make_directory(dir, true)
      end
      _G.quarto.doc = { input_file = tmp }
      with_document_path('/stale', function()
        for _, case in ipairs({
          { 'the resource path holds the document directory', plain, { plain, '.' } },
          { 'the resource path starts with another directory', plain, { other, plain, '.' } },
          { 'Pandoc splits the document directory at a colon', colon, { tmp .. '/a', 'b', '.' } },
          { 'the resource path names a missing directory', nil, { tmp .. '/missing', '.' } },
          { 'the resource path does not hold the document directory', nil, { '.' } },
          { 'Pandoc gives no resource path', nil, nil },
        }) do
          PANDOC_STATE = { resource_path = case[3] }
          local dir, reason = engine.document_dir()
          equal(dir, case[2], string.format('`engine.document_dir` gives %s when the input file is a directory and %s',
            case[2] and 'the document directory' or 'nil', case[1]))
          equal(reason, case[2] == nil and 'this Quarto does not name the document in a filter after quarto' or nil,
            string.format('`engine.document_dir` gives %s reason when %s', case[2] and 'no' or 'a', case[1]))
        end
      end)
      PANDOC_STATE = previous_state
    end)

    -- slide_level
    local previous_writer = PANDOC_WRITER_OPTIONS
    PANDOC_WRITER_OPTIONS = { slide_level = 3 }
    returns('`engine.slide_level` reads a numeric writer option', 3, engine.slide_level, nil)
    PANDOC_WRITER_OPTIONS = { slide_level = {} }
    returns('`engine.slide_level` reads slide-level from the metadata when the writer option is not a number',
      3, engine.slide_level, pandoc.Meta({ ['slide-level'] = pandoc.Inlines('3') }))
    returns('`engine.slide_level` reads a string slide-level', 4, engine.slide_level,
      pandoc.Meta({ ['slide-level'] = '4' }))
    returns('`engine.slide_level` gives 2 without either', 2, engine.slide_level, nil)
    PANDOC_WRITER_OPTIONS = nil
    returns('`engine.slide_level` gives 2 without writer options', 2, engine.slide_level, pandoc.Meta({}))
    PANDOC_WRITER_OPTIONS = previous_writer

    -- is_quarto_1 and is_quarto_2
    -- Quarto 2 reports version 0 to a filter after `quarto` for Typst and Word.
    for _, case in ipairs({
      { '1.11.10', true, false },
      { '99.9.9', true, false },
      { '2.0.56', false, true },
      { '0', false, true },
    }) do
      with_version(case[1], function()
        equal(engine.is_quarto_1(), case[2], string.format('`engine.is_quarto_1` for version %s', case[1]))
        equal(engine.is_quarto_2(), case[3], string.format('`engine.is_quarto_2` for version %s', case[1]))
      end)
    end
    local previous_quarto = _G.quarto
    for _, case in ipairs({ { {}, 'without a version' }, { false, 'without the quarto global' } }) do
      _G.quarto = case[1] or nil
      equal(engine.is_quarto_1(), false, '`engine.is_quarto_1` ' .. case[2])
      equal(engine.is_quarto_2(), false, '`engine.is_quarto_2` ' .. case[2])
    end
    _G.quarto = previous_quarto

    -- is_output
    local previous_format = FORMAT
    local function output(format, kind)
      FORMAT = format
      local ok_call, value = pcall(engine.is_output, kind)
      return ok_call and value
    end
    _G.quarto.format = nil
    for _, case in ipairs({
      { 'html', 'html', true }, { 'html5', 'html', true }, { 'epub3', 'html', true },
      { 'revealjs', 'html', true }, { 'revealjs', 'revealjs', true }, { 'slidy', 'html', true },
      { 'typst', 'typst', true }, { 'typst', 'html', false }, { 'docx', 'docx', true },
      { 'html', 'revealjs', false }, { 'docx', 'html', false },
    }) do
      equal(output(case[1], case[2]), case[3],
        string.format('`engine.is_output(%q)` is %s for FORMAT %s', case[2], tostring(case[3]), case[1]))
    end
    for _, kind in ipairs({ 'latex', 'pptx' }) do
      local raised, message = pcall(engine.is_output, kind)
      check(not raised and tostring(message):find('html, revealjs, typst, docx', 1, true) ~= nil,
        string.format('`engine.is_output(%q)` raises with the accepted kinds', kind), tostring(message))
    end
    _G.quarto.format = { is_html_output = function() return true end }
    equal(output('typst', 'html'), true, '`engine.is_output` uses quarto.format when it exists')
    _G.quarto.format = nil
    FORMAT = previous_format
  end)

  os.getenv = previous_getenv
  _G.quarto = previous_quarto
  check(ok, 'the engine checks ran without raising', err)
end

io.stdout:write('# engine routes\n')

do
  --- Each case sets `quarto` to the APIs that one engine has, so the route
  --- that the function takes is the one under test.
  local engine = modules['engine']
  local previous_quarto = _G.quarto
  local Version = pandoc.types.Version
  local ok, err = pcall(function()
    _G.quarto = {}
    local parts = engine.version_list(Version('1.2.3'))
    check(#parts == 3 and parts[1] == 1 and parts[2] == 2 and parts[3] == 3,
      '`engine.version_list` gives the parts of a Version by index', table.concat(parts, ','))

    -- string_to_blocks
    local stub_blocks = pandoc.Blocks({ pandoc.Para({ pandoc.Str('stub') }) })
    local parsed
    _G.quarto = { utils = { string_to_blocks = function(source)
      parsed = source
      return stub_blocks
    end } }
    local blocks, reason = engine.string_to_blocks('*a*')
    check(blocks == stub_blocks and reason == nil and parsed == '*a*',
      '`engine.string_to_blocks` uses quarto.utils.string_to_blocks when it exists',
      string.format('got %s, %s', tostring(blocks), tostring(reason)))
    _G.quarto = {}
    blocks, reason = engine.string_to_blocks('*a*')
    check(pandoc.utils.type(blocks) == 'Blocks' and #blocks == 1 and blocks[1].t == 'Para'
      and blocks[1].content[1].t == 'Emph',
      '`engine.string_to_blocks` reads the source with pandoc without quarto.utils.string_to_blocks',
      tostring(blocks))
    equal(reason, 'Quarto constructs in the source are not processed by this Quarto',
      '`engine.string_to_blocks` gives the reason without quarto.utils.string_to_blocks')

    -- decorated_code_block
    _G.quarto = {}
    local block = engine.decorated_code_block(pandoc.CodeBlock('x'), 'f.py')
    check(block.t == 'CodeBlock' and block.attributes.filename == 'f.py',
      '`engine.decorated_code_block` sets the filename attribute without quarto.DecoratedCodeBlock', tostring(block))
    local code = pandoc.CodeBlock('x')
    _G.quarto = { DecoratedCodeBlock = function(params) return params end }
    local decorated = engine.decorated_code_block(code, 'f.py')
    check(decorated.filename == 'f.py' and decorated.code_block == code,
      '`engine.decorated_code_block` uses quarto.DecoratedCodeBlock when it exists')

    -- bundle_resources
    _G.quarto = { version = Version('1.8.25') }
    local dep = { name = 'd' }
    local got, place = engine.bundle_resources(dep, { 'a.mp3' })
    check(got == dep and dep.resources == nil and place == 'document',
      '`engine.bundle_resources` leaves the dependency as it is on Quarto 1', tostring(place))
    _G.quarto = { version = Version('2.0.53') }
    got, place = engine.bundle_resources({ name = 'd' }, { 'a.mp3' })
    check(type(got.resources) == 'table' and #got.resources == 1 and got.resources[1] == 'a.mp3'
      and place == 'dependency',
      '`engine.bundle_resources` adds the files to the dependency on Quarto 2', tostring(place))
    got = engine.bundle_resources({ name = 'd', resources = { 'x.css' } }, { 'a.mp3', 'b.mp3' })
    equal(table.concat(got.resources, ','), 'x.css,a.mp3,b.mp3',
      '`engine.bundle_resources` keeps the resources that the dependency has')

    -- add_format_resource
    local recorded = {}
    _G.quarto = { doc = { add_format_resource = function(file) recorded[#recorded + 1] = file end } }
    engine.add_format_resource('a.mp3')
    equal(recorded[1], 'a.mp3', '`engine.add_format_resource` calls quarto.doc.add_format_resource when it exists')
    _G.quarto = { doc = {} }
    check(pcall(engine.add_format_resource, 'a.mp3'),
      '`engine.add_format_resource` does nothing without quarto.doc.add_format_resource')

    -- add_html_dependency
    local added, included = {}, {}
    local doc_api = {
      add_html_dependency = function(value) added[#added + 1] = value end,
      include_text = function(where, text) included[#included + 1] = where .. '=' .. text end,
    }
    _G.quarto = { version = Version('1.8.25'), doc = doc_api }
    engine.add_html_dependency({ name = 'd', version = '1.0.0', head = 'H' })
    check(added[1] ~= nil and added[1].head == 'H' and added[1].version == '1.0.0' and #included == 0,
      '`engine.add_html_dependency` passes the head in the dependency on Quarto 1')
    _G.quarto = { version = Version('2.0.53'), doc = doc_api }
    engine.add_html_dependency({ name = 'd', version = '1.0.0', head = 'H' })
    check(added[2] ~= nil and added[2].head == nil and added[2].version == '1.0.0' and included[1] == 'in-header=H',
      '`engine.add_html_dependency` sends the head through include_text on Quarto 2', table.concat(included, ','))
    engine.add_html_dependency({ name = 'd', version = '1.0.0' })
    check(#added == 3 and #included == 1,
      '`engine.add_html_dependency` registers a repeated name and includes no text without a head')

    -- brand
    _G.quarto = {}
    local brand, brand_reason = engine.brand()
    check(brand == nil and brand_reason == 'this Quarto exposes no brand to Lua',
      '`engine.brand` gives nil and the reason without quarto.brand', tostring(brand_reason))
    local brand_api = {}
    _G.quarto = { brand = brand_api }
    returns('`engine.brand` gives quarto.brand when it exists', brand_api, engine.brand)

    -- document_has_brand
    pandoc.system.with_temporary_directory('brand', function(tmp)
      _G.quarto = { project = { directory = tmp } }
      returns('`engine.document_has_brand` is false in a project without a brand', false,
        engine.document_has_brand, pandoc.Meta({}))
      returns('`engine.document_has_brand` is true when the metadata sets brand', true,
        engine.document_has_brand, pandoc.Meta({ brand = 'x.yml' }))
      write(tmp .. '/_brand.yml', '')
      returns('`engine.document_has_brand` is true with a project _brand.yml', true,
        engine.document_has_brand, pandoc.Meta({}))
      os.remove(tmp .. '/_brand.yml')
      write(tmp .. '/_brand.yaml', '')
      returns('`engine.document_has_brand` is true with a project _brand.yaml', true,
        engine.document_has_brand, pandoc.Meta({}))
      os.remove(tmp .. '/_brand.yaml')
      pandoc.system.make_directory(tmp .. '/_brand')
      returns('`engine.document_has_brand` is true with a project _brand directory', true,
        engine.document_has_brand, pandoc.Meta({}))
      returns('`engine.document_has_brand` is false when the metadata sets brand to false', false,
        engine.document_has_brand, pandoc.Meta({ brand = false }))
      write(tmp .. '/_brand.yml', '')
      _G.quarto = { version = Version('1.12.4'), project = { directory = tmp } }
      returns('`engine.document_has_brand` is true with a project _brand.yml on Quarto 1', true,
        engine.document_has_brand, pandoc.Meta({}))
      _G.quarto = { version = Version('2.0.56'), project = { directory = tmp } }
      returns('`engine.document_has_brand` is false on Quarto 2 with a _brand.yml that no key names', false,
        engine.document_has_brand, pandoc.Meta({}))
      returns('`engine.document_has_brand` is true on Quarto 2 when the metadata sets brand', true,
        engine.document_has_brand, pandoc.Meta({ brand = '_brand.yml' }))
    end)
    _G.quarto = {}
    returns('`engine.document_has_brand` is false without a project directory', false,
      engine.document_has_brand, pandoc.Meta({}))

    -- pdf_engine and use_latex_package
    _G.quarto = { doc = {} }
    local pdf, pdf_reason = engine.pdf_engine()
    check(pdf == nil and pdf_reason == 'this Quarto has no quarto.doc.pdf_engine',
      '`engine.pdf_engine` gives nil and the reason without quarto.doc.pdf_engine', tostring(pdf_reason))
    local unset, set = pandoc.Meta({}), pandoc.Meta({ ['pdf-engine'] = pandoc.Inlines('pdflatex') })
    --- Call `engine.pdf_engine` with a `quarto` that gives `value`.
    local function pdf_engine_with(version, value, meta)
      _G.quarto = { version = version and Version(version), doc = { pdf_engine = function() return value end } }
      local name, why = engine.pdf_engine(meta)
      return string.format('%s/%s', name, why)
    end
    equal(pdf_engine_with('2.0.56', 'pdflatex', unset), 'lualatex/nil',
      '`engine.pdf_engine` gives the default engine of Quarto 2 when the document sets none')
    equal(pdf_engine_with('2.0.56', 'pdflatex', set), 'pdflatex/nil',
      '`engine.pdf_engine` keeps pdflatex on Quarto 2 when the document sets it')
    equal(pdf_engine_with('2.0.56', 'xelatex', pandoc.Meta({ ['pdf-engine'] = 'xelatex' })), 'xelatex/nil',
      '`engine.pdf_engine` keeps another engine on Quarto 2')
    equal(pdf_engine_with('2.0.56', 'pdflatex', nil), 'pdflatex/nil',
      '`engine.pdf_engine` gives the value of Quarto 2 as it is without metadata')
    equal(pdf_engine_with('1.12.4', 'pdflatex', unset), 'pdflatex/nil',
      '`engine.pdf_engine` gives the value of Quarto 1 as it is')
    equal(pdf_engine_with('99.9.9', 'pdflatex', unset), 'pdflatex/nil',
      '`engine.pdf_engine` gives the value of a Quarto 1 development build as it is')
    equal(pdf_engine_with(nil, 'pdflatex', unset), 'pdflatex/nil',
      '`engine.pdf_engine` gives the value as it is without a version')

    local package_call = {}
    _G.quarto = { doc = {
      use_latex_package = function(name, options) package_call = { name, options } end,
    } }
    local used, latex_reason = engine.use_latex_package('xcolor', 'dvipsnames')
    check(used == true and latex_reason == nil and package_call[1] == 'xcolor' and package_call[2] == 'dvipsnames',
      '`engine.use_latex_package` calls quarto.doc.use_latex_package when it exists')

    --- The header lines that Quarto 1 writes for a package.
    local function guarded(name, options)
      return '\\makeatletter\n\\@ifpackageloaded{' .. name .. '}{}{\\usepackage' .. options .. '{' .. name
        .. '}}\n\\makeatother'
    end
    local lines = {}
    _G.quarto = { doc = { include_text = function(where, text) lines[#lines + 1] = where .. '=' .. text end } }
    local previous_format = FORMAT
    FORMAT = 'pdf'
    used, latex_reason = engine.use_latex_package('ulem', 'normalem')
    check(used == true and latex_reason == nil and lines[1] == 'in-header=' .. guarded('ulem', '[normalem]'),
      '`engine.use_latex_package` adds the package with its options to the header', table.concat(lines, ' '))
    engine.use_latex_package('ulem', 'normalem')
    engine.use_latex_package('ulem')
    equal(#lines, 1, '`engine.use_latex_package` adds a package once, with the options of the first call')
    engine.use_latex_package('soul')
    equal(lines[2], 'in-header=' .. guarded('soul', ''), '`engine.use_latex_package` adds a package without options')
    FORMAT = 'html'
    used, latex_reason = engine.use_latex_package('tikz')
    check(used == true and latex_reason == nil and #lines == 2,
      '`engine.use_latex_package` adds nothing to a page that is not LaTeX', table.concat(lines, ' '))
    FORMAT = previous_format

    -- writes_source_code_classes
    returns('`engine.writes_source_code_classes` is true for the pandoc of Quarto 1', true,
      engine.writes_source_code_classes)
    returns('`engine.writes_source_code_classes` gives the same value on a second call', true,
      engine.writes_source_code_classes)
  end)
  _G.quarto = previous_quarto
  check(ok, 'the engine route checks ran without raising', err)
end

io.stdout:write('# git\n')

do
  local git = load_module('git')

  --- Check one remote address as git prints it, and with `.git`, a final
  --- slash, and both.
  local function parses(expected, address)
    for _, suffix in ipairs({ '', '.git', '/', '.git/' }) do
      returns(string.format('`git.parse_remote_url` reads %q', address .. suffix),
        expected, git.parse_remote_url, address .. suffix)
    end
  end

  parses('owner/repo', 'https://host.example/owner/repo')
  parses('owner/repo', 'https://user:placeholder@host.example/owner/repo')
  parses('owner/repo', 'git@host.example:owner/repo')
  parses('owner/repo', 'git@[2001:db8::1]:owner/repo')
  parses('owner/repo', 'ssh://git@host.example:2222/owner/repo')
  parses('owner/repo', 'git://host.example/owner/repo')
  parses('owner/owner.github.io', 'https://host.example/owner/owner.github.io')
  parses('owner/re.po', 'git@host.example:owner/re.po')
  parses('group/sub/project', 'https://host.example/group/sub/project')
  parses('group/sub/project', 'git@host.example:group/sub/project')

  --- @type string[] Addresses that name no repository on a host
  local refused = {
    '',
    '/srv/git/owner/repo',
    '../owner/repo',
    'owner/repo',
    'C:/git/owner/repo',
    'C:\\git\\owner\\repo',
    'file:///srv/git/owner/repo',
    'https://host.example/repo',
    'https://host.example/',
    'git@host.example:repo',
    'https://user:place/holder@host.example/owner/repo',
    'user:placeholder@host.example:owner/repo',
    'helper::https://host.example/owner/repo',
    'fatal: not a git repository',
  }
  for _, address in ipairs(refused) do
    returns(string.format('`git.parse_remote_url` gives nil for %q', address),
      nil, git.parse_remote_url, address)
  end
  returns('`git.parse_remote_url` gives nil for nil', nil, git.parse_remote_url, nil)
  returns('`git.parse_remote_url` ignores the line ending that git prints', 'owner/repo',
    git.parse_remote_url, 'https://host.example/owner/repo.git\r\n')
end

do
  -- Quarto 2 keeps the working directory of the process, so the tests run
  -- from this repository and check that the remote comes from the repository
  -- that holds the document instead.
  local git = load_module('git')
  local previous_quarto = _G.quarto
  local ok, err = pcall(function()
    pandoc.system.with_temporary_directory('git', function(tmp)
      local repo = tmp .. "/doc's repo"
      local plain = tmp .. '/no-repo'
      pandoc.system.make_directory(repo, true)
      pandoc.system.make_directory(plain, true)
      assert(os.execute('git -C ' .. quote(repo) .. ' init -q && git -C ' .. quote(repo)
        .. ' remote add origin https://github.com/example/doc-repo.git'), 'cannot create the test repository')

      _G.quarto = { doc = { input_file = repo .. '/doc.qmd' } }
      returns('`git.get_repository` reads the remote of the repository that holds the document',
        'example/doc-repo', git.get_repository)

      assert(os.execute('git -C ' .. quote(repo)
        .. ' remote set-url origin https://user:placeholder@host.example/owner/owner.github.io'),
        'cannot change the remote of the test repository')
      returns('`git.get_repository` keeps the credentials of the remote out of the name',
        'owner/owner.github.io', git.get_repository)

      _G.quarto = { doc = { input_file = plain .. '/doc.qmd' } }
      returns('`git.get_repository` gives nil for a document outside a repository',
        nil, git.get_repository)

      _G.quarto = { doc = { input_file = repo } }
      returns('`git.get_repository` gives nil when Quarto does not name the document',
        nil, git.get_repository)
    end)
  end)
  _G.quarto = previous_quarto
  check(ok, 'the git checks ran without raising', err)
end

io.stdout:write('# engine on both engines\n')

do
  --- Render a website (a root page and a page in `sub/`) and a single file
  --- with each engine on the PATH. A filter writes every engine value into the
  --- page, and the check compares them with the expected values and across
  --- the two engines.
  local filter = table.concat({
    "local engine = require(quarto.utils.resolve_path('_vendor/engine.lua'):gsub('%.lua$', ''))",
    'function Pandoc(doc)',
    '  local values = {',
    "    tostring(engine.project_repo_url(doc.meta)), tostring(engine.project_site_url(doc.meta)),",
    "    tostring(engine.project_kind(doc.meta)), tostring(engine.document_dir()),",
    "    tostring(engine.slide_level(doc.meta)), tostring(engine.is_output('html')),",
    '  }',
    "  doc.blocks:insert(pandoc.Para(pandoc.Str('ENGINE[' .. table.concat(values, '|') .. ']')))",
    '  return doc',
    'end',
  }, '\n') .. '\n'

  pandoc.system.with_temporary_directory('engine-both', function(tmp)
    local site = tmp .. '/site'
    local single = tmp .. '/single'
    for _, dir in ipairs({ site .. '/sub', site .. '/_vendor', single .. '/_vendor' }) do
      pandoc.system.make_directory(dir, true)
    end
    for _, dir in ipairs({ site, single }) do
      assert(os.execute('cp ' .. quote(here .. 'modules') .. '/*.lua ' .. quote(dir .. '/_vendor')),
        'cannot copy the modules into ' .. dir)
      write(dir .. '/engine-filter.lua', filter)
    end
    write(site .. '/_quarto.yml', 'project:\n  type: website\nwebsite:\n  title: Site\n'
      .. '  repo-url: https://github.com/example/site\n  site-url: https://example.org\n'
      .. 'filters:\n  - engine-filter.lua\n')
    write(site .. '/index.qmd', '---\ntitle: Root\n---\n\nRoot.\n')
    write(site .. '/sub/index.qmd', '---\ntitle: Sub\nfilters:\n  - ../engine-filter.lua\n---\n\nSub.\n')
    write(single .. '/doc.qmd', '---\ntitle: Single\nformat: html\nfilters:\n  - engine-filter.lua\n---\n\nSingle.\n')

    --- The values of one page, with the document directory made relative to `tmp`.
    local function values(path)
      local raw = read(path):match('ENGINE%[(.-)%]')
      if raw == nil then
        return nil
      end
      local parts = {}
      for part in (raw .. '|'):gmatch('(.-)|') do
        parts[#parts + 1] = part
      end
      parts[4] = (parts[4]:gsub('^.*/engine%-both[^/]*', ''))
      return table.concat(parts, '|')
    end

    local expected = {
      root = 'https://github.com/example/site|https://example.org|website|/site|2|true',
      sub = 'https://github.com/example/site|https://example.org|website|/site/sub|2|true',
      single = 'nil|nil|nil|/single|2|true',
    }
    local seen = {}
    for _, engine_name in ipairs({ 'quarto', 'q2' }) do
      if os.execute(engine_name .. ' --version > /dev/null 2>&1') then
        os.execute('cd ' .. quote(site) .. ' && ' .. engine_name .. ' render > render-' .. engine_name .. '.log 2>&1')
        os.execute('cd ' .. quote(single) .. ' && ' .. engine_name .. ' render doc.qmd > render-' .. engine_name .. '.log 2>&1')
        local got = {
          root = values(site .. '/_site/index.html'),
          sub = values(site .. '/_site/sub/index.html'),
          single = values(single .. '/doc.html'),
        }
        for _, page in ipairs({ 'root', 'sub', 'single' }) do
          check(got[page] == expected[page],
            string.format('%s gives the expected engine values on the %s page', engine_name, page),
            string.format('expected %s; got %s; log: %s', expected[page], tostring(got[page]),
              read((page == 'single' and single or site) .. '/render-' .. engine_name .. '.log'):sub(-400)))
        end
        seen[engine_name] = got
      else
        io.stdout:write('skip ', engine_name, ' engine values: ', engine_name, ' is not on the PATH\n')
      end
    end
    if seen.quarto and seen.q2 then
      for _, page in ipairs({ 'root', 'sub', 'single' }) do
        check(seen.quarto[page] == seen.q2[page],
          'quarto and q2 give the same engine values on the ' .. page .. ' page',
          string.format('quarto %s; q2 %s', tostring(seen.quarto[page]), tostring(seen.q2[page])))
      end
    end
  end)
end

io.stdout:write('# document directory on both engines\n')

do
  --- Render a page in a subdirectory of a project, and a single file from the
  --- folder above it, with each engine on the PATH. One filter before `quarto`
  --- and one after it write the document directory to a file, because a Word
  --- document is not text.
  pandoc.system.with_temporary_directory('document-dir', function(tmp)
    local project, single = tmp .. '/project', tmp .. '/single'
    local page = '---\ntitle: Page\nfilters:\n  - before.lua\n  - quarto\n  - after.lua\n---\n\nText.\n'
    for _, dir in ipairs({ project .. '/sub', single .. '/deep' }) do
      pandoc.system.make_directory(dir .. '/_vendor', true)
      assert(os.execute('cp ' .. quote(here .. 'modules') .. '/*.lua ' .. quote(dir .. '/_vendor')),
        'cannot copy the modules into ' .. dir)
      for _, stage in ipairs({ 'before', 'after' }) do
        write(dir .. '/' .. stage .. '.lua', table.concat({
          "local engine = require(quarto.utils.resolve_path('_vendor/engine.lua'):gsub('%.lua$', ''))",
          'function Pandoc()',
          string.format('  local handle = assert(io.open(%q, "w"))', tmp .. '/' .. stage .. '.txt'),
          '  handle:write(tostring((engine.document_dir())))',
          '  handle:close()',
          'end',
        }, '\n') .. '\n')
      end
      write(dir .. '/doc.qmd', page)
    end
    write(project .. '/_quarto.yml', 'project:\n  type: default\n')

    for _, engine_name in ipairs({ 'quarto', 'q2' }) do
      for _, format in ipairs({ 'html', 'typst', 'docx' }) do
        -- Quarto 2 needs a Pandoc and a Typst of its own for these formats.
        local needs = engine_name .. ' --version'
        if engine_name == 'q2' and format ~= 'html' then
          needs = needs .. ' && pandoc --version' .. (format == 'typst' and ' && typst --version' or '')
        end
        if os.execute('{ ' .. needs .. '; } > /dev/null 2>&1') then
          for _, case in ipairs({ { project, 'sub' }, { single, 'deep' } }) do
            os.remove(tmp .. '/before.txt')
            os.remove(tmp .. '/after.txt')
            os.execute('cd ' .. quote(case[1]) .. ' && ' .. engine_name .. ' render ' .. case[2] .. '/doc.qmd --to '
              .. format .. ' < /dev/null > ' .. quote(tmp .. '/render.log') .. ' 2>&1')
            local expected = pandoc.path.filename(case[1]) .. '/' .. case[2]
            for _, stage in ipairs({ 'before', 'after' }) do
              local got = read(tmp .. '/' .. stage .. '.txt'):gsub('^.*/document%-dir[^/]*/', '')
              check(got == expected, string.format('%s gives %s as the document directory %s `quarto` in %s',
                engine_name, expected, stage, format), string.format('got %q; log: %s', got, read(tmp .. '/render.log'):sub(-400)))
            end
          end
        else
          io.stdout:write('skip ', engine_name, ' document directory in ', format, ': not on the PATH: ', needs, '\n')
        end
      end
    end
  end)
end

io.stdout:write('# engine routes on both engines\n')

do
  --- Render one page of a project that has a `_brand.yml` with each engine on
  --- the PATH. A filter calls each route, writes the results into the page as
  --- `data-` attributes, and registers a dependency with a `head` and a
  --- bundled file.
  local filter = table.concat({
    "local engine = require(quarto.utils.resolve_path('_vendor/engine.lua'):gsub('%.lua$', ''))",
    'function Pandoc(doc)',
    "  local blocks, blocks_reason = engine.string_to_blocks('*a*')",
    "  local dep, place = engine.bundle_resources({ name = 'routes', version = '1.0.0',",
    "    scripts = { 'routes.js' }, head = '<script id=\"routes-head\"></script>' }, { 'chime.mp3' })",
    '  engine.add_html_dependency(dep)',
    "  engine.add_format_resource('chime.mp3')",
    '  local brand, brand_reason = engine.brand()',
    '  local pdf, pdf_reason = engine.pdf_engine(doc.meta)',
    "  local used, latex_reason = engine.use_latex_package('xcolor')",
    '  local first = blocks[1]',
    '  local values = {',
    "    blocks = first.t .. '/' .. first.content[1].t,",
    "    ['blocks-reason'] = tostring(blocks_reason),",
    '    place = place,',
    '    brand = type(brand),',
    "    ['brand-reason'] = tostring(brand_reason),",
    "    ['has-brand'] = tostring(engine.document_has_brand(doc.meta)),",
    "    ['pdf-reason'] = tostring(pdf_reason),",
    "    latex = tostring(used) .. '/' .. tostring(latex_reason),",
    "    version = tostring(engine.version_list(quarto.version)[1]),",
    "    classes = tostring(engine.writes_source_code_classes()),",
    '  }',
    "  doc.blocks:insert(pandoc.Div(pandoc.Para('routes'), pandoc.Attr('routes', {}, values)))",
    "  doc.blocks:insert(engine.decorated_code_block(pandoc.CodeBlock('print(1)'), 'routes-file.py'))",
    '  return doc',
    'end',
  }, '\n') .. '\n'

  pandoc.system.with_temporary_directory('engine-routes', function(tmp)
    -- The filter and its files sit in their own directory, as in an
    -- extension: Quarto 1 refuses to copy a format resource onto itself.
    local filter_dir = tmp .. '/filter'
    pandoc.system.make_directory(filter_dir .. '/_vendor', true)
    assert(os.execute('cp ' .. quote(here .. 'modules') .. '/*.lua ' .. quote(filter_dir .. '/_vendor')),
      'cannot copy the modules into ' .. filter_dir)
    write(filter_dir .. '/routes-filter.lua', filter)
    write(filter_dir .. '/routes.js', '')
    write(filter_dir .. '/chime.mp3', '')
    write(tmp .. '/_brand.yml', 'color:\n  primary: "#336699"\n')
    write(tmp .. '/_quarto.yml', 'project:\n  type: default\n')
    write(tmp .. '/doc.qmd',
      '---\ntitle: Routes\nformat: html\nfilters:\n  - filter/routes-filter.lua\n---\n\nRoutes.\n')
    write(tmp .. '/no-brand.qmd',
      '---\ntitle: No brand\nformat: html\nbrand: false\nfilters:\n  - filter/routes-filter.lua\n---\n\nNo brand.\n')

    --- Tell whether a file exists.
    local function exists(path)
      local handle = io.open(path, 'r')
      if handle then
        handle:close()
      end
      return handle ~= nil
    end

    local blocks_reason = 'Quarto constructs in the source are not processed by this Quarto'
    local expected = {
      quarto = {
        blocks = 'Para/Emph', ['blocks-reason'] = 'nil', place = 'document', brand = 'table',
        ['brand-reason'] = 'nil', ['has-brand'] = 'true', ['pdf-reason'] = 'nil', latex = 'true/nil',
        classes = 'true',
      },
      q2 = {
        blocks = 'Para/Emph', ['blocks-reason'] = blocks_reason, place = 'dependency', brand = 'table',
        ['brand-reason'] = 'nil', ['has-brand'] = 'false',
        ['pdf-reason'] = 'nil', latex = 'true/nil', version = '2', classes = 'false',
      },
    }

    local keys = {}
    for key in pairs(expected.q2) do
      keys[#keys + 1] = key
    end
    table.sort(keys)

    for _, engine_name in ipairs({ 'quarto', 'q2' }) do
      if os.execute(engine_name .. ' --version > /dev/null 2>&1') then
        if engine_name == 'q2' and not q2_since('2.0.56-nightly') then
          expected.q2['pdf-reason'] = 'this Quarto has no quarto.doc.pdf_engine'
        end
        if engine_name == 'q2' and not q2_since('2.0.56') then
          expected.q2.brand = 'nil'
          expected.q2['brand-reason'] = 'this Quarto exposes no brand to Lua'
        end
        for _, output in ipairs({ 'doc.html', 'no-brand.html', 'chime.mp3' }) do
          os.remove(tmp .. '/' .. output)
        end
        os.execute('rm -rf ' .. quote(tmp .. '/doc_files') .. ' ' .. quote(tmp .. '/no-brand_files'))
        os.execute('cd ' .. quote(tmp) .. ' && ' .. engine_name
          .. ' render doc.qmd --to html < /dev/null > render.log 2>&1')
        local page, log = read(tmp .. '/doc.html'), read(tmp .. '/render.log')
        local tail = log:sub(-400)
        local tag = page:match('<div[^>]-id="routes"[^>]*>') or ''
        for _, key in ipairs(keys) do
          local value = expected[engine_name][key]
          if value ~= nil then
            local got = tag:match('data%-' .. key:gsub('%-', '%%-') .. '="(.-)"')
            check(got == value, string.format('%s gives %s for the %s route value', engine_name, value, key),
              string.format('got %s; log: %s', tostring(got), tail))
          end
        end
        local head = page:match('<head>(.-)</head>') or ''
        check(head:find('id="routes-head"', 1, true) ~= nil,
          engine_name .. ' puts the dependency head inside <head>', tail)
        check(page ~= '' and page:find('usepackage', 1, true) == nil,
          engine_name .. ' puts no LaTeX package in an HTML page', tail)
        check(page:find('routes.js', 1, true) ~= nil, engine_name .. ' links the dependency script', tail)
        check(page:find('routes-file.py', 1, true) ~= nil,
          engine_name .. ' shows the file name of the decorated code block', tail)
        os.execute('cd ' .. quote(tmp) .. ' && ' .. engine_name
          .. ' render no-brand.qmd --to html < /dev/null > render-no-brand.log 2>&1')
        local no_brand_page = read(tmp .. '/no-brand.html')
        local no_brand_log = read(tmp .. '/render-no-brand.log')
        if engine_name == 'quarto' then
          local no_brand = no_brand_page:match('<div[^>]-id="routes"[^>]*>') or ''
          equal(no_brand:match('data%-has%-brand="(.-)"'), 'false',
            'quarto gives false for has-brand when the document sets brand: false')
        else
          -- q2 2.0.53 rejects `brand: false` with Q-14-1 and writes no page.
          check(no_brand_page == '' and no_brand_log:find('Q-14-1', 1, true) ~= nil,
            'q2 stops the render with Q-14-1 when the document sets brand: false', no_brand_log:sub(-400))
        end
        if engine_name == 'quarto' then
          local major = tag:match('data%-version="(.-)"')
          check(major == '1' or major == '99', 'quarto gives a Quarto 1 major version from engine.version_list',
            tostring(major))
          check(exists(tmp .. '/chime.mp3'), 'quarto copies the format resource beside the document', tail)
        else
          check(log:find('Q-11-1', 1, true) == nil, 'q2 gives no Q-11-1 warning for the dependency head', tail)
          local libs = tmp .. '/doc_files/libs/routes/1.0.0/'
          check(exists(libs .. 'routes.js') and exists(libs .. 'chime.mp3'),
            'q2 copies the bundled file beside the dependency script', tail)
        end
      else
        io.stdout:write('skip ', engine_name, ' engine route values: ', engine_name, ' is not on the PATH\n')
      end
    end
  end)
end

io.stdout:write('# schema-check\n')

do
  -- The module reports through `logging`, reads `_schema.yml` through
  -- `quarto.utils.resolve_path`, and takes its validator as an argument. The
  -- first two are stood in for here, and the third is a stub, so the checks
  -- below need neither a render nor a schema file on disk.
  local check_mod = modules['schema-check']

  --- Messages the module reported, in order, with the level it chose.
  local recorded = {}

  local previous_quarto = _G.quarto
  local previous_exit = os.exit
  local previous_getenv = os.getenv

  -- Strict mode stays off here whatever the shell exports, so only
  -- `strict_checker` turns it on.
  os.getenv = function(name)
    if name == 'QUARTO_SCHEMA_STRICT' then return nil end
    return previous_getenv(name)
  end

  --- Records an `os.exit` call rather than ending the run, so that a module
  --- which stops a render is a failed check instead of a truncated report.
  local exits = 0

  local function install_stubs()
    recorded = {}
    _G.quarto = {
      log = {
        error = function(m) recorded[#recorded + 1] = { level = 'error', message = m } end,
        warning = function(m) recorded[#recorded + 1] = { level = 'warning', message = m } end,
        output = function(m) recorded[#recorded + 1] = { level = 'output', message = m } end,
        debug = function(m) recorded[#recorded + 1] = { level = 'debug', message = m } end,
      },
      utils = {
        resolve_path = function(path) return path end,
      },
    }
  end

  --- A validator with the three functions the module calls, plus the option
  --- extraction it needs to read a document. `spec` decides what each returns.
  --- @param spec table {err, schema, provided, valid, errors, warnings, defaults, call}
  local function stub_validator(spec)
    return {
      -- The path is kept so a check can read where the module went looking,
      -- which is the whole of what the schema path argument decides.
      load_schema = function(path)
        spec.schema_path = path
        return spec.schema, spec.err
      end,
      -- The arguments are kept so a check can read which block the module
      -- asked for, which the schema's `optionsKey` decides.
      extract_meta_options = function(meta, name, options_key)
        spec.extract_args = { meta, name, options_key }
        return spec.provided or {}
      end,
      validate = function(values, _, options)
        -- The module resolves the defaults with a second pass over an empty
        -- table, which the real validator answers with the declared defaults
        -- alone. The two passes are told apart by that empty table.
        if next(values) == nil and options ~= nil and options.unknown == 'ignore' then
          return true, {}, {}, spec.defaults or {}
        end
        return spec.valid ~= false, spec.errors or {}, spec.warnings or {}, spec.merged or {}
      end,
      -- The module discards the first return here, unlike on the options pass,
      -- where `valid` gates whether the errors are reported at all. A finding
      -- about a call is reported whatever the verdict. So
      -- `spec.call` carries no `valid`: setting one would say nothing.
      validate_shortcode = function(name, args, kwargs, entry)
        -- Kept so a check can read what the module handed over, not only what
        -- it did with the answer.
        spec.seen = { name = name, args = args, kwargs = kwargs, entry = entry }
        local call = spec.call or {}
        return true, call.errors or {}, call.warnings or {},
          { arguments = {}, attributes = {} }
      end,
      -- Stands in for the real function closely enough for the module's own
      -- job, which is deciding what to call and in what order. `spec.groups`
      -- names the groups the schema declares; a group absent from it hands the
      -- input straight back, which is what the real one does with no
      -- descriptors. Each declared group applies its own map of replacements,
      -- so a check can read whether the second pass saw the first pass's work.
      validate_attributes = function(attributes, group, _)
        spec.attr_calls = spec.attr_calls or {}
        spec.attr_calls[#spec.attr_calls + 1] = { group = group, input = attributes }
        local declared = (spec.groups or {})[group]
        if declared == nil then
          return true, {}, {}, attributes
        end
        local merged = {}
        for key, value in pairs(attributes or {}) do merged[key] = value end
        -- One map stands in for both of the real function's effects, since a
        -- coerced value and an applied default are the same thing here: a key
        -- the group decides the value of.
        for key, value in pairs(declared.resolve or {}) do merged[key] = value end
        return #(declared.errors or {}) == 0, declared.errors or {}, declared.warnings or {}, merged
      end,
      -- `spec.formats` names the format groups the schema declares, each with
      -- what it resolves to and what it found. A group absent from it answers
      -- an empty table, which is what the real one does with no descriptors.
      validate_format = function(meta, format, _)
        spec.format_calls = spec.format_calls or {}
        spec.format_calls[#spec.format_calls + 1] = { format = format, meta = meta }
        local declared = (spec.formats or {})[format]
        if declared == nil then
          return true, {}, {}, {}
        end
        return #(declared.errors or {}) == 0, declared.errors or {}, declared.warnings or {},
          declared.merged or {}
      end,
      -- `spec.languages` names the cell languages the schema declares, each
      -- with what it resolves to and what it found. A language absent from it
      -- hands the options straight back, which is what the real one does with
      -- an undeclared language.
      validate_cells = function(options, language, schema)
        spec.cell_calls = spec.cell_calls or {}
        spec.cell_calls[#spec.cell_calls + 1] = { options = options, language = language, schema = schema }
        local declared = (spec.languages or {})[language]
        if declared == nil then
          return true, {}, {}, options
        end
        return #(declared.errors or {}) == 0, declared.errors or {}, declared.warnings or {},
          declared.merged or {}
      end,
      -- `spec.element` holds what the one element check finds and resolves to.
      validate_element = function(element_type, classes, identifier, attributes, schema)
        spec.element_calls = spec.element_calls or {}
        spec.element_calls[#spec.element_calls + 1] = {
          element_type = element_type, classes = classes, identifier = identifier,
          attributes = attributes, schema = schema,
        }
        local declared = spec.element or {}
        return #(declared.errors or {}) == 0, declared.errors or {}, declared.warnings or {},
          declared.merged or attributes, {}
      end,
    }
  end

  --- The one shortcode entry every call check below is made against.
  local ICONIFY_ENTRY = {
    arguments = {
      { name = 'icon', required = true, examples = { 'fa6-brands:github' } },
    },
    attributes = {
      size = { type = 'string' },
    },
  }

  local function schema_with(options, shortcodes)
    return { options = options or {}, shortcodes = shortcodes or {} }
  end

  os.exit = function() exits = exits + 1 end

  -- An unreadable schema is reported once, and the checker then does nothing.
  do
    install_stubs()
    local ok, checker = pcall(check_mod.new,
      stub_validator({ err = 'Could not open schema file: _schema.yml' }), 'demo')
    check(ok, 'an unreadable schema does not raise', not ok and tostring(checker) or nil)
    if ok then
      equal(#recorded, 1, 'an unreadable schema is reported once')
      equal(recorded[1] and recorded[1].level, 'warning', 'an unreadable schema is a warning')
      equal(recorded[1] and recorded[1].message,
        '[demo] Could not open schema file: _schema.yml',
        'the validator message is reported unchanged, with the extension name')

      local defaults_ok, defaults, resolved = pcall(checker.options, checker, {})
      check(defaults_ok and type(defaults) == 'table' and next(defaults) == nil,
        'without a schema `options` returns an empty table',
        defaults_ok and tostring(defaults) or ('raised: ' .. tostring(defaults)))
      equal(resolved, nil, 'without a schema `options` resolves nothing')

      local call_ok, err = pcall(checker.call, checker, 'iconify', {}, {})
      check(call_ok, 'without a schema `call` does not raise',
        not call_ok and tostring(err) or nil)
      equal(#recorded, 1, 'without a schema nothing further is reported')
    end
  end

  -- Where the schema is read from. `resolve_path` answers relative to the
  -- entry point that is running, so an extension whose entry points sit in a
  -- subdirectory never finds a schema named `_schema.yml`. The third argument
  -- names the file instead, and its absence has to leave every existing two
  -- argument caller reading exactly what it read before.
  do
    install_stubs()
    local spec = { schema = schema_with({}) }
    check_mod.new(stub_validator(spec), 'demo')
    equal(spec.schema_path, '_schema.yml', 'two arguments still read `_schema.yml`')
    equal(#recorded, 0, 'two arguments report nothing')
  end

  do
    install_stubs()
    local spec = { schema = schema_with({}) }
    check_mod.new(stub_validator(spec), 'demo', '../_schema.yml')
    equal(spec.schema_path, '../_schema.yml', 'a third argument names the schema to read')
    equal(#recorded, 0, 'a third argument reports nothing')
  end

  -- The given path is resolved the same way the default is, so a caller writes
  -- a path relative to its own entry point rather than an absolute one. The
  -- stub above answers `resolve_path` with the path unchanged, which cannot
  -- tell a resolved path from one passed straight through.
  do
    install_stubs()
    _G.quarto.utils.resolve_path = function(path)
      return '/project/_extensions/demo/filters/' .. path
    end
    local spec = { schema = schema_with({}) }
    check_mod.new(stub_validator(spec), 'demo', '../_schema.yml')
    equal(spec.schema_path, '/project/_extensions/demo/filters/../_schema.yml',
      'the given path is resolved before it is read')
  end

  -- A path that names nothing is the finding an unreadable `_schema.yml`
  -- already is: reported once, and the checker then does nothing.
  do
    install_stubs()
    local spec = { err = 'Could not open schema file: ../_schema.yml' }
    local checker = check_mod.new(stub_validator(spec), 'demo', '../_schema.yml')
    equal(spec.schema_path, '../_schema.yml',
      'a schema that cannot be read was looked for at the given path')
    equal(#recorded, 1, 'a schema absent from the given path is reported once')
    equal(recorded[1] and recorded[1].level, 'warning',
      'a schema absent from the given path is a warning')
    equal(recorded[1] and recorded[1].message,
      '[demo] Could not open schema file: ../_schema.yml',
      'the validator message names the path it was given')

    local defaults, resolved = checker:options({})
    check(type(defaults) == 'table' and next(defaults) == nil,
      'a checker built on a missing path returns an empty defaults table', tostring(defaults))
    equal(resolved, nil, 'a checker built on a missing path resolves nothing')
    checker:call('iconify', {}, {})
    equal(#recorded, 1, 'a checker built on a missing path reports nothing further')
  end

  -- `options` hands back what the schema declares as its defaults.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({ set = { type = 'string', default = 'octicon' } }),
      defaults = { set = 'octicon' },
    }), 'demo')
    local defaults = checker:options({})
    equal(defaults.set, 'octicon', '`options` returns the resolved defaults')
    equal(#recorded, 0, 'a valid configuration reports nothing')
  end

  -- The configuration is checked once per render, so an extension may ask for
  -- the defaults on every shortcode without filling the log. The stub reports
  -- a finding on every pass, so a second check would show as a second message.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({ set = { type = 'string', default = 'octicon' } }),
      provided = { bogus = 'x' },
      warnings = { 'bogus: is not a recognised key and was ignored.' },
      defaults = { set = 'octicon' },
    }), 'demo')

    local first = checker:options({})
    equal(first.set, 'octicon', '`options` returns the defaults on the first call')
    equal(#recorded, 1, 'the first call reports what it finds')

    local again = checker:options({})
    equal(again.set, 'octicon', '`options` returns the same defaults when asked again')
    equal(#recorded, 1, '`options` checks the configuration once per render')
  end

  -- The single check is what the `meta` of a later call is traded for, and the
  -- trade has to be visible rather than assumed. Quarto hands a shortcode a new
  -- metadata table on every call holding the same content, so a checker that
  -- honoured the later argument would repeat every finding once per shortcode.
  -- The validator here records what it was handed and answers from it, so a
  -- checker that read the second metadata would come back with `fontawesome`
  -- rather than with a table the stub would have returned either way.
  do
    install_stubs()
    local spec = {
      schema = schema_with({ set = { type = 'string', default = 'octicon' } }),
      provided = { bogus = 'x' },
      warnings = { 'bogus: is not a recognised key and was ignored.' },
    }
    local validator = stub_validator(spec)
    local handed = {}
    validator.extract_meta_options = function(meta)
      handed[#handed + 1] = meta
      spec.defaults = { set = meta.extensions.demo.set }
      return spec.provided
    end
    local checker = check_mod.new(validator, 'demo')

    local first_meta = { extensions = { demo = { set = 'octicon' } } }
    local second_meta = { extensions = { demo = { set = 'fontawesome' } } }

    local first = checker:options(first_meta)
    equal(#handed, 1, 'the first call reads the metadata it is given')
    check(handed[1] == first_meta, 'the first call hands the validator its own metadata',
      tostring(handed[1]))
    equal(first.set, 'octicon', 'the first call answers from the metadata it read')

    local later = checker:options(second_meta)
    equal(#handed, 1, 'a later call never reads the metadata it is given')
    equal(later.set, 'octicon', 'a later call returns what the first call resolved')
    equal(#recorded, 1, 'a later call reports nothing about the metadata it is given')
  end

  -- The defaults are handed over as a copy. This module is vendored into many
  -- extensions, and it publishes the defaults on a convenient path, so a
  -- caller writing a computed fallback into what it received is an easy and
  -- quiet mistake. The write must stay with the caller that made it.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({ set = { type = 'string', default = 'octicon' } }),
      defaults = { set = 'octicon' },
    }), 'demo')

    local first = checker:options({})
    first.set = 'poisoned'
    first.added = 'poisoned'

    local second, resolved = checker:options({})
    check(second ~= first, 'each call returns its own defaults table',
      'the same table came back twice')
    equal(second.set, 'octicon', 'writing to the returned defaults leaves the checker unchanged')
    equal(second.added, nil, 'a key added to the returned defaults does not reach the checker')
    equal(resolved.defaults.set, 'octicon', 'the resolved defaults are unchanged as well')
  end

  -- A default is not always a scalar. One extension in the fleet declares
  -- `default: []` for an array option, and another a mapping default, so the
  -- copy has to go all the way down. A caller inserting into the array it
  -- received must not change what the checker holds.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({
        ['page-exclude'] = { type = 'array', default = {} },
        ['slide-change-cue'] = { type = 'object', default = { visual = true } },
      }),
      defaults = {
        ['page-exclude'] = { '/drafts/*' },
        ['slide-change-cue'] = { visual = true, audio = false },
      },
    }), 'demo')

    local first = checker:options({})
    table.insert(first['page-exclude'], 'poisoned')
    first['slide-change-cue'].visual = 'poisoned'

    local second, resolved = checker:options({})
    check(second['page-exclude'] ~= first['page-exclude'],
      'each call returns its own array default', 'the same array came back twice')
    equal(#second['page-exclude'], 1,
      'inserting into a returned array leaves the checker unchanged')
    equal(second['page-exclude'][1], '/drafts/*', 'the array default keeps its own entry')
    equal(second['slide-change-cue'].visual, true,
      'writing into a returned mapping default leaves the checker unchanged')
    equal(resolved.defaults['page-exclude'][1], '/drafts/*',
      "the checker's own array default is unchanged")
    equal(#resolved.defaults['page-exclude'], 1,
      "the checker's own array default gained no entry")
  end

  -- The recursion is unbounded, not one level below the top container. The
  -- two defaults above both sit one level down and hold scalars, so they
  -- cannot tell "recurse once more" from "recurse all the way".
  --
  -- Nothing in the fleet nests a default three deep today, so this covers the
  -- format rather than a schema in play. That is deliberate, and it is the
  -- same argument that settled the depth: the vocabulary allows an array of
  -- objects whose properties are objects, so the shape is reachable by a
  -- schema nobody has written yet.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({ entries = { type = 'array' } }),
      defaults = {
        entries = { { name = 'first', options = { colour = 'blue' } } },
      },
    }), 'demo')

    local first = checker:options({})
    first.entries[1].name = 'poisoned'
    first.entries[1].options.colour = 'poisoned'

    local second, resolved = checker:options({})
    check(second.entries[1] ~= first.entries[1],
      'each call returns its own array element', 'the same element came back twice')
    check(second.entries[1].options ~= first.entries[1].options,
      'each call returns its own nested mapping', 'the same mapping came back twice')
    equal(second.entries[1].name, 'first',
      'a write two levels down leaves the checker unchanged')
    equal(second.entries[1].options.colour, 'blue',
      'a write three levels down leaves the checker unchanged')
    equal(resolved.defaults.entries[1].options.colour, 'blue',
      "the checker's own value three levels down is unchanged")
  end

  -- The validator is injected from an independent source, so a schema without
  -- every section this module reads must not end the render.
  do
    install_stubs()
    local ok, err = pcall(function()
      local checker = check_mod.new(stub_validator({ schema = {} }), 'demo')
      checker:options({})
      checker:call('iconify', {}, {})
    end)
    check(ok, 'a schema with no sections does not raise', not ok and tostring(err) or nil)
  end

  -- An option the schema rejects is reported: it names a value the extension
  -- cannot use, and the author has to correct it.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({ inline = { type = 'boolean' } }),
      provided = { inline = 'sometimes' },
      valid = false,
      errors = { 'inline: must be of type "boolean", got "string".' },
      defaults = {},
    }), 'demo')
    checker:options({})
    equal(#recorded, 1, 'a rejected option is reported once')
    equal(recorded[1] and recorded[1].level, 'warning', 'a rejected option is a warning')
    equal(recorded[1] and recorded[1].message,
      '[demo] inline: must be of type "boolean", got "string".',
      'the rejected option message is reported unchanged')
  end

  -- The second return carries what the document set as well as what it
  -- resolved to. An extension needs `provided` to tell a value the author
  -- wrote from a key they never set, which no default can answer: a default is
  -- always present once declared, so `merged` alone cannot tell the two apart.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({
        inline = { type = 'boolean', default = true },
        set = { type = 'string', default = 'octicon' },
      }),
      provided = { inline = false },
      merged = { inline = false, set = 'octicon' },
      defaults = { inline = true, set = 'octicon' },
    }), 'demo')

    local defaults, resolved = checker:options({})
    equal(defaults.inline, true, '`options` still returns the defaults first')
    check(type(resolved) == 'table', '`options` returns a resolved table second',
      tostring(resolved))
    equal(resolved.defaults.inline, true, 'the resolved table carries the defaults')
    equal(resolved.merged.inline, false, 'the resolved table carries the merged values')
    equal(resolved.provided.inline, false, '`provided` holds a value the document wrote')
    equal(resolved.provided.set, nil, '`provided` omits a key the document never set')

    -- Without `provided` these two cases are the same table entry, which is
    -- the fault this return exists to prevent.
    check(resolved.provided.inline ~= nil and resolved.provided.set == nil,
      '`provided` tells a written value from an absent key',
      string.format('inline=%s set=%s', tostring(resolved.provided.inline),
        tostring(resolved.provided.set)))
    equal(resolved.merged.set, 'octicon',
      'an absent key still resolves to its default in `merged`')

    local again_defaults, again_resolved = checker:options({})
    equal(again_defaults.inline, true, 'the cached call returns the same defaults')
    check(again_resolved == resolved, 'the cached call returns the same resolved table',
      tostring(again_resolved))
  end

  -- Reading one option. Every extension needs the value of a single key, and
  -- before this each one read the document itself and decided what counted as
  -- true. Six different answers reached the fleet, none of them the schema's,
  -- so `enabled: no` turned a filter off in one extension and left it on in
  -- another. This reads what the validator resolved, so the schema is the only
  -- answer, and a key the document never set resolves to its declared default.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({
        enabled = { type = 'boolean', default = true },
        set = { type = 'string', default = 'octicon' },
      }),
      provided = { enabled = 'no' },
      merged = { enabled = false, set = 'octicon' },
      defaults = { enabled = true, set = 'octicon' },
    }), 'demo')

    checker:options({})
    equal(checker:option('enabled'), false,
      '`option` returns what the validator resolved, not what the document wrote')
    equal(checker:option('set'), 'octicon',
      '`option` returns the declared default for a key the document never set')
    equal(checker:option('absent'), nil, '`option` returns nil for a key no schema declares')
    equal(#recorded, 0, '`option` reports nothing about a key it can answer')
  end

  -- `option` before `options` is a fault in the extension, not in the document.
  -- It cannot answer, and answering nil in silence is the same quiet wrong
  -- value this whole path exists to stop, so it says so once.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({ enabled = { type = 'boolean', default = true } }),
      merged = { enabled = false },
      defaults = { enabled = true },
    }), 'demo')

    equal(checker:option('enabled'), nil, '`option` before `options` answers nothing')
    equal(#recorded, 1, '`option` before `options` is reported once')
    equal(recorded[1] and recorded[1].level, 'warning',
      '`option` before `options` is a warning, because the caller gets no value')
    equal(recorded[1] and recorded[1].message,
      '[demo] schema-check: `option("enabled")` was called before `options`',
      'the message names the key and the call that was missed')
  end

  -- A key that is not a string is the typo `option(meta)` makes, next to
  -- `options(meta)` one letter away. It is reported rather than indexed, so the
  -- mistake shows up instead of resolving to nil.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({ enabled = { type = 'boolean', default = true } }),
      merged = { enabled = false },
      defaults = { enabled = true },
    }), 'demo')
    checker:options({})

    equal(checker:option({}), nil, '`option` given a table answers nothing')
    equal(#recorded, 1, '`option` given a table is reported once')
    equal(recorded[1] and recorded[1].level, 'warning', 'a key that is not a string is a warning')
    check(recorded[1] and recorded[1].message:find('must be a string', 1, true) ~= nil,
      'the message says a key must be a string',
      recorded[1] and recorded[1].message or 'nothing was reported')
  end

  -- Without a schema there is nothing to resolve against, and the checker has
  -- already said so once. A second message per key read would bury it.
  do
    install_stubs()
    local checker = check_mod.new(
      stub_validator({ err = 'Could not open schema file: _schema.yml' }), 'demo')
    checker:options({})
    equal(checker:option('enabled'), nil, 'without a schema `option` answers nothing')
    equal(#recorded, 1, 'without a schema `option` reports nothing further')
  end

  -- Where the options are read from. A schema that names `optionsKey` keeps
  -- its options under that top-level key rather than under
  -- `extensions.<name>`, and the validator reads whichever key it is handed.
  do
    install_stubs()
    local schema = schema_with({ enabled = { type = 'boolean', default = true } })
    schema.optionsKey = 'revealjs-demo'
    local spec = { schema = schema }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    checker:options({})
    equal(spec.extract_args and spec.extract_args[3], 'revealjs-demo',
      'options passes the schema optionsKey')
    equal(spec.extract_args and spec.extract_args[2], 'demo',
      'options still passes the extension name beside optionsKey')
  end

  do
    install_stubs()
    local spec = { schema = schema_with({ enabled = { type = 'boolean', default = true } }) }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    checker:options({})
    check(spec.extract_args ~= nil and spec.extract_args[3] == nil,
      'options passes nil without optionsKey',
      spec.extract_args and tostring(spec.extract_args[3]) or 'extract_meta_options was not called')
  end

  -- A document written before the move to `optionsKey` still holds its
  -- options under `extensions.<name>`. The validator no longer reads them, so
  -- the checker says once which key it reads instead.
  local function warnings_of(list)
    local found = {}
    for _, entry in ipairs(list) do
      if entry.level == 'warning' then found[#found + 1] = entry.message end
    end
    return found
  end

  do
    install_stubs()
    local schema = schema_with({ enabled = { type = 'boolean', default = true } })
    schema.optionsKey = 'revealjs-demo'
    local checker = check_mod.new(stub_validator({ schema = schema }), 'demo')
    checker:options({ extensions = { demo = { enabled = false } } })
    local found = warnings_of(recorded)
    equal(#found, 1, 'an extensions.<name> block beside optionsKey gives one warning')
    check(found[1] ~= nil and found[1]:find('extensions.demo', 1, true) ~= nil
        and found[1]:find('revealjs-demo', 1, true) ~= nil,
      'the warning names the old block and the optionsKey',
      found[1] or 'nothing was reported')
  end

  do
    install_stubs()
    local schema = schema_with({ enabled = { type = 'boolean', default = true } })
    schema.optionsKey = 'revealjs-demo'
    local checker = check_mod.new(stub_validator({ schema = schema }), 'demo')
    checker:options({ ['revealjs-demo'] = { enabled = false }, extensions = { other = {} } })
    equal(#warnings_of(recorded), 0, 'no warning when the options sit under optionsKey only')
  end

  -- A bare `extensions.<name>:` key is YAML null, which Pandoc delivers as an
  -- empty string. The validator counts it as absent, and so does the warning.
  do
    install_stubs()
    local schema = schema_with({ enabled = { type = 'boolean', default = true } })
    schema.optionsKey = 'revealjs-demo'
    local checker = check_mod.new(stub_validator({ schema = schema }), 'demo')
    checker:options({ extensions = { demo = '' } })
    equal(#warnings_of(recorded), 0, 'no warning for a bare extensions.<name> key')
  end

  -- A scalar under `extensions` holds no block to index, so the check must
  -- not raise on it.
  for _, scalar in ipairs({ '', true, 2 }) do
    install_stubs()
    local schema = schema_with({ enabled = { type = 'boolean', default = true } })
    schema.optionsKey = 'revealjs-demo'
    local checker = check_mod.new(stub_validator({ schema = schema }), 'demo')
    local ok, err = pcall(checker.options, checker, { extensions = scalar })
    check(ok, 'options does not raise on extensions = ' .. tostring(scalar), tostring(err))
    equal(#warnings_of(recorded), 0, 'no warning for extensions = ' .. tostring(scalar))
  end

  do
    install_stubs()
    local spec = { schema = schema_with({ enabled = { type = 'boolean', default = true } }) }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    checker:options({ extensions = { demo = { enabled = false } } })
    equal(#warnings_of(recorded), 0, 'no warning for extensions.<name> without optionsKey')
  end

  -- The switch. `enabled` is never implied: the extension is off only when
  -- its schema declares `enabled` and the document resolves it to `false`.
  -- Every other case answers true, so a missing schema or an undeclared key
  -- never turns an extension off.
  local SWITCH = { enabled = { type = 'boolean', default = true } }

  --- Fresh stubs, and a checker whose schema declares `enabled` and whose
  --- document resolves it to `on`.
  local function switch_checker(on)
    install_stubs()
    return check_mod.new(stub_validator({
      schema = schema_with(SWITCH),
      provided = not on and { enabled = false } or nil,
      merged = { enabled = on },
      defaults = { enabled = true },
    }), 'demo')
  end

  do
    local checker = switch_checker(true)
    checker:options({})
    returns('enabled is true by default', true, function() return checker:enabled() end)
    equal(#recorded, 0, 'enabled reports nothing when it can answer')
  end

  do
    local checker = switch_checker(false)
    checker:options({})
    returns('enabled follows a resolved false', false, function() return checker:enabled() end)
  end

  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({ set = { type = 'string', default = 'octicon' } }),
      provided = { enabled = false },
      merged = { enabled = false },
      defaults = { set = 'octicon' },
    }), 'demo')
    checker:options({})
    returns('enabled ignores an undeclared enabled', true, function() return checker:enabled() end)
  end

  do
    install_stubs()
    local checker = check_mod.new(stub_validator({ err = 'missing' }), 'demo')
    checker:options({})
    returns('enabled without a schema is true', true, function() return checker:enabled() end)
    equal(#recorded, 1, 'enabled without a schema reports nothing further')
  end

  do
    local checker = switch_checker(false)
    returns('enabled before options is misuse, and answers true', true,
      function() return checker:enabled() end)
    equal(#recorded, 1, 'enabled before options is reported once')
    equal(recorded[1] and recorded[1].level, 'warning', 'enabled before options is a warning')
    local message = recorded[1] and recorded[1].message or ''
    check(message:find('`enabled', 1, true) ~= nil and message:find('`options`', 1, true) ~= nil,
      'the message names `enabled` and `options`', message)
  end

  -- The wrappers that read the switch. `guard` puts the options check in a
  -- table of its own ahead of the extension's tables, because Pandoc runs
  -- inlines, then blocks, then `Meta` within one table. Each handler after it
  -- runs only when the extension is switched on.

  --- A document with one `Str "x"`, walked through each table in order, as
  --- Pandoc does with a list of filters.
  local function run_guarded(filters)
    local doc = pandoc.Pandoc({ pandoc.Para({ pandoc.Str('x') }) }, pandoc.Meta({}))
    for _, filter in ipairs(filters) do
      doc = doc:walk(filter)
    end
    return pandoc.utils.stringify(doc.blocks)
  end

  --- The text of the document after the guarded filters ran. `guard` is
  --- called directly, so an error from it fails the run.
  local function guarded_text(checker, filters)
    return run_guarded(check_mod.guard(checker, filters))
  end

  local function to_y() return pandoc.Str('y') end

  do
    local checker = switch_checker(true)
    equal(guarded_text(checker, { { Str = to_y } }), 'y', 'guard runs the handlers when enabled')
    equal(#recorded, 0, 'guard reports nothing when enabled')
  end

  do
    local checker = switch_checker(false)
    equal(guarded_text(checker, { { Str = to_y } }), 'x', 'guard skips the handlers when disabled')
    equal(#recorded, 0, 'guard reports nothing when disabled')
  end

  do
    local guarded = check_mod.guard(switch_checker(true), { { traverse = 'topdown', Str = to_y } })
    equal(#guarded, 2, 'guard adds one table ahead of the extension')
    equal(guarded[2].traverse, 'topdown', 'guard keeps traverse')
  end

  -- A topdown handler that returns `el, false` stops the walk below it. The
  -- wrapper must hand both values back, or the handler under it runs.
  do
    local inner = false
    local text = guarded_text(switch_checker(true), { {
      traverse = 'topdown',
      Para = function(el) return el, false end,
      Str = function() inner = true; return pandoc.Str('y') end,
    } })
    check(not inner, 'guard keeps the false of a topdown handler')
    equal(text, 'x', 'guard leaves the element under a stopped walk as it is')
  end

  do
    local checker = switch_checker(true)
    local text = guarded_text(checker, { Str = to_y })
    equal(#recorded, 1, 'guard reports a single table')
    equal(recorded[1] and recorded[1].level, 'warning', 'a single table is a misuse warning')
    equal(text, 'y', 'guard still wraps a single table')
  end

  do
    local checker = switch_checker(true)
    local guarded = check_mod.guard(checker, 'filters')
    equal(#recorded, 1, 'guard reports a value that is not a table')
    equal(recorded[1] and recorded[1].level, 'warning', 'a value that is not a table is a misuse warning')
    equal(#guarded, 1, 'guard returns only the options table for a value that is not a table')
  end

  -- A handler given in place of a filter table is skipped and reported, and
  -- the tables around it are still wrapped.
  do
    local checker = switch_checker(true)
    local ok, guarded = pcall(check_mod.guard, checker, { function() end, { Str = to_y } })
    check(ok, 'guard does not raise on an entry that is not a table', tostring(guarded))
    equal(#recorded, 1, 'guard reports an entry that is not a table')
    equal(recorded[1] and recorded[1].level, 'warning', 'an entry that is not a table is a misuse warning')
    equal(ok and #guarded, 2, 'guard skips an entry that is not a table and keeps the rest')
  end

  do
    local seen = false
    guarded_text(switch_checker(true), {
      { Str = to_y },
      { Meta = function() seen = true end },
    })
    check(seen, 'guard keeps a Meta handler of the extension')
  end

  -- A handler named in `ungated` runs whatever the switch says, for setup
  -- that stays on when the extension is off.
  do
    local seen = false
    local text = run_guarded(check_mod.guard(switch_checker(false), {
      { Str = to_y, Meta = function() seen = true end },
    }, { ungated = { 'Meta' } }))
    check(seen, 'guard runs an ungated handler when disabled')
    equal(text, 'x', 'guard still skips the other handlers when disabled')
    equal(#recorded, 0, 'guard reports nothing for a valid ungated list')
  end

  do
    local text = run_guarded(check_mod.guard(switch_checker(true), {
      { Str = to_y },
    }, { ungated = { 'Str' } }))
    equal(text, 'y', 'guard runs an ungated handler when enabled')
  end

  do
    local checker = switch_checker(false)
    local text = run_guarded(check_mod.guard(checker, { { Str = to_y } }, 'Str'))
    equal(#recorded, 1, 'guard reports options that are not a table')
    equal(recorded[1] and recorded[1].level, 'warning', 'options that are not a table are a misuse warning')
    equal(text, 'x', 'guard gates every handler when the options are not a table')
  end

  do
    local checker = switch_checker(false)
    local text = run_guarded(check_mod.guard(checker, { { Str = to_y } }, { ungated = { 1, 'Str' } }))
    equal(#recorded, 1, 'guard reports an ungated entry that is not a string')
    equal(recorded[1] and recorded[1].level, 'warning', 'an ungated entry that is not a string is a misuse warning')
    equal(text, 'y', 'guard keeps the valid ungated entries')
  end

  do
    local checker = switch_checker(false)
    local text = run_guarded(check_mod.guard(checker, { { Str = to_y } }, { ungated = 'Str' }))
    equal(#recorded, 1, 'guard reports an ungated value that is not a list')
    equal(text, 'x', 'guard gates every handler when ungated is not a list')
  end

  do
    local checker = switch_checker(false)
    local text = run_guarded(check_mod.guard(checker, { { Str = to_y } }, { ungated = { Str = true } }))
    equal(#recorded, 1, 'guard reports an ungated set in place of a list')
    equal(text, 'x', 'guard gates every handler when ungated is a set')
  end

  do
    local checker = switch_checker(false)
    local text = run_guarded(check_mod.guard(checker, {
      { Str = to_y, Meta = function() end },
    }, { ungated = { 'Meta', Str = true } }))
    equal(#recorded, 1, 'guard reports an ungated list with extra keys')
    equal(text, 'x', 'guard gates a handler named by a key outside the list')
  end

  do
    local checker = switch_checker(false)
    run_guarded(check_mod.guard(checker, { { Str = to_y } }, { ungated = { 'str' } }))
    equal(#recorded, 1, 'guard reports an ungated name that matches no handler')
    local message = recorded[1] and recorded[1].message or ''
    check(message:find('`str`', 1, true) ~= nil, 'the message names the unmatched handler', message)
  end

  do
    run_guarded(check_mod.guard(switch_checker(false), {
      { Str = to_y },
      { Meta = function() end },
    }, { ungated = { 'Meta' } }))
    equal(#recorded, 0, 'guard accepts an ungated name that only one table defines')
  end

  do
    local called = false
    local wrapped = check_mod.shortcode(switch_checker(false), function() called = true end)
    local result = wrapped({}, {}, {}, {}, 'inline')
    check(result ~= nil and #result == 0 and pandoc.utils.type(result) == 'Inlines',
      'shortcode returns empty when disabled', tostring(result))
    check(not called, 'shortcode does not call the handler when disabled')
    equal(#recorded, 0, 'shortcode logs nothing when disabled')
  end

  do
    local answer = pandoc.Str('icon')
    local wrapped = check_mod.shortcode(switch_checker(true), function() return answer end)
    equal(wrapped({}, {}, {}, {}, 'inline'), answer, 'shortcode calls the handler when enabled')
  end

  -- A shortcode alone in its paragraph runs in block context. Empty inlines
  -- there leave an empty paragraph, and q2 reads empty blocks as empty
  -- inlines, so the wrapper answers one empty `Plain`, which prints nothing.
  do
    local wrapped = check_mod.shortcode(switch_checker(false), function() return pandoc.Str('z') end)
    local result = wrapped({}, {}, {}, {}, 'block')
    check(pandoc.utils.type(result) == 'Blocks' and #result == 1
      and result[1].t == 'Plain' and #result[1].content == 0,
      'shortcode returns one empty Plain in block context when disabled', tostring(result))
  end

  do
    install_stubs()
    local validator = stub_validator({
      schema = schema_with(SWITCH), provided = { enabled = false },
      merged = { enabled = false }, defaults = { enabled = true },
    })
    local extract = validator.extract_meta_options
    local extracted = 0
    validator.extract_meta_options = function(...)
      extracted = extracted + 1
      return extract(...)
    end
    local wrapped = check_mod.shortcode(check_mod.new(validator, 'demo'),
      function() return pandoc.Str('z') end)
    for _ = 1, 3 do wrapped({}, {}, {}, {}, 'inline') end
    equal(extracted, 1, 'shortcode checks options once')
    equal(#recorded, 0, 'shortcode on a disabled page logs nothing across calls')
  end

  -- A first call without metadata cannot read the switch. Its fallback answer
  -- is not kept, so a later call with metadata still turns the extension off.
  do
    local wrapped = check_mod.shortcode(switch_checker(false), function() return pandoc.Str('z') end)
    wrapped({}, {}, nil, {}, 'inline')
    local result = wrapped({}, {}, {}, {}, 'inline')
    check(pandoc.utils.type(result) == 'Inlines' and #result == 0,
      'shortcode reads the switch from a later call after a call without metadata', tostring(result))
  end

  -- A handler that is not a function, such as a misspelt name that reads nil,
  -- is the same caller fault as a bad filter list: it is reported once, and
  -- the shortcode answers empty inlines in place of a nil call at render time.
  do
    local wrapped = check_mod.shortcode(switch_checker(true), nil)
    equal(#recorded, 1, 'shortcode reports a handler that is not a function')
    equal(recorded[1] and recorded[1].level, 'warning', 'a handler that is not a function is a misuse warning')
    local ok, result = pcall(wrapped, {}, {}, {}, {}, 'inline')
    check(ok and result ~= nil and #result == 0 and pandoc.utils.type(result) == 'Inlines',
      'shortcode with no handler returns empty inlines', tostring(result))
  end

  do
    local called = false
    local given
    local kept = pandoc.Inlines({ pandoc.Str('kept') })
    local wrapped = check_mod.shortcode(switch_checker(false), function() called = true end,
      function(...)
        given = table.pack(...)
        return kept
      end)
    local call = { { 'text' }, { colour = 'red' }, {}, { 'text' }, 'inline' }
    local result = wrapped(table.unpack(call))
    check(rawequal(result, kept), 'shortcode returns what the fallback returns when disabled', tostring(result))
    check(not called, 'shortcode does not call the handler when the fallback answers')
    equal(given and given.n, 5, 'the fallback gets as many arguments as the handler')
    for position, value in ipairs(call) do
      check(given ~= nil and rawequal(given[position], value),
        'the fallback gets argument ' .. position .. ' of the handler', tostring(given and given[position]))
    end
    equal(#recorded, 0, 'shortcode with a fallback logs nothing when disabled')
  end

  do
    local called = false
    local answer = pandoc.Str('icon')
    local wrapped = check_mod.shortcode(switch_checker(true), function() return answer end,
      function() called = true end)
    equal(wrapped({}, {}, {}, {}, 'inline'), answer, 'shortcode with a fallback calls the handler when enabled')
    check(not called, 'shortcode does not call the fallback when enabled')
  end

  -- A fallback returns nil when the call has no content to keep. Quarto 1
  -- prints the source of the shortcode for a nil result, so the wrapper
  -- answers as it does without a fallback.
  do
    local wrapped = check_mod.shortcode(switch_checker(false), function() end, function() return nil end)
    local result = wrapped({}, {}, {}, {}, 'block')
    check(pandoc.utils.type(result) == 'Blocks' and #result == 1
      and result[1].t == 'Plain' and #result[1].content == 0,
      'a fallback that returns nil gives one empty Plain in block context', tostring(result))
    result = wrapped({}, {}, {}, {}, 'inline')
    check(pandoc.utils.type(result) == 'Inlines' and #result == 0,
      'a fallback that returns nil gives empty inlines in inline context', tostring(result))
  end

  do
    local wrapped = check_mod.shortcode(switch_checker(false), function() end, 'text')
    equal(#recorded, 1, 'shortcode reports a fallback that is not a function')
    equal(recorded[1] and recorded[1].level, 'warning', 'a fallback that is not a function is a misuse warning')
    local ok, result = pcall(wrapped, {}, {}, {}, {}, 'inline')
    check(ok and pandoc.utils.type(result) == 'Inlines' and #result == 0,
      'shortcode ignores a fallback that is not a function', tostring(result))
  end

  -- A value that is not a checker, such as swapped arguments, has no channel
  -- to report through, so the wrappers raise at load time with a message
  -- that names the fault.
  do
    local ok_guard, guard_err = pcall(check_mod.guard, { { Str = function() end } }, switch_checker(true))
    check(not ok_guard and tostring(guard_err):find('`guard` needs a checker', 1, true) ~= nil,
      'guard raises a clear error for a value that is not a checker', tostring(guard_err))
    local ok_short, short_err = pcall(check_mod.shortcode, function() end, switch_checker(true))
    check(not ok_short and tostring(short_err):find('`shortcode` needs a checker', 1, true) ~= nil,
      'shortcode raises a clear error for a value that is not a checker', tostring(short_err))
  end

  -- Checking one element's attributes. The `attributes` section declares a map
  -- of groups, and a schema may use both a group named after the element and
  -- `_any`, which quarto-revealjs-tabset does: `panel-tabset` carries the
  -- tabset's own attributes and `_any` carries one a slide can take. So both
  -- apply, and the specific group runs last, over the result of `_any`. The
  -- real function hands an undeclared key straight back, so chaining the two
  -- passes is the whole of the merge.
  do
    install_stubs()
    local spec = {
      schema = { options = {}, shortcodes = {}, attributes = { ['_any'] = {}, tabset = {} } },
      groups = {
        ['_any'] = { resolve = { ['skip-clone'] = false } },
        ['panel-tabset'] = { resolve = { ['tab-active'] = 0 } },
      },
    }
    local checker = check_mod.new(stub_validator(spec), 'demo')

    local merged = checker:attributes({ ['skip-clone'] = 'no', other = 'kept' }, 'panel-tabset')
    equal(merged['skip-clone'], false, '`attributes` returns what `_any` resolved')
    equal(merged['tab-active'], 0, '`attributes` applies the named group over that result')
    equal(merged.other, 'kept', '`attributes` hands an undeclared attribute back unchanged')
    equal(#recorded, 0, '`attributes` reports nothing when every value is accepted')

    equal(#spec.attr_calls, 2, '`attributes` checks both `_any` and the named group')
    equal(spec.attr_calls[1].group, '_any', '`_any` is checked first, being the least specific')
    equal(spec.attr_calls[2].group, 'panel-tabset', 'the named group is checked second')
    equal(spec.attr_calls[2].input['skip-clone'], false,
      'the named group sees what `_any` resolved, not the original input')
  end

  -- A finding about an element's attribute is a warning. The attribute stays on
  -- the element whatever the schema says, so the rendered output does not
  -- change because of the finding, which is the reason a shortcode attribute is
  -- a warning too.
  do
    install_stubs()
    local spec = {
      schema = { options = {}, shortcodes = {}, attributes = { tabset = {} } },
      groups = {
        ['panel-tabset'] = {
          resolve = {},
          errors = { 'panel-tabset.tab-active: must be of type "integer", got "x".' },
          warnings = { 'panel-tabset.tab-actve: is not a recognised key and was ignored.' },
        },
      },
    }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    checker:attributes({ ['tab-active'] = 'x' }, 'panel-tabset')

    equal(#recorded, 2, 'both the error and the warning are reported')
    equal(recorded[1].level, 'warning', 'a rejected attribute value is a warning')
    equal(recorded[2].level, 'warning', 'an unrecognised attribute is a warning')
    equal(recorded[1].message,
      '[demo] panel-tabset.tab-active: must be of type "integer", got "x".',
      'the validator message is reported unchanged, with the extension name')
  end

  -- Without a schema, or without an `attributes` section, there is nothing to
  -- check against and the attributes come back as they went in.
  do
    install_stubs()
    local checker = check_mod.new(
      stub_validator({ err = 'Could not open schema file: _schema.yml' }), 'demo')
    local given = { size = 'lg' }
    check(checker:attributes(given, 'modal') == given,
      'without a schema `attributes` hands back the table it was given', 'a different table')
    equal(#recorded, 1, 'without a schema `attributes` reports nothing further')

    install_stubs()
    local plain = check_mod.new(stub_validator({ schema = schema_with({}) }), 'demo')
    local held = { size = 'lg' }
    check(plain:attributes(held, 'modal') == held,
      'with no `attributes` section the table is handed back', 'a different table')
    equal(#recorded, 0, 'with no `attributes` section nothing is reported')
  end

  -- `_any` given as the group is one pass, not two. An extension that maps
  -- every element onto the catch-all group would otherwise get every finding
  -- of that group twice for each element it handed over.
  do
    install_stubs()
    local spec = {
      schema = { options = {}, shortcodes = {}, attributes = { ['_any'] = {} } },
      groups = {
        ['_any'] = { resolve = {}, warnings = { 'flag: is not a recognised key and was ignored.' } },
      },
    }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    checker:attributes({ flag = 'x' }, '_any')

    equal(#spec.attr_calls, 1, '`_any` given as the group is checked once')
    equal(#recorded, 1, '`_any` given as the group reports its finding once')
  end

  -- The validator is injected, so a copy older than this module can lack the
  -- function this method needs. Calling it raises, and a raise here would
  -- remove the document, which is the one thing this module promises not to do.
  do
    install_stubs()
    local validator = stub_validator({
      schema = { options = {}, shortcodes = {}, attributes = { modal = {} } },
    })
    validator.validate_attributes = nil
    local checker = check_mod.new(validator, 'demo')

    local given = { size = 'lg' }
    local ok, merged = pcall(checker.attributes, checker, given, 'modal')
    check(ok, 'a validator without `validate_attributes` does not raise',
      not ok and tostring(merged) or nil)
    check(ok and merged == given, 'the attributes are handed back unchanged',
      'a different table')
    equal(#recorded, 1, 'a validator without `validate_attributes` is reported once')
    equal(recorded[1] and recorded[1].level, 'warning',
      'a validator that cannot check attributes is a warning')

    -- The condition belongs to the render, not to the element. A filter calls
    -- this once per element, so a stale vendored validator would otherwise
    -- write the same line for every element in the document.
    checker:attributes({ size = 'sm' }, 'modal')
    checker:attributes({ size = 'xl' }, 'modal')
    equal(#recorded, 1, 'a validator without `validate_attributes` is reported once per render')
  end

  -- An element with no attributes at all is not a caller fault, and it answers
  -- the same shape as one that has some, whether or not a schema was read.
  do
    install_stubs()
    local spec = {
      schema = { options = {}, shortcodes = {}, attributes = { ['_any'] = {} } },
      groups = { ['_any'] = { resolve = { flag = true } } },
    }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    local merged = checker:attributes(nil, 'modal')
    check(type(merged) == 'table', 'nil attributes answer a table', tostring(merged))
    equal(merged.flag, true, 'nil attributes still take what `_any` declares')
    equal(#recorded, 0, 'nil attributes report nothing')

    install_stubs()
    local bare = check_mod.new(stub_validator({ schema = schema_with({}) }), 'demo')
    local empty = bare:attributes(nil, 'modal')
    check(type(empty) == 'table' and next(empty) == nil,
      'without an `attributes` section nil attributes answer an empty table', tostring(empty))
    equal(#recorded, 0, 'without an `attributes` section nil attributes report nothing')
  end

  -- A group that is not a string is the same caller fault `option` guards, and
  -- it is reported rather than looked up. `nil` is not that fault: an element
  -- with no group of its own still takes whatever `_any` declares.
  do
    install_stubs()
    local spec = {
      schema = { options = {}, shortcodes = {}, attributes = { ['_any'] = {} } },
      groups = { ['_any'] = { resolve = { flag = true } } },
    }
    local checker = check_mod.new(stub_validator(spec), 'demo')

    local merged = checker:attributes({ flag = 'yes' }, nil)
    equal(merged.flag, true, 'without a group `attributes` still applies `_any`')
    equal(#spec.attr_calls, 1, 'without a group only `_any` is checked')
    equal(#recorded, 0, 'without a group nothing is reported')

    install_stubs()
    spec.attr_calls = nil
    local other = check_mod.new(stub_validator(spec), 'demo')
    equal(other:attributes({ flag = 'yes' }, {}), nil, '`attributes` given a table group answers nothing')
    equal(#recorded, 1, 'a group that is not a string is reported once')
    equal(recorded[1].level, 'warning', 'a group that is not a string is a warning')
  end

  -- Checking one output format's options. Quarto merges the options of the
  -- selected format into the top level of the metadata, so the check needs the
  -- document rather than an element, and it reads the metadata `options` was
  -- given. The extension names its own format, as it names an attribute group,
  -- because the format name is a name the extension contributes and not one
  -- this module can work out.
  do
    install_stubs()
    local spec = {
      schema = { options = {}, shortcodes = {}, formats = { ['mcanouil-html'] = {} } },
      formats = {
        ['mcanouil-html'] = {
          merged = { style = 'academic', ['title-block-authors'] = false },
          errors = { 'mcanouil-html.style: must be one of: professional, academic, got nonsense.' },
        },
      },
    }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    local meta = { style = 'academic' }
    checker:options(meta)

    local merged = checker:format('mcanouil-html')
    equal(merged and merged.style, 'academic', '`format` returns what the format resolved')
    equal(merged and merged['title-block-authors'], false,
      'a format option written as `no` comes back as false')
    equal(#spec.format_calls, 1, 'the format is checked once')
    check(spec.format_calls[1].meta == meta,
      'the check reads the metadata `options` was given', tostring(spec.format_calls[1].meta))
    equal(#recorded, 1, 'a rejected format option is reported')
    equal(recorded[1] and recorded[1].level, 'warning',
      'a rejected format option is a warning, as a rejected document option is')

    -- A filter may ask more than once in one render. The answer is the same,
    -- and repeating the finding would fill the log the way `options` refuses to.
    local again = checker:format('mcanouil-html')
    check(again == merged, 'asking again returns the same table', tostring(again))
    equal(#spec.format_calls, 1, 'asking again does not check the format twice')
    equal(#recorded, 1, 'asking again reports nothing further')
  end

  -- `format` needs the metadata, which only `options` supplies, and it needs a
  -- name it can look up. Both faults are the caller's, so both are reported.
  do
    install_stubs()
    local spec = {
      schema = { options = {}, shortcodes = {}, formats = { ['mcanouil-html'] = {} } },
      formats = { ['mcanouil-html'] = { merged = { style = 'academic' } } },
    }
    local early = check_mod.new(stub_validator(spec), 'demo')
    equal(early:format('mcanouil-html'), nil, '`format` before `options` answers nothing')
    equal(#recorded, 1, '`format` before `options` is reported once')
    equal(recorded[1] and recorded[1].level, 'warning',
      '`format` before `options` is a warning, because the caller gets no value')

    install_stubs()
    local checker = check_mod.new(stub_validator(spec), 'demo')
    checker:options({})
    equal(checker:format({}), nil, '`format` given a table answers nothing')
    equal(#recorded, 1, 'a format name that is not a string is reported once')
    equal(recorded[1] and recorded[1].level, 'warning',
      'a format name that is not a string is a warning')
  end

  -- A schema with no `formats` section has nothing to say about a format, and
  -- the checker has already reported an unreadable schema once.
  do
    install_stubs()
    local bare = check_mod.new(stub_validator({ schema = schema_with({}) }), 'demo')
    bare:options({})
    equal(bare:format('mcanouil-html'), nil, 'with no `formats` section `format` answers nothing')
    equal(#recorded, 0, 'with no `formats` section nothing is reported')

    install_stubs()
    local broken = check_mod.new(
      stub_validator({ err = 'Could not open schema file: _schema.yml' }), 'demo')
    broken:options({})
    equal(broken:format('mcanouil-html'), nil, 'without a schema `format` answers nothing')
    equal(#recorded, 1, 'without a schema `format` reports nothing further')
  end

  -- The same allowance `attributes` makes. `validate_format` is newer than the
  -- base contract, so a validator vendored before it exists is reported once
  -- for the render rather than called.
  do
    install_stubs()
    local validator = stub_validator({
      schema = { options = {}, shortcodes = {}, formats = { ['mcanouil-html'] = {} } },
    })
    validator.validate_format = nil
    local checker = check_mod.new(validator, 'demo')
    checker:options({})

    local ok, merged = pcall(checker.format, checker, 'mcanouil-html')
    check(ok, 'a validator without `validate_format` does not raise',
      not ok and tostring(merged) or nil)
    equal(ok and merged or nil, nil, 'a validator without `validate_format` answers nothing')
    equal(#recorded, 1, 'a validator without `validate_format` is reported once')

    checker:format('mcanouil-html')
    checker:format('letter-pdf')
    equal(#recorded, 1, 'a validator without `validate_format` is reported once per render')
  end

  -- Checking one code cell's comment-pipe options. The cell language picks the
  -- group, as an element's group picks one under `attributes`, and the options
  -- come back as the schema resolves them.
  do
    install_stubs()
    local spec = {
      schema = { options = {}, shortcodes = {}, cells = { typst = {} } },
      languages = {
        typst = {
          merged = { dpi = 300, label = 'fig-a' },
          errors = { 'typst.dpi: must be of type "integer", got "high".' },
          warnings = { 'typst.dpii: is not a recognised key and was ignored.' },
        },
      },
    }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    local given = { dpi = 'high', dpii = '1', label = 'fig-a' }

    local merged = checker:cells(given, 'typst')
    equal(merged and merged.dpi, 300, '`cells` returns what the cell options resolved')
    equal(#spec.cell_calls, 1, 'the cell is checked once')
    check(spec.cell_calls[1].options == given,
      'the check reads the options it was given', tostring(spec.cell_calls[1].options))
    equal(spec.cell_calls[1].language, 'typst', 'the check is handed the cell language')
    check(spec.cell_calls[1].schema == spec.schema,
      'the check is handed the schema that was read', tostring(spec.cell_calls[1].schema))
    equal(#recorded, 2, 'both the error and the warning are reported')
    equal(recorded[1] and recorded[1].level, 'warning',
      'a rejected cell option is a warning, as a rejected attribute is')
    equal(recorded[2] and recorded[2].level, 'warning', 'an unrecognised cell option is a warning')
    equal(recorded[1] and recorded[1].message,
      '[demo] typst.dpi: must be of type "integer", got "high".',
      'the validator message is reported unchanged, with the extension name')
  end

  -- Without a schema, or without a `cells` section, there is nothing to check
  -- against and the options come back as they went in.
  do
    install_stubs()
    local broken = check_mod.new(
      stub_validator({ err = 'Could not open schema file: _schema.yml' }), 'demo')
    local given = { dpi = '300' }
    check(broken:cells(given, 'typst') == given,
      'without a schema `cells` hands back the table it was given', 'a different table')
    equal(#recorded, 1, 'without a schema `cells` reports nothing further')

    install_stubs()
    local spec = { schema = schema_with({}) }
    local bare = check_mod.new(stub_validator(spec), 'demo')
    local held = { dpi = '300' }
    check(bare:cells(held, 'typst') == held,
      'with no `cells` section the table is handed back', 'a different table')
    equal(spec.cell_calls, nil, 'with no `cells` section the validator is not called')
    equal(#recorded, 0, 'with no `cells` section nothing is reported')
  end

  -- A language that is not a string is the same caller fault `format` guards,
  -- and it is reported rather than looked up.
  do
    install_stubs()
    local spec = { schema = { options = {}, shortcodes = {}, cells = { typst = {} } } }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    equal(checker:cells({ dpi = '300' }, nil), nil, '`cells` without a language answers nothing')
    equal(#recorded, 1, 'a missing language is reported once')
    equal(recorded[1] and recorded[1].level, 'warning', 'a missing language is a warning')

    install_stubs()
    local other = check_mod.new(stub_validator(spec), 'demo')
    equal(other:cells({ dpi = '300' }, {}), nil, '`cells` given a table language answers nothing')
    equal(#recorded, 1, 'a language that is not a string is reported once')
    equal(spec.cell_calls, nil, 'a language that is not a string is not looked up')
  end

  -- The same allowance `attributes` makes. `validate_cells` is newer than the
  -- base contract, so a validator vendored before it exists is reported once
  -- for the render rather than called.
  do
    install_stubs()
    local validator = stub_validator({
      schema = { options = {}, shortcodes = {}, cells = { typst = {} } },
    })
    validator.validate_cells = nil
    local checker = check_mod.new(validator, 'demo')

    local given = { dpi = '300' }
    local ok, merged = pcall(checker.cells, checker, given, 'typst')
    check(ok, 'a validator without `validate_cells` does not raise',
      not ok and tostring(merged) or nil)
    check(ok and merged == given, 'the cell options are handed back unchanged',
      'a different table')
    equal(#recorded, 1, 'a validator without `validate_cells` is reported once')
    equal(recorded[1] and recorded[1].level, 'warning',
      'a validator that cannot check cells is a warning')

    checker:cells({ dpi = '72' }, 'typst')
    checker:cells({ dpi = '96' }, 'python')
    equal(#recorded, 1, 'a validator without `validate_cells` is reported once per render')
  end

  -- An unknown option is advice, not a failure.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({ set = { type = 'string' } }),
      warnings = { 'bogus: is not a recognised key and was ignored.' },
      defaults = {},
    }), 'demo')
    local ok, err = pcall(checker.options, checker, {})
    check(ok, '`options` does not raise on an unknown option', not ok and tostring(err) or nil)
    equal(#recorded, 1, 'an unknown option is reported once')
    equal(recorded[1] and recorded[1].level, 'warning', 'an unknown option is a warning')
    equal(recorded[1] and recorded[1].message,
      '[demo] bogus: is not a recognised key and was ignored.',
      'the unknown option message is reported unchanged')
  end

  -- An unknown shortcode attribute is advice too.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({}, { iconify = ICONIFY_ENTRY }),
      call = { warnings = { 'iconify.bogus: is not a recognised key and was ignored.' } },
    }), 'demo')
    checker:call('iconify', { 'fa6-brands:github' }, { bogus = 'x' })
    equal(#recorded, 1, 'an unknown attribute is reported once')
    equal(recorded[1] and recorded[1].level, 'warning', 'an unknown attribute is a warning')
    equal(recorded[1] and recorded[1].message,
      '[demo] iconify.bogus: is not a recognised key and was ignored.',
      'the unknown attribute message is reported unchanged')
  end

  -- An attribute the schema rejects is a warning, not an error, because the
  -- rendered output does not change because of it. The call gives its required
  -- argument, so the missing argument path does not take over the reporting.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({}, { iconify = ICONIFY_ENTRY }),
      call = { errors = { 'iconify.size: must be one of: 1x, 2x, got 3z.' } },
    }), 'demo')
    checker:call('iconify', { 'fa6-brands:github' }, { size = '3z' })
    equal(#recorded, 1, 'a rejected attribute is reported once')
    equal(recorded[1] and recorded[1].level, 'warning',
      'a rejected attribute is a warning, because the output does not change')
    equal(recorded[1] and recorded[1].message,
      '[demo] iconify.size: must be one of: 1x, 2x, got 3z.',
      'the rejected attribute message is reported unchanged')
  end

  -- A quoted value checks as the same thing as an unquoted one. Quarto's
  -- metadata parser hands `aria-hidden='true'` over with its quotes attached,
  -- and without the strip the value is checked with them.
  do
    install_stubs()
    local spec = {
      schema = schema_with({}, { iconify = ICONIFY_ENTRY }),
      call = {},
    }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    checker:call('iconify', { 'fa6-brands:github' },
      { ['aria-hidden'] = "'true'", size = '2x' })

    equal(spec.seen and spec.seen.kwargs['aria-hidden'], 'true',
      'a surrounding quote pair is stripped before the check')
    equal(spec.seen and spec.seen.kwargs.size, '2x',
      'an unquoted value reaches the validator unchanged')
    equal(spec.seen and spec.seen.args[1], 'fa6-brands:github',
      'a positional argument reaches the validator as a string')
    equal(#recorded, 0, 'a call the schema accepts reports nothing')
  end

  -- An unknown kind is a fault in the module, and the message says so.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({ schema = schema_with({}) }), 'demo')
    local ok, err = pcall(checker._report, checker, 'not-a-kind', 'a finding')
    check(ok, 'an unknown kind does not raise', not ok and tostring(err) or nil)
    equal(recorded[1] and recorded[1].level, 'warning', 'an unknown kind is a warning')
    equal(recorded[1] and recorded[1].message,
      '[demo] schema-check has no kind "not-a-kind": a finding',
      'an unknown kind is named in the message')
  end

  -- A missing required argument gives one message, which replaces the validator's own.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({}, { iconify = ICONIFY_ENTRY }),
      call = { errors = { 'iconify argument 1 ("icon") is required but was not provided.' } },
    }), 'demo')
    checker:call('iconify', {}, {})
    equal(#recorded, 1, 'a missing required argument is reported once')
    equal(recorded[1] and recorded[1].level, 'warning', 'a missing required argument is a warning')
    equal(recorded[1] and recorded[1].message,
      '[demo] The "iconify" shortcode needs its "icon" argument. ' ..
      'For example: {{< iconify fa6-brands:github >}}.',
      'the missing argument message names the shortcode, the argument and an example')
  end

  -- A shortcode the schema does not declare is not this extension's business.
  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({}, { iconify = ICONIFY_ENTRY }),
      call = { warnings = { 'should not be reached' } },
    }), 'demo')
    checker:call('elsewhere', {}, {})
    equal(#recorded, 0, 'a shortcode absent from the schema is not checked')
  end

  --- Build a checker with `QUARTO_SCHEMA_STRICT` set to `value` while it reads it.
  --- `source` is a validator, or the `spec` of a stub validator.
  local function strict_checker(value, source)
    local validator = type(source.load_schema) == 'function' and source or stub_validator(source)
    local previous_getenv = os.getenv
    os.getenv = function(name)
      if name == 'QUARTO_SCHEMA_STRICT' then return value end
      return previous_getenv(name)
    end
    local ok, checker = pcall(check_mod.new, validator, 'demo')
    os.getenv = previous_getenv
    assert(ok, checker)
    return checker
  end

  do
    install_stubs()
    local ok, checker = pcall(check_mod.new, stub_validator({}), 'demo')
    check(ok, 'a validator that returns no schema and no error does not raise',
      not ok and tostring(checker) or nil)
    if ok then
      local attributes = { size = '3' }
      check(checker:element({ t = 'Div', classes = {}, identifier = '', attributes = attributes })
        == attributes,
        'without a schema `element` hands the attributes back', 'a different table')
    end
    equal(#recorded, 0, 'a validator that returns no schema and no error reports nothing')
  end

  do
    install_stubs()
    local ok, checker = pcall(check_mod.new,
      stub_validator({ schema = { options = {}, shortcodes = {}, attributes = 'Div' } }), 'demo')
    check(ok, 'an `attributes` section that is not a map does not raise',
      not ok and tostring(checker) or nil)
    if ok then
      local attributes = { size = '3' }
      check(checker:element({ t = 'Div', classes = {}, identifier = '', attributes = attributes })
        == attributes, 'an `attributes` section that is not a map checks nothing', 'a different table')
    end
  end

  --- An element as a filter receives it, with the four fields `element` reads.
  local function element_of(t, classes, identifier, attributes)
    return { t = t, classes = classes, identifier = identifier, attributes = attributes }
  end

  do
    install_stubs()
    local spec = { schema = { options = {}, shortcodes = {}, attributes = { _any = {} } } }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    local attributes = { ['tab-active'] = '2' }
    checker:element(element_of('Div', { 'panel-tabset' }, 'tabs-1', attributes))
    local seen = spec.element_calls and spec.element_calls[1] or {}
    equal(seen.element_type, 'Div', 'element: passes the element type to the validator')
    equal(seen.classes and seen.classes[1], 'panel-tabset',
      'element: passes the classes to the validator')
    equal(seen.identifier, 'tabs-1', 'element: passes the identifier to the validator')
    check(seen.attributes == attributes, 'element: passes the attributes to the validator',
      'a different table')
    check(seen.schema == spec.schema, 'element: passes the schema to the validator',
      'a different table')
  end

  do
    install_stubs()
    local merged = { ['tab-active'] = 2, kind = 'div' }
    local checker = check_mod.new(stub_validator({
      schema = { options = {}, shortcodes = {}, attributes = { _any = {} } },
      element = { merged = merged },
    }), 'demo')
    local resolved = checker:element(element_of('Div', { 'panel-tabset' }, '', { ['tab-active'] = '2' }))
    check(resolved == merged, 'element: returns the merged attributes', 'a different table')
    equal(#recorded, 0, 'element: an element the schema accepts reports nothing')
  end

  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = { options = {}, shortcodes = {}, attributes = { _any = {} } },
      element = {
        errors = { 'panel-tabset.tab-active: expected integer, got x.' },
        warnings = { 'panel-tabset.mode: is deprecated.' },
      },
    }), 'demo')
    checker:element(element_of('Div', { 'panel-tabset' }, '', { ['tab-active'] = 'x' }))
    equal(#recorded, 2, 'element: each finding is reported once')
    equal(recorded[1] and recorded[1].message,
      '[demo] panel-tabset.tab-active: expected integer, got x.',
      'element: an error is reported unchanged')
    equal(recorded[1] and recorded[1].level, 'warning',
      'element: an attribute error is reported at the attribute level')
  end

  do
    install_stubs()
    local validator = stub_validator({
      schema = { options = {}, shortcodes = {}, attributes = { _any = {} } },
    })
    validator.validate_element = nil
    local checker = check_mod.new(validator, 'demo')
    local attributes = { size = '3' }
    local ok, resolved = pcall(checker.element, checker, element_of('Div', {}, '', attributes))
    check(ok, 'element: an old validator does not raise', not ok and tostring(resolved) or nil)
    check(ok and resolved == attributes, 'element: an old validator hands the attributes back',
      'a different table')
    checker:element(element_of('Span', {}, '', {}))
    equal(#recorded, 1, 'element: an old validator is reported once')
    equal(recorded[1] and recorded[1].level, 'warning', 'element: an old validator is a warning')

    install_stubs()
    validator = stub_validator({
      schema = { options = {}, shortcodes = {}, attributes = { _any = {} } },
    })
    validator.validate_element = nil
    checker = strict_checker('1', validator)
    equal(#exit_codes(function() checker:element(element_of('Div', {}, '', {})) end), 1,
      'element: an old validator ends a strict render')
  end

  do
    install_stubs()
    local spec = { schema = { options = {}, shortcodes = {} } }
    local checker = check_mod.new(stub_validator(spec), 'demo')
    local attributes = { size = '3' }
    local resolved = checker:element(element_of('Div', { 'other' }, '', attributes))
    check(resolved == attributes, 'element: no attributes section returns the attributes untouched',
      'a different table')
    equal(spec.element_calls, nil, 'element: no attributes section calls no validator')
    equal(#recorded, 0, 'element: no attributes section reports nothing')
  end

  do
    install_stubs()
    local checker = check_mod.new(stub_validator({ schema = schema_with({}) }), 'demo')
    local ok, resolved = pcall(checker.element, checker, nil)
    check(ok, 'element: a missing element does not raise', not ok and tostring(resolved) or nil)
    equal(resolved, nil, 'element: a missing element resolves nothing')
    equal(recorded[1] and recorded[1].level, 'warning', 'element: a missing element is a misuse')
  end

  do
    install_stubs()
    local checker = check_mod.new(stub_validator({
      schema = schema_with({}, { iconify = ICONIFY_ENTRY }),
    }), 'demo')
    equal(checker:call('iconify', {}, {}), false,
      'call: returns false when a required argument is missing')
    equal(checker:call('iconify', { 'fa6-brands:github' }, {}), true, 'call: returns true otherwise')
    equal(checker:call('elsewhere', {}, {}), true,
      'call: returns true for a shortcode the schema does not declare')
    local bare = check_mod.new(stub_validator({ err = 'Could not open schema file: _schema.yml' }), 'demo')
    equal(bare:call('iconify', {}, {}), true, 'call: returns true without a schema')
  end

  --- Report `kind` on `checker`, then settle the check as a public method does.
  local function report_and_settle(checker, kind, message)
    return exit_codes(function()
      checker:_report(kind, message or 'a finding')
      checker:_settle()
    end)
  end

  do
    install_stubs()
    local checker = strict_checker('1', { schema = schema_with({}) })
    local codes = report_and_settle(checker, 'attribute_error', 'size: expected integer, got x.')
    equal(#codes, 1, 'strict: an error kind ends the render')
    equal(codes[1], 1, 'strict: the render ends with exit status 1')
    equal(#recorded, 1, 'strict: the finding is logged once')
    equal(recorded[1] and recorded[1].message, '[demo] size: expected integer, got x.',
      'strict: the finding is the message')
    equal(recorded[1] and recorded[1].level, 'error',
      'strict: an error kind is logged as an error')
    for _, kind in ipairs({ 'schema', 'misuse', 'missing_argument', 'option_error', 'call_error',
      'format_error', 'cell_error', 'outdated_validator', 'not-a-kind' }) do
      equal(#report_and_settle(checker, kind), 1, 'strict: ' .. kind .. ' ends the render')
    end
  end

  do
    install_stubs()
    local checker = strict_checker('1', { schema = schema_with({}) })
    for _, kind in ipairs({ 'option_warning', 'call_warning', 'attribute_warning',
      'format_warning', 'cell_warning' }) do
      equal(#report_and_settle(checker, kind), 0, 'strict: ' .. kind .. ' never ends the render')
    end
  end

  do
    install_stubs()
    local checker = strict_checker('1', {
      schema = { options = {}, shortcodes = {}, attributes = { _any = {} } },
      element = {
        errors = { 'size: expected integer, got x.', 'mode: must be one of: a, b, got z.' },
      },
    })
    local codes = exit_codes(function()
      checker:element(element_of('Div', {}, '', { size = 'x', mode = 'z' }))
    end)
    equal(#recorded, 1, 'strict: the errors of one check are logged as one message')
    equal(recorded[1] and recorded[1].message,
      '[demo] size: expected integer, got x.\n[demo] mode: must be one of: a, b, got z.',
      'strict: the message holds every error of the check')
    equal(#codes, 1, 'strict: one check that finds two errors ends the render once')
    equal(#exit_codes(function() checker:element(element_of('Span', {}, '', {})) end), 1,
      'strict: the next check that finds an error ends the render again')
  end

  -- `os.exit` raises an error in Quarto 2, which then shows only that error.
  do
    install_stubs()
    local checker = strict_checker('1', {
      schema = { options = {}, shortcodes = {}, attributes = { _any = {} } },
      element = { errors = { 'first.', 'second.' } },
    })
    local counting_exit = os.exit
    os.exit = function() error('os.exit(1)') end
    local ok, err = pcall(checker.element, checker, element_of('Div', {}, '', {}))
    os.exit = counting_exit
    check(not ok and err == '[demo] first.\n[demo] second.',
      'strict: every finding is raised when `os.exit` raises an error', tostring(err))
  end

  do
    install_stubs()
    local codes = exit_codes(function()
      strict_checker('1', { err = 'Could not open schema file: _schema.yml' })
    end)
    equal(#codes, 1, 'strict: an unreadable schema ends the render')
    equal(recorded[1] and recorded[1].message, '[demo] Could not open schema file: _schema.yml',
      'strict: an unreadable schema names the fault')
  end

  do
    for _, value in ipairs({ 'true', '0', '' }) do
      install_stubs()
      local checker = strict_checker(value, { schema = schema_with({}) })
      equal(#report_and_settle(checker, 'option_error'), 0,
        'strict: off unless the variable is exactly 1 (' .. value .. ')')
    end
    install_stubs()
    local checker = strict_checker(nil, { schema = schema_with({}) })
    equal(#report_and_settle(checker, 'option_error'), 0, 'strict: off when the variable is unset')
  end

  do
    install_stubs()
    local checker = strict_checker('1', { schema = schema_with({}, { iconify = ICONIFY_ENTRY }) })
    equal(#exit_codes(function() checker:call('iconify', {}, {}) end), 1,
      'strict: a missing required argument ends the render')
  end

  -- Nothing on any path ends the render.
  equal(exits, 0, 'no path calls `os.exit`')

  os.exit = previous_exit
  os.getenv = previous_getenv
  _G.quarto = previous_quarto
end

io.stdout:write('# schema-check on both engines\n')

do
  --- Render the `element-check` fixture with each engine on the PATH. Its filter
  --- checks every Div with `Checker:element` against the validator the fixture
  --- vendors, and writes the resolved attributes into the page.
  local function document(value)
    return '---\ntitle: Element\nformat: html\nfilters:\n  - element-check\n---\n\n'
      .. '::: {#tabs-1 .tabbed .bare tab-active="' .. value .. '"}\nTabs.\n:::\n'
  end

  -- The fixture vendors the validator release that `vendor.sh --declare`
  -- pins, so the two cannot drift apart.
  local catalogue = read(here .. 'scripts/sources.list'):match('\nsource quarto%-wizard %S+ %S+ (%S+)')
  local manifest = read(here .. 'tests/fixtures/element-check/_extensions/element-check/_dependencies.yml')
  local vendored = manifest:match('quarto%-wizard:.-version: "([^"]+)"')
  check(catalogue ~= nil and vendored == catalogue,
    'the element-check fixture vendors the validator release the catalogue pins',
    string.format('catalogue %s, fixture %s', tostring(catalogue), tostring(vendored)))

  pandoc.system.with_temporary_directory('schema-check-both', function(tmp)
    local extension = tmp .. '/_extensions/element-check'
    assert(os.execute('cp -R ' .. quote(here .. 'tests/fixtures/element-check/_extensions') .. ' '
      .. quote(tmp)), 'cannot copy the element-check fixture into ' .. tmp)
    vendor_modules(extension)
    write(tmp .. '/valid.qmd', document('2'))
    write(tmp .. '/invalid.qmd', document('x'))

    for _, engine_name in ipairs({ 'quarto', 'q2' }) do
      if os.execute(engine_name .. ' --version > /dev/null 2>&1') then
        --- Render one file, and return whether the render succeeded and its log.
        local function render(name, strict)
          local log = tmp .. '/' .. name .. '-' .. engine_name .. (strict and '-strict' or '') .. '.log'
          local env = strict and 'QUARTO_SCHEMA_STRICT=1 ' or 'QUARTO_SCHEMA_STRICT= '
          os.remove(tmp .. '/' .. name .. '.html')
          local ok = os.execute('cd ' .. quote(tmp) .. ' && ' .. env .. engine_name .. ' render '
            .. name .. '.qmd > ' .. quote(log) .. ' 2>&1')
          return ok == true, read(log)
        end

        local ok, log = render('valid', true)
        local got = read(tmp .. '/valid.html'):match('ELEMENT%[(.-)%]')
        equal(got, 'tab-active=number:2|kind=string:div|shared=boolean:false',
          engine_name .. ' resolves an element by class, type and `_any`')
        check(ok, engine_name .. ' renders a valid element in strict mode', log:sub(-400))

        ok, log = render('invalid', false)
        check(ok, engine_name .. ' renders an invalid element outside strict mode', log:sub(-400))
        check(log:find('tab-active', 1, true) ~= nil,
          engine_name .. ' reports an invalid element attribute', log:sub(-400))

        ok, log = render('invalid', true)
        check(not ok, engine_name .. ' fails an invalid element in strict mode', log:sub(-400))
        check(log:find('[element-check]', 1, true) ~= nil and log:find('tab-active', 1, true) ~= nil,
          engine_name .. ' names the finding when strict mode fails the render', log:sub(-400))
      else
        io.stdout:write('skip ', engine_name, ' element checks: ', engine_name, ' is not on the PATH\n')
      end
    end
  end)
end

io.stdout:write('# extension switch on both engines\n')

do
  --- Render the `extension-switch` fixture with each engine on the PATH. Its
  --- filter and its shortcode go through `guard` and `shortcode`, so the
  --- `enabled` option of the schema `optionsKey` turns both off.
  local fixture = here .. 'tests/fixtures/extension-switch/'
  local catalogue = read(here .. 'scripts/sources.list'):match('\nsource quarto%-wizard %S+ %S+ (%S+)')
  local manifest = read(fixture .. '_extensions/extension-switch/_dependencies.yml')
  local vendored = manifest:match('quarto%-wizard:.-version: "([^"]+)"')
  check(catalogue ~= nil and vendored == catalogue,
    'the extension-switch fixture vendors the validator release the catalogue pins',
    string.format('catalogue %s, fixture %s', tostring(catalogue), tostring(vendored)))

  local body = 'x {{< switch >}}\n\n{{< switch >}}\n\n'
    .. 'y {{< switch-text KEPT-INLINE >}}\n\n{{< switch-text KEPT-BLOCK >}}\n'
  local missing = '\n{{< switch-text >}}\n'
  local function document(front)
    return '---\ntitle: Switch\nformat: html\nfilters:\n  - extension-switch\n' .. front .. '---\n\n' .. body
  end

  pandoc.system.with_temporary_directory('extension-switch-both', function(tmp)
    local extension = tmp .. '/_extensions/extension-switch'
    assert(os.execute('cp -R ' .. quote(fixture .. '_extensions') .. ' ' .. quote(tmp)),
      'cannot copy the extension-switch fixture into ' .. tmp)
    vendor_modules(extension)
    write(tmp .. '/_quarto.yml', 'project:\n  type: default\nrevealjs-switch:\n  enabled: true\n')
    write(tmp .. '/on.qmd', document(''))
    write(tmp .. '/off.qmd', document('revealjs-switch:\n  enabled: false\n') .. missing)
    write(tmp .. '/missing.qmd', document('') .. missing .. '\nEND\n')
    write(tmp .. '/old.qmd', document('extensions:\n  extension-switch:\n    enabled: false\n'))
    write(tmp .. '/bare.qmd', document('extensions:\n  extension-switch:\n'))

    for _, engine_name in ipairs({ 'quarto', 'q2' }) do
      if os.execute(engine_name .. ' --version > /dev/null 2>&1') then
        local function render(name)
          local log = tmp .. '/' .. name .. '-' .. engine_name .. '.log'
          os.remove(tmp .. '/' .. name .. '.html')
          local ok = os.execute('cd ' .. quote(tmp) .. ' && ' .. engine_name .. ' render '
            .. name .. '.qmd > ' .. quote(log) .. ' 2>&1')
          return ok == true, read(log)
        end

        local ok, log = render('on')
        check(ok, engine_name .. ' renders a page with the extension on', log:sub(-400))
        local html = ok and read(tmp .. '/on.html') or ''
        check(html:find('SWITCH-ON', 1, true) ~= nil,
          engine_name .. ' runs the filter when `enabled` is `true`', html:sub(-400))
        check(html:find('SC-ON', 1, true) ~= nil,
          engine_name .. ' runs the shortcode when `enabled` is `true`', html:sub(-400))
        check(html:find('TEXT-ON', 1, true) ~= nil and html:find('KEPT', 1, true) == nil,
          engine_name .. ' runs the handler, not the fallback, when `enabled` is `true`', html:sub(-400))

        ok, log = render('missing')
        check(ok, engine_name .. ' renders a page that has a call with a missing argument', log:sub(-400))
        check(log:find('needs its "text" argument', 1, true) ~= nil,
          engine_name .. ' reports a missing required argument when `enabled` is `true`', log:sub(-400))
        html = read(tmp .. '/missing.html')
        check(html:find('TEXT-ON', 1, true) ~= nil and html:find('<p>END</p>', 1, true) ~= nil,
          engine_name .. ' writes the rest of a page that has a call with a missing argument', html:sub(-400))

        ok, log = render('off')
        check(ok, engine_name .. ' renders a page with the extension off, block shortcode included',
          log:sub(-400))
        html = ok and read(tmp .. '/off.html') or ''
        check(html:find('SWITCH-ON', 1, true) == nil,
          engine_name .. ' skips the filter when a page sets `enabled: false`', html:sub(-400))
        check(html:find('SC-ON', 1, true) == nil,
          engine_name .. ' skips the shortcode, inline and in its own block, when a page sets `enabled: false`',
          html:sub(-400))
        check(html:find('y KEPT-INLINE', 1, true) ~= nil and html:find('<p>KEPT-BLOCK</p>', 1, true) ~= nil,
          engine_name .. ' prints the fallback, inline and in its own block, when a page sets `enabled: false`',
          html:sub(-400))
        check(html:find('TEXT-ON', 1, true) == nil,
          engine_name .. ' skips the handler of a shortcode with a fallback when a page sets `enabled: false`',
          html:sub(-400))
        check(log:find('needs its "text" argument', 1, true) == nil,
          engine_name .. ' does not check a call when a page sets `enabled: false`', log:sub(-400))
        check(html:find('<p>x', 1, true) ~= nil,
          engine_name .. ' keeps the page text when the extension is off', html:sub(-400))
        check(not html:find('<p>%s*</p>'),
          engine_name .. ' leaves no empty paragraph where a block shortcode was', html:sub(-400))

        -- The old block is ignored, so the extension stays on, and the
        -- render names the key it reads.
        ok, log = render('old')
        check(ok, engine_name .. ' renders a page that still sets extensions.<name>', log:sub(-400))
        html = ok and read(tmp .. '/old.html') or ''
        check(html:find('SWITCH-ON', 1, true) ~= nil,
          engine_name .. ' ignores the old extensions.<name> block', html:sub(-400))
        check(log:find('"extensions.extension-switch" are ignored', 1, true) ~= nil
            and log:find('"revealjs-switch"', 1, true) ~= nil,
          engine_name .. ' warns that extensions.<name> is ignored and names the optionsKey',
          log:sub(-400))
        -- The fixture builds one checker for its filter and one for its
        -- shortcode, and each reads the options once. A q2 warning shows the
        -- message again in its source snippet, so only the first line of each
        -- warning counts: `(W) ` in Quarto 1, `Warning` in q2.
        local count = 0
        for line in log:gmatch('[^\n]+') do
          if (line:find('(W)', 1, true) or line:find('^Warning'))
            and line:find('"extensions.extension-switch" are ignored', 1, true) then
            count = count + 1
          end
        end
        equal(count, 2, engine_name .. ' warns once per checker about extensions.<name>')

        -- A bare key is YAML null. The engine must deliver it in a form the
        -- check reads as absent, so the page gets no warning.
        ok, log = render('bare')
        check(ok, engine_name .. ' renders a page with a bare extensions.<name> key', log:sub(-400))
        check(log:find('are ignored', 1, true) == nil,
          engine_name .. ' gives no warning for a bare extensions.<name> key', log:sub(-400))
      else
        io.stdout:write('skip ', engine_name, ' extension switch checks: ', engine_name,
          ' is not on the PATH\n')
      end
    end
  end)
end

io.stdout:write('# warning or failure on both engines\n')

do
  --- Render the `warn-or-fail` fixture with each engine on the PATH. A wrong
  --- option is a warning, and strict mode and `logging.fail` end the render.
  --- Each case runs in a filter and in a shortcode, because Quarto 2 handles
  --- an error of each in its own way.
  local fixtures = here .. 'tests/fixtures/'

  local function document(front, body)
    return '---\ntitle: Warn or fail\nformat: html\n' .. front .. '---\n\n' .. body .. '\n\nEND\n'
  end

  pandoc.system.with_temporary_directory('warn-or-fail-both', function(tmp)
    local extension = tmp .. '/_extensions/warn-or-fail'
    assert(os.execute('cp -R ' .. quote(fixtures .. 'warn-or-fail/_extensions') .. ' ' .. quote(tmp)),
      'cannot copy the warn-or-fail fixture into ' .. tmp)
    assert(os.execute('cp -R ' .. quote(fixtures .. 'element-check/_extensions/element-check/_vendor') .. ' '
      .. quote(extension .. '/_vendor')), 'cannot copy the validator into ' .. extension)
    vendor_modules(extension)

    local filters = 'filters:\n  - warn-or-fail\n'
    local wrong = 'extensions:\n  warn-or-fail:\n    size: x\n    mode: z\n'
    write(tmp .. '/options-filter.qmd', document(filters .. wrong, 'FILTER'))
    write(tmp .. '/options-shortcode.qmd', document(wrong, '{{< wf-options >}}'))
    write(tmp .. '/fail-filter.qmd', document(filters, 'FILTER-FAIL'))
    write(tmp .. '/fail-shortcode.qmd', document('', '{{< wf-fail >}}'))

    for _, engine_name in ipairs({ 'quarto', 'q2' }) do
      if os.execute(engine_name .. ' --version > /dev/null 2>&1') then
        --- Render one file, and return its exit status, its log and its page.
        local function render(name, strict)
          local log = tmp .. '/' .. name .. '.log'
          os.remove(tmp .. '/' .. name .. '.html')
          local _, _, status = os.execute('cd ' .. quote(tmp) .. ' && QUARTO_SCHEMA_STRICT='
            .. (strict and '1 ' or ' ') .. engine_name .. ' render ' .. name .. '.qmd > ' .. quote(log) .. ' 2>&1')
          return status, read(log), read(tmp .. '/' .. name .. '.html')
        end

        for _, where in ipairs({ 'filter', 'shortcode' }) do
          local prefix = engine_name .. ', in a ' .. where .. ': '
          local function names_both(log)
            return log:find('[warn-or-fail] size: must be', 1, true) ~= nil
              and log:find('[warn-or-fail] mode: must be', 1, true) ~= nil
          end

          local status, log, html = render('options-' .. where, false)
          equal(status, 0, prefix .. 'a wrong option gives exit status 0')
          -- Quarto 2 shows only the first of several warnings from one shortcode call.
          if engine_name == 'q2' and where == 'shortcode' then
            check(log:find('[warn-or-fail] ', 1, true) ~= nil, prefix .. 'a wrong option is reported', log:sub(-400))
          else
            check(names_both(log), prefix .. 'every wrong option is reported', log:sub(-400))
          end
          check(html:find(where:upper() .. '-RAN', 1, true) ~= nil and html:find('<p>END</p>', 1, true) ~= nil,
            prefix .. 'a wrong option leaves the whole page', html:sub(-400))

          status, log = render('options-' .. where, true)
          equal(status, 1, prefix .. 'a wrong option gives exit status 1 in strict mode')
          check(names_both(log), prefix .. 'strict mode shows every wrong option', log:sub(-400))

          status, log = render('fail-' .. where, false)
          equal(status, 1, prefix .. '`logging.fail` gives exit status 1')
          check(log:find('[warn-or-fail] The ' .. where .. ' cannot go on.', 1, true) ~= nil,
            prefix .. '`logging.fail` shows its message', log:sub(-400))
        end
      else
        io.stdout:write('skip ', engine_name, ' warning or failure checks: ', engine_name,
          ' is not on the PATH\n')
      end
    end
  end)
end

io.stdout:write('# html\n')

do
  -- `resolve_path` answers relative to the running entry point, so the stub
  -- answers relative to a fixture directory, and the dependency Quarto would
  -- add is recorded instead.
  local html = modules['html']
  local previous_quarto = _G.quarto
  local added

  local function from(dir)
    added = nil
    html.reset_dependencies()
    _G.quarto = {
      utils = { resolve_path = function(path) return dir .. '/' .. path end },
      doc = { add_html_dependency = function(config) added = config end },
    }
  end

  local function manifest(dir, text)
    pandoc.system.make_directory(dir, true)
    write(dir .. '/_extension.yml', text)
  end

  pandoc.system.with_temporary_directory('lua-modules-html', function(tmp)
    local root = tmp .. '/_extensions'

    manifest(root .. '/plain', 'title: Plain\nversion: 1.4.1\n')
    from(root .. '/plain')
    returns('the version is read from `_extension.yml`', '1.4.1', html.get_extension_version)

    manifest(root .. '/quoted', 'title: Quoted\r\nversion: "1.2.3"\r\n')
    from(root .. '/quoted')
    returns('a quoted version with CRLF line endings is read without quotes', '1.2.3',
      html.get_extension_version)

    manifest(root .. '/nested', 'contributes:\n  version: 9.9.9\nversion: 2.0.0\n')
    from(root .. '/nested')
    returns('only the top-level `version:` key counts', '2.0.0', html.get_extension_version)

    manifest(root .. '/deep', 'version: 5.0.0\n')
    pandoc.system.make_directory(root .. '/deep/filters', true)
    from(root .. '/deep/filters')
    returns('an entry point in a subfolder finds the manifest above it', '5.0.0',
      html.get_extension_version)

    pandoc.system.make_directory(root .. '/none/filters', true)
    from(root .. '/none/filters')
    local ok, err = pcall(html.get_extension_version)
    check(not ok, 'a missing manifest raises an error', 'it returned ' .. tostring(err))
    check(not ok and tostring(err):find(root .. '/none/_extension.yml', 1, true) ~= nil,
      'the error names the manifest path it searched', tostring(err))
    check(not ok and tostring(err):find('add `version:` to `_extension.yml`', 1, true) ~= nil,
      'the error says how to fix it', tostring(err))

    -- A manifest above the extension, or above an entry point that is not in
    -- an extension at all, belongs to something else and is never read.
    write(tmp .. '/_extension.yml', 'version: 0.0.0\n')
    from(root .. '/none/filters')
    check(not pcall(html.get_extension_version),
      'the search stops at the extension directory inside `_extensions`')
    pandoc.system.make_directory(tmp .. '/outside/sub', true)
    from(tmp .. '/outside/sub')
    local outside_ok, outside = pcall(html.get_extension_version)
    check(not outside_ok, 'outside `_extensions` only the entry point directory is searched',
      'it returned ' .. tostring(outside))

    -- The first manifest found is the extension's own, even without a
    -- version, so an `<owner>/_extension.yml` above it is never read.
    manifest(root .. '/owner', 'version: 0.0.1\n')
    manifest(root .. '/owner/named', 'title: Named\n')
    from(root .. '/owner/named')
    local named_ok, named = pcall(html.get_extension_version)
    check(not named_ok, 'the search stops at the first manifest, even one without a version',
      'it returned ' .. tostring(named))

    manifest(root .. '/one', 'version: 1.0.0\n')
    manifest(root .. '/two', 'version: 2.0.0\n')
    from(root .. '/one')
    returns('the first of two extensions gets its own version', '1.0.0', html.get_extension_version)
    from(root .. '/two')
    returns('the second of two extensions gets its own version', '2.0.0', html.get_extension_version)

    manifest(root .. '/dep', 'version: 3.0.0\n')
    from(root .. '/dep')
    html.ensure_html_dependency({ name = 'x' })
    equal(added and added.version, '3.0.0',
      '`ensure_html_dependency` takes the manifest version when none is given')

    from(root .. '/plain')
    html.ensure_html_dependency({ name = 'y', version = '4.1.1' })
    equal(added and added.version, '4.1.1', 'an explicit version wins over the manifest')

    from(root .. '/none/filters')
    html.ensure_html_dependency({ name = 'twice', version = '1.0.0' })
    local again_ok, again = pcall(html.ensure_html_dependency, { name = 'twice' })
    check(again_ok and again == false,
      'a dependency already added is skipped without reading a version', tostring(again))

    from(root .. '/none/filters')
    local dep_ok = pcall(html.ensure_html_dependency, { name = 'z' })
    check(not dep_ok and added == nil,
      '`ensure_html_dependency` raises and adds nothing when no version can be read')
  end)

  html.reset_dependencies()
  _G.quarto = previous_quarto
end

io.stdout:write('# embedded\n')

do
  -- Quarto keeps a stack of running scripts, and `resolve_path` answers
  -- relative to its top. The stub keeps the same stack and, like Quarto's
  -- `withScriptFile`, returns only the first value of the callback, so the
  -- checks see what a bundled filter sees inside a real render.
  local embedded = modules['embedded']
  local previous_quarto, previous_internal = _G.quarto, _G._quarto
  local stack, debug_messages, warnings = {}, {}, {}

  _G._quarto = {
    withScriptFile = function(file, callback)
      table.insert(stack, file)
      local result = callback()
      table.remove(stack, #stack)
      return result
    end,
  }
  _G.embedded_test_top = function() return stack[#stack] end

  local function project(root)
    _G.quarto = {
      project = { directory = root },
      log = {
        debug = function(message) debug_messages[#debug_messages + 1] = message end,
        warning = function(message) warnings[#warnings + 1] = message end,
      },
    }
  end

  local function manifest(dir, name)
    pandoc.system.make_directory(dir, true)
    write(dir .. '/' .. (name or '_extension.yml'), 'title: Copy\n')
  end

  pandoc.system.with_temporary_directory('lua-modules-embedded', function(tmp)
    local entry = tmp .. '/bundled/veil/veil.lua'
    pandoc.system.make_directory(tmp .. '/bundled/veil', true)
    write(entry, table.concat({
      'loaded_from = PANDOC_SCRIPT_FILE',
      'return { {',
      '  traverse = "topdown",',
      '  Str = function(el) return el, false end,',
      '} }',
    }, '\n'))

    --- Load the bundled entry from a project, and tell whether it was skipped.
    local function skipped_in(root)
      project(root)
      return next(embedded.load('veil', entry)) == nil
    end

    pandoc.system.make_directory(tmp .. '/empty', true)
    check(not skipped_in(tmp .. '/empty'), 'a project without `_extensions` has no copy')

    manifest(tmp .. '/owned/_extensions/local/veil')
    check(skipped_in(tmp .. '/owned'), 'a copy under `_extensions/<owner>/<name>` is found')

    manifest(tmp .. '/bare/_extensions/veil')
    check(skipped_in(tmp .. '/bare'), 'a copy under `_extensions/<name>` is found')

    manifest(tmp .. '/yaml/_extensions/local/veil', '_extension.yaml')
    check(skipped_in(tmp .. '/yaml'), 'a copy with `_extension.yaml` is found')

    manifest(tmp .. '/other/_extensions/local/other')
    check(not skipped_in(tmp .. '/other'), 'a copy of another extension does not count')

    check(not skipped_in(nil), 'a render outside a project has no copy')

    debug_messages = {}
    skipped_in(tmp .. '/owned')
    equal(#debug_messages, 1, 'the skip is logged once at debug level')
    check((debug_messages[1] or ''):find(tmp .. '/owned/_extensions/local/veil', 1, true) ~= nil,
      'the message names the project copy', debug_messages[1])

    project(tmp .. '/empty')
    local filters = embedded.load('veil', entry)
    equal(#filters, 1, 'without a project copy, the list of filters is kept')
    local filter = filters[1] or {}
    equal(filter.traverse, 'topdown', 'a field that is not a function is kept as it is')
    local first, second = filter.Str(pandoc.Str('x'))
    check(first ~= nil and first.text == 'x' and second == false,
      'a handler keeps every value it returns', tostring(second))

    local env_entry = tmp .. '/bundled/veil/env.lua'
    write(env_entry, 'return { Para = function() return embedded_test_top() end }')
    local single = embedded.load('veil', env_entry)
    check(#single == 1 and type(single[1].Para) == 'function',
      'a single filter table is returned as a list of one filter')
    equal(single[1].Para(pandoc.Para({})), env_entry,
      'a handler runs with the bundled entry on top of the script stack')

    local global_entry = tmp .. '/bundled/veil/global.lua'
    write(global_entry, 'function Para(el) return el end\nfile_seen = PANDOC_SCRIPT_FILE\n')
    local collected = embedded.load('veil', global_entry)[1] or {}
    check(type(collected.Para) == 'function',
      'an entry that returns nothing gives the functions it defines as its filter')
    equal(collected.file_seen, nil, 'only functions are collected from such an entry')

    local probe_entry = tmp .. '/bundled/veil/probe.lua'
    write(probe_entry, table.concat({
      'local at_load = embedded_test_top()',
      'return { Meta = function() return PANDOC_SCRIPT_FILE end, Div = function() return at_load end }',
    }, '\n'))
    local probe = embedded.load('veil', probe_entry)[1]
    equal(probe.Meta(nil), probe_entry, 'the entry sees its own path as `PANDOC_SCRIPT_FILE`')
    equal(probe.Div(nil), probe_entry, 'the entry loads with itself on top of the script stack')
    equal(rawget(_G, 'loaded_from'), nil, 'the entry does not write to the global environment')

    local mismatch_ok, mismatch = pcall(embedded.load, 'prism', entry)
    check(not mismatch_ok and tostring(mismatch):find('prism', 1, true) ~= nil
      and tostring(mismatch):find(entry, 1, true) ~= nil,
      'a name that is not the folder of the entry raises an error with both', tostring(mismatch))

    local internal = _G._quarto
    _G._quarto = nil
    local missing_ok, missing = pcall(embedded.load, 'veil', entry)
    _G._quarto = internal
    check(not missing_ok and tostring(missing):find('_quarto.withScriptFile', 1, true) ~= nil
      and tostring(missing):find(entry, 1, true) ~= nil,
      'without the internal Quarto API, `load` names it and the entry', tostring(missing))

    _G._quarto = nil
    project(tmp .. '/owned')
    local skip_ok, skip = pcall(embedded.load, 'veil', entry)
    _G._quarto = internal
    check(skip_ok and next(skip) == nil,
      'with a project copy, `load` skips without the internal Quarto API', tostring(skip))

    --- Load the bundled entry with `quarto2 = false` on one Quarto version.
    local function load_without_quarto2(root, version, without_internal)
      project(root)
      _G.quarto.version = pandoc.types.Version(version)
      _G.quarto.utils = { resolve_path = function(path) return path end }
      _G.quarto.doc = {}
      _G.quarto.metadata = { get = function() return pandoc.List({ 'veil' }) end }
      _G._quarto = not without_internal and internal or nil
      warnings = {}
      local loaded = embedded.load('veil', entry, { quarto2 = false })
      _G._quarto = internal
      return loaded
    end
    -- The version is 0 where Quarto 2 runs a filter inside Pandoc.
    for _, version in ipairs({ '2.0.56', '0' }) do
      check(next(load_without_quarto2(tmp .. '/empty', version, version ~= '0')) == nil,
        'version ' .. version .. ' skips a bundled filter with `quarto2 = false`')
      equal(#warnings, 1, 'version ' .. version .. ' warns once about it')
      equal(warnings[1], '[embedded] veil is skipped: it does not run on Quarto 2 yet.',
        'version ' .. version .. ' names the extension in the warning')
    end
    for _, version in ipairs({ '1.12.4', '99.9.9' }) do
      equal(#load_without_quarto2(tmp .. '/empty', version), 1,
        'version ' .. version .. ' ignores `quarto2 = false`')
      equal(#warnings, 0, 'version ' .. version .. ' does not warn about it')
    end
    load_without_quarto2(tmp .. '/owned', '2.0.56', true)
    equal(#warnings, 0, 'a project copy that replaces the bundled filter gives no `quarto2` warning')

    -- On Quarto 2, the paths of the bundled entry start from its own folder.
    do
      local alias_entry = tmp .. '/bundled/veil/alias.lua'
      write(alias_entry, table.concat({
        'local at_load = quarto.utils.resolve_path("a.lua")',
        'return { Div = function() return at_load end, Meta = function()',
        '  local utils, doc = quarto.utils, quarto.doc',
        '  doc.include_file("in-header", "a.html")',
        '  doc.includeFile("in-header", "b.html")',
        '  doc.addHtmlDependency({ name = "d", stylesheets = { "c.css" } })',
        '  return { utils.resolve_path("x"), utils.resolvePath("y"), utils.resolve_path("/z") }',
        'end }',
      }, '\n'))
      project(tmp .. '/empty')
      _G.quarto.version = pandoc.types.Version('2.0.56')
      local calls = {}
      local function identity(path) return path end
      local function include(_, path) calls[#calls + 1] = path end
      local function depend(dep) calls[#calls + 1] = dep.stylesheets[1] end
      _G.quarto.utils = { resolve_path = identity, resolvePath = identity }
      _G.quarto.doc = { include_file = include, includeFile = include, addHtmlDependency = depend,
        add_html_dependency = depend }
      -- Quarto 2 has no `_quarto` for its own filters.
      _G._quarto = nil
      local loaded = embedded.load('veil', alias_entry)[1]
      local paths = loaded.Meta(nil)
      _G._quarto = internal
      local dir = tmp .. '/bundled/veil/'
      equal(loaded.Div(nil), dir .. 'a.lua',
        'on Quarto 2, without the internal Quarto API, `resolve_path` starts from the bundled entry at load time')
      equal(table.concat(paths, ' '), dir .. 'x ' .. dir .. 'y /z',
        'on Quarto 2, `resolve_path` and `resolvePath` start from the folder of the bundled entry')
      equal(table.concat(calls, ' '), dir .. 'a.html ' .. dir .. 'b.html ' .. dir .. 'c.css',
        'on Quarto 2, `include_file` and the camel case names do the same')
      check(_G.quarto.utils.resolve_path == identity and _G.quarto.utils.resolvePath == identity
        and _G.quarto.doc.includeFile == include and _G.quarto.doc.addHtmlDependency == depend,
        'the Quarto functions come back after a call')
    end

    manifest(tmp .. '/loose/_extensions/local/veil')
    project(nil)
    _G.quarto.doc = { input_file = tmp .. '/loose/doc.qmd' }
    check(next(embedded.load('veil', entry)) == nil,
      'outside a project, a copy next to the input file is found')

    local scalar_entry = tmp .. '/bundled/veil/scalar.lua'
    write(scalar_entry, 'return true')
    project(tmp .. '/empty')
    local scalar_ok, scalar = pcall(embedded.load, 'veil', scalar_entry)
    check(not scalar_ok and tostring(scalar):find(scalar_entry, 1, true) ~= nil
      and tostring(scalar):find('boolean', 1, true) ~= nil,
      'an entry that returns something other than a filter raises an error naming it', tostring(scalar))

    manifest(tmp .. '/nested/posts/one/_extensions/local/veil')
    pandoc.system.make_directory(tmp .. '/nested/_extensions', true)
    project(tmp .. '/nested')
    _G.quarto.doc = { input_file = tmp .. '/nested/posts/one/index.qmd' }
    check(next(embedded.load('veil', entry)) == nil,
      'in a project, a copy next to an input file in a subfolder is found')

    local list_entry = tmp .. '/bundled/veil/list.lua'
    write(list_entry, 'return { function() end }')
    project(tmp .. '/empty')
    local list_ok, list_err = pcall(embedded.load, 'veil', list_entry)
    check(not list_ok and tostring(list_err):find(list_entry, 1, true) ~= nil
      and tostring(list_err):find('1', 1, true) ~= nil,
      'a list item that is not a filter raises an error naming the entry and the item', tostring(list_err))

    local topdown_entry = tmp .. '/bundled/veil/topdown.lua'
    write(topdown_entry, 'traverse = "topdown"\nfunction Para(el) return el end\n')
    local topdown = embedded.load('veil', topdown_entry)[1] or {}
    equal(topdown.traverse, 'topdown', 'an entry that returns nothing keeps its `traverse` setting')
    equal(topdown.PANDOC_SCRIPT_FILE, nil, 'the injected script path is not part of the filter')

    -- Quarto lists the filters of the page in `param('quarto-filters')`, so
    -- the stub answers with the entry points that a render would give.
    local previous_param = rawget(_G, 'param')
    local function filters(entry_points, before, after)
      _G.param = function(name)
        if name == 'quarto-filters' then
          return { entryPoints = entry_points or {}, beforeQuartoFilters = before or {},
            afterQuartoFilters = after or {}, quartoFilters = {} }
        end
      end
    end
    local owned_copy = tmp .. '/owned/_extensions/local/veil'

    filters({ { at = 'pre-quarto', path = owned_copy .. '/veil.lua' } })
    check(skipped_in(tmp .. '/owned'), 'a copy that the page names in `filters` is skipped')

    filters({}, { owned_copy .. '/veil.lua' })
    check(skipped_in(tmp .. '/owned'), 'a copy named in the list before the Quarto filters is skipped')

    filters({}, {}, { { path = owned_copy .. '/veil.lua' } })
    check(skipped_in(tmp .. '/owned'), 'a copy named in the list after the Quarto filters is skipped')

    filters({ { at = 'pre-quarto', path = tmp .. '/elsewhere/veil.lua' } })
    check(not skipped_in(tmp .. '/owned'), 'a copy that the page does not name leaves the bundled filter on')

    filters({ { at = 'pre-quarto', path = owned_copy .. '-extra/veil.lua' } })
    check(not skipped_in(tmp .. '/owned'), 'a named filter in a folder that only starts like the copy does not count')

    manifest(tmp .. '/cased/_extensions/local/Veil')
    filters({ { at = 'pre-quarto', path = tmp .. '/cased/_extensions/local/Veil/veil.lua' } })
    check(not skipped_in(tmp .. '/cased'), 'a copy whose folder name differs in case is not the same extension')

    manifest(tmp .. '/proj2/x/_extensions/local/veil')
    filters({ { at = 'pre-quarto', path = tmp .. '/proj2/x/_extensions/local/veil/veil.lua' } })
    project(tmp .. '/proj')
    pandoc.system.make_directory(tmp .. '/proj', true)
    _G.quarto.doc = { input_file = tmp .. '/proj2/x/doc.qmd' }
    check(next(embedded.load('veil', entry)) ~= nil,
      'a folder that only starts like the project directory is not searched')

    filters({ { at = 'pre-quarto', path = owned_copy .. '/veil.lua' } })
    project(tmp .. '/owned/')
    _G.quarto.doc = { input_file = tmp .. '/owned/doc.qmd' }
    check(next(embedded.load('veil', entry)) == nil, 'a project directory with a trailing separator still finds the copy')

    project('/')
    _G.quarto.doc = { input_file = tmp .. '/owned/doc.qmd' }
    check(next(embedded.load('veil', entry)) == nil, 'a project at the file system root still finds the copy and stops')

    _G.param = function(name)
      if name == 'quarto-filters' then
        return { quartoFilters = {} }
      end
    end
    check(skipped_in(tmp .. '/owned'), 'a filter list in a shape the module does not know keeps the copy first')

    _G.param = function() error('params are not ready') end
    local raised_ok, raised = pcall(skipped_in, tmp .. '/owned')
    check(raised_ok and raised == true, 'a filter list that raises an error keeps the copy first', tostring(raised))

    -- Quarto 2 gives no `quarto-filters` parameter to its own filters. The
    -- `filters` metadata lists what the page, the project and the format name,
    -- as they wrote it.
    _G.param = nil
    write(owned_copy .. '/veil.lua', 'return {}')
    pandoc.system.make_directory(tmp .. '/owned/posts', true)

    --- Load in the owned project, from a page in a subdirectory, on Quarto 2.
    local function skipped_with_metadata(entries)
      project(tmp .. '/owned')
      _G.quarto.version = pandoc.types.Version('2.0.56')
      _G.quarto.utils = { resolve_path = function(path) return path end }
      _G.quarto.doc = { input_file = tmp .. '/owned/posts/doc.qmd' }
      _G.quarto.metadata = { get = function(key) return key == 'filters' and entries or nil end }
      warnings = {}
      return next(embedded.load('veil', entry)) == nil
    end

    local wrapper = '_extensions/outer/bundled/veil.lua'
    local in_page = '../_extensions/local/veil/veil.lua'
    for _, case in ipairs({
      { 'its name', 'veil' },
      { 'its name as Inlines', pandoc.Inlines({ pandoc.Str('veil') }) },
      { 'its owner and name', 'local/veil' },
      { 'a path from the page', in_page },
      { 'a path from the project', '_extensions/local/veil/veil.lua' },
      { 'a path from the root of the project', '/_extensions/local/veil/veil.lua' },
      { 'an absolute path', owned_copy .. '/veil.lua' },
      { 'a path and a stage', { path = in_page, at = 'post-quarto' } },
      { 'its name and a stage', { path = pandoc.Inlines({ pandoc.Str('veil') }), at = 'post-quarto' } },
    }) do
      check(skipped_with_metadata(pandoc.List({ wrapper, case[2] })) and #warnings == 0,
        'the `filters` metadata names the copy by ' .. case[1], warnings[1])
    end
    for _, case in ipairs({
      { 'only the wrapper', wrapper },
      { 'a longer name', 'myveil' },
      { 'a file with the name of the extension', '../veil.lua' },
      { 'the bundled entry', entry },
    }) do
      check(not skipped_with_metadata(pandoc.List({ wrapper, case[2] })) and #warnings == 0,
        'the `filters` metadata with ' .. case[1] .. ' leaves the bundled filter on', warnings[1])
    end
    for description, entries in pairs({
      ['a path that no folder of the page resolves'] = pandoc.List({ wrapper, 'elsewhere/veil/veil.lua' }),
      ['no list'] = false,
    }) do
      check(skipped_with_metadata(entries) and #warnings == 1
        and warnings[1]:find('[embedded] veil', 1, true) == 1 and warnings[1]:find(owned_copy, 1, true) ~= nil,
        'on Quarto 2, ' .. description .. ' skips the bundled filter and warns once', warnings[1])
    end

    -- Quarto 2 does not tell the plugins of the format from those of the page.
    _G.quarto.metadata.get = function() return pandoc.List({ wrapper, 'veil' }) end
    equal(#embedded.load('veil', entry, { plugin = true }), 0, 'on Quarto 2, the plugin option adds no check')

    -- For Typst, Quarto 2 runs the filters after `quarto` without a project
    -- directory, but with the resolved filter list.
    for _, case in ipairs({
      { 'names the copy', owned_copy .. '/veil.lua', true },
      { 'does not name the copy', tmp .. '/format/bundled/veil.lua', false },
      { 'names the bundled entry', tmp .. '/bundled/other/../veil/veil.lua', false },
    }) do
      filters({ { at = 'post-quarto', path = case[2] } })
      project(nil)
      _G.quarto.version = pandoc.types.Version('0')
      _G.quarto.utils = { resolve_path = function(path) return path end }
      _G.quarto.doc = { input_file = tmp .. '/owned' }
      equal(next(embedded.load('veil', entry)) == nil, case[3],
        'without a project directory on Quarto 2, a list that ' .. case[1]
          .. (case[3] and ' turns the bundled filter off' or ' leaves the bundled filter on'))
    end

    -- A bundled filter can need to run before another filter of the format.
    -- A project copy runs where the page lists it, so `before` makes `load`
    -- warn when the copy runs after one of the named filters.
    local copy_entry = { at = 'pre-quarto', path = owned_copy .. '/veil.lua' }
    local window_entry = { at = 'pre-quarto', path = tmp .. '/format/bundled/code-window.lua' }

    --- Load in the owned project with a filter list and options, and return
    --- the filters and the warnings of that call.
    local function load_ordered(entry_points, options)
      filters(entry_points)
      project(tmp .. '/owned')
      local first = #warnings + 1
      local loaded = embedded.load('veil', entry, options)
      return loaded, { table.unpack(warnings, first) }
    end

    local loaded, ordered = load_ordered({ window_entry, copy_entry }, { before = { 'code-window' } })
    check(next(loaded) == nil, 'a copy that runs after a `before` filter still replaces the bundled filter')
    check(#ordered == 1 and ordered[1]:find(owned_copy, 1, true) ~= nil
      and ordered[1]:find('code-window', 1, true) ~= nil,
      'a copy that runs after a `before` filter warns with the copy and the filter', ordered[1])

    _, ordered = load_ordered({ copy_entry, window_entry }, { before = { 'code-window' } })
    check(#ordered == 0, 'a copy that runs before the `before` filter does not warn', ordered[1])

    _, ordered = load_ordered({ window_entry, { at = 'pre-ast', path = copy_entry.path } }, { before = { 'code-window' } })
    check(#ordered == 0, 'a copy in an earlier stage runs first, whatever its place in the list', ordered[1])

    _, ordered = load_ordered({ { at = 'post-quarto', path = window_entry.path }, copy_entry }, { before = { 'code-window' } })
    check(#ordered == 0, 'a `before` filter in a later stage runs after the copy', ordered[1])

    _, ordered = load_ordered({ window_entry, copy_entry })
    check(#ordered == 0, 'without `before`, a copy after another filter does not warn', ordered[1])

    _, ordered = load_ordered({ { at = 'pre-quarto', path = tmp .. '/format/bundled/code-window-extra.lua' }, copy_entry },
      { before = { 'code-window' } })
    check(#ordered == 0, 'a filter whose name only starts like a `before` name does not count', ordered[1])

    _, ordered = load_ordered({ { at = 'post-quarto', path = window_entry.path }, copy_entry,
      { at = 'pre-ast', path = tmp .. '/project/code-window.lua' } }, { before = { 'code-window' } })
    check(#ordered == 1, 'a `before` filter listed twice counts where it runs first', ordered[1])

    _, ordered = load_ordered({ window_entry, { at = 'pre-quarto', path = owned_copy .. '/main.lua' } },
      { before = { 'code-window' } })
    check(#ordered == 1, 'a copy whose entry has another file name is still checked', ordered[1])

    filters({ window_entry, copy_entry })
    project(tmp .. '/owned')
    local bad_ok, bad = pcall(embedded.load, 'veil', entry, { before = false })
    check(not bad_ok and tostring(bad):find('before', 1, true) ~= nil,
      'a `before` option that is not a list stops with a message that names it', tostring(bad))

    for _, wrong in ipairs({ { 'code-window.lua' }, { {} }, { '' }, { 'mcanouil/code-window' }, { 'code-window.Lua' } }) do
      local wrong_ok, wrong_err = pcall(embedded.load, 'veil', entry, { before = wrong })
      check(not wrong_ok and tostring(wrong_err):find('before', 1, true) ~= nil,
        'a `before` name that is not a bare filter name stops with a message that names it', tostring(wrong_err))
    end

    -- A bundled extension that also gives a Reveal.js plugin or a shortcode
    -- can end up split: the Lua of one copy with the plugin or the shortcode
    -- of the other. The options make `load` warn about it.
    local named_filter = { { at = 'pre-quarto', path = owned_copy .. '/veil.lua' } }
    local resolved_plugin = { name = 'RevealVeil', path = tmp .. '/bundled/veil' }

    local veil_named = pandoc.Inlines({ pandoc.Str('veil') })

    --- Load with options in a project, run the plugin check on the page
    --- metadata, and return the warnings and the number of filters.
    --- Without `entry_points`, Quarto gives no filter list.
    local function split_warnings(root, entry_points, plugins, options, format)
      if entry_points then
        filters(entry_points)
      else
        _G.param = nil
      end
      project(root)
      _G.quarto.doc = { is_format = function(name) return name == (format or 'revealjs') end }
      warnings = {}
      local loaded = embedded.load('veil', entry, options)
      local value = plugins or {}
      if pandoc.utils.type(value) == 'table' then
        value = pandoc.List(value)
      end
      local meta = { ['revealjs-plugins'] = value }
      for _, filter in ipairs(loaded) do
        if type(filter.Meta) == 'function' then
          filter.Meta(meta)
        end
      end
      return warnings, #loaded
    end

    local plugin = { plugin = true }
    local found = split_warnings(tmp .. '/owned', named_filter, { resolved_plugin }, plugin)
    equal(#found, 1, 'a copy named in `filters` only warns once')
    local message = found[1] or ''
    check(message:find('[embedded]', 1, true) == 1 and message:find('veil', 1, true) ~= nil
      and message:find('`filters`', 1, true) ~= nil and message:find('`revealjs-plugins`', 1, true) ~= nil
      and message:find('Name the copy in both lists.', 1, true) ~= nil,
      'the warning names the tool, both lists, and the fix', message)

    found = split_warnings(tmp .. '/owned', {}, { resolved_plugin, veil_named }, plugin)
    equal(#found, 1, 'a copy named in `revealjs-plugins` only warns once')

    found = split_warnings(tmp .. '/owned', named_filter, { resolved_plugin, veil_named }, plugin)
    equal(#found, 0, 'a copy named in both lists does not warn')

    found = split_warnings(tmp .. '/owned', {}, { resolved_plugin }, plugin)
    equal(#found, 0, 'a copy named in neither list does not warn')

    found = split_warnings(tmp .. '/owned', named_filter, {}, plugin, 'html')
    equal(#found, 0, 'a page that is not a deck does not warn about plugins')

    found = split_warnings(tmp .. '/owned', named_filter, veil_named, plugin)
    equal(#found, 0, 'a single plugin given without a list matches the copy')

    found = split_warnings(tmp .. '/owned', named_filter, { 'local/veil' }, plugin)
    equal(#found, 0, 'a plugin named with its owner matches the copy')

    found = split_warnings(tmp .. '/owned', named_filter, { 'myveil' }, plugin)
    equal(#found, 1, 'a plugin with a longer name is not a match')

    found = split_warnings(tmp .. '/owned', named_filter, { '_extensions/local/veil' }, plugin)
    equal(#found, 0, 'a plugin named by the path of the copy matches')

    local with_count
    found, with_count = split_warnings(tmp .. '/empty', {}, { 'veil' }, plugin)
    local _, without_count = split_warnings(tmp .. '/empty', {}, { 'veil' })
    check(#found == 0 and with_count == without_count,
      'without a project copy, the plugin option adds no check', with_count .. ' and ' .. without_count)

    found = split_warnings(tmp .. '/owned', nil, { 'veil' }, plugin)
    equal(#found, 0, 'without a filter list from Quarto, the plugin option does not warn')

    local _, plain_count = split_warnings(tmp .. '/owned', {}, {})
    equal(plain_count, 1, 'without options, `load` adds no check filter')

    local shortcode = { shortcode = true }
    found = split_warnings(tmp .. '/owned', {}, {}, shortcode)
    equal(#found, 1, 'a shortcode copy that `filters` does not name warns once')
    message = found[1] or ''
    check(message:find('[embedded]', 1, true) == 1 and message:find('veil', 1, true) ~= nil
      and message:find('shortcodes', 1, true) ~= nil and message:find('Name the copy in `filters`.', 1, true) ~= nil,
      'the shortcode warning names the tool, the shortcodes, and the fix', message)

    found = split_warnings(tmp .. '/owned', named_filter, {}, shortcode)
    equal(#found, 0, 'a shortcode copy named in `filters` does not warn')

    found = split_warnings(tmp .. '/empty', {}, {}, shortcode)
    equal(#found, 0, 'without a project copy, the shortcode option does not warn')

    _G.param = previous_param
  end)

  _G.embedded_test_top = nil
  _G.quarto, _G._quarto = previous_quarto, previous_internal
end

io.stdout:write('# embedded in a render\n')

--- A filter extension bundles `veil` under its own `_extensions/` and names a
--- wrapper that calls `load`. The bundled entry reads a file next to it through
--- `resolve_path`, so the page shows whether the internal script stack works in
--- a real render, and whether a project copy turns the bundled one off.
do
  pandoc.system.with_temporary_directory('lua-modules-embedded-render', function(tmp)
    local outer = tmp .. '/_extensions/outer'
    local bundled = outer .. '/_extensions/owner/veil'
    pandoc.system.make_directory(outer .. '/_vendor/quarto-lua-modules', true)
    pandoc.system.make_directory(outer .. '/bundled', true)
    pandoc.system.make_directory(bundled, true)
    assert(os.execute('cp ' .. quote(here .. 'modules/embedded.lua') .. ' '
      .. quote(outer .. '/_vendor/quarto-lua-modules/')), 'cannot copy the module into ' .. outer)
    write(outer .. '/_extension.yml',
      'title: Outer\nversion: 1.0.0\ncontributes:\n  filters:\n    - bundled/veil.lua\n')
    write(outer .. '/bundled/veil.lua', table.concat({
      "local embedded = require(quarto.utils.resolve_path('../_vendor/quarto-lua-modules/embedded.lua'):gsub('%.lua$', ''))",
      "return embedded.load('veil', quarto.utils.resolve_path('../_extensions/owner/veil/veil.lua'))",
    }, '\n') .. '\n')
    write(bundled .. '/_extension.yml', 'title: Veil\nversion: 0.1.0\ncontributes:\n  filters:\n    - veil.lua\n')
    write(bundled .. '/resource.txt', 'bundled-resource')
    write(bundled .. '/veil.lua', table.concat({
      "local function text()",
      "  local handle = assert(io.open(quarto.utils.resolve_path('resource.txt'), 'r'))",
      "  local content = handle:read('a')",
      "  handle:close()",
      "  return content",
      "end",
      "local at_load = text()",
      "return { Pandoc = function(doc)",
      "  doc.blocks:insert(pandoc.Para({ pandoc.Str(at_load .. '/' .. text()) }))",
      "  return doc",
      "end }",
    }, '\n') .. '\n')
    write(tmp .. '/_quarto.yml', 'project:\n  type: default\n')
    local function page_filters(names)
      write(tmp .. '/doc.qmd', '---\ntitle: Probe\nformat: html\nfilters:\n  - ' .. table.concat(names, '\n  - ') .. '\n---\n\nText.\n')
    end

    local function render(command)
      os.remove(tmp .. '/doc.html')
      os.execute('cd ' .. quote(tmp) .. ' && ' .. command .. ' render doc.qmd > render.log 2>&1')
      return read(tmp .. '/doc.html'), read(tmp .. '/render.log')
    end

    for _, engine in ipairs({ 'quarto', 'q2' }) do
      local description = engine .. ' runs a bundled filter whose paths resolve against the bundled copy'
      if os.execute(engine .. ' --version > /dev/null 2>&1') then
        os.remove(tmp .. '/_extensions/local/veil/_extension.yml')
        os.remove(tmp .. '/_extensions/local/veil/veil.lua')
        page_filters({ 'outer' })
        local page, output = render(engine)
        check(page:find('bundled-resource/bundled-resource', 1, true) ~= nil, description, output:sub(-600))

        pandoc.system.make_directory(tmp .. '/_extensions/local/veil', true)
        write(tmp .. '/_extensions/local/veil/_extension.yml',
          'title: Veil\nversion: 9.9.9\ncontributes:\n  filters:\n    - veil.lua\n')
        write(tmp .. '/_extensions/local/veil/veil.lua',
          "return { Pandoc = function(doc) doc.blocks:insert(pandoc.Para({ pandoc.Str('project-copy') })) return doc end }\n")
        page_filters({ 'outer', 'veil' })
        page, output = render(engine)
        check(page:find('project-copy', 1, true) ~= nil and page:find('bundled-resource', 1, true) == nil,
          engine .. ' skips the bundled filter when the project has its own copy', output:sub(-600))

        page_filters({ 'outer' })
        page, output = render(engine)
        check(page:find('bundled-resource', 1, true) ~= nil and page:find('project-copy', 1, true) == nil,
          engine .. ' runs the bundled filter when the page does not name the project copy', output:sub(-600))

        -- Each way to name the copy, from a page in a subdirectory. Quarto 1
        -- lists a path as it is written, so `load` does not see that it is in
        -- the copy, and both filters run. Only Quarto 2 checks the paths.
        pandoc.system.make_directory(tmp .. '/posts', true)
        for _, case in ipairs({
          { 'by its owner and name', page = 'local/veil' },
          { 'by a path', q2 = true, page = '../_extensions/local/veil/veil.lua' },
          { 'by a path and a stage', q2 = true, page = '{ path: ../_extensions/local/veil/veil.lua, at: post-quarto }' },
          { 'by its name and a stage', page = '{ path: veil, at: post-quarto }' },
          { 'by its name in `_quarto.yml`', project = 'veil' },
          { 'by a path in `_quarto.yml`', q2 = true, project = '_extensions/local/veil/veil.lua' },
        }) do
          if engine == 'q2' or not case.q2 then
            write(tmp .. '/_quarto.yml', 'project:\n  type: default\n'
              .. (case.project and 'filters:\n  - outer\n  - ' .. case.project .. '\n' or ''))
            write(tmp .. '/posts/doc.qmd', '---\ntitle: Probe\nformat: html\n'
              .. (case.page and 'filters:\n  - outer\n  - "@"\n' or ''):gsub('"@"', case.page or '') .. '---\n\nText.\n')
            os.remove(tmp .. '/posts/doc.html')
            os.execute('cd ' .. quote(tmp) .. ' && ' .. engine .. ' render posts/doc.qmd > render.log 2>&1')
            page, output = read(tmp .. '/posts/doc.html'), read(tmp .. '/render.log')
            check(page:find('project-copy', 1, true) ~= nil and page:find('bundled-resource', 1, true) == nil,
              engine .. ' runs only the project copy when it is named ' .. case[1], output:sub(-600))
          end
        end
        write(tmp .. '/_quarto.yml', 'project:\n  type: default\n')

        -- The plugin check does not run on Quarto 2.
        if engine == 'q2' then
          goto next_engine
        end

        -- A copy that also gives a Reveal.js plugin, named in only one list.
        do
          write(outer .. '/bundled/veil.lua', table.concat({
            "local embedded = require(quarto.utils.resolve_path('../_vendor/quarto-lua-modules/embedded.lua'):gsub('%.lua$', ''))",
            "return embedded.load('veil', quarto.utils.resolve_path('../_extensions/owner/veil/veil.lua'), { plugin = true })",
          }, '\n') .. '\n')
          write(tmp .. '/_extensions/local/veil/_extension.yml', table.concat({
            'title: Veil', 'version: 9.9.9', 'contributes:', '  filters:', '    - veil.lua',
            '  revealjs-plugins:', '    - name: RevealVeilStub', '      script:', '        - plugin.js', '',
          }, '\n'))
          write(tmp .. '/_extensions/local/veil/plugin.js',
            "window.RevealVeilStub = function () { return { id: 'veil-stub', init: function () {} }; };\n")
          local function deck(plugins)
            local lines = { '---', 'title: Probe', 'format: revealjs', 'filters:', '  - outer', '  - veil' }
            if plugins then
              lines[#lines + 1] = 'revealjs-plugins:'
              lines[#lines + 1] = '  - veil'
            end
            write(tmp .. '/doc.qmd', table.concat(lines, '\n') .. '\n---\n\n## Slide\n')
          end
          local split_warning = 'Name the copy in both lists.'
          deck(false)
          page, output = render(engine)
          check(output:find(split_warning, 1, true) ~= nil,
            engine .. ' warns when a deck names the project copy in `filters` only', output:sub(-600))
          deck(true)
          page, output = render(engine)
          check(page:find('project-copy', 1, true) ~= nil and output:find(split_warning, 1, true) == nil,
            engine .. ' does not warn when a deck names the project copy in both lists', output:sub(-600))
          write(tmp .. '/_quarto.yml', 'project:\n  type: default\nrevealjs-plugins:\n  - veil\n')
          deck(false)
          page, output = render(engine)
          write(tmp .. '/_quarto.yml', 'project:\n  type: default\n')
          check(page:find('project-copy', 1, true) ~= nil and output:find(split_warning, 1, true) == nil,
            engine .. ' does not warn when the project names the plugin in `_quarto.yml`', output:sub(-600))
          page_filters({ 'outer', 'veil' })
          page, output = render(engine)
          check(page:find('project-copy', 1, true) ~= nil and output:find(split_warning, 1, true) == nil,
            engine .. ' does not warn about plugins on a page that is not a deck', output:sub(-600))

          write(outer .. '/bundled/veil.lua', table.concat({
            "local embedded = require(quarto.utils.resolve_path('../_vendor/quarto-lua-modules/embedded.lua'):gsub('%.lua$', ''))",
            "return embedded.load('veil', quarto.utils.resolve_path('../_extensions/owner/veil/veil.lua'))",
          }, '\n') .. '\n')
          os.remove(tmp .. '/_extensions/local/veil/plugin.js')
        end
      else
        io.stdout:write('skip ', description, ': ', engine, ' is not on the PATH\n')
      end
      ::next_engine::
    end
  end)
end

io.stdout:write('# embedded extensions in a format\n')

--- `tests/fixtures/embedded-q2` is a project whose format bundles copies of
--- iconify, code-window and typst-extras. The copy of the project has a space
--- in its path, and one page is in a subdirectory.
do
  pandoc.system.with_temporary_directory('lua-modules-embedded-format', function(tmp)
    local pages = { 'index', 'pages/sub' }

    --- Render the project to one format, in its own copy.
    --- `change` can edit the copy before the render.
    --- @return string project The directory of the copy
    --- @return string output The log of the render
    local renders = 0
    local function render(engine, format, change)
      renders = renders + 1
      local project = tmp .. '/' .. engine .. ' ' .. format .. ' ' .. renders
      local vendored = project .. '/_extensions/outer/_vendor/quarto-lua-modules'
      assert(os.execute('cp -R ' .. quote(here .. 'tests/fixtures/embedded-q2') .. ' ' .. quote(project)),
        'cannot copy the project into ' .. project)
      pandoc.system.make_directory(vendored, true)
      assert(os.execute('cp ' .. quote(here .. 'modules/embedded.lua') .. ' ' .. quote(vendored .. '/')),
        'cannot copy the module into ' .. vendored)
      if change then
        change(project)
      end
      local log = tmp .. '/render.log'
      os.execute('cd ' .. quote(project) .. ' && ' .. engine .. ' render --to ' .. format .. ' > ' .. quote(log) .. ' 2>&1')
      return project, read(log)
    end

    for _, engine in ipairs({ 'quarto', 'q2' }) do
      if not os.execute(engine .. ' --version > /dev/null 2>&1') then
        io.stdout:write('skip ', engine, ' embedded extensions in a format: ', engine, ' is not on the PATH\n')
        goto next_engine
      end

      local project, output = render(engine, 'outer-html')
      for _, name in ipairs(pages) do
        local path = project .. '/_out/' .. name .. '.html'
        local page = read(path)
        check(page:find('window.IconifyPreload=', 1, true) ~= nil,
          engine .. ' runs the iconify filter on ' .. name, output:sub(-600))
        local has_icon = page:find('<iconify%-icon[^>]*icon="fluent%-emoji:exploding%-head"') ~= nil
        if engine == 'quarto' or q2_since('2.0.56-nightly') then
          check(has_icon, engine .. ' renders the icon on ' .. name, output:sub(-600))
        else
          -- The format names the extension in `shortcodes`, and this q2 reads only paths there.
          check(not has_icon and output:find('Shortcode `iconify` is not recognized', 1, true) ~= nil,
            engine .. ' does not know the iconify shortcode on ' .. name, output:sub(-600))
        end
        local href = page:match('href="([^"?]*code%-window[^"?]*/style%.css)')
        check(href ~= nil and read(pandoc.path.directory(path) .. '/' .. href) ~= ''
          and page:find('cw-style-', 1, true) ~= nil,
          engine .. ' links the code-window stylesheet, and writes the code-window script, on ' .. name, tostring(href))
      end

      -- Quarto 2 needs a Pandoc and a Typst of its own for this format.
      if engine == 'q2' and not os.execute('pandoc --version > /dev/null 2>&1 && typst --version > /dev/null 2>&1') then
        io.stdout:write('skip q2 embedded extensions in Typst: pandoc or typst is not on the PATH\n')
        goto next_engine
      end
      project, output = render(engine, 'outer-typst')
      for _, name in ipairs(pages) do
        -- Quarto 1 keeps the Typst source beside the page, and Quarto 2 beside the PDF.
        local source = read(project .. (engine == 'q2' and '/_out/' or '/') .. name .. '.typ')
        check(source:find('#let typst-extras-watermark', 1, true) ~= nil
          and source:find('TRIAL-WATERMARK', 1, true) ~= nil,
          engine .. ' writes the typst-extras library and its output for ' .. name, output:sub(-600))
      end

      -- A project copy of typst-extras, which runs after `quarto`. Each filter
      -- that runs writes the library once.
      for _, case in ipairs({ { 'names', 'filters: [typst-extras]\n' }, { 'does not name', '' } }) do
        project = render(engine, 'outer-typst', function(dir)
          pandoc.system.make_directory(dir .. '/_extensions/mcanouil', true)
          assert(os.execute('cp -R ' .. quote(dir .. '/_extensions/outer/_extensions/mcanouil/typst-extras') .. ' '
            .. quote(dir .. '/_extensions/mcanouil/')), 'cannot copy typst-extras into ' .. dir)
          write(dir .. '/pages/sub.qmd', '---\ntitle: Sub\nformat:\n  outer-typst:\n    keep-typ: true\n' .. case[2] .. '---\n\nText.\n')
        end)
        local source = read(project .. (engine == 'q2' and '/_out/' or '/') .. 'pages/sub.typ')
        local _, count = source:gsub('#let typst%-extras%-watermark', '')
        equal(count, 1, engine .. ' runs typst-extras once in Typst when a page ' .. case[1] .. ' the project copy')
      end
      ::next_engine::
    end
  end)
end

finish()
