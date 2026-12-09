local M = {}

function M.writeEnvironments()
    if quarto.doc.is_format("html:js") then
        quarto.doc.add_html_dependency({
            name = "prism",
            version = "1",
            scripts = {
                { path = "prism.js", afterBody = "true" }
            }
        })
        
        quarto.doc.add_html_dependency({
            name = "sq-components",
            version = "1.2.0",
            scripts = {
                { path = "plain-draggable.min.js" },
                { path = "latex-math.js" },
                { path = "sq-components.js" },
            }
        })
        quarto.doc.add_html_dependency({
            name = "alpine",
            version = "3.12",
            scripts = {
                { path = "sort-alpine.min.js", afterBody = "true" },
                { path = "alpine.min.js",      afterBody = "true" }
            },
        })
        quarto.doc.add_html_dependency({
            name = "qstyles",
            version = "1.2",
            stylesheets = { "qstyles.css", "prism-theme-github-light.css" }
        })

    end
end

function M.ShuffleInPlace(t)
    for i = #t, 2, -1 do
        local j = math.random(i)
        t[i], t[j] = t[j], t[i]
    end
end

-- считаем количество пробелов в начале строки
function M.count_leading_spaces(str)
    local match = str:match("^%s+")
    if match then
        return #match
    else
        return 0
    end
end

function M.RandomStringID(length)
    local res = ""
    for i = 1, length do
        res = res .. string.char(math.random(97, 122))
    end
    return res
end

-- в мультистрочном блоке инструкций
-- удаляем начальные пробелы в каждой строке
function M.trim_initial_spaces(input)
    -- Разбиваем строку на строки по символу новой строки
    local lines = {}
    for line in input:gmatch("[^\r\n]+") do
        -- Удаляем начальные пробелы
        line = line:gsub("^%s+", "")
        table.insert(lines, line)
    end

    -- Объединяем строки обратно в одну строку с символом новой строки
    return table.concat(lines, "\n")
end

function M.escapeHtmlDataAttribute(str)
    local entities = {
        ['"'] = "&quot;",
        ["'"] = "&#39;",
        ["<"] = "&lt;",
        [">"] = "&gt;",
        ["&"] = "&amp;",
        [" "] = "&#32;",
    }

    return str:gsub('[&<>"\'\t\n\r ]', function(c)
        return entities[c] or c
    end)
end

function M.css_style(str)
    local top, left, width, height = str:match("(%-?%d+%.?%d*) (%-?%d+%.?%d*) (%-?%d+%.?%d*) (%-?%d+%.?%d*)")
    return string.format("style=\"top: %s%%; left: %s%%; width: %s%%; height: %s%%\"", top, left, width, height)
end

-- escape a string for use inside a JavaScript string literal (single or double quotes)
function M.escapeJsString(str)
    local map = {
        ["\\"] = "\\\\",
        ['"'] = '\\"',
        ["'"] = "\\'",
        ["\n"] = "\\n",
        ["\r"] = "\\r",
        ["<"] = "\\u003c",
    }
    return (str:gsub("[\\\"'\n\r<]", map))
end

-- encode a list of strings as a JSON array of strings
function M.jsonStringArray(list)
    local map = {
        ["\\"] = "\\\\",
        ['"'] = '\\"',
        ["\n"] = "\\n",
        ["\r"] = "\\r",
        ["\t"] = "\\t",
    }
    local parts = {}
    for _, item in ipairs(list) do
        local esc = item:gsub("[\\\"\n\r\t]", map)
        table.insert(parts, '"' .. esc .. '"')
    end
    return "[" .. table.concat(parts, ",") .. "]"
end

-- split a string on a plain (non-pattern) separator; trims parts, drops empty ones
function M.splitPlain(str, sep)
    local res = {}
    local start = 1
    while true do
        local i, j = string.find(str, sep, start, true)
        local piece
        if i == nil then
            piece = str:sub(start)
        else
            piece = str:sub(start, i - 1)
        end
        piece = piece:gsub("^%s+", ""):gsub("%s+$", "")
        if piece ~= "" then table.insert(res, piece) end
        if i == nil then break end
        start = j + 1
    end
    return res
end

-- escape the characters that are special inside an HTML attribute value
function M.escapeAttr(str)
    local map = {
        ["&"] = "&amp;",
        ["<"] = "&lt;",
        [">"] = "&gt;",
        ['"'] = "&quot;",
        ["'"] = "&#39;",
    }
    return (str:gsub("[&<>\"']", map))
end

-- The document's math engine ("mathjax", "katex", ...), from the writer options.
local function mathMethod()
    local m = PANDOC_WRITER_OPTIONS and PANDOC_WRITER_OPTIONS.html_math_method
    if type(m) == "table" then m = m.method end
    return tostring(m or "mathjax"):lower()
end

-- Inline math written the way Pandoc writes it for the document's math engine,
-- so the page's own renderer (MathJax or Quarto's KaTeX loader) typesets it,
-- with the page's macros.
function M.mathSpan(tex)
    local esc = M.escapeAttr(tex)
    if mathMethod() == "katex" then
        return '<span class="math inline">' .. esc .. '</span>'
    end
    return '<span class="math inline">\\(' .. esc .. '\\)</span>'
end

-- Text with $...$ inline math, as HTML.
function M.textWithMath(str)
    local out, pos = {}, 1
    while true do
        local s, e, tex = string.find(str, "%$(.-)%$", pos)
        if not s then break end
        table.insert(out, M.escapeAttr(string.sub(str, pos, s - 1)))
        table.insert(out, M.mathSpan(tex))
        pos = e + 1
    end
    table.insert(out, M.escapeAttr(string.sub(str, pos)))
    return table.concat(out)
end

return M

