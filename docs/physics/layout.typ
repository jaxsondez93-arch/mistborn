#let ink = rgb("#15283a")
#let teal = rgb("#006662")
#let muted = rgb("#456073")
#let rule = rgb("#c6d8dc")
#let wash = rgb("#eff7f7")

#let guide(section, title, subtitle, body) = {
  set document(title: title, author: "Mistborn Allomancy Sandbox")
  set page(paper: "us-letter", margin: (x: 0.70in, top: 0.61in, bottom: 0.72in),
    footer: align(bottom)[
      #line(length: 100%, stroke: 0.6pt + rule)
      #set text(font: "Liberation Sans", size: 8pt, fill: muted)
      #context grid(columns: (1fr, auto), [MISTBORN SANDBOX / #section], counter(page).display())
    ])
  set text(font: "Libertinus Serif", size: 11pt, fill: ink, lang: "en")
  set par(leading: 0.58em, spacing: 0.86em)
  set heading(numbering: none)
  show heading.where(level: 1): set text(font: "Liberation Sans", size: 19pt, fill: ink)
  show heading.where(level: 2): set text(font: "Liberation Sans", size: 13pt, fill: teal)
  show figure.caption: set text(size: 9.5pt, fill: muted)
  show raw: set text(size: 8.6pt)
  show link: set text(fill: teal)
  set table(stroke: 0.5pt + rule, inset: 6pt)
  text(font: "Liberation Sans", size: 9pt, weight: "bold", fill: teal, tracking: 1pt, upper(section))
  v(7pt)
  text(font: "Liberation Sans", size: 29pt, weight: "bold", fill: ink, title)
  v(5pt)
  text(size: 13pt, fill: muted, subtitle)
  v(9pt)
  line(length: 100%, stroke: 0.8pt + rule)
  v(8pt)
  body
}

#let note(label, body) = block(width: 100%, inset: (x: 11pt, y: 8pt), fill: wash,
  stroke: (left: 2pt + teal), above: 7pt, below: 8pt)[
  #text(font: "Liberation Sans", weight: "bold", size: 9pt, fill: teal, upper(label))
  #linebreak()
  #body
]
