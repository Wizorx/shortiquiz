local EXTENSION_NAME = "shortiquiz"

local utils = require("./utils")
local l10n  = require("./localize")

-- qinput with latex=true: the student types LaTeX (or plain math), sees it
-- rendered while typing, and the answer is checked by value (see latex-math.js).
--
--   {{< qinput "\frac{\sqrt{3}}{2}" latex=true >}}
--   {{< qinput "\frac{\hbar}{2}\cos\theta" latex=true vars="hbar,theta" >}}
--   {{< qinput "1/8 ;; 0.125" latex=true check="numeric" tol=0.001 >}}
--
-- kwargs: sep (separator of accepted answers, default ";;"), check
-- ("auto" | "numeric" | "expr" | "exact"), vars, tol, show, hints, size, gate.
local function latexInput(args, kwargs)
  local lang = pandoc.utils.stringify(quarto.metadata.get("lang"))
  l10n.load(lang)

  local raw = pandoc.utils.stringify(args[1] or "")
  local sep = pandoc.utils.stringify(kwargs["sep"])
  if sep == "" then sep = ";;" end
  local answers = utils.splitPlain(raw, sep)

  local check = pandoc.utils.stringify(kwargs["check"])
  if check == "" then check = "auto" end
  local vars = utils.splitPlain(pandoc.utils.stringify(kwargs["vars"]), ",")
  local tol = pandoc.utils.stringify(kwargs["tol"])
  local show = pandoc.utils.stringify(kwargs["show"])
  if show == "" then show = answers[1] or "" end
  local hintsText = pandoc.utils.stringify(kwargs["hints"])
  local size = pandoc.utils.stringify(kwargs["size"])
  if size == "" then size = "18" end
  local g = pandoc.utils.stringify(kwargs["gate"])

  local html = [[
    <span class="qlatex" x-data="qlatex"
      data-gate="]] .. utils.escapeAttr(g) .. [["
      data-answers="]] .. utils.escapeAttr(utils.jsonStringArray(answers)) .. [["
      data-vars="]] .. utils.escapeAttr(utils.jsonStringArray(vars)) .. [["
      data-check="]] .. utils.escapeAttr(check) .. [["
      data-tol="]] .. utils.escapeAttr(tol) .. [["
      data-show="]] .. utils.escapeAttr(show) .. [["
      data-msg-syntax="]] .. utils.escapeAttr(l10n("latexSyntaxError")) .. [["
      data-msg-var="]] .. utils.escapeAttr(l10n("latexUnknownVariable")) .. [[">
    <span class="qinput__container qlatex__container" x-show="questionVisibility" x-transition>
      <input type="text" size="]] .. utils.escapeAttr(size) .. [[" x-model="draft"
        x-on:change="submit()" placeholder="???" title="]] .. utils.escapeAttr(l10n("latexInputTitle")) .. [["
        spellcheck="false" autocomplete="off" autocapitalize="off"/>
      <span class="qinput__warning" x-show="wrong" x-cloak x-transition> <span :class="{ 'shake-head': isShakeHead }">x</span> </span>]]

  if hintsText ~= "" then
    local tipId = utils.RandomStringID(8)
    html = html .. [[<span x-show="hints" x-transition x-cloak id="]] .. tipId .. [[" class="qinput__tooltip">
            <span class="pulse">?</span>
          </span>
          <script>
          tippy('#]] .. tipId .. [[', {
              content: "]] .. utils.escapeJsString(hintsText) .. [[",
              theme: "qhint",
              maxWidth: 250,
              hideOnClick: false,
              onMount(instance) {
                  if (window.MathJax && MathJax.typesetPromise) MathJax.typesetPromise([instance.popper]);
              },
          });
          </script>]]
  end

  html = html .. [[</span>
    <span class="qlatex__preview" x-ref="preview" x-show="questionVisibility && draft.trim() !== ''" x-cloak></span>
    <span class="qlatex__error" x-show="questionVisibility && errorMessage !== ''" x-text="errorMessage" x-cloak></span>
    <span :class="attempt === 1 ? 'q__answer_first_try' : 'q__answer'" x-ref="answer" x-show="answerVisibility" x-cloak x-transition.delay.200ms>]] ..
      utils.mathSpan(show) .. [[</span>
    </span>]]

  return pandoc.RawInline('html', html)
end

-- An option of qselect latex=true as HTML: the whole option is math, unless
-- it contains $...$, in which case it is text with inline math. The math is
-- typeset by the page's engine (MathJax or KaTeX), with the page's macros.
local function latexOptionHtml(opt)
  if string.find(opt, "%$") then
    return utils.textWithMath(opt)
  end
  return utils.mathSpan(opt)
