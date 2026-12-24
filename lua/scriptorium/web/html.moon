-- SPDX-License-Identifier: MIT
-- Copyright (c) 2025 jperon
-- Copié de custos (src/auth/html.moon, licence MIT), sans changement du code.

-- Tags without children render as self-closing (`<br/>`) only for HTML void
-- elements (input, meta, br, img, link, hr…) ; all others keep a closing tag.

--- Concise HTML DSL.
-- `h = require "auth.html"` then `h.<tag> ...` returns an HTML string.
-- Each call accepts any mix of:
--   * tables — array part = children, key/value part = attributes
--   * strings / numbers — appended as children
--   * functions — called with no argument, result appended as child
-- Tags without children render as self-closing for HTML void elements only.
--
-- Example:
--   with require "auth.html"
--     print .div id: "test", class: "example",
--       "Hello ", .em "world!"
-- @module auth.html

concat   = table.concat
remove   = table.remove
insert   = table.insert

elements_vides = {
  area: true, base: true, br: true, col: true, embed: true, hr: true,
  img: true, input: true, link: true, meta: true, param: true,
  source: true, track: true, wbr: true
}

--- Renders an HTML tag.
-- @tparam string tag Tag name (e.g. "div", "br")
-- @param ...  Children (string/number/function) or attribute tables
-- @treturn string Rendered HTML
render_tag = (tag, ...) ->
  children = {}
  attrs    = {}

  for i = 1, select "#", ...
    arg = select i, ...
    t   = type arg
    switch t
      when "table"
        -- Array part → children (consumed in order)
        while #arg > 0
          insert children, remove arg, 1
        -- Remaining pairs → attributes
        for k, v in pairs arg
          insert attrs, " #{k}=\"#{v}\""
      when "function"
        insert children, arg!
      when "string", "number"
        insert children, arg

  attr_html = concat attrs
  if #children == 0 and elements_vides[tag]
    "<#{tag}#{attr_html}/>"
  else
    "<#{tag}#{attr_html}>#{concat children, '\n'}</#{tag}>"

html = {}
setmetatable html, __index: (k) =>
  (...) -> render_tag k, ...
html
