/*
 * latex-math.js: parse and evaluate LaTeX (or plain) math typed by students,
 * so that qinput answers can be compared by value instead of by text.
 *
 * Exposes window.QLatex with:
 *   QLatex.parse(src)                -> AST (throws QLatexError on bad syntax)
 *   QLatex.check(input, cfg)         -> true / false (throws QLatexError)
 *   QLatex.render(el, tex)           -> typeset `tex` into `el` (MathJax / KaTeX / text)
 *   QLatex.normalize(src)            -> canonical string used for "exact" comparison
 *
 * Numbers are complex ({re, im}), so answers such as e^{i\pi/2} or \sqrt{-4}
 * evaluate correctly.
 */
(function (global) {
    "use strict";

    class QLatexError extends Error {
        constructor(kind, detail) {
            super(kind + (detail ? ": " + detail : ""));
            this.kind = kind; // "syntax" | "unknownVar"
            this.detail = detail || "";
        }
    }

    // ------------------------------------------------------------------
    // complex arithmetic
    // ------------------------------------------------------------------
    const C = (re, im = 0) => ({ re, im });
    const add = (a, b) => C(a.re + b.re, a.im + b.im);
    const sub = (a, b) => C(a.re - b.re, a.im - b.im);
    const mul = (a, b) =>
        C(a.re * b.re - a.im * b.im, a.re * b.im + a.im * b.re);
    const div = (a, b) => {
        const d = b.re * b.re + b.im * b.im;
        return C((a.re * b.re + a.im * b.im) / d, (a.im * b.re - a.re * b.im) / d);
    };
    const cabs = (a) => Math.hypot(a.re, a.im);
    const isReal = (a) => a.im === 0;
    const cexp = (a) => {
        const r = Math.exp(a.re);
        return isReal(a) ? C(r) : C(r * Math.cos(a.im), r * Math.sin(a.im));
    };
    const clog = (a) => C(Math.log(cabs(a)), Math.atan2(a.im + 0, a.re));
    const cpow = (a, b) => {
        if (isReal(a) && isReal(b) && (a.re >= 0 || Number.isInteger(b.re))) {
            return C(Math.pow(a.re, b.re));
        }
        if (a.re === 0 && a.im === 0) return b.re > 0 ? C(0) : C(NaN);
        return cexp(mul(b, clog(a)));
    };
    const csqrt = (a) =>
        isReal(a) && a.re >= 0 ? C(Math.sqrt(a.re)) : cpow(a, C(0.5));
    const I = C(0, 1);
    const csin = (z) =>
        isReal(z)
            ? C(Math.sin(z.re))
            : div(sub(cexp(mul(I, z)), cexp(mul(C(0, -1), z))), C(0, 2));
    const ccos = (z) =>
        isReal(z)
            ? C(Math.cos(z.re))
            : div(add(cexp(mul(I, z)), cexp(mul(C(0, -1), z))), C(2));
    const csinh = (z) => div(sub(cexp(z), cexp(C(-z.re, -z.im))), C(2));
    const ccosh = (z) => div(add(cexp(z), cexp(C(-z.re, -z.im))), C(2));
    const realOnly = (f) => (z) => (isReal(z) ? C(f(z.re)) : C(NaN));
    const factorial = (z) => {
        if (!isReal(z) || z.re < 0 || !Number.isInteger(z.re) || z.re > 170)
            return C(NaN);
        let r = 1;
        for (let k = 2; k <= z.re; k++) r *= k;
        return C(r);
    };

    const FUNCS = {
        sin: csin,
        cos: ccos,
        tan: (z) => div(csin(z), ccos(z)),
        cot: (z) => div(ccos(z), csin(z)),
        sec: (z) => div(C(1), ccos(z)),
        csc: (z) => div(C(1), csin(z)),
        sinh: csinh,
        cosh: ccosh,
        tanh: (z) => div(csinh(z), ccosh(z)),
        coth: (z) => div(ccosh(z), csinh(z)),
        arcsin: realOnly(Math.asin),
        arccos: realOnly(Math.acos),
        arctan: realOnly(Math.atan),
        exp: cexp,
        ln: clog,
        log: clog, // natural log, as usual in physics
        sqrt: csqrt,
        abs: (z) => C(cabs(z)),
    };

    const GREEK = [
        "alpha", "beta", "gamma", "delta", "epsilon", "varepsilon", "zeta",
        "eta", "theta", "vartheta", "iota", "kappa", "lambda", "mu", "nu",
        "xi", "rho", "varrho", "sigma", "tau", "upsilon", "phi", "varphi",
        "chi", "psi", "omega", "Gamma", "Delta", "Theta", "Lambda", "Xi",
        "Sigma", "Upsilon", "Phi", "Psi", "Omega", "hbar", "ell",
    ];
    const ALIASES = { varphi: "phi", vartheta: "theta", varepsilon: "epsilon", varrho: "rho" };
    const PLAIN_WORDS = Object.keys(FUNCS).concat(["pi"]).sort((a, b) => b.length - a.length);

    const UNICODE = {
        "−": "-", "–": "-", "·": "*", "⋅": "*", "×": "*", "÷": "/", "∣": "|",
        "ħ": "\\hbar ", "π": "\\pi ", "√": "\\sqrt ", "²": "^2", "³": "^3",
        "α": "\\alpha ", "β": "\\beta ", "γ": "\\gamma ", "δ": "\\delta ",
        "ε": "\\epsilon ", "ζ": "\\zeta ", "η": "\\eta ", "θ": "\\theta ",
        "κ": "\\kappa ", "λ": "\\lambda ", "μ": "\\mu ", "ν": "\\nu ",
        "ξ": "\\xi ", "ρ": "\\rho ", "σ": "\\sigma ", "τ": "\\tau ",
        "φ": "\\phi ", "ϕ": "\\phi ", "χ": "\\chi ", "ψ": "\\psi ",
        "ω": "\\omega ", "Δ": "\\Delta ", "Ω": "\\Omega ",
    };

    // ------------------------------------------------------------------
    // pre-processing and tokenizing
    // ------------------------------------------------------------------
    function preprocess(src) {
        let s = String(src);
        s = s.replace(/[−–·⋅×÷∣ħπ√²³αβγδεζηθκλμνξρστφϕχψωΔΩ]/g, (c) => UNICODE[c]);
        s = s.replace(/\\(left|right)\s*\./g, "");
        s = s.replace(/\\(left|right|bigl|bigr|Bigl|Bigr|biggl|biggr|Biggl|Biggr|big|Big|bigg|Bigg)(?![a-zA-Z])/g, "");
        s = s.replace(/\\(quad|qquad)(?![a-zA-Z])/g, " ");
        s = s.replace(/\\[,;:! ]/g, " ");
        s = s.replace(/\\[dtc]frac(?![a-zA-Z])/g, "\\frac");
        s = s.replace(/\\(mathrm|text|textrm|operatorname|mathit)\s*\{([^{}]*)\}/g, "$2");
        s = s.replace(/\\(cdot|times|ast)(?![a-zA-Z])/g, "*");
        s = s.replace(/\\div(?![a-zA-Z])/g, "/");
        s = s.replace(/\\(lvert|rvert|vert|mid)(?![a-zA-Z])/g, "|");
        s = s.replace(/\{,\}/g, ".");
        s = s.replace(/(\d),(\d)/g, "$1.$2"); // decimal comma
        return s;
    }

    function tokenize(src) {
        const s = preprocess(src);
        const out = [];
        let i = 0;
        while (i < s.length) {
            const c = s[i];
            if (/\s/.test(c)) { i++; continue; }
            if (/[0-9.]/.test(c)) {
                let j = i;
                while (j < s.length && /[0-9.]/.test(s[j])) j++;
                const txt = s.slice(i, j);
                if (txt === "." || (txt.match(/\./g) || []).length > 1)
                    throw new QLatexError("syntax", txt);
                out.push({ t: "num", v: txt });
                i = j;
                continue;
            }
            if (c === "\\") {
                let j = i + 1;
                while (j < s.length && /[a-zA-Z]/.test(s[j])) j++;
                if (j === i + 1) throw new QLatexError("syntax", "\\" + (s[j] || ""));
                out.push({ t: "cmd", v: s.slice(i + 1, j) });
                i = j;
                continue;
            }
            if (/[a-zA-Z]/.test(c)) {
                // plain letters: known function names, otherwise one letter each
                let j = i;
                while (j < s.length && /[a-zA-Z]/.test(s[j])) j++;
                const run = s.slice(i, j);
                let k = 0;
                while (k < run.length) {
                    const w = PLAIN_WORDS.find((w) => run.startsWith(w, k));
                    if (w) { out.push({ t: "cmd", v: w }); k += w.length; }
                    else { out.push({ t: "id", v: run[k] }); k++; }
                }
                i = j;
                continue;
            }
            if ("+-*/^_()[]{}|!".includes(c)) {
                out.push({ t: "op", v: c });
                i++;
                continue;
            }
            throw new QLatexError("syntax", c);
        }
        return out;
    }

    // ------------------------------------------------------------------
    // parser (recursive descent), producing an AST
    // ------------------------------------------------------------------
    function parse(src) {
        const toks = tokenize(src);
        if (toks.length === 0) throw new QLatexError("syntax", "");
        let p = 0;
        let absDepth = 0;
        const peek = () => toks[p];
        const isOp = (v) => peek() && peek().t === "op" && peek().v === v;
        const expect = (v) => {
            if (!isOp(v)) throw new QLatexError("syntax", v);
            p++;
        };

        function startsFactor(tk) {
            if (!tk) return false;
            if (tk.t === "num" || tk.t === "id" || tk.t === "cmd") return true;
            if (tk.t === "op") {
                if ("([{".includes(tk.v)) return true;
                if (tk.v === "|") return absDepth === 0;
            }
            return false;
        }

        function parseExpr() {
            let left = parseTerm();
            while (isOp("+") || isOp("-")) {
                const o = peek().v; p++;
                left = { k: "bin", o, a: left, b: parseTerm() };
            }
            return left;
        }

        function parseTerm() {
            let left = parseUnary();
            for (;;) {
                if (isOp("*") || isOp("/")) {
                    const o = peek().v; p++;
                    left = { k: "bin", o, a: left, b: parseUnary() };
                } else if (startsFactor(peek())) {
                    left = { k: "bin", o: "*", a: left, b: parsePower() };
                } else break;
            }
            return left;
        }

        function parseUnary() {
            if (isOp("-")) { p++; return { k: "neg", a: parseUnary() }; }
            if (isOp("+")) { p++; return parseUnary(); }
            return parsePower();
        }

        // a single LaTeX argument: {group}, one digit, or one primary
        function parseArg() {
            const tk = peek();
            if (!tk) throw new QLatexError("syntax", "");
            if (tk.t === "op" && tk.v === "{") {
                p++;
                const e = parseExpr();
                expect("}");
                return e;
            }
            if (tk.t === "num") {
                if (tk.v.length > 1 && /^\d/.test(tk.v)) {
                    // \frac12 or x^23: LaTeX takes a single character
                    const first = tk.v[0];
                    tk.v = tk.v.slice(1);
                    return { k: "num", v: C(parseFloat(first)) };
                }
                p++;
                return { k: "num", v: C(parseFloat(tk.v)) };
            }
            if (tk.t === "op" && tk.v === "(") return parsePrimary();
            if (tk.t === "op" && tk.v === "-") { p++; return { k: "neg", a: parseArg() }; }
            return parsePrimary();
        }

        function parsePower() {
            let base = parsePostfix();
            if (isOp("^")) {
                p++;
                const ex = parseArg();
                base = { k: "pow", a: base, b: ex };
            }
            return base;
        }

        function parsePostfix() {
            let e = parsePrimary();
            while (isOp("!")) { p++; e = { k: "fact", a: e }; }
            return e;
        }

        function readSubscript() {
            if (!isOp("_")) return "";
            p++;
            const tk = peek();
            if (!tk) throw new QLatexError("syntax", "_");
            if (tk.t === "op" && tk.v === "{") {
                let depth = 0, txt = "";
                do {
                    const t = toks[p++];
                    if (!t) throw new QLatexError("syntax", "{");
                    if (t.t === "op" && t.v === "{") depth++;
                    else if (t.t === "op" && t.v === "}") depth--;
                    else txt += t.v;
                } while (depth > 0);
                return txt;
            }
            p++;
            if (tk.t === "num") {
                const first = tk.v[0];
                if (tk.v.length > 1) { tk.v = tk.v.slice(1); p--; }
                return first;
            }
            return tk.v;
        }

        // argument of a function written without brackets: \sin 2x, \ln x
        function parseFunctionArg() {
            const tk = peek();
            if (tk && tk.t === "op" && "([{|".includes(tk.v)) return parsePostfix();
            let e = parseUnary();
            while (startsFactor(peek()) && !(peek().t === "cmd" && FUNCS[peek().v])) {
                e = { k: "bin", o: "*", a: e, b: parsePower() };
            }
            return e;
        }

        function parsePrimary() {
            const tk = peek();
            if (!tk) throw new QLatexError("syntax", "");
            if (tk.t === "num") {
                p++;
                return { k: "num", v: C(parseFloat(tk.v)) };
            }
            if (tk.t === "op") {
                if (tk.v === "(" || tk.v === "[" || tk.v === "{") {
                    const close = { "(": ")", "[": "]", "{": "}" }[tk.v];
                    p++;
                    const saved = absDepth; absDepth = 0;
                    const e = parseExpr();
                    absDepth = saved;
                    expect(close);
                    return e;
                }
                if (tk.v === "|") {
                    p++;
                    absDepth++;
                    const e = parseExpr();
                    absDepth--;
                    expect("|");
                    return { k: "fn", f: "abs", a: e };
                }
                throw new QLatexError("syntax", tk.v);
            }
            if (tk.t === "id") {
                p++;
                const sub = readSubscript();
                return { k: "var", n: sub ? tk.v + "_" + sub : tk.v };
            }
            // commands
            const name = tk.v;
            p++;
            if (name === "frac") {
                const a = parseArg();
                const b = parseArg();
                return { k: "bin", o: "/", a, b };
            }
            if (name === "sqrt") {
                let index = null;
                if (isOp("[")) { p++; index = parseExpr(); expect("]"); }
                const a = parseArg();
                return index
                    ? { k: "pow", a, b: { k: "bin", o: "/", a: { k: "num", v: C(1) }, b: index } }
                    : { k: "fn", f: "sqrt", a };
            }
            if (name === "pi") return { k: "num", v: C(Math.PI) };
            if (FUNCS[name]) {
                let power = null;
                if (isOp("^")) { p++; power = parseArg(); }
                const arg = parseFunctionArg();
                const call = { k: "fn", f: name, a: arg };
                return power ? { k: "pow", a: call, b: power } : call;
            }
            if (GREEK.includes(name)) {
                const base = ALIASES[name] || name;
                const sub = readSubscript();
                return { k: "var", n: sub ? base + "_" + sub : base };
            }
            throw new QLatexError("syntax", "\\" + name);
        }

        const ast = parseExpr();
        if (p < toks.length) throw new QLatexError("syntax", toks[p].v);
        return ast;
    }

    // ------------------------------------------------------------------
    // evaluation
    // ------------------------------------------------------------------
    function freeVars(ast, acc = new Set()) {
        if (!ast) return acc;
        if (ast.k === "var") acc.add(ast.n);
        ["a", "b"].forEach((key) => ast[key] && freeVars(ast[key], acc));
        return acc;
    }

    function evaluate(ast, env) {
        switch (ast.k) {
            case "num": return ast.v;
            case "var":
                if (Object.prototype.hasOwnProperty.call(env, ast.n)) return env[ast.n];
                if (ast.n === "e") return C(Math.E);
                if (ast.n === "i") return C(0, 1);
                throw new QLatexError("unknownVar", ast.n);
            case "neg": { const a = evaluate(ast.a, env); return C(-a.re, -a.im); }
            case "bin": {
                const a = evaluate(ast.a, env), b = evaluate(ast.b, env);
                return ast.o === "+" ? add(a, b) : ast.o === "-" ? sub(a, b)
                     : ast.o === "*" ? mul(a, b) : div(a, b);
            }
            case "pow": return cpow(evaluate(ast.a, env), evaluate(ast.b, env));
            case "fact": return factorial(evaluate(ast.a, env));
            case "fn": return FUNCS[ast.f](evaluate(ast.a, env));
        }
        throw new QLatexError("syntax", ast.k);
    }

    const finite = (z) => Number.isFinite(z.re) && Number.isFinite(z.im);

    // canonical variable name: "\omega_{0}" -> "omega_0", "\varphi" -> "phi"
    function canonicalVar(v) {
        let s = String(v).trim().replace(/^\\/, "").replace(/[{}\s\\]/g, "");
        const [base, ...rest] = s.split("_");
        const b = ALIASES[base] || base;
        return rest.length ? b + "_" + rest.join("_") : b;
    }

    function normalize(src) {
        return preprocess(src)
            .replace(/\s+/g, "")
            .replace(/([\^_])\{([^{}])\}/g, "$1$2")
            .replace(/^\{(.*)\}$/, "$1");
    }

    /*
     * cfg = {
     *   answers: ["\\frac{1}{8}", ...],   accepted answers (any one is enough)
     *   mode: "auto" | "numeric" | "expr" | "exact",
     *   vars: ["theta", "hbar"],           symbols allowed in the answer
     *   tol: null | number                 absolute tolerance (default: relative 1e-6)
     * }
     */
    function check(input, cfg) {
        const answers = cfg.answers || [];
        const mode = cfg.mode || "auto";
        const normIn = normalize(input);
        if (answers.some((a) => normalize(a) === normIn)) return true;
        if (mode === "exact") return false;

        const userAst = parse(input); // throws on bad syntax
        const vars = (cfg.vars || []).map(canonicalVar);
        const allowed = new Set(vars);
        for (const v of freeVars(userAst)) {
            if (!allowed.has(v) && v !== "e" && v !== "i") throw new QLatexError("unknownVar", v);
        }

        for (const ans of answers) {
            let ansAst;
            try { ansAst = parse(ans); } catch (e) { continue; }
            if (compare(userAst, ansAst, vars, cfg.tol)) return true;
        }
        return false;
    }

    function compare(ua, ea, vars, tol) {
        const points = vars.length ? 8 : 1;
        let valid = 0;
        for (let k = 0; k < points * 3 && valid < points; k++) {
            const env = {};
            vars.forEach((v) => { env[v] = C(0.4 + 1.3 * Math.random()); });
            let a, b;
            try { b = evaluate(ea, env); } catch (e) { return false; }
            if (!finite(b)) continue;
            try { a = evaluate(ua, env); } catch (e) { if (e.kind === "unknownVar") throw e; return false; }
            if (!finite(a)) return false;
            const diff = cabs(sub(a, b));
            const limit = tol != null && tol !== "" ? Number(tol) : 1e-6 * Math.max(1, cabs(b));
            if (diff > limit) return false;
            valid++;
        }
        return valid > 0;
    }

    // ------------------------------------------------------------------
    // rendering (MathJax 3, KaTeX, or plain text)
    // ------------------------------------------------------------------
    // KaTeX: macros the page defined with \gdef (e.g. \ket), so the live
    // preview knows them too. KaTeX keeps each formula's source in a TeX
    // annotation, so the definitions are read back from there once.
    let macros = null;
    function pageMacros() {
        if (macros) return macros;
        macros = {};
        document.querySelectorAll('annotation[encoding="application/x-tex"]').forEach((a) => {
            const src = a.textContent;
            if (/\\(gdef|global|newcommand|renewcommand|def)\b/.test(src)) {
                try { global.katex.renderToString(src, { throwOnError: false, globalGroup: true, macros }); }
                catch (e) { /* ignore */ }
            }
        });
        return macros;
    }

    let chain = Promise.resolve();
    function render(el, tex) {
        if (!el) return;
        const MJ = global.MathJax;
        if (MJ && typeof MJ.typesetPromise === "function") {
            chain = chain.then(() => {
                if (MJ.typesetClear) MJ.typesetClear([el]);
                el.textContent = "\\(" + tex + "\\)";
                return MJ.typesetPromise([el]);
            }).catch(() => { el.textContent = tex; });
            return chain;
        }
        if (global.katex && typeof global.katex.render === "function") {
            try { global.katex.render(tex, el, { throwOnError: false, macros: pageMacros() }); }
            catch (e) { el.textContent = tex; }
            return Promise.resolve();
        }
        el.textContent = tex;
        return Promise.resolve();
    }

    global.QLatex = { parse, check, render, normalize, evaluate, freeVars, canonicalVar, QLatexError };
})(window);
