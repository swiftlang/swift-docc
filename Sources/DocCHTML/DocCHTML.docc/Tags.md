# HTML elements

DocC's HTML module defines typed accessors (functions) for the known HTML elements.

When these accessors were initially defined they accepted an explicit list of `[HTMLNode]` contents for a reduced overhead in construction of the HTML hierarchy.
With these style of accessors, the Swift code to construct an HTML hierarchy like this:

```html
<h1 id="something">
  <a href="#something">    
    Some <b>formatted</b> text    
  </a>    
</h1>
```

uses explicit named array parameters for both `attributes` and `contents`:

```swift
h1(attributes: [.id("something")], contents: [
    a(attributes: [.href("#something")], contents: [
        .text("Some "),
        b(contents: [.text("formatted")]),
        .text(" text"),
    ])
])
```

Over time, many of these accessors will instead switch to a builder syntax---leveraging ``HTMLBuilder``---so that the calling code to construct the same HTML hierarchy can look like this:

```swift
h1(.id("something")) {
    a(.href("#something")) {
        "Some "
        b { "formatted" }
        " text"
    }
}
```

## Topics

### Document

- ``html(_:contents:)``
- ``head(_:contents:)``
- ``body(_:contents:)``

### Metadata

- ``base(attributes:)``
- ``link(_:)``
- ``meta(_:)``
- ``title(attributes:text:)``

### Sections

- ``address(attributes:contents:)``
- ``article(attributes:contents:)``
- ``aside(attributes:contents:)``
- ``footer(_:contents:)``
- ``h1(_:contents:)``
- ``h2(_:contents:)``
- ``heading(level:attributes:contents:)``
- ``header(_:contents:)``
- ``hgroup(_:contents:)``
- ``nav(attributes:contents:)``
- ``section(attributes:contents:)``

### Grouping

- ``blockquote(attributes:contents:)``
- ``dd(attributes:contents:)``
- ``div(attributes:contents:)``
- ``dl(attributes:contents:)``
- ``dt(attributes:contents:)``
- ``figcaption(attributes:contents:)``
- ``figure(attributes:contents:)``
- ``hr``
- ``li(attributes:contents:)``
- ``main(attributes:contents:)``
- ``menu(attributes:contents:)``
- ``ol(attributes:contents:)``
- ``p(attributes:contents:)``
- ``pre(attributes:contents:)``
- ``search(attributes:contents:)``
- ``ul(attributes:contents:)``
    
### Text-level semantics
    
- ``a(_:contents:)``
- ``abbr(attributes:contents:)``
- ``b(attributes:contents:)``
- ``bdi(attributes:contents:)``
- ``bdo(attributes:contents:)``
- ``br``
- ``cite(attributes:contents:)``
- ``code(attributes:contents:)``
- ``data(attributes:contents:)``
- ``dfn(attributes:contents:)``
- ``em(attributes:contents:)``
- ``i(attributes:contents:)``
- ``kbd(attributes:contents:)``
- ``mark(attributes:contents:)``
- ``q(attributes:contents:)``
- ``rp(attributes:text:)``
- ``rt(attributes:contents:)``
- ``ruby(attributes:contents:)``
- ``s(attributes:contents:)``
- ``samp(attributes:contents:)``
- ``small(attributes:contents:)``
- ``span(attributes:contents:)``
- ``strong(attributes:contents:)``
- ``sub(attributes:contents:)``
- ``sup(attributes:contents:)``
- ``time(attributes:contents:)``
- ``u(attributes:contents:)``
- ``var(attributes:contents:)``
- ``wbr``
    
### Edits
    
- ``del(attributes:contents:)``
- ``ins(attributes:contents:)``
    
### Embedded content
    
- ``area(attributes:)``
- ``audio(attributes:contents:)``
- ``embed(attributes:)``
- ``iframe(attributes:)``
- ``img(attributes:)``
- ``map(attributes:contents:)``
- ``object(attributes:contents:)``
- ``picture(attributes:contents:)``
- ``source(attributes:)``
- ``track(attributes:)``
- ``video(attributes:contents:)``
    
### Tables
    
- ``caption(attributes:contents:)``
- ``col(attributes:)``
- ``colGroup(attributes:contents:)``
- ``table(attributes:contents:)``
- ``tbody(attributes:contents:)``
- ``td(attributes:contents:)``
- ``tfoot(attributes:contents:)``
- ``th(attributes:contents:)``
- ``thead(attributes:contents:)``
- ``tr(attributes:contents:)``
    
### Forms
    
- ``button(attributes:contents:)``
- ``dataList(attributes:contents:)``
- ``fieldSet(_:contents:)``
- ``form(attributes:contents:)``
- ``input(_:)``
- ``label(_:contents:)``
- ``legend(_:contents:)``
- ``meter(attributes:contents:)``
- ``optGroup(attributes:contents:)``
- ``option(attributes:contents:)``
- ``output(attributes:contents:)``
- ``progress(attributes:contents:)``
- ``select(attributes:contents:)``
- ``selectedContent(attributes:contents:)``
- ``textArea(attributes:text:)``
    
### Interactive elements
    
- ``details(attributes:contents:)``
- ``dialog(attributes:contents:)``
- ``summary(attributes:contents:)``
    
### Scripting
    
- ``canvas(attributes:contents:)``
- ``noScript(attributes:contents:)``
- ``script(attributes:contents:)``
- ``slot(attributes:contents:)``
- ``template(attributes:contents:)``
