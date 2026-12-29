const SVG = 'http://www.w3.org/2000/svg';

/**
 * Makes an element. `on…` are listeners, `vars` CSS custom properties, everything else an attribute; `false`, `null` and `undefined` are left out.
 * Text goes in as text. There is no markup in strings anywhere, and no style attribute, so the page can forbid both.
 */
export function make(tag, props = {}, ...children) {
  return fill(document.createElement(tag), props, children);
}

export function makeSvg(tag, props = {}, ...children) {
  return fill(document.createElementNS(SVG, tag), props, children);
}

export function icon(name, className = '') {
  return makeSvg('svg', { class: `icon ${className}`.trim(), 'aria-hidden': 'true', focusable: 'false' }, makeSvg('use', { href: `#i-${name}` }));
}

function fill(element, props, children) {
  for (const [name, value] of Object.entries(props)) {
    if (value === false || value === null || value === undefined) continue;
    if (name.startsWith('on')) element.addEventListener(name.slice(2), value);
    else if (name === 'vars') for (const [key, v] of Object.entries(value)) element.style.setProperty(`--${key}`, v);
    else element.setAttribute(name, value === true ? '' : value);
  }
  element.append(...children.flat(Infinity).filter((child) => child !== null && child !== undefined && child !== false));
  return element;
}
