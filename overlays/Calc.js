.pragma library

// The calculator's arithmetic: a small recursive-descent parser, never
// eval(), so what is typed can only ever be math.
//
//   evaluate("2(3 + 4)^2", ans) -> { ok: true, value: 98 }
//   evaluate("2 +", ans)        -> { ok: false, incomplete: true }
//   evaluate("2 + foo", ans)    -> { ok: false, error: "unknown foo" }
//
// Grammar, loosest first:
//   sum      term (("+" | "-") term)*        200 + 15% = 230, a percent of the left side
//   term     unary ((* / mod) unary | implicit)*   2pi, 3(4), (1)(2) multiply
//   unary    ("-" | "+") unary | power       -2^2 = -4
//   power    postfix ("^" | "**") unary      right-associative
//   postfix  atom ("!" | "%")*               % is a percent unless an operand follows
//   atom     number | name | name(args) | (sum)
//
// Numbers: 1.5, .5, 1e3, 0xff, 0b101, 0o17, 1_000. A comma between digit
// groups outside parentheses is a thousands separator (a pasted 1,234.56);
// inside a call it separates arguments: max(1, 2).

var CONSTANTS = {
    pi: Math.PI, "π": Math.PI, tau: 2 * Math.PI, e: Math.E,
    phi: (1 + Math.sqrt(5)) / 2,
    deg: Math.PI / 180,   // sin(30deg)
}

function factorial(n) {
    if (n < 0 || n !== Math.floor(n)) throw "factorial needs a whole number"
    if (n > 170) return Infinity
    var r = 1
    for (var i = 2; i <= n; i++) r *= i
    return r
}

var FUNCTIONS = {
    sqrt: Math.sqrt, cbrt: Math.cbrt, abs: Math.abs,
    sin: Math.sin, cos: Math.cos, tan: Math.tan,
    asin: Math.asin, acos: Math.acos, atan: Math.atan, atan2: Math.atan2,
    sinh: Math.sinh, cosh: Math.cosh, tanh: Math.tanh,
    ln: Math.log, log: Math.log10, log2: Math.log2, log10: Math.log10, exp: Math.exp,
    floor: Math.floor, ceil: Math.ceil, round: Math.round, trunc: Math.trunc, sign: Math.sign,
    min: Math.min, max: Math.max, hypot: Math.hypot, pow: Math.pow,
    fact: factorial,
}

var INCOMPLETE = { incomplete: true }

function isPrefix(name) {
    var all = Object.keys(CONSTANTS).concat(Object.keys(FUNCTIONS), ["ans", "mod"])
    for (var i = 0; i < all.length; i++) if (all[i].indexOf(name) === 0) return true
    return false
}

function groupingCommas(src) {
    // drop "1,234" style separators at paren depth 0 only
    var out = "", depth = 0
    for (var i = 0; i < src.length; i++) {
        var c = src[i]
        if (c === "(") depth++
        else if (c === ")") depth--
        if (c === "," && depth <= 0 && /\d/.test(src[i - 1] || "") && /^\d{3}(?!\d)/.test(src.slice(i + 1))) continue
        out += c
    }
    return out
}

function tokenize(src) {
    var toks = []
    var re = /\s*(?:(0x[0-9a-f_]+|0b[01_]+|0o[0-7_]+)|((?:\d[\d_]*\.?[\d_]*|\.\d[\d_]*)(?:e[+-]?\d+)?)|([a-zπ][a-z0-9_]*)|(\*\*|[-+*\/^%!(),×÷−·]))/giy
    var m
    re.lastIndex = 0
    while (re.lastIndex < src.length) {
        var at = re.lastIndex
        m = re.exec(src)
        if (!m) {
            if (/^\s*$/.test(src.slice(at))) break
            throw "can't read “" + src.slice(at).trim()[0] + "”"
        }
        if (m[1]) {
            var s = m[1].toLowerCase().replace(/_/g, "")
            var base = s[1] === "x" ? 16 : s[1] === "b" ? 2 : 8
            toks.push({ t: "num", v: parseInt(s.slice(2), base), based: true })
        } else if (m[2]) toks.push({ t: "num", v: parseFloat(m[2].replace(/_/g, "")) })
        else if (m[3]) toks.push({ t: "name", v: m[3].toLowerCase() })
        else {
            var op = m[4]
            if (op === "×" || op === "·") op = "*"
            else if (op === "÷") op = "/"
            else if (op === "−") op = "-"
            else if (op === "**") op = "^"
            toks.push({ t: "op", v: op })
        }
    }
    return toks
}

function Parser(toks, ans) {
    this.toks = toks
    this.i = 0
    this.ans = ans
    this.based = false
}

Parser.prototype.peek = function (k) { return this.toks[this.i + (k || 0)] }
Parser.prototype.next = function () {
    var t = this.toks[this.i++]
    if (!t) throw INCOMPLETE
    return t
}
Parser.prototype.isOp = function (v, k) { var t = this.peek(k); return t && t.t === "op" && t.v === v }
Parser.prototype.startsOperand = function (k) {
    var t = this.peek(k)
    return !!t && (t.t === "num" || t.t === "name" || (t.t === "op" && t.v === "("))
}

// sum returns a number; a term reports whether it was a bare percent so
// "200 + 15%" can mean 15% of 200
Parser.prototype.sum = function () {
    var left = this.term().v
    while (this.isOp("+") || this.isOp("-")) {
        var op = this.next().v
        var r = this.term()
        var rv = r.pct ? left * r.v : r.v
        left = op === "+" ? left + rv : left - rv
    }
    return left
}

