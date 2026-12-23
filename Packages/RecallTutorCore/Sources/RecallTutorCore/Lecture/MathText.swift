import Foundation

/// Rewrites LaTeX as plain text. Lectures are asked not to use it, and sometimes do.
enum MathText {
    /// Longest first, because "\in" is also how "\infty" starts.
    private static let symbols: [(latex: String, unicode: String)] = [
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "zeta": "ζ",
        "eta": "η", "theta": "θ", "lambda": "λ", "mu": "μ", "nu": "ν", "xi": "ξ", "pi": "π",
        "rho": "ρ", "sigma": "σ", "tau": "τ", "phi": "φ", "psi": "ψ", "omega": "ω",
        "Gamma": "Γ", "Delta": "Δ", "Theta": "Θ", "Lambda": "Λ", "Pi": "Π", "Sigma": "Σ",
        "Phi": "Φ", "Psi": "Ψ", "Omega": "Ω",
        "times": "×", "div": "÷", "cdot": "·", "pm": "±", "leq": "≤", "geq": "≥", "neq": "≠",
        "approx": "≈", "infty": "∞", "sqrt": "√", "sum": "∑", "int": "∫", "rightarrow": "→",
        "leftarrow": "←", "Rightarrow": "⇒", "in": "∈", "notin": "∉", "subset": "⊂",
        "cup": "∪", "cap": "∩",
    ]
    .map { (latex: "\\" + $0.key, unicode: $0.value) }
    .sorted { $0.latex.count > $1.latex.count }

    private static let superscripts: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵",
        "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹", "n": "ⁿ",
    ]

    static func plain(_ input: String) -> String {
        // Nearly all text has none of these.
        guard input.contains(where: { "$\\^".contains($0) }) || input.contains("_{") else { return input }

        var text = replace(#"\$\$([\s\S]*?)\$\$"#, in: input, with: "$1")
        // Not "$5 and $10": math has no space inside its dollar signs, or a digit after them.
        text = replace(#"\$(?=\S)([^$\n]*?\S)\$(?!\d)"#, in: text, with: "$1")

        let fraction = #"\\frac\{([^{}]*)\}\{([^{}]*)\}"#
        while text.range(of: fraction, options: .regularExpression) != nil {
            text = replace(fraction, in: text, with: "($1)/($2)")
        }
        text = replace(#"\^\{([0-9n])\}"#, in: text, with: "^$1")
        text = replace(#"\^\{([^}]+)\}"#, in: text, with: "^($1)")
        text = replace(#"_\{([^}]+)\}"#, in: text, with: "_($1)")
        for (digit, superscript) in superscripts {
            // "x^2y" is x²y, but "2^10" has no short form and "a^next" isn't one.
            let end = digit == "n" ? "(?![0-9A-Za-z])" : "(?![0-9])"
            text = replace("\\^\(digit)\(end)", in: text, with: String(superscript))
        }

        for symbol in symbols {
            text = text.replacingOccurrences(of: symbol.latex, with: symbol.unicode)
        }
        // What's left, such as \text{...}, is worth its contents.
        text = replace(#"\\[a-zA-Z]+\{([^}]*)\}"#, in: text, with: "$1")
        return replace(#"\\[a-zA-Z]+"#, in: text, with: "")
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
    }
}