end

-- qselect with latex=true: a custom dropdown (a native <select> can only show
-- plain text), whose options are typeset by the page's math engine.
--
--   {{< qselect "\frac{\hbar}{2};; -\frac{\hbar}{2};; \hbar;; 0" latex=true >}}
--   {{< qselect "only $l = 1$;; $l = 0$ and $l = 2$" latex=true >}}
--
-- The first option is the correct one. kwargs: sep (default ";;"), show, gate.
local function latexSelect(args, kwargs)
  local raw = pandoc.utils.stringify(args[1] or "")
  local sep = pandoc.utils.stringify(kwargs["sep"])
  if sep == "" then sep = ";;" end
  local options = utils.splitPlain(raw, sep)
  local show = pandoc.utils.stringify(kwargs["show"])
  local g = pandoc.utils.stringify(kwargs["gate"])

  local order = {}
  for i = 1, #options do order[i] = i end
  utils.ShuffleInPlace(order)
  local correct = 0
  for pos, i in ipairs(order) do
    if i == 1 then correct = pos - 1 end
  end

  local html = [[
    <span class="qselectm" x-data="qselectmath"
      data-gate="]] .. utils.escapeAttr(g) .. [["
      data-correct="]] .. correct .. [[">
    <span class="qinput__container qselectm__container" x-show="questionVisibility" x-transition>
      <span class="qselectm__wrap" x-on:click.outside="open = false" x-on:keydown.escape="open = false">
        <button type="button" class="qselectm__button" x-on:click="open = !open"
          aria-haspopup="listbox" :aria-expanded="open">
          <span class="qselectm__label" x-ref="label">???</span><span class="qselectm__caret" aria-hidden="true">▾</span>
        </button>
        <span class="qselectm__list" role="listbox" x-show="open" x-cloak x-transition.origin.top>]]

  for pos, i in ipairs(order) do
    html = html .. [[<button type="button" role="option" class="qselectm__option" data-i="]] .. (pos - 1) ..
      [[" x-on:click="pick(]] .. (pos - 1) .. [[)">]] .. latexOptionHtml(options[i]) .. [[</button>]]
  end

  local answerHtml = latexOptionHtml(show ~= "" and show or (options[1] or ""))

  html = html .. [[</span>
      </span>
      <span class="qinput__warning" x-show="wrong" x-cloak x-transition> <span :class="{ 'shake-head': isShakeHead }">x</span> </span>
    </span>
    <span :class="attempt === 1 ? 'q__answer_first_try' : 'q__answer'" x-show="answerVisibility" x-cloak x-transition.delay.200ms>]] ..
      answerHtml .. [[</span>
    </span>]]

  return pandoc.RawInline('html', html)
end


return {
  ['qselect'] = function(args, kwargs, meta)
    -- TODO добавить выбор стиля: обычный текст или моноширный.
    utils.writeEnvironments()
    if pandoc.utils.stringify(kwargs["latex"]) == "true" then
      return latexSelect(args, kwargs)
    end
    local optionsStr = utils.escapeHtmlDataAttribute(pandoc.utils.stringify(args[1]))

    local showText = utils.escapeHtmlDataAttribute(pandoc.utils.stringify(kwargs["show"]))
    local mono = pandoc.utils.stringify(kwargs["mono"])
    local g = utils.escapeHtmlDataAttribute(pandoc.utils.stringify(kwargs["gate"]))

    local delimiter = "|"
    local options = {}
    for match in string.gmatch(optionsStr, "([^" .. delimiter .. "]+)") do
      table.insert(options, match)
    end

    local correctAnswer = options[1]
    -- какой ответ показывать: из первого параметра или ключа show
    if showText == '' then
      showText = correctAnswer
    end
    -- quarto.log.output(correctAnswer)
    local html = [[
    <span x-data="qselect(']]..correctAnswer..[[', ']]..g..[[')"
    data-gate=']] .. g .. [['>
    <span class="qinput__container" x-show="questionVisibility" x-transition>
      <select class="qselect__select"  x-model="answer">
        <option disabled>???</option>]]

    -- перемешиваем ответы, чтобы правильный ответ не всегда был первым в списке
    utils.ShuffleInPlace(options)

    for _, option in ipairs(options) do
      html = html .. '<option>' .. option .. '</option>'
    end

    -- если выбран моноширный стиль ответа, оборачиваем его в тег <code>
    local answerFormated = showText
    if mono == "true" then
      answerFormated = [[<code>]] .. showText .. [[</code>]]
    end

    html = html .. [[
      </select>
      <span class="qinput__warning" x-show="wrong" x-transition x-cloak>
        <span :class="{ 'shake-head': isShakeHead }">x</span>
      </span>
      </span>
      <span :class="attempt === 1 ? 'q__answer_first_try' : 'q__answer'" x-show="answerVisibility"  x-transition.delay.200ms>]] ..
        answerFormated .. [[</span></span>]]

    return pandoc.RawBlock('html', html)
  end,
  ['qinput'] = function(args, kwargs, meta)
    utils.writeEnvironments()
    if pandoc.utils.stringify(kwargs["latex"]) == "true" then
      return latexInput(args, kwargs)
    end
    local correctAnswer = utils.escapeHtmlDataAttribute(args[1])
    local showText = utils.escapeHtmlDataAttribute(pandoc.utils.stringify(kwargs["show"]))
    local hintsText = pandoc.utils.stringify(kwargs["hints"])
    local size = pandoc.utils.stringify(kwargs["size"])
    local mono = pandoc.utils.stringify(kwargs["mono"])
    local tol = pandoc.utils.stringify(kwargs["tol"])
    local g = utils.escapeHtmlDataAttribute(pandoc.utils.stringify(kwargs["gate"]))


    -- размер поля для ввода по умолчанию
    if size == '' then
      size = '2'
    end

    local tolHtml = nil
    if tol ~= nil and tol ~= "" then
      tolHtml = tol
    else
      tolHtml = "null"
    end

    local html = [[
    <span x-data="qinput(']]..correctAnswer..[[', ]]..tolHtml..[[ , ']]..g..[[')"
    data-gate=']] .. g .. [['>
    <span class="qinput__container" x-show="questionVisibility" x-transition>
      <input type="text" size="]] .. size .. [["   x-model.lazy="answer" placeholder="???" x-on:change="attempt++"/>
      <span class="qinput__warning" x-show="wrong" x-cloak x-transition> <span :class="{ 'shake-head': isShakeHead }">x</span> </span>]]

    if hintsText ~= '' then
      local tipId = utils.RandomStringID(8)
      html = html ..
          [[<span x-show="hints" x-transition x-cloak id="]] .. tipId ..
          [[" class="qinput__tooltip" x-clock>
            <span class="pulse">?</span>
          </span>

          <script>
          tippy('#]] .. tipId .. [[', {
              content: "]] .. utils.escapeJsString(hintsText) .. [[",
              theme: "qhint",
              maxWidth: 250,
              hideOnClick: false,
          });
          </script>
          ]]
    end


    html = html .. [[</span>]]
    -- какой ответ показывать: из первого параметра или ключа show
    if showText == '' then
      if mono == "true" then
        html = html ..
            [[<span :class="attempt === 1 ? 'q__answer_first_try' : 'q__answer'" x-show="answerVisibility" x-transition.delay.200ms x-cloak>
            <code x-text="correctAnswer[0]"></code>
          </span>]]
      else
        html = html ..
            [[<span :class="attempt === 1 ? 'q__answer_first_try' : 'q__answer'" x-show="answerVisibility" x-text="correctAnswer[0]" x-cloak x-transition.delay.200ms></span>]]
      end
    else
      if mono == "true" then
        html = html ..
            [[<span :class="attempt === 1 ? 'q__answer_first_try' : 'q__answer'" x-show="answerVisibility" x-cloak x-transition.delay.200ms>
            <code>]] .. showText .. [[</code></span>]]
      else
        html = html ..
            [[<span :class="attempt === 1 ? 'q__answer_first_try' : 'q__answer'" x-show="answerVisibility" x-cloak  x-transition.delay.200ms>]] ..
            showText .. [[</span>]]
      end
    end

    html = html .. [[</span>]]

    return pandoc.RawBlock('html', html)
  end,
  ['qnext'] = function(args, kwargs, meta)
    local lang = pandoc.utils.stringify(quarto.metadata.get("lang"))
    l10n.load(lang)

    utils.writeEnvironments()
    
    local text = l10n("next")
    if args[1] ~= nil then
      text = utils.escapeHtmlDataAttribute(pandoc.utils.stringify(args[1]))
    end
    local g = utils.escapeHtmlDataAttribute(pandoc.utils.stringify(kwargs["gate"]))

    local html = [[
    <div class="qnext__container">
    <button
      x-data="qnext(']]..g..[[')"
      x-bind="options"
      data-gate=']] .. g .. [['
    >
    ]]..text..[[
    </button>
    </div>]]
    return pandoc.RawBlock('html', html)
  end
}