Parser.prototype.term = function () {
    var first = this.unary()
    var v = first.v, pct = first.pct, more = false
    for (;;) {
        var t = this.peek()
        if (t && t.t === "op" && (t.v === "*" || t.v === "/")) {
            this.next()
            var r = this.unary().v
            v = t.v === "*" ? v * r : v / r
        } else if (t && t.t === "name" && t.v === "mod") {
            this.next()
            var d = this.unary().v
            v = v - d * Math.floor(v / d)
        } else if (this.startsOperand()) {
            v *= this.unary().v   // implicit: 2pi, 3(4)
        } else break
        more = true
    }
    return { v: v, pct: pct && !more }
}

Parser.prototype.unary = function () {
    if (this.isOp("-")) { this.next(); var n = this.unary(); return { v: -n.v, pct: n.pct } }
    if (this.isOp("+")) { this.next(); return this.unary() }
    return this.power()
}

Parser.prototype.power = function () {
    var base = this.postfix()
    if (this.isOp("^")) {
        this.next()
        return { v: Math.pow(base.v, this.unary().v), pct: false }
    }
    return base
}

Parser.prototype.postfix = function () {
    var v = this.atom(), pct = false
    for (;;) {
        if (this.isOp("!")) { this.next(); v = factorial(v); pct = false }
        else if (this.isOp("%")) {
            // an operand after it makes % a modulo, handled as one here
            this.next()
            if (this.startsOperand() || this.isOp("-") && this.startsOperand(1)) {
                var d = this.unary().v
                v = v - d * Math.floor(v / d)
                pct = false
            } else { v = v / 100; pct = true }
        } else break
    }
    return { v: v, pct: pct }
}

Parser.prototype.atom = function () {
    var t = this.next()
    if (t.t === "num") { if (t.based) this.based = true; return t.v }
    if (t.t === "op" && t.v === "(") {
        var v = this.sum()
        if (this.peek()) {
            if (!this.isOp(")")) throw "expected )"
            this.next()
        }   // a missing ) at the very end is forgiven: "sqrt(2" works
        return v
    }
    if (t.t === "name") {
        if (t.v === "ans") return this.ans
        if (CONSTANTS.hasOwnProperty(t.v)) return CONSTANTS[t.v]
        if (FUNCTIONS.hasOwnProperty(t.v)) {
            var f = FUNCTIONS[t.v]
            if (!this.isOp("(")) {
                if (!this.peek()) throw INCOMPLETE
                return f(this.power().v)   // sqrt 2, sin 30deg
            }
            this.next()
            var args = []
            if (!this.isOp(")") && this.peek()) {
                args.push(this.sum())
                while (this.isOp(",")) { this.next(); args.push(this.sum()) }
            }
            if (this.peek()) {
                if (!this.isOp(")")) throw "expected )"
                this.next()
            }
            if (args.length === 0) throw INCOMPLETE
            return f.apply(null, args)
        }
        // "sq" on the way to "sqrt" is typing, not a mistake
        if (!this.peek() && isPrefix(t.v)) throw INCOMPLETE
        throw "unknown " + t.v
    }
    if (t.t === "op" && t.v === ")") throw "unexpected )"
    throw "unexpected " + t.v
}

function evaluate(src, ans) {
    if (!src || !src.trim()) return { ok: false, empty: true }
    try {
        var p = new Parser(tokenize(groupingCommas(src)), ans || 0)
        var v = p.sum()
        if (p.peek()) throw (p.isOp(")") ? "unexpected )" : "unexpected " + p.peek().v)
        if (isNaN(v)) return { ok: false, error: "not a number" }
        return { ok: true, value: v, based: p.based }
    } catch (e) {
        if (e === INCOMPLETE) return { ok: false, incomplete: true }
        return { ok: false, error: typeof e === "string" ? e : String(e) }
    }
}

// 12 significant digits hides float noise (0.1 + 0.2 is 0.3); very big or
// very small values go to exponent form.
function plain(v) {
    if (v === Infinity) return "∞"
    if (v === -Infinity) return "-∞"
    if (v === 0) return "0"
    var a = Math.abs(v)
    if (a >= 1e15 || a < 1e-9) return v.toExponential(10).replace(/\.?0+e/, "e").replace("e+", "e")
    var s = String(Number(v.toPrecision(12)))
    if (/e/.test(s)) s = Number(s).toFixed(12).replace(/\.?0+$/, "")
    return s
}

// the same, with thousands grouped, for reading
function pretty(v) {
    var s = plain(v)
    if (/e|∞/.test(s)) return s
    var neg = s[0] === "-"
    if (neg) s = s.slice(1)
    var parts = s.split(".")
    parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ",")
    return (neg ? "-" : "") + parts.join(".")
}

// hex and binary beside an integer result, when the input used a base
function bases(v) {
    if (v !== Math.floor(v) || Math.abs(v) > Number.MAX_SAFE_INTEGER) return ""
    var neg = v < 0, a = Math.abs(v)
    var b = a.toString(2)
    return (neg ? "-" : "") + "0x" + a.toString(16) + "   " + (neg ? "-" : "") + "0b" + (b.length > 32 ? "…" + b.slice(-32) : b)
}
