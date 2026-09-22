--[[
  context.lua — extract in-app contextual help from the methodology source.

  Walks the Pandoc AST for fenced divs carrying the `context` class:

      ::: {.context key="score" short="One sentence, plain language."}
      Body paragraphs. Rendered to HTML and shown in the dashboard popover.
      :::

  and writes `context.json` next to the project root. `_quarto.yml`'s
  `post-render` step copies that file into the rendered site, so the published
  document and the machine-readable bundle always ship together and can never
  describe different versions of the methodology.

  The contract with the dashboard is this JSON file, not the prose. Prose can be
  rewritten freely; only changing or removing a `key` is a breaking change.
]]

local entries = {}
local seen_keys = {}
local current_anchor = nil
local current_title = nil

-- Track the most recent heading so each context block inherits its section
-- title and anchor. Authors therefore never repeat the anchor by hand.
function Header(el)
  current_anchor = el.identifier
  current_title = pandoc.utils.stringify(el.content)
  return nil
end

function Div(el)
  if not el.classes:includes("context") then
    return nil
  end

  local key = el.attributes["key"]
  if key == nil or key == "" then
    error("context.lua: a .context block is missing its `key` attribute (near section '" ..
      tostring(current_title) .. "')")
  end
  if seen_keys[key] then
    error("context.lua: duplicate context key '" .. key .. "'")
  end
  seen_keys[key] = true

  local short = el.attributes["short"]
  if short == nil or short == "" then
    error("context.lua: context block '" .. key .. "' is missing its `short` attribute")
  end

  -- Context bodies are rendered outside the document's own HTML pipeline, so
  -- anything needing MathJax will not survive into the dashboard popover.
  -- Formulae belong in the standalone document, not in in-app help.
  local body = pandoc.Pandoc(el.content)
  local has_math = false
  pandoc.walk_block(pandoc.Div(el.content), {
    Math = function(_) has_math = true end
  })
  if has_math then
    io.stderr:write("context.lua: WARNING — context block '" .. key ..
      "' contains math, which will not render in the dashboard popover.\n")
  end

  entries[#entries + 1] = {
    key = key,
    title = current_title or key,
    anchor = current_anchor or "",
    short = short,
    html = pandoc.write(body, "html")
  }

  -- Strip the marker attributes so they do not leak into the published HTML.
  el.attributes["key"] = nil
  el.attributes["short"] = nil
  return el
end

function Pandoc(doc)
  if #entries == 0 then
    error("context.lua: no .context blocks found — refusing to write an empty bundle")
  end

  local meta = doc.meta
  local bundle = {
    schema_version = 1,
    generated_at = os.date("!%Y-%m-%dT%H:%M:%SZ"),
    source_commit = os.getenv("GITHUB_SHA") or "local",
    doc_url = os.getenv("CPF_METHODOLOGY_DOC_URL") or
      (meta["doc-url"] and pandoc.utils.stringify(meta["doc-url"])) or "",
    entries = entries
  }

  local out = io.open("context.json", "w")
  if out == nil then
    error("context.lua: could not open context.json for writing")
  end
  out:write(pandoc.json.encode(bundle))
  out:close()

  io.stderr:write("context.lua: wrote context.json with " .. #entries .. " entries\n")
  return doc
end
