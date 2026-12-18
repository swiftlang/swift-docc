# ``DocCHTML``

DocC's HTML module exist to create an API boundary between DocC's model objects and the HTML output format.

## Design

This module was created in response to lessons learnt from the lack of API boundaries with the JSON output format, and the issues that follows.

A guiding principle for this API boundary is that as much as possible of the rendering logic should reside in the HTML module,
and that the calling code in DocC should primarily be responsible for preparing the data that the HTML module needs.

### Page components

Specific page "components"---such as the breadcrumbs, availability list, parameter section, Topics section, etc.---are defined as extension _methods_ on ``MarkdownRenderer``.

Because the `SwiftDocC` module depends on the `DocCHTML` module---and not the other way around---
this means that the HTML rendering logic for these "components" cannot directly access key model types,
such as `Symbol`, `Article`, `LinkResolver`, `DocumentationContext`, `Availability`, `ResolvedTopicReference`, `DataAsset`, etc.
Instead, each "component" function defines only the minimal inputs that it needs, in an as prepared state as possible.

This part if the design means that there is an API boundary and a difference in responsibility between the component and the caller. 
- The component defines exactly the information that it needs and is responsible for transforming that into an HTML element hierarchy.
- The caller---in practice `SwiftDocC.HTMLRenderer`---is responsible for preparing that information from other model types in SwiftDocC.

For example, the ``MarkdownRenderer/availability(_:moduleNames:)`` method defines ``MarkdownRenderer/AvailabilityInfo`` as the information that it needs to render the list of availability. 
Note that the caller is responsible for ordering the availability items and is responsible for transforming `SemanticVersion` types into `String` values for the ``MarkdownRenderer/AvailabilityInfo/introduced`` and ``MarkdownRenderer/AvailabilityInfo/deprecated`` properties.

The ``MarkdownRenderer/parameters(_:)`` method follows a similar pattern and defines ``MarkdownRenderer/ParameterInfo`` as the prepared information that it needs about each parameter.
Note that each parameter's content is unknown ([`any Markup`]) and is rendered using the renderer's regular visit methods.

Where possible, create components based on function rather than purpose. 
For example; the Topics section and the See Also section conceptually represent different information but look the same on the rendered page. 
Both these share a common ``MarkdownRenderer/groupedSection(named:groups:)`` component.
Similarly, the Mentioned In section and the Relationships section conceptually represent different information but look the same on the rendered page.
Both these share a common ``MarkdownRenderer/groupedListSection(named:groups:)`` component.

The responsibility of knowing which page components come together in which order to form the full page falls on the caller---which means `SwiftDocC.HTMLRenderer` in practice.
The reasoning behind this is that most of that work involves inspecting SwiftDocC model types and making decisions based on those values.
If this logic were to be moved into the HTML module it would likely remain almost as much work `SwiftDocC.HTMLRenderer` to compute all the values that the HTML module needs from the SwiftDocC model types.

Page "components" that are too small or too simple don't need to be defined as extension _methods_ on ``MarkdownRenderer`` and cross this API boundary. 
For example, the page's abstract is only a rendered paragraph in the page's first section. 
There's nothing more for the caller to prepare than the paragraph and the "components" rendering logic is nothing more than calling ``MarkdownRenderer/visit(_:into:)`` on that paragraph.
Similarly, the deprecation summary is nothing more than an `<aside>` element with a specific ``HTMLNode/Attribute/class(_:)`` name. 
There is little to be gained from defining an extension _methods_ on ``MarkdownRenderer`` for this purpose. 
The slight be benefit there is is that it's easier to test the component in isolation. 
For more information, see <doc:#Testing-HTML-components> below.

### Requesting additional information 

While visiting paragraphs of freeform authored content (`any Markup`) the renderer may need additional information, that's not found in the markup, to create the HTML element hierarchy.
This for example happens when the content includes:
- links to other pages or on-page sections
- references to local assets in the catalog
- block directives that represent content; for example `@TabNavigator`, `@Links`, or `@Row`

For this information the API design changes from a "push" design where the caller prepares the data up-front to a "pull" model where the renderer requests additional data as it needs it.
Specifically, for links to pages the renderer calls ``LinkProvider/element(for:)``, 
for references to assets the renderer calls ``LinkProvider/assetNamed(_:)``, 
and for block directives the render calls ``RenderableDirectiveParser/parse(blockDirective:)``.

In practice both the ``LinkProvider`` and ``RenderableDirectiveParser`` only have one real conforming type each (`ContextLinkProvider` and `ContextDirectiveParser` respectively). 
These types are responsible for gathering the necessary data from all throughout the `SwiftDocC` module's model types and return the prepared minimum specific data that the renderer needs.

> Note:
> A few page components use the "pull" (``LinkProvider/element(for:)``) design instead of a "push" design.
> This design inconsistency should likely be fixed by moving these components to a "push" design instead so that the "pull" design is only utilized for freeform authored content. 
> However, making these changes haven't been a priority.

### Rendering "goals"

