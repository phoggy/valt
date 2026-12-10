// The valt logo: a safe whose door screen shows bits, in Tokyo Night colors. The light variant (the default) is drawn
// light, for paper and light backgrounds; the dark variant is a dark safe, for dark backgrounds. Its text is drawn by
// typst, so the SVG made from it has the text as outlines and looks the same without the fonts. After changing it,
// regenerate etc/valt-logo.svg (used by the paper key, the README and valt's web site) and etc/valt-logo-dark.svg (the
// README and web site, in dark mode) with:
//
//   typst compile --font-path etc/fonts --ignore-system-fonts etc/valt-logo.typ etc/valt-logo.svg
//   typst compile --font-path etc/fonts --ignore-system-fonts --input variant=dark etc/valt-logo.typ etc/valt-logo-dark.svg

#let variant = sys.inputs.at("variant", default: "light")
#assert(variant in ("light", "dark"), message: "variant must be light or dark, not " + variant)

#let colors = if variant == "light" {
  (body: white, edge: rgb("#1a1b26"), edgeWidth: 4pt, lines: rgb("#1a1b26"), feet: rgb("#1a1b26"),
   screen: rgb("#24283b"), bits: rgb("#64ffff"), name: rgb("#9854f1"))
} else {
  (body: rgb("#1a1b26"), edge: rgb("#414868"), edgeWidth: 3pt, lines: rgb("#565f89"), feet: rgb("#414868"),
   screen: rgb("#16161e"), bits: rgb("#64ffff"), name: rgb("#c864dc"))
}

#set page(width: 188pt, height: 160pt, margin: 0pt, fill: none)
#set text(top-edge: "baseline", bottom-edge: "baseline")

// Text centered on x, its baseline at y
#let centered(x, y, body) = place(dx: 0pt, dy: y, box(width: 2 * x, align(center, body)))

#place(dx: 16pt, dy: 148pt, rect(width: 28pt, height: 12pt, radius: 2pt, fill: colors.feet))
#place(dx: 144pt, dy: 148pt, rect(width: 28pt, height: 12pt, radius: 2pt, fill: colors.feet))
#place(dx: 2pt, dy: 2pt, rect(width: 184pt, height: 148pt, radius: 10pt, fill: colors.body,
  stroke: colors.edgeWidth + colors.edge))
#place(dx: 26pt, dy: 20pt, rect(width: 138pt, height: 118pt, radius: 3pt, stroke: 2pt + colors.lines))
#place(dx: 18pt, dy: 36pt, rect(width: 13pt, height: 24pt, radius: 4pt, fill: colors.body, stroke: 2pt + colors.lines))
#place(dx: 18pt, dy: 98pt, rect(width: 13pt, height: 24pt, radius: 4pt, fill: colors.body, stroke: 2pt + colors.lines))
#place(dx: 44pt, dy: 28pt, rect(width: 102pt, height: 70pt, radius: 6pt, fill: colors.screen))

#let digits(row) = text(font: "Fira Code", weight: "bold", size: 14.5pt, tracking: 3pt, fill: colors.bits, row)
#for (i, row) in ("101101", "011010", "110011", "010110").enumerate() {
  centered(95pt, 46pt + i * 15pt, digits(row))
}

// The name, sized to span the digits exactly and lined up with them (the dark variant's screen edge is hard to see, so
// the digits are the edge both variants share), centered between the screen and the bottom of the door
#context {
  let name(size) = text(font: "Google Sans Flex", weight: 600, size: size, fill: colors.name, "valt")
  let width = measure(digits("101101")).width - 3pt // without the tracking after the last digit
  let left = (190pt - width - 3pt) / 2 // where centered() starts the digits
  let body = name(32pt * (width / measure(name(32pt)).width))
  let height = measure(text(top-edge: "bounds", bottom-edge: "baseline", body)).height
  place(dx: left, dy: (98pt + 138pt + height) / 2, body)
}
