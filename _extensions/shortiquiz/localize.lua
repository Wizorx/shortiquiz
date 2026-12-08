
-- // LOCALIZATIONS STRINGS //
local loc_data = {
  en = {
    inputPlaceholder = "Input Your Answer",
    checkAnswer = "Check",
    incorrectNumberOfBlocks = "Incorrect Number of Blocks in the Solution",
    incorrectOrderOfBlocks = "Incorrect Order of Blocks or Indentation Errors",
    incorrectIndentationOfBlocks = "Incorrect Indentation Errors",
    nextQuestion = "Next Question",
    question = "Question",
    getAHint = "Get a Hint",
    solution = "Solution",
    nextStep = "Next Step",
    showFullSolution = "Show Full Solution",
    qSpotInstruction = "Drag the numbered markers onto the image",
    next = "Next",
    latexSyntaxError = "Could not read this expression. Check the brackets and commands.",
    latexUnknownVariable = "This symbol is not expected in the answer:",
    latexInputTitle = "Type the answer in LaTeX or as plain math, then press Enter"
  },
  ru = {
    inputPlaceholder = "Введите ответ",
    checkAnswer = "Проверить",
    incorrectNumberOfBlocks = "В решении неправильное количество блоков",
    incorrectOrderOfBlocks = "Неправильный порядок блоков",
    incorrectIndentationOfBlocks = "Неправильные отступы",
    nextQuestion = "Следующий вопрос",
    question = "Вопрос",
    getAHint = "Получить подсказку",
    solution = "Получить решение",
    nextStep = "Следующий шаг",
    showFullSolution = "Показать всё решение",
    qSpotInstruction = "Перетащите на изображение пронумерованные маркеры",
    next = "Далее",
    latexSyntaxError = "Не удалось разобрать выражение. Проверьте скобки и команды.",
    latexUnknownVariable = "Этот символ не ожидается в ответе:",
    latexInputTitle = "Введите ответ в LaTeX или обычной записью и нажмите Enter"
  },
  pt = {
    inputPlaceholder = "Digite a resposta",
    checkAnswer = "Conferir",
    incorrectNumberOfBlocks = "Número errado de blocos na solução",
    incorrectOrderOfBlocks = "Ordem dos blocos errada",
    incorrectIndentationOfBlocks = "Indentação errada",
    nextQuestion = "Próxima pergunta",
    question = "Pergunta",
    getAHint = "Mostrar o próximo passo",
    solution = "Ver a solução",
    nextStep = "Próximo passo",
    showFullSolution = "Mostrar a solução inteira",
    qSpotInstruction = "Arraste os marcadores numerados para a imagem",
    next = "Continuar",
    latexSyntaxError = "Não consegui ler a expressão. Confira os parênteses e os comandos.",
    latexUnknownVariable = "Este símbolo não era esperado na resposta:",
    latexInputTitle = "Digite a resposta em LaTeX ou em notação comum e aperte Enter"
  }
}
-- // END OF LOCALIZATION STRINGS //

-- localisation helper function
local M = {}
local current_loc_data = loc_data["en"] -- default language: english

-- set localisation language
function M.load(lang)
  current_loc_data = loc_data[lang] or loc_data["en"]
end

function M.get(key)
  return current_loc_data[key] or loc_data["en"][key] or key
end

-- make table callable
setmetatable(M, {
  __call = function(_, key)
    return M.get(key)
  end
})

return M