DocC uses HTML representations of the page for two rather different use cases:
- Pages that are still rendered with DocC-Render include a minimal, unstyled, semantic HTML representation of the page's content inside the `<noscript>` tag so that tools that don't evaluate JavaScript can access the documentation content.
- Full fidelity static HTML pages are made up entirely of DocC's styled HTML representation. 

The same rendering code is used to produce both these HTML outputs and where necessary uses a ``RenderGoal`` parameter to make customizations for each use case;
where the ``RenderGoal/conciseness`` goal represents the minimal unstyled content and the ``RenderGoal/richness`` goal represents the full fidelity pages.
For example, the `conciseness` version of the ``MarkdownRenderer/declaration(_:)`` output joins all declaration fragments into a single `<code>` element whereas the `richness` version of the same output creates individual elements for each fragments so that the declaration can visually distinguish keywords, type names, attributes, identifiers, etc. in the declaration that people read on the page. 

Regardless of rendering "goal"; strive to use _semantic_ elements as much as possible. 
Try to only use `<div>` and `<span>` elements as a last resort if there is no semantic element that represents that content.
Similarly, try to use ``HTMLNode/Attribute/class(_:)`` attributes as a last resort when semantic elements cannot otherwise be distinguished by their location in the element hierarchy.

For example, the page's "eyebrow" text is the `<p>` element before the `<h1>` element in the first section's `<hgroup>` element. 
With this information it's unnecessary to add an "eyebrow" class name or id as well.

> Tip:
> The various HTML element functions in `<doc:Tags>` include information from the HTML specification about when that type of element semantically represents.

### Testing HTML components

Following the guiding principle for the HTML module's API boundary;
the different responsibilities between the components and the caller--in practice `SwiftDocC.HTMLRenderer`---lend themselves to different types of tests.

The component can be tested in isolation---in MarkdownRenderer+PageElementsTests.swift---to verify that it produces the expected HTML for a wide variety of inputs.
These tests, or the component, doesn't need to be concerned with what specific combination of symbol or catalog information becomes those inputs.  

To verify that the caller prepares the correct inputs for the components from specific combination of symbol or catalog information,
it's good to add one or a few additional tests---in HTMLRenderingTests.swift---to verify that `SwiftDocC.HTMLRenderer` passes the right inputs to the component.
You don't need to repeat every resulting input that the component's tests are already covering.
In a test pyramid analogy; the test of the caller can be though of as the "integration test" to the component's isolated "unit tests".


If your test is HTMLRenderingTests is rendering many full pages and only verifying small amounts of the output---for example using `contains(_:)`---
it could be an indication that there's a logic in the renderer for a page component that would be beneficial to extract and test more in isolation.

Depending on the ratio between the complexity of the rendering and the complexity of preparing the data for the rendering,
this "component" may either be best suited for an extension method in the HTML module (if most of the complexity is in rendering the data)
or an extension method on the `SwiftDocC.HTMLRenderer` itself (if most of the complexity is in preparing the data).

For example, it may become useful to extract the page's "hero" section into its own function---
not for code reuse but to allow tests in HTMLRenderingTests.swift to verify only the "hero" section without needing to also verifying all the HTML of the overview section, topics, relationships, etc. that are present on the page but not directly relevant to that specific test.
Similarly, it may become useful to extract the HTMLRenderer's code that prepares the data for the Topics section and passes it to the ``MarkdownRenderer/groupedSection(named:groups:)`` component---
again, not for code reuse but to allow tests in HTMLRenderingTests.swift to verify only the Topics section without also verifying all the HTML for the "hero" section before it if the information in the hero sectino isn't directly relevant to that specific test.

## Topics

### Essentials

The HTML element hierarchy is represented using nodes with attributes.

- ``HTMLNode``
- <doc:Tags>
- ``HTMLNode/Attribute``
- ``RenderGoal``

### Resolving links to pages and assets in freeform content.

When encountering links to pages or assets in freeform content; use these types to resolve the links and return the prepared information necessary to render the link or asset.

- ``LinkProvider``
- ``LinkedElement``
- ``LinkedAsset``

### Rendering content block directives

When encountering content block directives in freeform content; use these types to compute the information necessary to render the directive into HTML nodes.

- ``RenderableDirectiveParser``
- ``RenderableDirective``

### Rendering page "components"

Define functions to represent page "components" and call them with their already prepared minimum necessary data. 

- ``MarkdownRenderer/availability(_:moduleNames:)``
- ``MarkdownRenderer/breadcrumbs(references:currentPageNames:isDeprecated:isBeta:)``
- ``MarkdownRenderer/declaration(_:)``
- ``MarkdownRenderer/groupedSection(named:groups:)``
- ``MarkdownRenderer/groupedListSection(named:groups:)``
- ``MarkdownRenderer/parameters(_:)``
- ``MarkdownRenderer/returns(_:)``

### Rendering Markdown to HTML

Convert freeform Markdown content, representing unstructured authored documentation content, into HTML nodes.

- ``MarkdownRenderer``
- ``MarkdownRenderer/visit(_:into:)``

### Formatting 

Convert an HTML element hierarchy into a data representation suitable for serialization. 

- ``HTMLFormatter``
- ``HTMLFormatter/format(_:options:)``
- ``HTMLFormatter/Options``
