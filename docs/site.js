// The site's own script, on top of the theme's. zensical.toml lists this file
// under extra_javascript, and scripts/docs.py copies it in.
//
// The theme draws its search dialog in a shadow root, attached to a div it
// adds to the body, where docs/site.css can't reach. This adds a stylesheet
// to that shadow root, drawing the dialog solid, as site.css draws the
// theme's other surfaces. The classes are the theme's own, minified: after an
// upgrade of Zensical, check that they still name the dialog (.e), its panel
// on a narrow screen (.t), and the scrim behind it (.l).

const SEARCH_STYLE = `
  .e,
  .t {
    background-color: rgb(var(--color-background));
  }
  .e,
  .t,
  .l {
    -webkit-backdrop-filter: none;
    backdrop-filter: none;
  }
`;

function styleShadowRoot(element) {
  const root = element.shadowRoot;
  if (!root || root.querySelector("style[data-site]")) {
    return;
  }
  const style = document.createElement("style");
  style.dataset.site = "";
  style.textContent = SEARCH_STYLE;
  root.appendChild(style);
}

for (const element of document.body.children) {
  styleShadowRoot(element);
}
new MutationObserver((records) => {
  for (const record of records) {
    for (const node of record.addedNodes) {
      if (node instanceof Element) {
        styleShadowRoot(node);
      }
    }
  }
}).observe(document.body, { childList: true });
